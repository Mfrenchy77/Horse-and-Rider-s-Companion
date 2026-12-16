import 'package:bloc/bloc.dart';
import 'package:database_repository/database_repository.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_state.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_helpers.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_sync.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/sport_lenses/sport_lens_calculator.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/sport_lenses/sport_lens_models.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/sport_lenses/sport_lens_repository.dart';

// Only navigation is restored. Profile data and permissions may have changed
// while viewing a lesson or searching.
typedef _BrowseSelection = ({
  SkillTreeV2ViewMode viewMode,
  SkillTreeV2BrowseStep browseStep,
  SkillTreeV2SkillOrigin? skillOrigin,
  SkillCategory? realm,
  String? activityId,
  String? skillId,
  DifficultyState? level,
  Set<String> expandedFamilyIds,
});

class _ProfileSkillCache {
  const _ProfileSkillCache({
    required this.progressBySkillId,
    required this.verificationsBySkillId,
    required this.verificationEvents,
  });

  final Map<String, SkillProgressRecord> progressBySkillId;
  final Map<String, SkillVerificationRecord> verificationsBySkillId;
  final List<VerificationEvent> verificationEvents;
}

class SkillTreeV2Cubit extends Cubit<SkillTreeV2State> {
  SkillTreeV2Cubit({
    required this.repository,
    SkillSubject initialSubject = SkillSubject.rider,
    SportLensRepository? sportLensRepository,
  }) : _sportLensRepository =
           sportLensRepository ?? const SportLensRepository(),
       super(SkillTreeV2State(subject: initialSubject));

  final SkillTreeV2Repository repository;
  final SportLensRepository _sportLensRepository;
  final Map<String, _ProfileSkillCache> _profileCache = {};
  final Map<String, Future<void>> _inFlightProfileLoads = {};
  String? _activeProfileRequestKey;
  final Map<(SkillSubject, SkillCategory), String> _lastExpandedFamilyByRealm =
      {};
  _BrowseSelection? _selectionBeforeSearch;
  _BrowseSelection? _selectionBeforeProfileSkill;

  _BrowseSelection get _selection => (
    viewMode: state.viewMode,
    browseStep: state.browseStep,
    skillOrigin: state.skillOrigin,
    realm: state.realm,
    activityId: state.selectedActivityId,
    skillId: state.selectedSkillId,
    level: state.selectedLevel,
    expandedFamilyIds: state.expandedFamilyIds,
  );

  void _restoreSelection(_BrowseSelection previous) {
    emit(
      state.copyWith(
        viewMode: previous.viewMode,
        searchQuery: '',
        browseStep: previous.browseStep,
        skillOrigin: previous.skillOrigin,
        clearSkillOrigin: previous.skillOrigin == null,
        realm: previous.realm,
        clearRealm: previous.realm == null,
        selectedActivityId: previous.activityId,
        clearSelectedActivity: previous.activityId == null,
        expandedFamilyIds: previous.expandedFamilyIds,
        selectedSkillId: previous.skillId,
        clearSelectedSkill: previous.skillId == null,
        selectedLevel: previous.level,
        clearSelectedLevel: previous.level == null,
        clearActionMessage: true,
      ),
    );
  }

  void _clearReturnSelections() {
    _selectionBeforeSearch = null;
    _selectionBeforeProfileSkill = null;
  }

  SkillTreeV2Store get store => repository.store;

  InMemorySkillTreeV2Store? get _inMemoryStore {
    final current = repository.store;
    if (current is InMemorySkillTreeV2Store) return current;
    if (current is HybridCurriculumSkillTreeV2Store &&
        current.primaryStore is InMemorySkillTreeV2Store) {
      return current.primaryStore as InMemorySkillTreeV2Store;
    }
    return null;
  }

  bool get isInMemoryStore => _inMemoryStore != null;

  Future<void> initialize({
    SkillSubject? initialSubject,
    String? profileDocId,
    String? initialActivityId,
  }) async {
    final subject = initialSubject ?? state.subject;
    _clearReturnSelections();
    _lastExpandedFamilyByRealm.clear();
    emit(
      state.copyWith(
        isLoading: true,
        clearError: true,
        subject: subject,
        clearRealm: true,
        browseStep: SkillTreeV2BrowseStep.landing,
        clearSkillOrigin: true,
        selectedActivityId: initialActivityId,
        clearSelectedActivity: initialActivityId == null,
        searchQuery: '',
        expandedFamilyIds: const {},
        clearSelectedSkill: true,
        clearSelectedLevel: true,
      ),
    );
    try {
      final curriculumFuture = Future.wait<Object>([
        repository.fetchFamilies(),
        repository.fetchSkills(),
      ]);
      final profileFuture = syncProfile(
        subject: subject,
        profileDocId: profileDocId,
      );
      final curriculum = await curriculumFuture;
      if (isClosed) return;
      final families = curriculum[0] as List<SkillFamily>;
      final skills = curriculum[1] as List<CurriculumSkill>;
      final cachedRegistry = SportLensRepository.cachedRegistry;
      final validActivityId = cachedRegistry == null
          ? state.selectedActivityId
          : cachedRegistry.activityById(state.selectedActivityId)?.id;
      emit(
        state.copyWith(
          isLoading: false,
          families: families,
          skills: skills,
          sportLensRegistry: cachedRegistry,
          selectedActivityId: validActivityId,
          clearSelectedActivity:
              cachedRegistry != null && validActivityId == null,
        ),
      );
      if (cachedRegistry == null) {
        _loadSportLensesInBackground();
      }
      await profileFuture;
    } catch (e) {
      if (isClosed) return;
      emit(
        state.copyWith(
          isLoading: false,
          errorMessage: 'Unable to load the Skill Tree.',
        ),
      );
    }
  }

  void _loadSportLensesInBackground() {
    _sportLensRepository.load().then(
      (registry) {
        if (isClosed) return;
        final validActivityId = registry
            .activityById(state.selectedActivityId)
            ?.id;
        emit(
          state.copyWith(
            sportLensRegistry: registry,
            selectedActivityId: validActivityId,
            clearSelectedActivity: validActivityId == null,
          ),
        );
      },
      onError: (_) {},
    );
  }

  Future<void> syncProfile({
    required SkillSubject subject,
    required String? profileDocId,
  }) async {
    final trimmed = profileDocId?.trim();
    final key = (trimmed == null || trimmed.isEmpty)
        ? '${subject.name}:none'
        : '${subject.name}:$trimmed';
    _activeProfileRequestKey = key;
    if (key == state.loadedProfileKey &&
        (state.profileLoadStatus == SkillProfileLoadStatus.loaded ||
            (trimmed == null || trimmed.isEmpty))) {
      return;
    }
    final cached = _profileCache[key];
    if (cached != null) {
      emit(
        state.copyWith(
          progressBySkillId: cached.progressBySkillId,
          verificationsBySkillId: cached.verificationsBySkillId,
          verificationEvents: cached.verificationEvents,
          loadedProfileKey: key,
          profileLoadStatus: SkillProfileLoadStatus.loaded,
        ),
      );
      return;
    }
    if (trimmed != null && trimmed.isNotEmpty) {
      // Immediately clear previous profile progress to avoid stale
      // bleed-through during async profile switching.
      emit(
        state.copyWith(
          progressBySkillId: const {},
          verificationsBySkillId: const {},
          verificationEvents: const [],
          clearLoadedProfileKey: true,
          profileLoadStatus: SkillProfileLoadStatus.loading,
        ),
      );
    }
    final existing = _inFlightProfileLoads[key];
    if (existing != null) return existing;
    final future = _loadProfileData(subject: subject, profileDocId: trimmed)
        .whenComplete(() {
          _inFlightProfileLoads.remove(key);
        });
    _inFlightProfileLoads[key] = future;
    return future;
  }

  Future<void> refreshProfileData({
    required SkillSubject subject,
    required String? profileDocId,
  }) {
    final trimmed = profileDocId?.trim();
    final key = (trimmed == null || trimmed.isEmpty)
        ? '${subject.name}:none'
        : '${subject.name}:$trimmed';
    _activeProfileRequestKey = key;
    return _loadProfileData(subject: subject, profileDocId: trimmed);
  }

  Future<void> _loadProfileData({
    required SkillSubject subject,
    required String? profileDocId,
  }) async {
    final trimmed = profileDocId?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      final noneKey = '${subject.name}:none';
      if (isClosed ||
          (_activeProfileRequestKey != null &&
              _activeProfileRequestKey != noneKey)) {
        return;
      }
      emit(
        state.copyWith(
          progressBySkillId: const {},
          verificationsBySkillId: const {},
          verificationEvents: const [],
          loadedProfileKey: noneKey,
          profileLoadStatus: SkillProfileLoadStatus.idle,
        ),
      );
      return;
    }

    final key = '${subject.name}:$trimmed';
    try {
      final results = await Future.wait<Object>([
        repository.fetchProgress(subject: subject, profileDocId: trimmed),
        repository.fetchVerifications(subject: subject, profileDocId: trimmed),
        repository.fetchVerificationEvents(
          subject: subject,
          profileDocId: trimmed,
        ),
      ]);
      final progress = results[0] as Map<String, SkillProgressRecord>;
      final verifications = results[1] as Map<String, SkillVerificationRecord>;
      final events = results[2] as List<VerificationEvent>;
      _profileCache[key] = _ProfileSkillCache(
        progressBySkillId: progress,
        verificationsBySkillId: verifications,
        verificationEvents: events,
      );
      if (isClosed ||
          (_activeProfileRequestKey != null &&
              _activeProfileRequestKey != key)) {
        return;
      }
      emit(
        state.copyWith(
          progressBySkillId: progress,
          verificationsBySkillId: verifications,
          verificationEvents: events,
          loadedProfileKey: key,
          profileLoadStatus: SkillProfileLoadStatus.loaded,
        ),
      );
    } catch (e, stackTrace) {
      AppLogger.warning(
        LogCategory.skillTree,
        'Failed to load Skill Tree profile data '
        '[subject=${subject.toWireString()}]',
        error: e,
        stackTrace: stackTrace,
      );
      if (isClosed ||
          (_activeProfileRequestKey != null &&
              _activeProfileRequestKey != key)) {
        return;
      }
      emit(
        state.copyWith(
          progressBySkillId: const {},
          verificationsBySkillId: const {},
          verificationEvents: const [],
          clearLoadedProfileKey: true,
          profileLoadStatus: SkillProfileLoadStatus.error,
        ),
      );
    }
  }

  Future<void> selectSubject(
    SkillSubject subject, {
    String? profileDocId,
  }) async {
    if (subject == state.subject) {
      await syncProfile(subject: subject, profileDocId: profileDocId);
      return;
    }
    await switchProfileContext(subject: subject, profileDocId: profileDocId);
  }

  Future<void> switchProfileContext({
    required SkillSubject subject,
    required String? profileDocId,
  }) async {
    _clearReturnSelections();
    _lastExpandedFamilyByRealm.clear();
    emit(
      state.copyWith(
        subject: subject,
        clearRealm: true,
        browseStep: SkillTreeV2BrowseStep.landing,
        clearSkillOrigin: true,
        viewMode: SkillTreeV2ViewMode.browse,
        searchQuery: '',
        expandedFamilyIds: const {},
        clearSelectedSkill: true,
        clearSelectedLevel: true,
        clearActionMessage: true,
      ),
    );
    await syncProfile(subject: subject, profileDocId: profileDocId);
  }

  bool _isValidFamilyForRealm(
    String familyId,
    SkillSubject subject,
    SkillCategory realm,
  ) =>
      state.families.any(
        (f) => f.id == familyId && f.subject == subject && f.realm == realm,
      ) ||
      state.skills.any(
        (s) =>
            s.familyId == familyId &&
            s.subject == subject &&
            s.realm == realm,
      );

  void _rememberExpandedFamily() {
    final realm = state.realm;
    if (realm == null) return;
    final current = state.expandedFamilyIds
        .where((id) => _isValidFamilyForRealm(id, state.subject, realm))
        .firstOrNull;
    if (current != null) {
      _lastExpandedFamilyByRealm[(state.subject, realm)] = current;
    }
  }

  void clearRealm({bool clearActivity = false}) {
    if (_selectionBeforeSearch == null) _rememberExpandedFamily();
    _clearReturnSelections();
    emit(
      state.copyWith(
        clearRealm: true,
        browseStep: SkillTreeV2BrowseStep.landing,
        clearSkillOrigin: true,
        clearSelectedActivity: clearActivity,
        viewMode: SkillTreeV2ViewMode.browse,
        searchQuery: '',
        expandedFamilyIds: const {},
        clearSelectedSkill: true,
        clearSelectedLevel: true,
        clearActionMessage: true,
      ),
    );
  }

  void selectRealm(
    SkillCategory realm, {
    bool preserveOpenSkill = false,
    bool restoreFamily = true,
  }) {
    if (!state.availableRealms.contains(realm)) return;
    final isAlreadyShowingCategory =
        !preserveOpenSkill &&
        realm == state.realm &&
        state.browseStep == SkillTreeV2BrowseStep.category &&
        state.searchQuery.trim().isEmpty &&
        state.viewMode == SkillTreeV2ViewMode.browse &&
        state.selectedSkillId == null;
    final isAlreadyShowingSplitCategory =
        preserveOpenSkill &&
        realm == state.realm &&
        state.browseStep == SkillTreeV2BrowseStep.skill &&
        state.searchQuery.trim().isEmpty &&
        state.viewMode == SkillTreeV2ViewMode.browse;
    if ((isAlreadyShowingCategory || isAlreadyShowingSplitCategory) &&
        (restoreFamily || state.expandedFamilyIds.isEmpty)) {
      return;
    }
    if (_selectionBeforeSearch == null) _rememberExpandedFamily();
    _clearReturnSelections();

    final rememberedFamilyId =
        _lastExpandedFamilyByRealm[(state.subject, realm)];
    final hasRememberedFamily =
        restoreFamily &&
        rememberedFamilyId != null &&
        _isValidFamilyForRealm(rememberedFamilyId, state.subject, realm) &&
        (state.selectedActivity == null ||
            state.activitySkills.any(
              (skill) => skill.familyId == rememberedFamilyId,
            ));
    final nextExpanded = hasRememberedFamily
        ? <String>{rememberedFamilyId}
        : const <String>{};

    if (preserveOpenSkill &&
        state.browseStep == SkillTreeV2BrowseStep.skill &&
        state.selectedSkill != null) {
      emit(
        state.copyWith(
          realm: realm,
          viewMode: SkillTreeV2ViewMode.browse,
          searchQuery: '',
          expandedFamilyIds: nextExpanded,
          clearActionMessage: true,
        ),
      );
      return;
    }

    emit(
      state.copyWith(
        realm: realm,
        browseStep: SkillTreeV2BrowseStep.category,
        clearSkillOrigin: true,
        viewMode: SkillTreeV2ViewMode.browse,
        searchQuery: '',
        expandedFamilyIds: nextExpanded,
        clearSelectedSkill: true,
        clearSelectedLevel: true,
        clearActionMessage: true,
      ),
    );
  }

  void toggleFamilyExpanded(String familyId) {
    final alreadyExpanded = state.expandedFamilyIds.contains(familyId);
    final next = alreadyExpanded ? const <String>{} : <String>{familyId};
    final targetRealm =
        state.realm ??
        state.families.where((f) => f.id == familyId).firstOrNull?.realm;
    if (targetRealm != null) {
      if (alreadyExpanded) {
        _lastExpandedFamilyByRealm.remove((state.subject, targetRealm));
      } else {
        _lastExpandedFamilyByRealm[(state.subject, targetRealm)] = familyId;
      }
    }
    emit(state.copyWith(expandedFamilyIds: next));
  }

  /// Closes an open skill reader back to its category family list, preserving
  /// the expanded family for quick return.
  void closeSkillToCategory() {
    final skill = state.selectedSkill;
    final targetRealm = skill?.realm ?? state.realm;
    if (skill != null && targetRealm != null) {
      _lastExpandedFamilyByRealm[(skill.subject, targetRealm)] = skill.familyId;
    }
    final rememberedFamilyId = targetRealm == null
        ? null
        : _lastExpandedFamilyByRealm[(state.subject, targetRealm)];
    emit(
      state.copyWith(
        browseStep: targetRealm != null
            ? SkillTreeV2BrowseStep.category
            : SkillTreeV2BrowseStep.landing,
        clearSkillOrigin: true,
        realm: targetRealm,
        clearRealm: targetRealm == null,
        expandedFamilyIds: rememberedFamilyId != null
            ? <String>{rememberedFamilyId}
            : state.expandedFamilyIds,
        clearSelectedSkill: true,
        clearSelectedLevel: true,
        clearActionMessage: true,
      ),
    );
  }

  /// A search can be opened on top of a My Skills or verification lesson.
  /// Dismiss its result first without consuming the underlying return point.
  void closeDirectSkill({bool toLanding = false}) {
    if (state.searchQuery.trim().isNotEmpty && !toLanding) {
      _showSearchResults(state.searchQuery);
      return;
    }
    final previous = _selectionBeforeProfileSkill;
    if (previous != null && !toLanding) {
      _selectionBeforeProfileSkill = null;
      _restoreSelection(previous);
      return;
    }
    clearRealm();
  }

  void setViewMode(SkillTreeV2ViewMode mode) {
    if (mode == _selectionBeforeProfileSkill?.viewMode &&
        state.searchQuery.trim().isEmpty) {
      closeDirectSkill();
      return;
    }
    emit(state.copyWith(viewMode: mode, clearActionMessage: true));
  }

  /// Clears any active skill selection (e.g., when navigating to an unknown
  /// skill URL so a stale previously selected skill does not remain open).
  void clearSelection() {
    if (state.selectedSkillId == null &&
        state.selectedLevel == null &&
        state.browseStep != SkillTreeV2BrowseStep.skill) {
      return;
    }
    emit(
      state.copyWith(
        browseStep: state.realm != null
            ? SkillTreeV2BrowseStep.category
            : SkillTreeV2BrowseStep.landing,
        clearSkillOrigin: true,
        clearSelectedSkill: true,
        clearSelectedLevel: true,
        clearActionMessage: true,
      ),
    );
  }

  DifficultyState? _preferredLevelForSkill(
    CurriculumSkill? skill,
    SportLensActivity? activity,
  ) {
    if (skill == null) return null;
    if (activity != null) {
      final credited = creditedLevelsForActivitySkill(
        activity: activity,
        subject: state.subject,
        skillId: skill.id,
      );
      if (credited != null && credited.isNotEmpty) {
        return credited.first;
      }
    }
    return skill.availableLevels.firstOrNull;
  }

  /// Activity narrows lists only. Ignore a stale picker callback if a lesson
  /// or search has opened since the picker was shown.
  void selectActivity(String? activityId) {
    if (state.searchQuery.trim().isNotEmpty ||
        (state.viewMode == SkillTreeV2ViewMode.browse &&
            state.browseStep == SkillTreeV2BrowseStep.skill)) {
      return;
    }
    final activity = state.sportLensRegistry?.activityById(activityId);
    final next = state.copyWith(
      selectedActivityId: activity?.id,
      clearSelectedActivity: activity == null,
      viewMode: SkillTreeV2ViewMode.browse,
      clearSelectedSkill: true,
      clearSelectedLevel: true,
      clearSkillOrigin: true,
      clearActionMessage: true,
    );
    final visible = next.visibleSkills;
    final keepCategory =
        state.viewMode == SkillTreeV2ViewMode.browse &&
        state.realm != null &&
        visible.isNotEmpty;
    final expanded = keepCategory
        ? visible
              .map((skill) => skill.familyId)
              .toSet()
              .intersection(state.expandedFamilyIds)
        : const <String>{};
    _clearReturnSelections();
    emit(
      next.copyWith(
        browseStep: keepCategory
            ? SkillTreeV2BrowseStep.category
            : SkillTreeV2BrowseStep.landing,
        clearRealm: !keepCategory,
        expandedFamilyIds: expanded,
      ),
    );
  }

  /// Opens a skill from its category family list (enables desktop split view).
  void openSkillFromCategory(CurriculumSkill skill, {DifficultyState? level}) {
    if (skill.subject != state.subject) return;
    _clearReturnSelections();
    _lastExpandedFamilyByRealm[(skill.subject, skill.realm)] = skill.familyId;
    final activity = state.selectedActivity;
    final clearActivity =
        activity != null &&
        activity.itemForSkill(skill.subject, skill.id) == null;
    final nextLevel =
        level ??
        _preferredLevelForSkill(skill, clearActivity ? null : activity);
    emit(
      state.copyWith(
        subject: skill.subject,
        realm: skill.realm,
        clearSelectedActivity: clearActivity,
        viewMode: SkillTreeV2ViewMode.browse,
        browseStep: SkillTreeV2BrowseStep.skill,
        skillOrigin: SkillTreeV2SkillOrigin.category,
        expandedFamilyIds: {skill.familyId},
        selectedSkillId: skill.id,
        selectedLevel: nextLevel,
        clearSelectedLevel: nextLevel == null,
        clearActionMessage: true,
      ),
    );
  }

  void openSkillInExplore(
    CurriculumSkill skill, {
    DifficultyState? level,
    SkillTreeV2SkillOrigin origin = SkillTreeV2SkillOrigin.direct,
    bool externalLink = false,
  }) {
    final fromProfile =
        !externalLink &&
        skill.subject == state.subject &&
        state.viewMode != SkillTreeV2ViewMode.browse;
    _selectionBeforeProfileSkill = fromProfile ? _selection : null;
    _selectionBeforeSearch = null;
    if (!fromProfile) {
      _lastExpandedFamilyByRealm[(skill.subject, skill.realm)] = skill.familyId;
    }
    final activity = state.sportLensRegistry?.activityById(
      state.selectedActivityId,
    );
    final clearActivity =
        fromProfile ||
        (activity != null &&
            activity.itemForSkill(skill.subject, skill.id) == null);
    final nextLevel = level ?? skill.availableLevels.firstOrNull;
    emit(
      state.copyWith(
        subject: skill.subject,
        realm: skill.realm,
        clearSelectedActivity: clearActivity,
        viewMode: SkillTreeV2ViewMode.browse,
        browseStep: SkillTreeV2BrowseStep.skill,
        skillOrigin: origin,
        searchQuery: '',
        expandedFamilyIds: {skill.familyId},
        selectedSkillId: skill.id,
        selectedLevel: nextLevel,
        clearSelectedLevel: nextLevel == null,
        clearActionMessage: true,
      ),
    );
  }

  void setMatrixFilter(AbilityMatrixFilter filter) {
    emit(state.copyWith(matrixFilter: filter));
  }

  void setResourceSort(SkillTreeV2ResourceSort sort) {
    emit(state.copyWith(resourceSort: sort));
  }

  // A suggestion from an empty search still belongs to the area that
  // launched it, even though results span the entire subject.
  SkillCategory? get searchOriginRealm => _selectionBeforeSearch?.realm;

  void setSearchQuery(String query) {
    if (query.trim().isEmpty) {
      final previous = _selectionBeforeSearch;
      _selectionBeforeSearch = null;
      if (previous != null) {
        _restoreSelection(previous);
      } else {
        emit(state.copyWith(searchQuery: ''));
      }
      return;
    }
    _selectionBeforeSearch ??= _selection;
    _showSearchResults(query);
  }

  void _showSearchResults(String query) {
    emit(
      state.copyWith(
        searchQuery: query,
        viewMode: SkillTreeV2ViewMode.browse,
        browseStep: SkillTreeV2BrowseStep.landing,
        clearRealm: true,
        expandedFamilyIds: const {},
        clearSkillOrigin: true,
        clearSelectedSkill: true,
        clearSelectedLevel: true,
        clearActionMessage: true,
      ),
    );
  }

  void selectSkill(
    String? skillId, {
    DifficultyState? level,
    SkillTreeV2SkillOrigin? origin,
  }) {
    if (skillId == null) {
      clearSelection();
      return;
    }
    final skill = state.skills.where((s) => s.id == skillId).firstOrNull;
    if (skill == null || skill.subject != state.subject) return;
    if (_selectionBeforeSearch == null &&
        _selectionBeforeProfileSkill == null) {
      _lastExpandedFamilyByRealm[(skill.subject, skill.realm)] = skill.familyId;
    }
    final activity = state.selectedActivity;
    final clearActivity =
        activity != null &&
        activity.itemForSkill(skill.subject, skill.id) == null;
    final nextLevel = (level != null && skill.availableLevels.contains(level))
        ? level
        : skill.availableLevels.firstOrNull;
    final resolvedOrigin =
        origin ??
        (state.searchQuery.trim().isNotEmpty
            ? SkillTreeV2SkillOrigin.direct
            : (state.browseStep == SkillTreeV2BrowseStep.category ||
                      (state.browseStep == SkillTreeV2BrowseStep.skill &&
                          state.skillOrigin ==
                              SkillTreeV2SkillOrigin.category))
            ? SkillTreeV2SkillOrigin.category
            : SkillTreeV2SkillOrigin.direct);
    emit(
      state.copyWith(
        subject: skill.subject,
        realm: skill.realm,
        clearSelectedActivity: clearActivity,
        viewMode: SkillTreeV2ViewMode.browse,
        browseStep: SkillTreeV2BrowseStep.skill,
        skillOrigin: resolvedOrigin,
        expandedFamilyIds: {skill.familyId},
        selectedSkillId: skill.id,
        selectedLevel: nextLevel,
        clearActionMessage: true,
      ),
    );
  }

  void selectLevel(DifficultyState level) {
    final skill = state.selectedSkill;
    if (skill == null || !skill.availableLevels.contains(level)) return;
    emit(state.copyWith(selectedLevel: level));
  }

  Future<bool> setSelfAssessment({
    required String skillId,
    required DifficultyState level,
    required LevelState? levelState,
    required String profileDocId,
    required String actorUid,
    String? actorName,
  }) async {
    final targetSubject = state.subject;
    final trimmedProfile = profileDocId.trim();
    final targetKey = '${targetSubject.name}:$trimmedProfile';
    final baseProgress = Map<String, SkillProgressRecord>.from(
      _profileCache[targetKey]?.progressBySkillId ??
          (state.loadedProfileKey == targetKey
              ? state.progressBySkillId
              : const {}),
    );
    emit(state.copyWith(isSubmitting: true, clearActionMessage: true));
    try {
      await repository.setLevelProgress(
        subject: targetSubject,
        profileDocId: trimmedProfile,
        skillId: skillId,
        level: level,
        state: levelState,
        actorUid: actorUid,
        actorName: actorName,
      );
      final updatedProgress = Map<String, SkillProgressRecord>.from(
        baseProgress,
      );
      final existing = updatedProgress[skillId];
      final nextLevels = Map<DifficultyState, LevelProgress>.from(
        existing?.levels ?? const {},
      );
      final now = DateTime.now().toUtc();
      if (levelState == null || levelState == LevelState.NO_PROGRESS) {
        nextLevels.remove(level);
      } else {
        nextLevels[level] = LevelProgress(
          state: levelState == LevelState.VERIFIED
              ? LevelState.PROFICIENT
              : levelState,
          updatedAt: now,
          updatedByUid: actorUid,
          updatedByName: actorName,
        );
      }
      updatedProgress[skillId] = SkillProgressRecord(
        skillId: skillId,
        subject: targetSubject,
        levels: nextLevels,
        updatedAt: now,
      );
      final cachedTarget = _profileCache[targetKey];
      _profileCache[targetKey] = _ProfileSkillCache(
        progressBySkillId: updatedProgress,
        verificationsBySkillId:
            cachedTarget?.verificationsBySkillId ??
            (state.loadedProfileKey == targetKey
                ? state.verificationsBySkillId
                : const {}),
        verificationEvents:
            cachedTarget?.verificationEvents ??
            (state.loadedProfileKey == targetKey
                ? state.verificationEvents
                : const []),
      );
      final label = switch (levelState) {
        LevelState.LEARNING => 'Marked as Learning.',
        LevelState.PROFICIENT => 'Marked as Proficient.',
        _ => 'Self-assessment cleared.',
      };
      if (isClosed) return true;
      final stillOnTarget =
          state.subject == targetSubject &&
          (_activeProfileRequestKey == null ||
              _activeProfileRequestKey == targetKey);
      if (stillOnTarget) {
        emit(
          state.copyWith(
            isSubmitting: false,
            progressBySkillId: updatedProgress,
            loadedProfileKey: targetKey,
            profileLoadStatus: SkillProfileLoadStatus.loaded,
            actionMessage: label,
          ),
        );
      } else {
        emit(state.copyWith(isSubmitting: false));
      }
      SkillTreeV2Sync.notifyProgressChanged(
        subject: targetSubject,
        profileDocId: trimmedProfile,
      );
      return true;
    } catch (e, stackTrace) {
      AppLogger.warning(
        LogCategory.skillTree,
        'SkillTreeV2 setSelfAssessment failed '
        '[subject=${targetSubject.toWireString()}, skillId=$skillId, '
        'level=${difficultyToKey(level)}]',
        error: e,
        stackTrace: stackTrace,
      );
      if (isClosed) return false;
      emit(
        state.copyWith(
          isSubmitting: false,
          actionMessage: _formatSaveAssessmentError(e),
        ),
      );
      return false;
    }
  }

  String _formatSaveAssessmentError(Object error) {
    if (error is RepositoryException) {
      switch (error.kind) {
        case RepositoryFailureKind.permissionDenied:
        case RepositoryFailureKind.unauthenticated:
          return 'Could not save assessment. Please verify your email or '
              'sign in again.';
        case RepositoryFailureKind.unavailable:
          return 'Could not save assessment because the network is '
              'unavailable. Please try again.';
        case RepositoryFailureKind.notFound:
        case RepositoryFailureKind.invalidArgument:
        case RepositoryFailureKind.unexpected:
          break;
      }
    }
    return 'Could not save assessment. Please try again.';
  }

  Future<bool> applyLocalVerification({
    required CurriculumSkill skill,
    required DifficultyState level,
    required bool verified,
    required String profileDocId,
    required String coachUid,
    required String coachName,
    String? reason,
  }) async {
    final inMemory = _inMemoryStore;
    if (inMemory == null) return false;
    emit(state.copyWith(isSubmitting: true, clearActionMessage: true));
    inMemory.applyVerificationLocally(
      subject: skill.subject,
      profileDocId: profileDocId,
      skillId: skill.id,
      skillName: skill.name,
      level: level,
      verified: verified,
      coachUid: coachUid,
      coachName: coachName,
      reason: reason,
    );
    await _loadProfileData(subject: skill.subject, profileDocId: profileDocId);
    emit(
      state.copyWith(
        isSubmitting: false,
        actionMessage: verified ? 'Level verified.' : 'Verification revoked.',
      ),
    );
    SkillTreeV2Sync.notifyProgressChanged(
      subject: skill.subject,
      profileDocId: profileDocId,
    );
    return true;
  }

  void clearActionMessage() {
    if (state.actionMessage != null) {
      emit(state.copyWith(clearActionMessage: true));
    }
  }
}
