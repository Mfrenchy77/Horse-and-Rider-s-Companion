import 'package:bloc/bloc.dart';
import 'package:database_repository/database_repository.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_state.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_helpers.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_sync.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/sport_lenses/sport_lens_calculator.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/sport_lenses/sport_lens_models.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/sport_lenses/sport_lens_repository.dart';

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
  final Map<(SkillSubject, SkillCategory), (String skillId, DifficultyState?)>
  _lastSelectionByRealm = {};
  ({SkillCategory? realm, String? skillId, DifficultyState? level})?
  _selectionBeforeSearch;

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
    _selectionBeforeSearch = null;
    emit(
      state.copyWith(
        isLoading: true,
        clearError: true,
        subject: subject,
        clearRealm: true,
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
    _selectionBeforeSearch = null;
    emit(
      state.copyWith(
        subject: subject,
        clearRealm: true,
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

  void _rememberRealmSelection() {
    final realm = state.realm;
    final skill = state.selectedSkill;
    if (realm != null &&
        skill != null &&
        skill.subject == state.subject &&
        skill.realm == realm) {
      _lastSelectionByRealm[(state.subject, realm)] = (
        skill.id,
        state.effectiveSelectedLevel,
      );
    }
  }

  void clearRealm() {
    if (_selectionBeforeSearch == null) _rememberRealmSelection();
    _selectionBeforeSearch = null;
    emit(
      state.copyWith(
        clearRealm: true,
        viewMode: SkillTreeV2ViewMode.browse,
        searchQuery: '',
        expandedFamilyIds: const {},
        clearSelectedSkill: true,
        clearSelectedLevel: true,
        clearActionMessage: true,
      ),
    );
  }

  void selectRealm(SkillCategory realm) {
    if (!state.availableRealms.contains(realm)) return;
    if (realm == state.realm &&
        state.searchQuery.trim().isEmpty &&
        state.viewMode == SkillTreeV2ViewMode.browse) {
      return;
    }
    if (_selectionBeforeSearch == null) _rememberRealmSelection();
    _selectionBeforeSearch = null;

    CurriculumSkill? nextSkill;
    DifficultyState? nextLevel;
    final remembered = _lastSelectionByRealm[(state.subject, realm)];
    if (remembered != null) {
      nextSkill = state.skills
          .where(
            (s) =>
                s.id == remembered.$1 &&
                s.subject == state.subject &&
                s.realm == realm &&
                s.status == CurriculumSkillStatus.active,
          )
          .firstOrNull;
      if (nextSkill != null &&
          remembered.$2 != null &&
          nextSkill.availableLevels.contains(remembered.$2)) {
        nextLevel = remembered.$2;
      }
    }
    nextSkill ??= _firstSkillFor(state.skills, state.subject, realm);
    nextLevel ??= nextSkill?.availableLevels.firstOrNull;

    emit(
      state.copyWith(
        realm: realm,
        viewMode: SkillTreeV2ViewMode.browse,
        searchQuery: '',
        expandedFamilyIds: const {},
        selectedSkillId: nextSkill?.id,
        selectedLevel: nextLevel,
        clearSelectedSkill: nextSkill == null,
        clearSelectedLevel: nextSkill == null,
        clearActionMessage: true,
      ),
    );
  }

  void toggleFamilyExpanded(String familyId) {
    final next = Set<String>.from(state.expandedFamilyIds);
    if (!next.add(familyId)) {
      next.remove(familyId);
    }
    emit(state.copyWith(expandedFamilyIds: next));
  }

  void setViewMode(SkillTreeV2ViewMode mode) {
    emit(state.copyWith(viewMode: mode, clearActionMessage: true));
  }

  /// Clears any active skill selection (e.g., when navigating to an unknown
  /// skill URL so a stale previously selected skill does not remain open).
  void clearSelection() {
    if (state.selectedSkillId == null && state.selectedLevel == null) return;
    emit(
      state.copyWith(
        clearSelectedSkill: true,
        clearSelectedLevel: true,
        clearActionMessage: true,
      ),
    );
  }

  List<CurriculumSkill> _activityFilteredSubjectSkills(
    SportLensActivity? activity,
  ) {
    if (activity == null) return state.activeSubjectSkills;
    return filterSkillsForActivity(
      skills: state.activeSubjectSkills,
      activity: activity,
      subject: state.subject,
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

  /// Public "Explore by Activity" filter. Performs zero profile reads and
  /// preserves Subject, profile identity, and recorded progress.
  void selectActivity(String? activityId) {
    final activity = state.sportLensRegistry?.activityById(activityId);
    final trimmedQuery = state.searchQuery.trim();
    if (activity == null) {
      if (state.selectedActivityId == null) return;
      if (trimmedQuery.isNotEmpty) {
        final matching = state.activeSubjectSkills
            .where((skill) => skill.matchesQuery(trimmedQuery))
            .toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
        final keepSelected = matching.any(
          (skill) => skill.id == state.selectedSkillId,
        );
        final nextSkill = keepSelected
            ? state.selectedSkill
            : _selectionBeforeSearch?.realm == null
            ? null
            : matching.firstOrNull;
        final nextLevel = keepSelected
            ? state.selectedLevel
            : nextSkill?.availableLevels.firstOrNull;
        emit(
          state.copyWith(
            clearSelectedActivity: true,
            selectedSkillId: nextSkill?.id,
            selectedLevel: nextLevel,
            clearSelectedSkill: nextSkill == null,
            clearSelectedLevel: nextLevel == null,
            clearActionMessage: true,
          ),
        );
        return;
      }
      emit(
        state.copyWith(
          clearSelectedActivity: true,
          clearActionMessage: true,
        ),
      );
      return;
    }

    final mapped = _activityFilteredSubjectSkills(activity);
    final currentRealmHasMapped =
        state.realm != null && mapped.any((s) => s.realm == state.realm);
    final nextRealm = currentRealmHasMapped ? state.realm : null;
    final visible = trimmedQuery.isNotEmpty
        ? (mapped.where((s) => s.matchesQuery(trimmedQuery)).toList()
            ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)))
        : (nextRealm == null
              ? mapped
              : mapped.where((s) => s.realm == nextRealm).toList());
    final keepSelected = visible.any((s) => s.id == state.selectedSkillId);
    final nextSkill = keepSelected
        ? state.selectedSkill
        : (trimmedQuery.isNotEmpty && _selectionBeforeSearch?.realm == null)
        ? null
        : visible.firstOrNull;
    final nextLevel = keepSelected
        ? state.selectedLevel
        : _preferredLevelForSkill(nextSkill, activity);

    emit(
      state.copyWith(
        selectedActivityId: activity.id,
        viewMode: SkillTreeV2ViewMode.browse,
        realm: nextRealm,
        clearRealm: nextRealm == null,
        selectedSkillId: nextSkill?.id,
        selectedLevel: nextLevel,
        clearSelectedSkill: nextSkill == null,
        clearSelectedLevel: nextLevel == null,
        clearActionMessage: true,
      ),
    );
  }

  void openSkillInExplore(CurriculumSkill skill, {DifficultyState? level}) {
    _selectionBeforeSearch = null;
    final activity = state.selectedActivity;
    final clearActivity =
        activity != null &&
        activity.itemForSkill(skill.subject, skill.id) == null;
    emit(
      state.copyWith(
        subject: skill.subject,
        realm: skill.realm,
        clearSelectedActivity: clearActivity,
        viewMode: SkillTreeV2ViewMode.browse,
        searchQuery: '',
        expandedFamilyIds: {skill.familyId},
        selectedSkillId: skill.id,
        selectedLevel: level ?? skill.availableLevels.firstOrNull,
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

  void setSearchQuery(String query) {
    final trimmed = query.trim();
    final activity = state.selectedActivity;
    final pool = _activityFilteredSubjectSkills(activity);
    if (trimmed.isEmpty) {
      final previous = _selectionBeforeSearch;
      _selectionBeforeSearch = null;
      if (previous == null) {
        emit(state.copyWith(searchQuery: query));
        return;
      }
      final prevInPool =
          previous.skillId != null &&
          pool.any((skill) => skill.id == previous.skillId);
      final nextRealm =
          activity != null &&
              previous.realm != null &&
              !pool.any((skill) => skill.realm == previous.realm)
          ? null
          : previous.realm;
      final fallbackSkill = prevInPool
          ? null
          : (nextRealm == null
                ? (activity != null ? pool.firstOrNull : null)
                : pool.where((skill) => skill.realm == nextRealm).firstOrNull);
      final nextSkillId = prevInPool ? previous.skillId : fallbackSkill?.id;
      final nextLevel = prevInPool
          ? previous.level
          : _preferredLevelForSkill(fallbackSkill, activity);
      emit(
        state.copyWith(
          searchQuery: query,
          realm: nextRealm,
          clearRealm: nextRealm == null,
          selectedSkillId: nextSkillId,
          clearSelectedSkill: nextSkillId == null,
          selectedLevel: nextLevel,
          clearSelectedLevel: nextLevel == null,
        ),
      );
      return;
    }

    if (_selectionBeforeSearch == null) {
      _rememberRealmSelection();
      _selectionBeforeSearch = (
        realm: state.realm,
        skillId: state.selectedSkillId,
        level: state.selectedLevel,
      );
    }
    final matching = pool
        .where((skill) => skill.matchesQuery(trimmed))
        .toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final keepSelected = matching.any(
      (skill) => skill.id == state.selectedSkillId,
    );
    final nextSkill = keepSelected
        ? state.selectedSkill
        : _selectionBeforeSearch?.realm == null
        ? null
        : matching.firstOrNull;
    final nextLevel = keepSelected
        ? state.selectedLevel
        : _preferredLevelForSkill(nextSkill, activity);
    emit(
      state.copyWith(
        searchQuery: query,
        selectedSkillId: nextSkill?.id,
        selectedLevel: nextLevel,
        clearSelectedSkill: nextSkill == null,
        clearSelectedLevel: nextLevel == null,
      ),
    );
  }

  void selectSkill(String? skillId, {DifficultyState? level}) {
    if (skillId == null) {
      emit(state.copyWith(clearSelectedSkill: true, clearSelectedLevel: true));
      return;
    }
    final skill = state.skills.where((s) => s.id == skillId).firstOrNull;
    if (skill == null) return;
    final activity = state.selectedActivity;
    final clearActivity =
        activity != null &&
        activity.itemForSkill(skill.subject, skill.id) == null;
    final nextLevel = (level != null && skill.availableLevels.contains(level))
        ? level
        : skill.availableLevels.firstOrNull;
    emit(
      state.copyWith(
        subject: skill.subject,
        realm: skill.realm,
        clearSelectedActivity: clearActivity,
        viewMode: SkillTreeV2ViewMode.browse,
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

  CurriculumSkill? _firstSkillFor(
    List<CurriculumSkill> skills,
    SkillSubject subject,
    SkillCategory realm,
  ) {
    final matching =
        skills
            .where(
              (s) =>
                  s.status == CurriculumSkillStatus.active &&
                  s.subject == subject &&
                  s.realm == realm,
            )
            .toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return matching.firstOrNull;
  }
}
