import 'package:database_repository/database_repository.dart';
import 'package:equatable/equatable.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_helpers.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/sport_lenses/sport_lens_calculator.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/sport_lenses/sport_lens_models.dart';

enum SkillTreeV2ViewMode { browse, summary, matrix }

/// Progressive-disclosure browsing step in Explore mode (Final Direction D).
enum SkillTreeV2BrowseStep { landing, category, skill }

/// How the active skill was opened on desktop vs. narrow layouts.
enum SkillTreeV2SkillOrigin { category, direct }

enum AbilityMatrixFilter { needsReview, verified, allWithActivity }

class SkillTreeV2State extends Equatable {
  const SkillTreeV2State({
    this.isLoading = true,
    this.isSubmitting = false,
    this.errorMessage,
    this.actionMessage,
    this.subject = SkillSubject.rider,
    this.realm,
    this.selectedActivityId,
    this.sportLensRegistry,
    this.profileLoadStatus = SkillProfileLoadStatus.idle,
    this.viewMode = SkillTreeV2ViewMode.browse,
    this.browseStep = SkillTreeV2BrowseStep.landing,
    this.skillOrigin,
    this.matrixFilter = AbilityMatrixFilter.needsReview,
    this.resourceSort = SkillTreeV2ResourceSort.helpfulness,
    this.searchQuery = '',
    this.families = const [],
    this.skills = const [],
    this.expandedFamilyIds = const {},
    this.selectedSkillId,
    this.selectedLevel,
    this.progressBySkillId = const {},
    this.verificationsBySkillId = const {},
    this.verificationEvents = const [],
    this.loadedProfileKey,
  });

  final bool isLoading;
  final bool isSubmitting;
  final String? errorMessage;
  final String? actionMessage;
  final SkillSubject subject;
  final SkillCategory? realm;
  final String? selectedActivityId;
  final SportLensRegistry? sportLensRegistry;
  final SkillProfileLoadStatus profileLoadStatus;
  final SkillTreeV2ViewMode viewMode;
  final SkillTreeV2BrowseStep browseStep;
  final SkillTreeV2SkillOrigin? skillOrigin;
  final AbilityMatrixFilter matrixFilter;
  final SkillTreeV2ResourceSort resourceSort;
  final String searchQuery;
  final List<SkillFamily> families;
  final List<CurriculumSkill> skills;
  final Set<String> expandedFamilyIds;
  final String? selectedSkillId;
  final DifficultyState? selectedLevel;
  final Map<String, SkillProgressRecord> progressBySkillId;
  final Map<String, SkillVerificationRecord> verificationsBySkillId;
  final List<VerificationEvent> verificationEvents;
  final String? loadedProfileKey;

  // Retain the browse filter for Back, but search the entire current subject.
  SportLensActivity? get selectedActivity => searchQuery.trim().isNotEmpty
      ? null
      : sportLensRegistry?.activityById(selectedActivityId);

  List<DifficultyState>? creditedLevelsForSelectedActivity(String skillId) {
    // The activity may still filter the adjacent category pane. It must
    // never hide a difficulty in the open lesson.
    if (browseStep == SkillTreeV2BrowseStep.skill) return null;
    final activity = selectedActivity;
    if (activity == null) return null;
    return creditedLevelsForActivitySkill(
      activity: activity,
      subject: subject,
      skillId: skillId,
    );
  }

  List<SkillCategory> get availableRealms => realmsForSubject(subject);

  List<CurriculumSkill> get subjectSkills =>
      skills.where((s) => s.subject == subject).toList();

  List<CurriculumSkill> get activeSubjectSkills => subjectSkills
      .where((s) => s.status == CurriculumSkillStatus.active)
      .toList();

  List<CurriculumSkill> get activitySkills {
    final activity = selectedActivity;
    if (activity == null) return activeSubjectSkills;
    return filterSkillsForActivity(
      skills: activeSubjectSkills,
      activity: activity,
      subject: subject,
    );
  }

  List<SkillFamily> get realmFamilies =>
      families.where((f) => f.subject == subject && f.realm == realm).toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  List<CurriculumSkill> get visibleSkills {
    final activity = selectedActivity;
    final pool = activity == null
        ? activeSubjectSkills
        : filterSkillsForActivity(
            skills: activeSubjectSkills,
            activity: activity,
            subject: subject,
          );
    final trimmed = searchQuery.trim();
    if (trimmed.isNotEmpty) {
      return pool.where((s) => s.matchesQuery(trimmed)).toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    }
    if (realm != null) {
      return pool.where((s) => s.realm == realm).toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    }
    if (activity != null) {
      return List<CurriculumSkill>.from(pool)
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    }
    return const [];
  }

  CurriculumSkill? get selectedSkill {
    if (selectedSkillId == null) return null;
    for (final skill in skills) {
      if (skill.id == selectedSkillId) return skill;
    }
    return null;
  }

  DifficultyState? get effectiveSelectedLevel {
    final skill = selectedSkill;
    if (skill == null || skill.availableLevels.isEmpty) return null;
    final credited = creditedLevelsForSelectedActivity(skill.id);
    final allowedLevels = (credited != null && credited.isNotEmpty)
        ? [
            for (final level in skill.availableLevels)
              if (credited.contains(level)) level,
          ]
        : skill.availableLevels;
    final effectiveLevels = allowedLevels.isNotEmpty
        ? allowedLevels
        : skill.availableLevels;
    if (selectedLevel != null && effectiveLevels.contains(selectedLevel)) {
      return selectedLevel;
    }
    return effectiveLevels.first;
  }

  SkillTreeV2State copyWith({
    bool? isLoading,
    bool? isSubmitting,
    String? errorMessage,
    bool clearError = false,
    String? actionMessage,
    bool clearActionMessage = false,
    SkillSubject? subject,
    SkillCategory? realm,
    bool clearRealm = false,
    String? selectedActivityId,
    bool clearSelectedActivity = false,
    SportLensRegistry? sportLensRegistry,
    SkillProfileLoadStatus? profileLoadStatus,
    SkillTreeV2ViewMode? viewMode,
    SkillTreeV2BrowseStep? browseStep,
    SkillTreeV2SkillOrigin? skillOrigin,
    bool clearSkillOrigin = false,
    AbilityMatrixFilter? matrixFilter,
    SkillTreeV2ResourceSort? resourceSort,
    String? searchQuery,
    List<SkillFamily>? families,
    List<CurriculumSkill>? skills,
    Set<String>? expandedFamilyIds,
    String? selectedSkillId,
    bool clearSelectedSkill = false,
    DifficultyState? selectedLevel,
    bool clearSelectedLevel = false,
    Map<String, SkillProgressRecord>? progressBySkillId,
    Map<String, SkillVerificationRecord>? verificationsBySkillId,
    List<VerificationEvent>? verificationEvents,
    String? loadedProfileKey,
    bool clearLoadedProfileKey = false,
  }) {
    return SkillTreeV2State(
      isLoading: isLoading ?? this.isLoading,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      actionMessage: clearActionMessage
          ? null
          : (actionMessage ?? this.actionMessage),
      subject: subject ?? this.subject,
      realm: clearRealm ? null : (realm ?? this.realm),
      selectedActivityId: clearSelectedActivity
          ? null
          : (selectedActivityId ?? this.selectedActivityId),
      sportLensRegistry: sportLensRegistry ?? this.sportLensRegistry,
      profileLoadStatus: profileLoadStatus ?? this.profileLoadStatus,
      viewMode: viewMode ?? this.viewMode,
      browseStep: browseStep ?? this.browseStep,
      skillOrigin: clearSkillOrigin
          ? null
          : (skillOrigin ?? this.skillOrigin),
      matrixFilter: matrixFilter ?? this.matrixFilter,
      resourceSort: resourceSort ?? this.resourceSort,
      searchQuery: searchQuery ?? this.searchQuery,
      families: families ?? this.families,
      skills: skills ?? this.skills,
      expandedFamilyIds: expandedFamilyIds ?? this.expandedFamilyIds,
      selectedSkillId: clearSelectedSkill
          ? null
          : (selectedSkillId ?? this.selectedSkillId),
      selectedLevel: clearSelectedLevel
          ? null
          : (selectedLevel ?? this.selectedLevel),
      progressBySkillId: progressBySkillId ?? this.progressBySkillId,
      verificationsBySkillId:
          verificationsBySkillId ?? this.verificationsBySkillId,
      verificationEvents: verificationEvents ?? this.verificationEvents,
      loadedProfileKey: clearLoadedProfileKey
          ? null
          : (loadedProfileKey ?? this.loadedProfileKey),
    );
  }

  @override
  List<Object?> get props => [
    isLoading,
    isSubmitting,
    errorMessage,
    actionMessage,
    subject,
    realm,
    selectedActivityId,
    sportLensRegistry,
    profileLoadStatus,
    viewMode,
    browseStep,
    skillOrigin,
    matrixFilter,
    resourceSort,
    searchQuery,
    families,
    skills,
    expandedFamilyIds,
    selectedSkillId,
    selectedLevel,
    progressBySkillId,
    verificationsBySkillId,
    verificationEvents,
    loadedProfileKey,
  ];
}
