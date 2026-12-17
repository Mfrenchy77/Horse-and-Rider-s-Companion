// ignore_for_file: lines_longer_than_80_chars

import 'package:database_repository/database_repository.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/CommonWidgets/appbar_title.dart';
import 'package:horseandriderscompanion/CommonWidgets/themed_app_bar.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_shell_scope.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/guest_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/skill_tree_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/Connections/connection_repository.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/Dialogs/AddHorseDialog/add_horse_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/HorseProfile/horse_profile_page.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/RiderProfile/Logbook/rider_logbook_page.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/RiderProfile/profile_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/create_resource_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/resource_update_skills_dialog.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_cubit.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_state.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_helpers.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_recommendations.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_sync.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/sport_lenses/sport_lens_models.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/ability_summary_v2_view.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/curriculum_draft_dialogs.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/curriculum_import_dialog.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/curriculum_revision_dialogs.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/illustrated_category_gallery.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/instructor_ability_matrix_v2_view.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_detail_v2_panel.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_family_list_v2.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_tree_motion.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_tree_v2_header.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/suggest_improvement_dialog.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Utilities/share_helper.dart';
import 'package:horseandriderscompanion/Utilities/view_utils.dart';
import 'package:horseandriderscompanion/horse_and_rider_icons.dart';

class SkillTreeV2View extends StatefulWidget {
  const SkillTreeV2View({
    super.key,
    this.repository,
    this.enableLocalInstructorPreview = false,
    this.enableCurriculumPublishing = kEnableCurriculumPublishing,
    this.initialSkillId,
    this.initialLevel,
    this.onReturnToSkillCaller,
    this.initialStartDiscover = false,
    this.initialActivityId,
    this.onPickCurriculumImportFile,
  });

  final SkillTreeV2Repository? repository;
  final bool enableLocalInstructorPreview;
  final bool enableCurriculumPublishing;
  final String? initialSkillId;
  final DifficultyState? initialLevel;
  final VoidCallback? onReturnToSkillCaller;
  final bool initialStartDiscover;
  final String? initialActivityId;
  final CurriculumImportFilePicker? onPickCurriculumImportFile;

  static InMemorySkillTreeV2Store _previewProgressStore =
      InMemorySkillTreeV2Store();

  @visibleForTesting
  static void resetPreviewStoreForTest() {
    _previewProgressStore = InMemorySkillTreeV2Store();
  }

  static SkillTreeV2Repository defaultRepository() {
    if (Firebase.apps.isEmpty) {
      return SkillTreeV2Repository(
        store: HybridCurriculumSkillTreeV2Store(
          primaryStore: _previewProgressStore,
        ),
      );
    }
    return SkillTreeV2Repository(store: FirestoreSkillTreeV2Store());
  }

  @override
  State<SkillTreeV2View> createState() => _SkillTreeV2ViewState();
}

class _SkillTreeV2ViewState extends State<SkillTreeV2View> {
  late final SkillTreeV2Cubit _cubit;
  final ScrollController _scrollController = ScrollController();
  final ScrollController _listScrollController = ScrollController();
  final ScrollController _detailScrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final FocusNode _searchOpenerFocusNode = FocusNode();
  final FocusScopeNode _contentFocusScopeNode = FocusScopeNode();
  bool _isSearchOpen = false;
  // The same logical list or lesson can move between scroll controllers.
  // Keep its position by screen identity, local to this profile and branch.
  PageStorageBucket _positions = PageStorageBucket();
  String? _pendingInitialSkillId;
  DifficultyState? _pendingInitialLevel;
  bool _pendingInitialIsExternal = false;
  bool _openedViaExternalSkillLink = false;
  VoidCallback? _skillLinkCaller;
  bool _suppressNextSubjectSwitch = false;
  bool _browsingHorseSkillsFromRider = false;
  bool _detailOpenedFromMySkills = false;
  (String skillId, DifficultyState? level)? _riderSkillBeforeHorseBrowse;
  LocalHistoryEntry? _localHistoryEntry;
  bool _suppressLocalHistoryRemovalCallback = false;
  final Object _headerSlotToken = Object();
  ShellTopBarController? _shellController;
  bool _isAdminEditMode = false;
  bool _isPreviewingDraft = true;
  bool _hasUnsavedDraftChanges = false;
  bool _isDraftBusy = false;
  SkillTreeCurriculumDraft? _draft;
  CurriculumPublicationStatus _publicationStatus =
      CurriculumPublicationStatus.idle;
  bool _isRecoveryBusy = false;
  List<String> _contributorNames = const [];
  String? _readerSectionSkillId;
  SkillDetailSection _readerSection = SkillDetailSection.standards;
  late final SkillTreeV2Repository _repository;

  bool _isVerifiedAdmin(AppState appState) =>
      !appState.isGuest && appState.user.emailVerified && appState.isAdmin;

  void _invalidateCurriculumCache() {
    final store = _repository.store;
    if (store is FirestoreSkillTreeV2Store) {
      store.invalidateCache();
    } else if (store is HybridCurriculumSkillTreeV2Store) {
      store.invalidateCache();
    }
  }

  Future<void> _loadContributorNames() async {
    try {
      final repo = context.read<SkillTreeSuggestionsRepository?>();
      if (repo == null) return;
      final names = await repo.fetchPublicContributorNames();
      if (!mounted || names.isEmpty) return;
      setState(() => _contributorNames = names);
    } catch (_) {
      // Non-blocking community recognition load.
    }
  }

  Future<void> _loadPublicationStatus() async {
    final appState = context.read<AppCubit>().state;
    if (!_isVerifiedAdmin(appState)) return;
    try {
      final draftRepo = context.read<SkillTreeDraftRepository?>();
      if (draftRepo == null) return;
      final status = await draftRepo.fetchPublicationStatus();
      if (!mounted) return;
      setState(() => _publicationStatus = status);
    } catch (_) {
      // Non-blocking status check.
    }
  }

  Future<void> _resumeInterruptedPublication() async {
    final draftRepo = context.read<SkillTreeDraftRepository?>();
    if (draftRepo == null) return;
    setState(() => _isRecoveryBusy = true);
    try {
      final published = await draftRepo.publishDraft(
        resumeFailedPublication: true,
      );
      _invalidateCurriculumCache();
      await _loadPublicationStatus();
      if (!mounted) return;
      setState(() {
        _draft = null;
        _hasUnsavedDraftChanges = false;
        _isAdminEditMode = false;
        _isPreviewingDraft = false;
        _isRecoveryBusy = false;
      });
      await _cubit.initialize(
        initialSubject: _cubit.state.subject,
        profileDocId: _profileDocIdFor(
          context.read<AppCubit>().state,
          _cubit.state.subject,
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Resumed and completed Curriculum Revision '
            '#${published.revisionNumber}.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isRecoveryBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not resume publication: $e')),
      );
    }
  }

  Future<void> _discardInterruptedPublication() async {
    final draftRepo = context.read<SkillTreeDraftRepository?>();
    if (draftRepo == null) return;
    final confirmed = await showAppGlassDialog<bool>(
      context: context,
      builder: (dialogContext) => AppGlassDialog(
        title: const Text('Discard Unpublished Changes?'),
        content: const Text(
          'This clears the interrupted publication attempt. The live Skill '
          'Tree and your saved curriculum draft remain intact.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirmDiscardInterruptedPublicationButton'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Discard Unpublished Changes'),
          ),
        ],
      ),
    );
    if (!(confirmed ?? false) || !mounted) return;

    setState(() => _isRecoveryBusy = true);
    try {
      await draftRepo.discardFailedPublication();
      await _loadPublicationStatus();
      if (!mounted) return;
      setState(() => _isRecoveryBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Interrupted publication attempt discarded.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isRecoveryBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not discard publication: $e')),
      );
    }
  }

  SkillTreeV2State _effectiveState(SkillTreeV2State publishedState) {
    final draft = _draft;
    if (draft == null || !_isPreviewingDraft) return publishedState;
    return publishedState.copyWith(
      families: draft.families,
      skills: draft.skills,
    );
  }

  Future<void> _toggleAdminEditMode(SkillTreeV2State publishedState) async {
    if (_isAdminEditMode) {
      setState(() {
        _isAdminEditMode = false;
      });
      return;
    }

    setState(() {
      _isAdminEditMode = true;
      _isPreviewingDraft = true;
      _isDraftBusy = true;
    });
    if (publishedState.realm == null) {
      _cubit.selectRealm(publishedState.availableRealms.first);
    }

    try {
      final draftRepo = context.read<SkillTreeDraftRepository?>();
      final remoteDraft = await draftRepo?.fetchDraft();
      final status = await draftRepo?.fetchPublicationStatus();
      if (!mounted) return;
      setState(() {
        if (status != null) _publicationStatus = status;
        _draft ??=
            remoteDraft ??
            SkillTreeCurriculumDraft(
              families: List<SkillFamily>.from(publishedState.families),
              skills: List<CurriculumSkill>.from(publishedState.skills),
            );
        _isDraftBusy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _draft ??= SkillTreeCurriculumDraft(
          families: List<SkillFamily>.from(publishedState.families),
          skills: List<CurriculumSkill>.from(publishedState.skills),
        );
        _isDraftBusy = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Loaded local draft fallback: $e')),
      );
    }
  }

  Future<void> _saveDraft() async {
    final draft = _draft;
    if (draft == null) return;
    final draftRepo = context.read<SkillTreeDraftRepository?>();
    if (draftRepo == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Draft repository is not configured.')),
      );
      return;
    }

    setState(() => _isDraftBusy = true);
    try {
      final saved = await draftRepo.saveDraft(draft);
      if (!mounted) return;
      setState(() {
        _draft = saved;
        _hasUnsavedDraftChanges = false;
        _isDraftBusy = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Curriculum draft saved (not yet published).'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isDraftBusy = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to save draft: $e')));
    }
  }

  Future<void> _discardDraft() async {
    final confirmed = await showAppGlassDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Discard Curriculum Draft?'),
        content: const Text(
          'This will discard all draft curriculum edits and revert to the '
          'published curriculum. User progress is unaffected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (!(confirmed ?? false) || !mounted) return;

    setState(() => _isDraftBusy = true);
    try {
      final draftRepo = context.read<SkillTreeDraftRepository?>();
      await draftRepo?.discardDraft();
      if (!mounted) return;
      setState(() {
        _draft = null;
        _hasUnsavedDraftChanges = false;
        _isAdminEditMode = false;
        _isPreviewingDraft = false;
        _isDraftBusy = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Curriculum draft discarded.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isDraftBusy = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to discard draft: $e')));
    }
  }

  Future<void> _addOrEditFamily(
    SkillTreeV2State effectiveState, {
    SkillFamily? initial,
  }) async {
    final draft =
        _draft ??
        SkillTreeCurriculumDraft(
          families: List<SkillFamily>.from(effectiveState.families),
          skills: List<CurriculumSkill>.from(effectiveState.skills),
        );
    final result = await showAppGlassDialog<SkillFamily>(
      context: context,
      builder: (_) => EditSkillFamilyDialog(
        initialFamily: initial,
        defaultSubject: effectiveState.subject,
        defaultRealm:
            effectiveState.realm ?? effectiveState.availableRealms.first,
        existingFamilyIds: draft.families.map((f) => f.id).toSet(),
        defaultSortOrder: effectiveState.realmFamilies.length + 1,
      ),
    );
    if (result == null || !mounted) return;

    final updatedFamilies = List<SkillFamily>.from(draft.families);
    final existingIdx = updatedFamilies.indexWhere((f) => f.id == result.id);
    if (existingIdx >= 0) {
      updatedFamilies[existingIdx] = result;
    } else {
      updatedFamilies.add(result);
    }

    setState(() {
      _draft = SkillTreeCurriculumDraft(
        families: updatedFamilies,
        skills: draft.skills,
        updatedByUid: draft.updatedByUid,
        updatedByName: draft.updatedByName,
        updatedAt: draft.updatedAt,
      );
      _hasUnsavedDraftChanges = true;
      _isPreviewingDraft = true;
    });
    if (!effectiveState.expandedFamilyIds.contains(result.id)) {
      _cubit.toggleFamilyExpanded(result.id);
    }
  }

  Future<void> _addOrEditSkill(
    SkillTreeV2State effectiveState, {
    required SkillFamily family,
    CurriculumSkill? initial,
  }) async {
    final draft =
        _draft ??
        SkillTreeCurriculumDraft(
          families: List<SkillFamily>.from(effectiveState.families),
          skills: List<CurriculumSkill>.from(effectiveState.skills),
        );
    final publishedSkill = initial == null
        ? null
        : _cubit.state.skills.where((s) => s.id == initial.id).firstOrNull;
    final familySkillCount = draft.skills
        .where((s) => s.familyId == family.id)
        .length;
    final result = await showAppGlassDialog<CurriculumSkill>(
      context: context,
      builder: (_) => EditCurriculumSkillDialog(
        initialSkill: initial,
        publishedSkill: publishedSkill,
        family: family,
        allSkills: draft.skills,
        existingSkillIds: draft.skills.map((s) => s.id).toSet(),
        defaultSortOrder: familySkillCount + 1,
        initialExpandedLevel: initial == null
            ? null
            : effectiveState.effectiveSelectedLevel,
      ),
    );
    if (result == null || !mounted) return;

    final updatedSkills = List<CurriculumSkill>.from(draft.skills);
    final existingIdx = updatedSkills.indexWhere((s) => s.id == result.id);
    if (existingIdx >= 0) {
      updatedSkills[existingIdx] = result;
    } else {
      updatedSkills.add(result);
    }

    setState(() {
      _draft = SkillTreeCurriculumDraft(
        families: draft.families,
        skills: updatedSkills,
        updatedByUid: draft.updatedByUid,
        updatedByName: draft.updatedByName,
        updatedAt: draft.updatedAt,
      );
      _hasUnsavedDraftChanges = true;
      _isPreviewingDraft = true;
    });
    _cubit.selectSkill(result.id);
  }

  Future<void> _openDraftPreview(SkillTreeV2State publishedState) async {
    final draft = _draft;
    if (draft == null) return;
    await showAppGlassDialog<void>(
      context: context,
      builder: (_) => DraftPreviewDialog(
        publishedFamilies: publishedState.families,
        publishedSkills: publishedState.skills,
        draftFamilies: draft.families,
        draftSkills: draft.skills,
        isPreviewingDraft: _isPreviewingDraft,
        onTogglePreview: (value) {
          setState(() {
            _isPreviewingDraft = value;
          });
        },
      ),
    );
  }

  Future<void> _openImportCurriculumDialog(
    SkillTreeV2State publishedState,
  ) async {
    final draft =
        _draft ??
        SkillTreeCurriculumDraft(
          families: List<SkillFamily>.from(publishedState.families),
          skills: List<CurriculumSkill>.from(publishedState.skills),
        );
    final imported = await showAppGlassDialog<SkillTreeCurriculumDraft>(
      context: context,
      builder: (_) => CurriculumImportDialog(
        publishedFamilies: publishedState.families,
        publishedSkills: publishedState.skills,
        currentDraftFamilies: draft.families,
        currentDraftSkills: draft.skills,
        onPickFile: widget.onPickCurriculumImportFile,
      ),
    );
    if (imported == null || !mounted) return;

    setState(() {
      _draft = SkillTreeCurriculumDraft(
        families: imported.families,
        skills: imported.skills,
        updatedByUid: draft.updatedByUid,
        updatedByName: draft.updatedByName,
        updatedAt: draft.updatedAt,
      );
      _hasUnsavedDraftChanges = true;
      _isPreviewingDraft = true;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Imported curriculum into draft (unsaved). Review changes, '
          'Save Draft, then Publish when ready.',
        ),
      ),
    );
  }

  Future<void> _openPublishDialog(SkillTreeV2State publishedState) async {
    final draft = _draft;
    final draftRepo = context.read<SkillTreeDraftRepository?>();
    if (draft == null || draftRepo == null) return;
    final published = await showAppGlassDialog<CurriculumRevisionSummary>(
      context: context,
      builder: (_) => CurriculumPublishDialog(
        publishedFamilies: publishedState.families,
        publishedSkills: publishedState.skills,
        draftFamilies: draft.families,
        draftSkills: draft.skills,
        publishingEnabled: widget.enableCurriculumPublishing,
        onPublish: (notes) async {
          if (_hasUnsavedDraftChanges) {
            await draftRepo.saveDraft(draft);
          }
          return draftRepo.publishDraft(notes: notes);
        },
      ),
    );
    if (published == null || !mounted) return;
    _invalidateCurriculumCache();
    await _loadPublicationStatus();
    if (!mounted) return;
    setState(() {
      _draft = null;
      _hasUnsavedDraftChanges = false;
      _isAdminEditMode = false;
      _isPreviewingDraft = false;
    });
    await _cubit.initialize(
      initialSubject: _cubit.state.subject,
      profileDocId: _profileDocIdFor(
        context.read<AppCubit>().state,
        _cubit.state.subject,
      ),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Published Curriculum Revision #${published.revisionNumber}.',
        ),
      ),
    );
  }

  Future<void> _openRevisionHistory(SkillTreeV2State publishedState) async {
    final draftRepo = context.read<SkillTreeDraftRepository?>();
    if (draftRepo == null) return;
    await showAppGlassDialog<void>(
      context: context,
      builder: (_) => CurriculumRevisionHistoryDialog(
        draftRepository: draftRepo,
        currentFamilies: publishedState.families,
        currentSkills: publishedState.skills,
        publishingEnabled: widget.enableCurriculumPublishing,
        onRestored: (_) {
          _invalidateCurriculumCache();
          _loadPublicationStatus();
          _loadContributorNames();
          _cubit.initialize(
            initialSubject: _cubit.state.subject,
            profileDocId: _profileDocIdFor(
              context.read<AppCubit>().state,
              _cubit.state.subject,
            ),
          );
        },
      ),
    );
  }

  Widget _buildAdminDraftBanner(
    BuildContext context,
    SkillTreeV2State publishedState,
    SkillTreeV2State effectiveState,
  ) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('skillTreeV2AdminDraftBanner'),
      padding: const EdgeInsets.all(AppTokens.spaceMd),
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(
          color: theme.colorScheme.tertiary.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppTokens.spaceSm,
        children: [
          if (_publicationStatus.needsAttention)
            CurriculumPublicationRecoveryBanner(
              status: _publicationStatus,
              publishingEnabled: widget.enableCurriculumPublishing,
              isBusy: _isRecoveryBusy,
              onResume: _resumeInterruptedPublication,
              onDiscard: _discardInterruptedPublication,
            ),
          Row(
            children: [
              const Icon(Icons.edit_note_outlined, size: 20),
              const SizedBox(width: AppTokens.spaceSm),
              Expanded(
                child: Text(
                  _isPreviewingDraft
                      ? (_hasUnsavedDraftChanges
                            ? 'Admin Draft Mode · Unsaved draft changes'
                            : 'Admin Draft Mode · Previewing draft')
                      : 'Admin Draft Mode · Viewing published curriculum',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (_isDraftBusy)
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          Wrap(
            spacing: AppTokens.spaceSm,
            runSpacing: AppTokens.spaceXs,
            children: [
              if (_isAdminEditMode)
                FilledButton.tonalIcon(
                  key: const Key('draftAddFamilyButton'),
                  onPressed: _isDraftBusy
                      ? null
                      : () => _addOrEditFamily(effectiveState),
                  icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                  label: const Text('Add Skill Family'),
                ),
              OutlinedButton.icon(
                key: const Key('draftImportButton'),
                onPressed: _isDraftBusy
                    ? null
                    : () => _openImportCurriculumDialog(publishedState),
                icon: const Icon(Icons.upload_file_outlined, size: 18),
                label: const Text('Import Curriculum'),
              ),
              OutlinedButton.icon(
                key: const Key('draftPreviewButton'),
                onPressed: _isDraftBusy
                    ? null
                    : () => _openDraftPreview(publishedState),
                icon: const Icon(Icons.compare_arrows_outlined, size: 18),
                label: Text(
                  _isPreviewingDraft ? 'Preview Changes' : 'Switch to Draft',
                ),
              ),
              FilledButton.icon(
                key: const Key('draftSaveButton'),
                onPressed: _isDraftBusy ? null : _saveDraft,
                icon: const Icon(Icons.save_outlined, size: 18),
                label: const Text('Save Draft'),
              ),
              TextButton.icon(
                key: const Key('draftDiscardButton'),
                onPressed: _isDraftBusy ? null : _discardDraft,
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                label: const Text('Discard Changes'),
              ),
              OutlinedButton.icon(
                key: const Key('draftRevisionHistoryButton'),
                onPressed: _isDraftBusy
                    ? null
                    : () => _openRevisionHistory(publishedState),
                icon: const Icon(Icons.history_outlined, size: 18),
                label: const Text('Revision History'),
              ),
              if (widget.enableCurriculumPublishing)
                FilledButton.tonalIcon(
                  key: const Key('draftPublishButton'),
                  onPressed: _isDraftBusy
                      ? null
                      : () => _openPublishDialog(publishedState),
                  icon: const Icon(Icons.publish_outlined, size: 18),
                  label: const Text('Publish Curriculum'),
                )
              else
                const Tooltip(
                  message: 'Publishing is currently disabled in production.',
                  child: OutlinedButton(
                    key: Key('draftPublishDisabledButton'),
                    onPressed: null,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.publish_outlined, size: 18),
                        SizedBox(width: 8),
                        Text('Publish (Future Workflow)'),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _pendingInitialSkillId = widget.initialSkillId;
    _pendingInitialLevel = widget.initialLevel;
    _pendingInitialIsExternal = widget.initialSkillId != null;
    final appState = context.read<AppCubit>().state;
    final initialSubject = appState.isForRider
        ? SkillSubject.rider
        : SkillSubject.horse;
    SkillTreeV2Repository? providedRepo;
    try {
      providedRepo = context.read<SkillTreeV2Repository?>();
    } catch (_) {
      providedRepo = null;
    }
    _repository =
        widget.repository ?? providedRepo ?? _resolveDefaultRepository();
    _cubit =
        SkillTreeV2Cubit(
          repository: _repository,
          initialSubject: initialSubject,
        )..initialize(
          initialSubject: initialSubject,
          profileDocId: _profileDocIdFor(appState, initialSubject),
          initialActivityId: widget.initialActivityId,
        );
    _loadPublicationStatus();
    _loadContributorNames();
    GuestSpotlightTour.skillTreeHooks = GuestSpotlightSkillTreeHooks(
      expandFirstFamily: _expandFirstFamilyForTour,
      ensureSkillSelected: _ensureSkillSelectedForTour,
      showFamilyList: _showFamilyListForTour,
    );
    SkillTreeSpotlightTour.hooks = SkillTreeSpotlightHooks(
      showCategories: _showCategoriesForTour,
      showFamilyList: _showFamilyListForTour,
      expandFirstFamily: _expandFirstFamilyForTour,
      ensureSkillSelected: _ensureSkillSelectedForTour,
      selectSecondLevelIfAvailable: _selectSecondLevelForTour,
      expandGuidance: () {},
    );
  }

  @override
  void didUpdateWidget(covariant SkillTreeV2View oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialSkillId != null &&
        (widget.initialSkillId != oldWidget.initialSkillId ||
            widget.initialLevel != oldWidget.initialLevel ||
            widget.onReturnToSkillCaller != oldWidget.onReturnToSkillCaller)) {
      _pendingInitialSkillId = widget.initialSkillId;
      _pendingInitialLevel = widget.initialLevel;
      _pendingInitialIsExternal = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _applyPendingInitialSkillIfReady(
            context.read<AppCubit>(),
            _cubit.state,
          );
        }
      });
    } else if (oldWidget.initialSkillId != null &&
        widget.initialSkillId == null) {
      _skillLinkCaller = null;
      _pendingInitialSkillId = null;
      _pendingInitialLevel = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || widget.initialSkillId != null) return;
        _returnFromHorseBrowse();
        _showAllCategories(preserveDiscoverQuery: widget.initialStartDiscover);
      });
    } else if (!oldWidget.initialStartDiscover &&
        widget.initialStartDiscover &&
        widget.initialSkillId == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || widget.initialSkillId != null) return;
        _returnFromHorseBrowse();
        _showAllCategories(preserveDiscoverQuery: true);
      });
    } else if (widget.initialActivityId != oldWidget.initialActivityId &&
        widget.initialActivityId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _cubit.selectActivity(widget.initialActivityId);
      });
    }
  }

  void _applyPendingInitialSkillIfReady(
    AppCubit appCubit,
    SkillTreeV2State state,
  ) {
    if (!mounted ||
        state.isLoading ||
        state.skills.isEmpty ||
        _pendingInitialSkillId == null) {
      return;
    }
    final targetId = _pendingInitialSkillId!;
    final targetLevel = _pendingInitialLevel;
    final isExternal = _pendingInitialIsExternal;
    _skillLinkCaller = isExternal ? widget.onReturnToSkillCaller : null;
    setState(() {
      _pendingInitialSkillId = null;
      _pendingInitialLevel = null;
      _pendingInitialIsExternal = false;
    });

    final resolved =
        state.skills.where((s) => s.id == targetId).firstOrNull ??
        state.skills.where((s) => s.legacyIds.contains(targetId)).firstOrNull;
    if (resolved == null) {
      _openedViaExternalSkillLink = false;
      _cubit.clearSelection();
      _syncLocalHistoryEntry();
      return;
    }

    final resolvedLevel =
        targetLevel != null && resolved.availableLevels.contains(targetLevel)
        ? targetLevel
        : resolved.availableLevels.firstOrNull;

    final currentIsForRider = appCubit.state.isForRider;
    final targetIsForRider = resolved.subject == SkillSubject.rider;
    // A new link replaces an offstage search or My Skills reader. An in-tree
    // Horse browse still needs its own Rider return context and difficulty.
    if (isExternal) {
      _isSearchOpen = false;
      _searchFocusNode.unfocus();
      _searchController.clear();
      if (_skillLinkCaller != null || targetIsForRider || !currentIsForRider) {
        _detailOpenedFromMySkills = false;
      }
    }
    if (_skillLinkCaller != null) {
      _riderSkillBeforeHorseBrowse = null;
    } else if (!targetIsForRider &&
        currentIsForRider &&
        !_browsingHorseSkillsFromRider) {
      final previous = state.selectedSkill;
      _riderSkillBeforeHorseBrowse = previous?.subject == SkillSubject.rider
          ? (previous!.id, state.effectiveSelectedLevel)
          : null;
    } else if (targetIsForRider) {
      _riderSkillBeforeHorseBrowse = null;
    }
    _browsingHorseSkillsFromRider = !targetIsForRider && currentIsForRider;
    _openedViaExternalSkillLink =
        isExternal &&
        (_skillLinkCaller != null || !_browsingHorseSkillsFromRider);
    if (!_browsingHorseSkillsFromRider &&
        currentIsForRider != targetIsForRider) {
      _suppressNextSubjectSwitch = true;
      appCubit.setSkillSubject(isForRider: targetIsForRider);
    }
    _cubit.syncProfile(
      subject: resolved.subject,
      profileDocId: _profileDocIdFor(appCubit.state, resolved.subject),
    );
    _readerSectionSkillId = null;
    _readerSection = SkillDetailSection.standards;
    _cubit.openSkillInExplore(
      resolved,
      level: resolvedLevel,
      externalLink: isExternal,
    );

    _syncDesktopHeaderSlot();
    _syncLocalHistoryEntry();
    _resetDetailScrollToTop();
  }

  SkillTreeV2Repository _resolveDefaultRepository() =>
      SkillTreeV2View.defaultRepository();

  void _selectRelatedSkill(String skillId) {
    final state = _cubit.state;
    final target = state.skills.where((s) => s.id == skillId).firstOrNull;
    if (target == null) return;
    _readerSectionSkillId = null;
    _readerSection = SkillDetailSection.standards;
    if (target.subject == state.subject) {
      _cubit.selectSkill(
        skillId,
        origin: state.skillOrigin ?? SkillTreeV2SkillOrigin.direct,
      );
      _syncLocalHistoryEntry();
      _resetDetailScrollToTop();
      return;
    }

    // Resolve the destination together with its profile or read-only context.
    _pendingInitialSkillId = skillId;
    _pendingInitialLevel = state.effectiveSelectedLevel;
    _pendingInitialIsExternal = false;
    _applyPendingInitialSkillIfReady(context.read<AppCubit>(), state);
  }

  void _openSearch() {
    if (_isSearchOpen) {
      if (_searchFocusNode.canRequestFocus) {
        _searchFocusNode.requestFocus();
      }
      return;
    }
    setState(() => _isSearchOpen = true);
    _syncDesktopHeaderSlot();
    _syncLocalHistoryEntry();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _searchFocusNode.canRequestFocus) {
        _searchFocusNode.requestFocus();
      }
    });
  }

  void _closeSearch({bool restoreOpenerFocus = false}) {
    if (!_isSearchOpen && _cubit.state.searchQuery.isEmpty) return;
    setState(() => _isSearchOpen = false);
    _searchController.clear();
    _cubit.setSearchQuery('');
    _syncDesktopHeaderSlot();
    _syncLocalHistoryEntry();
    if (restoreOpenerFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _searchOpenerFocusNode.canRequestFocus) {
          _searchOpenerFocusNode.requestFocus();
        }
      });
    }
  }

  void _onSearchQueryChanged(String query) {
    _cubit.setSearchQuery(query);
    if (query.trim().isNotEmpty) _scrollListToTop();
    _syncLocalHistoryEntry();
    _syncDesktopHeaderSlot();
  }

  Future<void> _showActivityFilterDialog(SkillTreeV2State state) async {
    final activities =
        state.sportLensRegistry?.activities ?? const <SportLensActivity>[];
    if (activities.isEmpty) return;
    final picked = await showAppGlassDialog<String?>(
      context: context,
      builder: (dialogContext) => AppGlassDialog(
        title: const Text('Browse by activity'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 360),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  key: const Key('skillTreeV2ActivityOptionAll'),
                  leading: Icon(
                    state.selectedActivityId == null
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                  ),
                  title: const Text('All activities'),
                  onTap: () => Navigator.of(dialogContext).pop(''),
                ),
                for (final activity in activities)
                  ListTile(
                    key: Key('skillTreeV2ActivityOption_${activity.id}'),
                    leading: Icon(
                      state.selectedActivityId == activity.id
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                    ),
                    title: Text(activity.label),
                    onTap: () => Navigator.of(dialogContext).pop(activity.id),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (!mounted || picked == null) return;
    setState(() => _detailOpenedFromMySkills = false);
    _cubit.selectActivity(picked.isEmpty ? null : picked);
    _syncLocalHistoryEntry();
    _syncDesktopHeaderSlot();
  }

  Future<void> _handleLogPracticeForSkill({
    required BuildContext context,
    required AppState appState,
    required CurriculumSkill skill,
    required DifficultyState? selectedLevel,
    required CoachingConnection? coachingLink,
    required String? profileDocId,
  }) async {
    if (_isHorseBrowse(appState) ||
        appState.isGuest ||
        appState.usersProfile == null ||
        skill.status == CurriculumSkillStatus.retired) {
      return;
    }
    final activeHorse =
        !appState.isForRider &&
            appState.horseProfile != null &&
            !appState.horseProfile!.isArchived
        ? appState.horseProfile
        : null;
    final tag = PracticedSkillTag(
      skillId: skill.id,
      skillName: skill.name,
      subject: skill.subject.name,
      level: selectedLevel?.name.toLowerCase(),
    );
    final saved = await RiderLogbookPage.addEntry(
      context,
      initialHorse: activeHorse,
      horseConnection: activeHorse != null ? coachingLink : null,
      initialType: RiderLogType.training,
      initialPracticedSkills: [tag],
    );
    if ((saved ?? false) && mounted) {
      await _cubit.refreshProfileData(
        subject: _cubit.state.subject,
        profileDocId: profileDocId,
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shellController?.unregisterHeaderSlot(_headerSlotToken);
    _shellController = NavigationShellScope.controllerOf(context);
    _syncDesktopHeaderSlot();
  }

  void _syncDesktopHeaderSlot() {
    final controller = _shellController;
    if (controller == null) return;
    final state = _cubit.state;
    final isVerifiedAdmin = _isVerifiedAdmin(context.read<AppCubit>().state);
    controller.registerHeaderSlot(
      _headerSlotToken,
      ShellHeaderSlotConfig(
        semanticHeading: 'Skill Tree',
        preferredWidth: AppTokens.minTouchTarget * 2,
        compactWidth: AppTokens.minTouchTarget * 2,
        revisionKey: (
          _isSearchOpen,
          _isAdminEditMode,
          isVerifiedAdmin,
          state.viewMode,
          state.browseStep,
          state.selectedSkillId != null,
          state.selectedActivityId,
        ),
        searchBuilder: _isSearchOpen
            ? (_, colors) => SkillTreeAppBarSearchField(
                controller: _searchController,
                focusNode: _searchFocusNode,
                foregroundColor: colors.foreground,
                mutedForegroundColor: colors.mutedForeground,
                fillColor: colors.inputFill,
                borderColor: colors.inputBorder,
                onChanged: _onSearchQueryChanged,
                onClose: () => _closeSearch(restoreOpenerFocus: true),
              )
            : null,
        builder: (_, _, colors) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              key: const Key('skillTreeV2AppBarSearchButton'),
              focusNode: _searchOpenerFocusNode,
              tooltip: 'Search skills',
              style: IconButton.styleFrom(
                fixedSize: const Size.square(AppTokens.minTouchTarget),
                foregroundColor: colors.foreground,
                hoverColor: colors.hoverFill,
                focusColor: colors.hoverFill,
              ),
              icon: const Icon(Icons.search),
              onPressed: _isSearchOpen
                  ? () => _closeSearch(restoreOpenerFocus: true)
                  : _openSearch,
            ),
            _buildOverflowMenu(foreground: colors.foreground),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _shellController?.unregisterHeaderSlot(_headerSlotToken);
    GuestSpotlightTour.skillTreeHooks = null;
    SkillTreeSpotlightTour.hooks = null;
    _localHistoryEntry = null;
    _searchController.dispose();
    _searchFocusNode.dispose();
    _searchOpenerFocusNode.dispose();
    _contentFocusScopeNode.dispose();
    _scrollController.dispose();
    _listScrollController.dispose();
    _detailScrollController.dispose();
    _cubit.close();
    super.dispose();
  }

  void _expandFirstFamilyForTour() {
    if (!mounted) return;
    _prepareCategoryForTour();
    final state = _cubit.state;
    final visible = state.visibleSkills;
    for (final family in state.realmFamilies) {
      final hasSkills = visible.any((s) => s.familyId == family.id);
      if (!hasSkills) continue;
      if (!state.expandedFamilyIds.contains(family.id)) {
        _cubit.toggleFamilyExpanded(family.id);
      }
      return;
    }
  }

  void _ensureSkillSelectedForTour() {
    if (!mounted) return;
    _prepareCategoryForTour();
    final state = _cubit.state;
    if (state.browseStep == SkillTreeV2BrowseStep.skill &&
        state.selectedSkill != null) {
      return;
    }

    final visible = state.visibleSkills;
    for (final family in state.realmFamilies) {
      final familySkills =
          visible.where((s) => s.familyId == family.id).toList()
            ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      if (familySkills.isEmpty) continue;
      if (!state.expandedFamilyIds.contains(family.id)) {
        _cubit.toggleFamilyExpanded(family.id);
      }
      _cubit.openSkillFromCategory(familySkills.first);
      _syncLocalHistoryEntry();
      return;
    }
  }

  void _showCategoriesForTour() {
    if (!mounted) return;
    final state = _cubit.state;
    if (_isSearchOpen ||
        state.searchQuery.isNotEmpty ||
        state.viewMode != SkillTreeV2ViewMode.browse ||
        state.browseStep != SkillTreeV2BrowseStep.landing) {
      _showAllCategories(preserveDiscoverQuery: true);
    }
  }

  void _showFamilyListForTour() {
    if (!mounted) return;
    _prepareCategoryForTour();
    if (_cubit.state.browseStep == SkillTreeV2BrowseStep.skill) {
      _cubit.closeSkillToCategory();
    }
    // Back from the skills step must expose the family list on phones, even
    // if this category remembers a previously opened family.
    final expanded = _cubit.state.expandedFamilyIds.firstOrNull;
    if (expanded != null) _cubit.toggleFamilyExpanded(expanded);
    _syncLocalHistoryEntry();
  }

  void _prepareCategoryForTour() {
    final state = _cubit.state;
    if (state.isLoading) return;
    if (_isSearchOpen || state.searchQuery.trim().isNotEmpty) {
      _closeSearch();
    }
    if (state.realm == null ||
        state.browseStep == SkillTreeV2BrowseStep.landing ||
        state.viewMode != SkillTreeV2ViewMode.browse ||
        state.searchQuery.trim().isNotEmpty) {
      final activeRealms = state.activitySkills.map((s) => s.realm).toSet();
      final realm = state.availableRealms
          .where(activeRealms.contains)
          .firstOrNull;
      if (realm == null) return;
      _cubit.selectRealm(realm);
      _syncLocalHistoryEntry();
    }
  }

  void _selectSecondLevelForTour() {
    if (!mounted) return;
    final skill = _cubit.state.selectedSkill;
    if (skill == null || skill.availableLevels.length < 2) return;
    _cubit.selectLevel(skill.availableLevels[1]);
  }

  void _resetDetailScrollToTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_detailScrollController.hasClients) {
        _detailScrollController.jumpTo(0);
      } else if (_cubit.state.browseStep == SkillTreeV2BrowseStep.skill &&
          _scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    });
  }

  bool get _canReturnToSkillCaller =>
      _openedViaExternalSkillLink &&
      _skillLinkCaller != null &&
      _cubit.state.browseStep == SkillTreeV2BrowseStep.skill;

  bool _returnToSkillCaller() {
    if (!_canReturnToSkillCaller) return false;
    final restore = _skillLinkCaller!;
    _skillLinkCaller = null;
    restore();
    return true;
  }

  bool get _hasInternalBackState {
    final state = _cubit.state;
    return _isSearchOpen ||
        _canReturnToSkillCaller ||
        state.searchQuery.trim().isNotEmpty ||
        _browsingHorseSkillsFromRider ||
        _detailOpenedFromMySkills ||
        state.viewMode != SkillTreeV2ViewMode.browse ||
        (state.browseStep != SkillTreeV2BrowseStep.landing &&
            !_openedViaExternalSkillLink);
  }

  void _syncLocalHistoryEntry() {
    final route = ModalRoute.of(context);
    if (route == null) return;
    if (_hasInternalBackState && _localHistoryEntry == null) {
      final entry = LocalHistoryEntry(onRemove: _onLocalHistoryRemoved);
      _localHistoryEntry = entry;
      route.addLocalHistoryEntry(entry);
    } else if (!_hasInternalBackState && _localHistoryEntry != null) {
      final entry = _localHistoryEntry;
      _localHistoryEntry = null;
      _suppressLocalHistoryRemovalCallback = true;
      try {
        entry?.remove();
      } finally {
        _suppressLocalHistoryRemovalCallback = false;
      }
    }
  }

  void _onLocalHistoryRemoved() {
    _localHistoryEntry = null;
    if (_suppressLocalHistoryRemovalCallback || !mounted) return;
    _stepBackInternally();
  }

  bool get _compact => MediaQuery.sizeOf(context).width < 900;

  void _stepBackInternally() {
    final state = _cubit.state;
    final reading =
        state.browseStep == SkillTreeV2BrowseStep.skill &&
        state.viewMode == SkillTreeV2ViewMode.browse;
    // Unwind the innermost surface first. Searching while reading leaves
    // both the original reader and its caller underneath the results.
    if (_isSearchOpen || state.searchQuery.trim().isNotEmpty) {
      if (reading && state.searchQuery.trim().isNotEmpty) {
        _cubit.closeDirectSkill();
      } else {
        _closeSearch(restoreOpenerFocus: true);
        return;
      }
    } else if (_returnToSkillCaller()) {
      return;
    } else if (state.viewMode == SkillTreeV2ViewMode.matrix) {
      _cubit.setViewMode(SkillTreeV2ViewMode.summary);
    } else if (state.viewMode == SkillTreeV2ViewMode.summary) {
      _cubit.setViewMode(SkillTreeV2ViewMode.browse);
    } else if (reading &&
        state.skillOrigin == SkillTreeV2SkillOrigin.category) {
      _cubit.closeSkillToCategory();
    } else if (_isHorseBrowse(context.read<AppCubit>().state) &&
        (reading || state.browseStep == SkillTreeV2BrowseStep.landing)) {
      _returnFromHorseBrowse();
      return;
    } else if (reading) {
      _detailOpenedFromMySkills = false;
      _cubit.closeDirectSkill();
    } else if (_compact && state.expandedFamilyIds.isNotEmpty) {
      _cubit.toggleFamilyExpanded(state.expandedFamilyIds.first);
    } else {
      _showAllCategories();
      return;
    }
    _syncDesktopHeaderSlot();
    _syncLocalHistoryEntry();
  }

  void _scrollListToTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final controller = _listScrollController.hasClients
          ? _listScrollController
          : _scrollController;
      if (controller.hasClients) controller.jumpTo(0);
    });
  }

  void _selectCategory(SkillCategory realm) {
    _openedViaExternalSkillLink = false;
    _detailOpenedFromMySkills = false;
    _cubit.selectRealm(realm, restoreFamily: !_compact);
    _scrollListToTop();
    _syncDesktopHeaderSlot();
    _syncLocalHistoryEntry();
  }

  void _showCategoryFamilies() {
    final state = _cubit.state;
    if (state.browseStep == SkillTreeV2BrowseStep.skill) {
      _cubit.closeSkillToCategory();
    }
    final family = _cubit.state.expandedFamilyIds.firstOrNull;
    if (family != null) _cubit.toggleFamilyExpanded(family);
    _syncDesktopHeaderSlot();
    _syncLocalHistoryEntry();
  }

  void _selectViewMode(SkillTreeV2ViewMode mode) {
    if (mode != SkillTreeV2ViewMode.browse &&
        _isHorseBrowse(context.read<AppCubit>().state)) {
      _returnFromHorseBrowse(showMySkills: true);
      return;
    }
    setState(() {
      _detailOpenedFromMySkills = false;
      _openedViaExternalSkillLink = false;
    });
    if (_isSearchOpen) {
      _isSearchOpen = false;
      _searchController.clear();
      _cubit.setSearchQuery('');
    }
    _cubit.setViewMode(mode);
    _syncDesktopHeaderSlot();
    _syncLocalHistoryEntry();
  }

  void _returnFromHorseBrowse({bool showMySkills = false}) {
    final appState = context.read<AppCubit>().state;
    if (!_isHorseBrowse(appState)) return;
    _closeSearch();
    final previous = _riderSkillBeforeHorseBrowse;
    final returnToSummary = showMySkills || _detailOpenedFromMySkills;
    final previousSkill = _cubit.state.skills
        .where((skill) => skill.id == previous?.$1)
        .firstOrNull;
    setState(() {
      _browsingHorseSkillsFromRider = false;
      _openedViaExternalSkillLink = false;
      _detailOpenedFromMySkills = false;
      _riderSkillBeforeHorseBrowse = null;
      _pendingInitialSkillId = null;
      _pendingInitialLevel = null;
    });
    _cubit.switchProfileContext(
      subject: SkillSubject.rider,
      profileDocId: _profileDocIdFor(appState, SkillSubject.rider),
    );
    if (returnToSummary) {
      _cubit.setViewMode(SkillTreeV2ViewMode.summary);
    } else if (previousSkill != null) {
      _cubit.openSkillInExplore(previousSkill, level: previous?.$2);
    }
    _syncDesktopHeaderSlot();
    _syncLocalHistoryEntry();
    _resetDetailScrollToTop();
  }

  List<String> _pathFor(SkillTreeV2State state) {
    if (state.viewMode != SkillTreeV2ViewMode.browse) {
      return [state.viewMode.name];
    }
    final skill = state.selectedSkill;
    final reading =
        state.browseStep == SkillTreeV2BrowseStep.skill && skill != null;
    if (state.searchQuery.trim().isNotEmpty) {
      return ['search', if (reading) 'skill:${skill.id}'];
    }
    if (reading) {
      return [
        if (state.skillOrigin == SkillTreeV2SkillOrigin.category) ...[
          'category:${skill.realm.name}',
          if (_compact) 'family:${skill.familyId}',
          if (_compact) 'skillCard:${skill.id}',
        ] else if (_detailOpenedFromMySkills)
          'summary',
        'skill:${skill.id}',
      ];
    }
    final family = state.expandedFamilyIds.firstOrNull;
    return [
      if (state.realm != null) 'category:${state.realm!.name}',
      if (_compact && family != null) 'familyCard:$family',
      if (_compact && family != null) 'family:$family',
    ];
  }

  void _openSkillFromCategory(CurriculumSkill skill, {DifficultyState? level}) {
    _openedViaExternalSkillLink = false;
    _detailOpenedFromMySkills = false;
    _readerSectionSkillId = null;
    _readerSection = SkillDetailSection.standards;
    _cubit.openSkillFromCategory(skill, level: level);
    _syncDesktopHeaderSlot();
    _syncLocalHistoryEntry();
    _resetDetailScrollToTop();
  }

  void _openSkillDirectly(
    CurriculumSkill skill, {
    DifficultyState? level,
    bool fromMySkills = false,
  }) {
    if (!_isSearchOpen) _openedViaExternalSkillLink = false;
    if (!_isSearchOpen) _detailOpenedFromMySkills = fromMySkills;
    _readerSectionSkillId = null;
    _readerSection = SkillDetailSection.standards;
    if (!fromMySkills && _cubit.state.searchQuery.trim().isNotEmpty) {
      _cubit.selectSkill(
        skill.id,
        level: level,
        origin: SkillTreeV2SkillOrigin.direct,
      );
    } else {
      _cubit.openSkillInExplore(skill, level: level);
    }
    _syncDesktopHeaderSlot();
    _syncLocalHistoryEntry();
    _resetDetailScrollToTop();
  }

  void _showAllCategories({bool preserveDiscoverQuery = false}) {
    setState(() {
      _detailOpenedFromMySkills = false;
      _openedViaExternalSkillLink = false;
      _isSearchOpen = false;
    });
    _searchController.clear();
    _cubit.clearRealm();
    _syncDesktopHeaderSlot();
    _syncLocalHistoryEntry();
    final hasSkillQuery = widget.initialSkillId != null;
    final clearDiscoverQuery =
        !preserveDiscoverQuery && widget.initialStartDiscover;
    if (!_browsingHorseSkillsFromRider &&
        (hasSkillQuery || clearDiscoverQuery)) {
      GoRouter.maybeOf(context)?.go('/SkillTree');
    }
  }

  void _handleAppBarBack(BuildContext context) {
    if (_hasInternalBackState) {
      if (_localHistoryEntry != null) {
        Navigator.of(context).maybePop();
      } else {
        _stepBackInternally();
      }
      return;
    }
    final cubit = context.read<AppCubit>()..changeIndex(0);
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      final appState = cubit.state;
      if (!appState.isForRider &&
          appState.horseProfile != null &&
          appState.horseId.isNotEmpty) {
        router.goNamed(
          HorseProfilePage.name,
          pathParameters: {HorseProfilePage.pathParams: appState.horseId},
        );
      } else {
        router.go(ProfilePage.path);
      }
    }
  }

  String? _profileDocIdFor(AppState appState, SkillSubject subject) {
    if (subject == SkillSubject.rider) {
      final rider = appState.isViewing
          ? appState.viewingProfile
          : appState.usersProfile;
      return rider?.email;
    }
    return _isHorseBrowse(appState) ? null : appState.horseProfile?.id;
  }

  bool _isHorseBrowse(AppState appState) =>
      _browsingHorseSkillsFromRider && appState.isForRider;

  SkillSubject _subjectForAppState(AppState appState) =>
      _isHorseBrowse(appState) || !appState.isForRider
      ? SkillSubject.horse
      : SkillSubject.rider;

  CoachingConnection? _activeCoachingLink(
    AppState appState,
    ConnectionsState? connectionState,
    SkillSubject subject,
  ) {
    if (appState.isGuest ||
        connectionState == null ||
        connectionState.email != appState.usersProfile?.email.toLowerCase()) {
      return null;
    }
    if (subject == SkillSubject.rider) {
      final rider = appState.isViewing
          ? appState.viewingProfile
          : appState.usersProfile;
      if (!appState.isViewing || rider == null) return null;
      return connectionState.instructorFor(rider.email);
    }
    final horse = appState.horseProfile;
    if (horse == null || horse.isArchived) return null;
    return connectionState.connections
        .where(
          (link) =>
              link.kind == 'horse' &&
              link.status == 'accepted' &&
              link.coach == connectionState.email &&
              link.horseId == horse.id &&
              link.learner == horse.currentOwnerId.toLowerCase() &&
              link.ownershipVersion == horse.ownershipVersion,
        )
        .firstOrNull;
  }

  Future<void> _handleVerifyLevel({
    required BuildContext context,
    required CurriculumSkill skill,
    required DifficultyState level,
    required bool verified,
    required CoachingConnection? coachingLink,
    required String? profileDocId,
    required AppState appState,
  }) async {
    if (_isHorseBrowse(appState)) return;
    final reasonController = TextEditingController();
    final confirmed = await showAppGlassDialog<bool>(
      context: context,
      builder: (dialogContext) => AppGlassDialog(
        title: Text(
          verified ? 'Verify Proficient Level' : 'Revoke Verification',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppTokens.spaceSm,
          children: [
            Text(
              verified
                  ? 'Verify ${skill.name} '
                        '(${difficultyDisplayLabel(level)}) as Proficient?'
                  : 'Revoke verification for ${skill.name} '
                        '(${difficultyDisplayLabel(level)})? '
                        'The self-assessment record will remain intact.',
            ),
            if (!verified)
              TextField(
                controller: reasonController,
                decoration: const InputDecoration(
                  labelText: 'Optional reason',
                  border: OutlineInputBorder(),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(verified ? 'Verify' : 'Revoke'),
          ),
        ],
      ),
    );
    final reason = reasonController.text.trim();
    reasonController.dispose();

    if (!(confirmed ?? false) || !context.mounted) return;

    if (coachingLink != null) {
      final connections = context.read<ConnectionsCubit?>();
      if (connections == null) return;
      final result = await connections.submit({
        'action': verified ? 'verifySkillLevel' : 'revokeSkillLevel',
        'id': coachingLink.id,
        'version': coachingLink.version,
        'recordId': ViewUtils.createId(),
        'skillId': skill.id,
        'level': level.name,
        if (!verified && reason.isNotEmpty) 'reason': reason,
      });
      if (!context.mounted) return;
      final ok = result?['verified'] == verified;
      if (ok && profileDocId != null) {
        await _cubit.refreshProfileData(
          subject: skill.subject,
          profileDocId: profileDocId,
        );
        SkillTreeV2Sync.notifyProgressChanged(
          subject: skill.subject,
          profileDocId: profileDocId,
        );
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? (verified ? 'Level verified.' : 'Verification revoked.')
                : connections.state.actionFeedback ??
                      'Could not update verification.',
          ),
        ),
      );
      return;
    }

    if (widget.enableLocalInstructorPreview &&
        _cubit.store is InMemorySkillTreeV2Store &&
        profileDocId != null) {
      await _cubit.applyLocalVerification(
        skill: skill,
        level: level,
        verified: verified,
        profileDocId: profileDocId,
        coachUid: appState.user.id,
        coachName: appState.usersProfile?.name ?? 'Preview Instructor',
        reason: reason.isEmpty ? null : reason,
      );
    }
  }

  Future<void> _suggestForArea(SkillTreeV2State state) async {
    final created = await showSuggestImprovementDialog(
      context,
      subject: state.subject,
      realm: state.realm ?? _cubit.searchOriginRealm,
    );
    if (created == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Suggestion submitted for review. Thank you!'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Watch only the profile, identity, permission, and resource-catalogue slices
    // used in build() so unrelated AppState updates do not rebuild SkillTreeV2View.
    context.select(
      (AppCubit c) => (
        c.state.isForRider,
        c.state.isViewing,
        c.state.isGuest,
        c.state.isAdmin,
        c.state.user.id,
        c.state.user.emailVerified,
        c.state.usersProfile?.email,
        c.state.usersProfile?.name,
        c.state.viewingProfile?.email,
        c.state.viewingProfile?.name,
        c.state.horseProfile?.id,
        c.state.horseProfile?.name,
        c.state.horseProfile?.currentOwnerId,
        c.state.horseProfile?.isArchived,
        c.state.hasResourceCatalogue,
        c.state.resources,
        c.state.allSkills,
      ),
    );
    final appState = context.read<AppCubit>().state;
    final connectionState = context.watch<ConnectionsCubit?>()?.state;

    return BlocProvider.value(
      value: _cubit,
      child: BlocListener<AppCubit, AppState>(
        listenWhen: (prev, curr) =>
            prev.isForRider != curr.isForRider ||
            prev.isViewing != curr.isViewing ||
            prev.viewingProfile?.email != curr.viewingProfile?.email ||
            prev.usersProfile?.email != curr.usersProfile?.email ||
            prev.horseProfile?.id != curr.horseProfile?.id,
        listener: (context, nextAppState) {
          _browsingHorseSkillsFromRider = false;
          _detailOpenedFromMySkills = false;
          _riderSkillBeforeHorseBrowse = null;
          _positions = PageStorageBucket();
          final nextSubject = nextAppState.isForRider
              ? SkillSubject.rider
              : SkillSubject.horse;
          final nextProfileDocId = _profileDocIdFor(nextAppState, nextSubject);
          if (_suppressNextSubjectSwitch) {
            _suppressNextSubjectSwitch = false;
            _cubit.syncProfile(
              subject: nextSubject,
              profileDocId: nextProfileDocId,
            );
            return;
          }
          _openedViaExternalSkillLink = false;
          if (_isSearchOpen) {
            setState(() => _isSearchOpen = false);
            _searchController.clear();
          }
          _cubit.switchProfileContext(
            subject: nextSubject,
            profileDocId: nextProfileDocId,
          );
          _syncDesktopHeaderSlot();
          _syncLocalHistoryEntry();
        },
        child: BlocConsumer<SkillTreeV2Cubit, SkillTreeV2State>(
          listenWhen: (prev, curr) =>
              (prev.actionMessage != curr.actionMessage &&
                  curr.actionMessage != null) ||
              prev.selectedSkillId != curr.selectedSkillId ||
              prev.browseStep != curr.browseStep ||
              prev.realm != curr.realm ||
              prev.viewMode != curr.viewMode ||
              prev.selectedActivityId != curr.selectedActivityId,
          listener: (context, state) {
            final msg = state.actionMessage;
            if (msg != null) {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text(msg)));
              _cubit.clearActionMessage();
            }
            _syncDesktopHeaderSlot();
            _syncLocalHistoryEntry();
          },
          builder: (context, state) {
            final isHorseBrowse = _isHorseBrowse(appState);
            final contextSubject = _subjectForAppState(appState);
            final profileDocId = _profileDocIdFor(appState, contextSubject);
            if (!state.isLoading &&
                state.skills.isNotEmpty &&
                _pendingInitialSkillId != null) {
              final appCubitRef = context.read<AppCubit>();
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  _applyPendingInitialSkillIfReady(appCubitRef, _cubit.state);
                }
              });
            } else if (contextSubject != state.subject) {
              final appCubitRef = context.read<AppCubit>();
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted || _pendingInitialSkillId != null) return;
                final liveSubject = _subjectForAppState(appCubitRef.state);
                if (liveSubject != _cubit.state.subject) {
                  _cubit.switchProfileContext(
                    subject: liveSubject,
                    profileDocId: _profileDocIdFor(
                      appCubitRef.state,
                      liveSubject,
                    ),
                  );
                }
              });
            } else {
              _cubit.syncProfile(
                subject: contextSubject,
                profileDocId: profileDocId,
              );
            }

            final isRiderSubject = contextSubject == SkillSubject.rider;
            final rider = appState.isViewing
                ? appState.viewingProfile
                : appState.usersProfile;
            final horse = isHorseBrowse ? null : appState.horseProfile;
            final profileLabel = isRiderSubject ? rider?.name : horse?.name;

            final userEmailLower = appState.usersProfile?.email.toLowerCase();
            final isHorseOwner =
                horse != null &&
                userEmailLower != null &&
                horse.currentOwnerId.toLowerCase() == userEmailLower;
            final canSelfAssess =
                !isHorseBrowse &&
                !appState.isGuest &&
                profileDocId != null &&
                profileDocId.isNotEmpty &&
                (isRiderSubject
                    ? !appState.isViewing
                    : isHorseOwner && !horse.isArchived);

            final selfAssessDisabledReason = canSelfAssess
                ? null
                : isHorseBrowse
                ? "Open a horse's profile to record Horse progress."
                : appState.isGuest
                ? 'Sign in to record self-assessments.'
                : isRiderSubject && appState.isViewing
                ? 'Viewing another rider profile (read-only self-assessment).'
                : !isRiderSubject && horse == null
                ? 'Select or add a horse profile to record Horse progress.'
                : !isRiderSubject && horse != null && horse.isArchived
                ? 'Archived horses are read-only.'
                : !isRiderSubject && !isHorseOwner
                ? 'Only the horse owner can record self-assessments.'
                : 'Select a profile to record progress.';

            final coachingLink = isHorseBrowse
                ? null
                : _activeCoachingLink(appState, connectionState, state.subject);
            final canVerify =
                !isHorseBrowse &&
                (coachingLink != null ||
                    (widget.enableLocalInstructorPreview &&
                        _cubit.isInMemoryStore &&
                        profileDocId != null));

            final isDesktopSplitWidth =
                MediaQuery.sizeOf(context).width >=
                AppTokens.desktopInsetBreakpoint;
            final isVerifiedAdmin = _isVerifiedAdmin(appState);
            final isAdminEditActive = isVerifiedAdmin && _isAdminEditMode;
            final publishedState = state;
            final effectiveState = _effectiveState(publishedState);
            final isSearching = effectiveState.searchQuery.trim().isNotEmpty;
            final isViewingSkill =
                effectiveState.viewMode == SkillTreeV2ViewMode.browse &&
                effectiveState.browseStep == SkillTreeV2BrowseStep.skill &&
                effectiveState.selectedSkill != null;
            final isCategoryStep =
                effectiveState.viewMode == SkillTreeV2ViewMode.browse &&
                !isSearching &&
                effectiveState.browseStep == SkillTreeV2BrowseStep.category &&
                effectiveState.realm != null;
            final focusedFamily =
                _compact &&
                isCategoryStep &&
                effectiveState.expandedFamilyIds.isNotEmpty;
            final activeRealms = effectiveState.selectedActivity == null
                ? effectiveState.availableRealms
                : effectiveState.availableRealms
                      .where(
                        effectiveState.activitySkills
                            .map((s) => s.realm)
                            .toSet()
                            .contains,
                      )
                      .toList();
            final path = _pathFor(effectiveState);
            final showSubjectBar =
                effectiveState.viewMode != SkillTreeV2ViewMode.browse ||
                (!isSearching &&
                    !isViewingSkill &&
                    (!isCategoryStep || isDesktopSplitWidth));
            final landingProfileId = appState.isGuest
                ? null
                : profileDocId?.trim();
            final landingProfileKey =
                landingProfileId == null || landingProfileId.isEmpty
                ? null
                : '${contextSubject.name}:$landingProfileId';
            final isSelectedSkillRetired =
                effectiveState.selectedSkill?.status ==
                CurriculumSkillStatus.retired;
            final effectiveCanSelfAssess =
                canSelfAssess && !isSelectedSkillRetired;
            final effectiveSelfAssessDisabledReason = isSelectedSkillRetired
                ? 'This skill has been retired. Historical progress is preserved.'
                : selfAssessDisabledReason;
            final effectiveCanVerify = canVerify && !isSelectedSkillRetired;
            GuestSpotlightTour.activeDifficultySkillId =
                effectiveState.selectedSkill?.id;
            SkillTreeSpotlightTour.activeSkillId =
                effectiveState.selectedSkill?.id;
            final appCubit = context.read<AppCubit>();
            bool canEditResourceFn(Resource resource) =>
                !appState.isGuest &&
                appState.usersProfile != null &&
                appCubit.canEditResource(resource);
            Future<void> editResourceFn(Resource resource) async {
              final profile = appState.usersProfile;
              if (profile == null) return;
              await showAppGlassDialog<void>(
                context: context,
                builder: (_) => CreateResourcDialog(
                  skills: appState.allSkills,
                  userProfile: profile,
                  resource: resource,
                ),
              );
            }

            Future<void> linkResourceSkillsFn(Resource resource) async {
              await showAppGlassDialog<void>(
                context: context,
                builder: (_) => UpdateResourceSkills(resource: resource),
              );
            }

            final Widget body;
            Widget Function(ScrollController snapshotController)?
            snapshotBuilder;
            if (publishedState.isLoading ||
                (_pendingInitialSkillId != null &&
                    publishedState.skills.isNotEmpty)) {
              body = const Center(child: CircularProgressIndicator());
            } else if (publishedState.errorMessage != null) {
              body = Center(child: Text(publishedState.errorMessage!));
            } else {
              Widget detailPanelFor({required bool includeOnBack}) {
                final selected = effectiveState.selectedSkill!;
                return SkillDetailV2Panel(
                  state: effectiveState,
                  skill: selected,
                  allResources: appState.resources,
                  canSelfAssess: effectiveCanSelfAssess,
                  selfAssessDisabledReason: effectiveSelfAssessDisabledReason,
                  canVerify: effectiveCanVerify,
                  isAdminEditMode: isAdminEditActive,
                  initialSection: _readerSectionSkillId == selected.id
                      ? _readerSection
                      : SkillDetailSection.standards,
                  onSectionChanged: (section) {
                    _readerSectionSkillId = selected.id;
                    _readerSection = section;
                  },
                  onEditSkill: () {
                    final family = effectiveState.families.firstWhere(
                      (f) => f.id == selected.familyId,
                    );
                    _addOrEditSkill(
                      effectiveState,
                      family: family,
                      initial: selected,
                    );
                  },
                  canEditResource: canEditResourceFn,
                  onEditResource: editResourceFn,
                  onLinkResourceSkills: linkResourceSkillsFn,
                  onBack: includeOnBack
                      ? () => _handleAppBarBack(context)
                      : null,
                  onBackToCategory:
                      _compact &&
                          effectiveState.skillOrigin ==
                              SkillTreeV2SkillOrigin.category
                      ? _showCategoryFamilies
                      : null,
                  onSelectLevel: _cubit.selectLevel,
                  onSelfAssess: (level, nextState) {
                    if (_isHorseBrowse(appState) || profileDocId == null) {
                      return;
                    }
                    _cubit.setSelfAssessment(
                      skillId: selected.id,
                      level: level,
                      levelState: nextState,
                      profileDocId: profileDocId,
                      actorUid: appState.user.id,
                      actorName: appState.usersProfile?.name,
                    );
                  },
                  onVerifyLevel: (level, {required verified}) =>
                      _handleVerifyLevel(
                        context: context,
                        skill: selected,
                        level: level,
                        verified: verified,
                        coachingLink: coachingLink,
                        profileDocId: profileDocId,
                        appState: appState,
                      ),
                  onSelectRelatedSkill: _selectRelatedSkill,
                  onChangeResourceSort: _cubit.setResourceSort,
                  onLogPractice:
                      isHorseBrowse ||
                          appState.isGuest ||
                          appState.usersProfile == null ||
                          selected.status == CurriculumSkillStatus.retired
                      ? null
                      : () => _handleLogPracticeForSkill(
                          context: context,
                          appState: appState,
                          skill: selected,
                          selectedLevel: effectiveState.effectiveSelectedLevel,
                          coachingLink: coachingLink,
                          profileDocId: profileDocId,
                        ),
                  onSuggestForSkill: () async {
                    final created = await showSuggestImprovementDialog(
                      context,
                      subject: effectiveState.subject,
                      realm: selected.realm,
                      familyId: selected.familyId,
                      targetSkill: selected,
                      targetLevel: effectiveState.effectiveSelectedLevel,
                    );
                    if (created != null && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Suggestion submitted for review. Thank you!',
                          ),
                        ),
                      );
                    }
                  },
                );
              }

              Widget buildFamilyList({
                required ValueChanged<CurriculumSkill> onSelectSkill,
              }) => SkillFamilyListV2(
                state: effectiveState,
                forceSingleColumn: true,
                drillIntoFamily: _compact && isCategoryStep,
                onSuggestFromSearch: isAdminEditActive
                    ? null
                    : () => _suggestForArea(effectiveState),
                isAdminEditMode: isAdminEditActive,
                contributorNames: _contributorNames,
                onSelectSkill: onSelectSkill,
                onToggleFamily: (family) {
                  _cubit.toggleFamilyExpanded(family);
                  if (_compact && !focusedFamily) _scrollListToTop();
                },
                onEditFamily: (family) =>
                    _addOrEditFamily(effectiveState, initial: family),
                onAddSkillToFamily: (family) =>
                    _addOrEditSkill(effectiveState, family: family),
              );

              final landingSuggestions =
                  (!appState.isGuest &&
                      !isAdminEditActive &&
                      effectiveState.viewMode == SkillTreeV2ViewMode.browse &&
                      !isSearching &&
                      effectiveState.selectedActivityId == null &&
                      landingProfileKey != null &&
                      publishedState.loadedProfileKey == landingProfileKey)
                  ? buildSkillTreeLandingSuggestions(
                      subject: contextSubject,
                      skills: effectiveState.skills,
                      progressBySkillId: publishedState.progressBySkillId,
                      verificationsBySkillId:
                          publishedState.verificationsBySkillId,
                      linkedResourceCount: (skill) {
                        final ids = effectiveResourceLookupIds(
                          skill: skill,
                          legacySkills: appState.allSkills,
                        );
                        return appState.resources
                            .where(
                              (resource) =>
                                  resource.skillTreeIds.any(ids.contains),
                            )
                            .length;
                      },
                    )
                  : null;
              final continueSuggestion =
                  landingSuggestions?.mode ==
                      SkillTreeLandingMode.continuePracticing
                  ? landingSuggestions?.primary
                  : null;

              final topChrome = <Widget>[
                if (_cubit.isInMemoryStore)
                  Container(
                    key: const Key('skillTreeV2PreviewBanner'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.spaceMd,
                      vertical: AppTokens.spaceSm,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(
                        context,
                      ).colorScheme.secondaryContainer.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.science_outlined, size: 18),
                        const SizedBox(width: AppTokens.spaceSm),
                        Expanded(
                          child: Text(
                            'Preview mode: Assessments are stored locally '
                            'for this session and are not saved to your '
                            'account.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (isVerifiedAdmin && (_isAdminEditMode || _draft != null))
                  _buildAdminDraftBanner(
                    context,
                    publishedState,
                    effectiveState,
                  ),
                ValueListenableBuilder<bool>(
                  valueListenable: SkillTreeSpotlightTour.isTourActive,
                  builder: (context, tourActive, _) => SkillTreeV2Header(
                    state: effectiveState,
                    hasHorseProfile: horse != null,
                    isBrowsingHorseSkills: isHorseBrowse,
                    onReturnToRiderSkills: _returnFromHorseBrowse,
                    profileLabel: profileLabel,
                    showSubjectHeader: showSubjectBar || tourActive,
                    onSelectRealm: _selectCategory,
                    onSelectViewMode: _selectViewMode,
                    onClearRealm: isAdminEditActive ? null : _showAllCategories,
                    onSelectActivity: isAdminEditActive
                        ? null
                        : (activityId) {
                            setState(() => _detailOpenedFromMySkills = false);
                            _cubit.selectActivity(activityId);
                            _syncDesktopHeaderSlot();
                            _syncLocalHistoryEntry();
                          },
                    onSearchChanged: _onSearchQueryChanged,
                  ),
                ),
                if (showSubjectBar &&
                    !isHorseBrowse &&
                    !isRiderSubject &&
                    horse == null &&
                    !appState.isGuest &&
                    appState.usersProfile != null)
                  _buildHorseSelectorBanner(
                    context,
                    userProfile: appState.usersProfile!,
                    onSelectHorse: (horseId) =>
                        appCubit.getHorseProfile(id: horseId),
                  ),
              ];

              if (isDesktopSplitWidth &&
                  isViewingSkill &&
                  effectiveState.skillOrigin ==
                      SkillTreeV2SkillOrigin.category) {
                final openSkill = effectiveState.selectedSkill!;
                body = RepaintBoundary(
                  child: Padding(
                    key: const Key('skillTreeV2View'),
                    padding: const EdgeInsets.all(AppTokens.spaceMd),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: AppTokens.spaceMd,
                          children: [
                            ...topChrome,
                            Expanded(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: AppTokens.spaceLg,
                                children: [
                                  SizedBox(
                                    width: 340,
                                    child: KeyedSubtree(
                                      key: const PageStorageKey('category'),
                                      child: SingleChildScrollView(
                                        key: const Key('skillTreeV2ListScroll'),
                                        controller: _listScrollController,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          spacing: AppTokens.spaceSm,
                                          children: [
                                            _wrapCategoriesTourKey(
                                              child: DesktopCategorySwitchStrip(
                                                subject: effectiveState.subject,
                                                realms: activeRealms,
                                                selectedRealm:
                                                    effectiveState.realm ??
                                                    openSkill.realm,
                                                openSkillRealm: openSkill.realm,
                                                onSelectRealm: (realm) {
                                                  _cubit.selectRealm(
                                                    realm,
                                                    preserveOpenSkill: true,
                                                  );
                                                  _scrollListToTop();
                                                  _syncDesktopHeaderSlot();
                                                  _syncLocalHistoryEntry();
                                                },
                                                onAllCategories:
                                                    _showAllCategories,
                                              ),
                                            ),
                                            _CategoryFamiliesHeading(
                                              state: effectiveState,
                                            ),
                                            buildFamilyList(
                                              onSelectSkill:
                                                  _openSkillFromCategory,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: KeyedSubtree(
                                      key: PageStorageKey(
                                        'skill:${openSkill.id}',
                                      ),
                                      child: SingleChildScrollView(
                                        key: const Key(
                                          'skillTreeV2DetailScroll',
                                        ),
                                        controller: _detailScrollController,
                                        child: Align(
                                          alignment: Alignment.topCenter,
                                          child: ConstrainedBox(
                                            constraints: const BoxConstraints(
                                              maxWidth: 700,
                                            ),
                                            child: KeyedSubtree(
                                              key: ValueKey(
                                                'desktopDetail_${openSkill.id}',
                                              ),
                                              child: detailPanelFor(
                                                includeOnBack: false,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              } else if (isDesktopSplitWidth && isCategoryStep) {
                body = RepaintBoundary(
                  child: Padding(
                    key: const Key('skillTreeV2View'),
                    padding: const EdgeInsets.all(AppTokens.spaceMd),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: AppTokens.spaceMd,
                          children: [
                            ...topChrome,
                            Expanded(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: AppTokens.spaceLg,
                                children: [
                                  SizedBox(
                                    width: 380,
                                    child: SingleChildScrollView(
                                      child: _wrapCategoriesTourKey(
                                        child: IllustratedCategoryGallery(
                                          subject: effectiveState.subject,
                                          realms: activeRealms,
                                          selectedRealm: effectiveState.realm,
                                          singleColumn: true,
                                          dense: true,
                                          onSelectRealm: (realm) {
                                            if (realm == effectiveState.realm) {
                                              _showAllCategories();
                                              return;
                                            }
                                            _selectCategory(realm);
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: KeyedSubtree(
                                      key: const PageStorageKey('category'),
                                      child: SingleChildScrollView(
                                        key: const Key('skillTreeV2ListScroll'),
                                        controller: _listScrollController,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          spacing: AppTokens.spaceSm,
                                          children: [
                                            Align(
                                              alignment: Alignment.centerLeft,
                                              child: TextButton.icon(
                                                key: const Key(
                                                  'skillTreeV2AllCategories',
                                                ),
                                                onPressed: _showAllCategories,
                                                icon: const Icon(
                                                  Icons.chevron_left,
                                                  size: 18,
                                                ),
                                                label: const Text(
                                                  'All categories',
                                                ),
                                              ),
                                            ),
                                            _CategoryFamiliesHeading(
                                              state: effectiveState,
                                            ),
                                            buildFamilyList(
                                              onSelectSkill:
                                                  _openSkillFromCategory,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              } else {
                final contentMaxWidth = isViewingSkill
                    ? 700.0
                    : isCategoryStep || isSearching
                    ? 760.0
                    : 1000.0;
                Widget buildNarrowBody({ScrollController? snapshotController}) {
                  final isSnapshot = snapshotController != null;
                  final isCompactPhone = MediaQuery.sizeOf(context).width < 600;
                  final scrollView = SingleChildScrollView(
                    key: isSnapshot ? null : const Key('skillTreeV2View'),
                    controller: snapshotController ?? _scrollController,
                    physics: isSnapshot
                        ? const NeverScrollableScrollPhysics()
                        : null,
                    padding: isCompactPhone
                        ? const EdgeInsets.fromLTRB(12, 8, 12, 16)
                        : const EdgeInsets.all(AppTokens.spaceMd),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: contentMaxWidth),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: isCompactPhone ? 10 : AppTokens.spaceMd,
                          children: [
                            ...topChrome,
                            if (effectiveState.viewMode ==
                                SkillTreeV2ViewMode.summary)
                              AbilitySummaryV2View(
                                state: effectiveState,
                                profileLabel: profileLabel,
                                profileDocId: appState.isGuest
                                    ? null
                                    : profileDocId,
                                isBrowsingHorseWithoutProfile:
                                    isHorseBrowse ||
                                    (!isRiderSubject && horse == null),
                                canVerify: canVerify,
                                onExploreActivity: (activityId) {
                                  setState(
                                    () => _detailOpenedFromMySkills = false,
                                  );
                                  _cubit.selectActivity(activityId);
                                  _syncDesktopHeaderSlot();
                                  _syncLocalHistoryEntry();
                                },
                                onOpenDictionaryForActivity: (activityId) =>
                                    context.push(
                                      '/Dictionary?activity=$activityId',
                                    ),
                                onBrowseRealm: _selectCategory,
                                onExploreSkills: _showAllCategories,
                                onSelectSkill: (skill, level) =>
                                    _openSkillDirectly(
                                      skill,
                                      level: level,
                                      fromMySkills: true,
                                    ),
                                onOpenReviewVerifications: canVerify
                                    ? () {
                                        _cubit.setViewMode(
                                          SkillTreeV2ViewMode.matrix,
                                        );
                                        _syncDesktopHeaderSlot();
                                        _syncLocalHistoryEntry();
                                      }
                                    : null,
                              )
                            else if (effectiveState.viewMode ==
                                    SkillTreeV2ViewMode.matrix &&
                                canVerify)
                              InstructorAbilityMatrixV2View(
                                state: effectiveState,
                                canVerify: canVerify,
                                onBackToMySkills: () {
                                  _cubit.setViewMode(
                                    SkillTreeV2ViewMode.summary,
                                  );
                                  _syncDesktopHeaderSlot();
                                  _syncLocalHistoryEntry();
                                },
                                onChangeFilter: _cubit.setMatrixFilter,
                                onSelectCell: (skill, level) =>
                                    _openSkillDirectly(skill, level: level),
                                onVerifyCell:
                                    (skill, level, {required verified}) =>
                                        _handleVerifyLevel(
                                          context: context,
                                          skill: skill,
                                          level: level,
                                          verified: verified,
                                          coachingLink: coachingLink,
                                          profileDocId: profileDocId,
                                          appState: appState,
                                        ),
                              )
                            else if (isViewingSkill)
                              KeyedSubtree(
                                key: ValueKey(
                                  'readingDetail_${effectiveState.selectedSkill!.id}',
                                ),
                                child: detailPanelFor(includeOnBack: true),
                              )
                            else if (isSearching)
                              KeyedSubtree(
                                key: const ValueKey('searchResultsList'),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  spacing: AppTokens.spaceSm,
                                  children: [
                                    _CategoryFamiliesHeading(
                                      state: effectiveState,
                                    ),
                                    buildFamilyList(
                                      onSelectSkill: _openSkillDirectly,
                                    ),
                                  ],
                                ),
                              )
                            else if (isCategoryStep)
                              KeyedSubtree(
                                key: const ValueKey('categoryFamilyAccordion'),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  spacing: AppTokens.spaceSm,
                                  children: [
                                    if (focusedFamily)
                                      Align(
                                        alignment:
                                            AlignmentDirectional.centerStart,
                                        child: SkillTreeMotionAnchor(
                                          id: 'category:${effectiveState.realm!.name}',
                                          zOrder: 2,
                                          borderRadius: BorderRadius.circular(
                                            AppTokens.radiusSm,
                                          ),
                                          child: CompactCategoryParentLink(
                                            subject: effectiveState.subject,
                                            realm: effectiveState.realm!,
                                            onPressed: _showCategoryFamilies,
                                          ),
                                        ),
                                      )
                                    else
                                      _wrapCategoriesTourKey(
                                        child: CompactSelectedCategoryBanner(
                                          subject: effectiveState.subject,
                                          realm: effectiveState.realm!,
                                          onAllCategories: _showAllCategories,
                                        ),
                                      ),
                                    buildFamilyList(
                                      onSelectSkill: _openSkillFromCategory,
                                    ),
                                  ],
                                ),
                              )
                            else ...[
                              _wrapCategoriesTourKey(
                                child: IllustratedCategoryGallery(
                                  subject: effectiveState.subject,
                                  realms: activeRealms,
                                  selectedRealm: null,
                                  onSelectRealm: _selectCategory,
                                ),
                              ),
                              if (continueSuggestion != null)
                                _ContinuePracticingLink(
                                  suggestion: continueSuggestion,
                                  onOpen: () => _openSkillDirectly(
                                    continueSuggestion.skill,
                                    level: continueSuggestion.level,
                                  ),
                                ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                  if (isSnapshot) return scrollView;
                  return RepaintBoundary(
                    child: KeyedSubtree(
                      key: PageStorageKey(
                        isCategoryStep && !focusedFamily
                            ? 'category'
                            : path.lastOrNull ?? 'landing',
                      ),
                      child: scrollView,
                    ),
                  );
                }

                snapshotBuilder = (controller) =>
                    buildNarrowBody(snapshotController: controller);
                body = buildNarrowBody();
              }
            }

            final barForeground =
                Theme.of(context).appBarTheme.foregroundColor ?? Colors.white;
            return Scaffold(
              appBar: NavigationShellScope.usesTopNavigationOf(context)
                  ? null
                  : ThemedAppBar(
                      centerTitle: true,
                      leading: BackButton(
                        key: const Key('skillTreeV2AppBarBackButton'),
                        onPressed: () => _handleAppBarBack(context),
                      ),
                      title: _isSearchOpen
                          ? SkillTreeAppBarSearchField(
                              controller: _searchController,
                              focusNode: _searchFocusNode,
                              foregroundColor: barForeground,
                              onChanged: _onSearchQueryChanged,
                              onClose: () =>
                                  _closeSearch(restoreOpenerFocus: true),
                            )
                          : const ResponsiveAppBarTitle(
                              wordmarkKey: Key('skillTreeV2AppBarWordmark'),
                              compactLogoKey: Key(
                                'skillTreeV2AppBarCompactLogo',
                              ),
                            ),
                      actions: [
                        if (!_isSearchOpen)
                          IconButton(
                            key: const Key('skillTreeV2AppBarSearchButton'),
                            focusNode: _searchOpenerFocusNode,
                            tooltip: 'Search skills',
                            icon: const Icon(Icons.search),
                            onPressed: _openSearch,
                          ),
                        _buildOverflowMenu(),
                      ],
                    ),
              body: AppScaffoldBackdrop(
                child: PageStorage(
                  bucket: _positions,
                  child: SkillTreeMotion(
                    key: ValueKey((contextSubject, profileDocId)),
                    path: path,
                    compact: _compact,
                    readScrollOffset: () => _scrollController.hasClients
                        ? _scrollController.offset
                        : 0.0,
                    buildSnapshot: snapshotBuilder,
                    onFallbackReturnFocus: () {
                      for (final node
                          in _contentFocusScopeNode.traversalDescendants) {
                        if (node.canRequestFocus &&
                            node != _contentFocusScopeNode) {
                          node.requestFocus();
                          return;
                        }
                      }
                    },
                    child: FocusScope(
                      node: _contentFocusScopeNode,
                      child: body,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _wrapCategoriesTourKey({required Widget child}) =>
      ValueListenableBuilder<bool>(
        valueListenable: SkillTreeSpotlightTour.isTourActive,
        builder: (context, tourActive, child) => KeyedSubtree(
          key: tourActive && !SkillTreeMotionScope.isSnapshotOf(context)
              ? SkillTreeSpotlightTour.categoriesKey
              : null,
          child: child!,
        ),
        child: child,
      );

  Future<void> _shareCurrentSkill() async {
    final skill = _effectiveState(_cubit.state).selectedSkill;
    if (skill == null) return;
    await shareAppLink(
      context,
      title: "${skill.name} — Horse & Rider's Companion",
      dialogTitle: 'Share Skill',
      url: buildSkillShareUrl(skill.id),
    );
  }

  // Resolve permissions and the current selection when the menu opens. The
  // desktop slot outlives individual SkillTreeV2Cubit rebuilds.
  Widget _buildOverflowMenu({Color? foreground}) {
    final appState = context.read<AppCubit>().state;
    final state = _effectiveState(_cubit.state);
    if (!_isVerifiedAdmin(appState) &&
        !_isAdminEditMode &&
        state.viewMode == SkillTreeV2ViewMode.browse &&
        state.browseStep == SkillTreeV2BrowseStep.skill &&
        state.selectedSkill != null) {
      // Occupy the same slot so Search stays put while drilling down.
      return IconButton(
        key: const Key('skillTreeV2ShareSkill'),
        tooltip: 'Share Skill',
        color: foreground,
        icon: const Icon(Icons.share_outlined),
        onPressed: _shareCurrentSkill,
      );
    }
    return ValueListenableBuilder<bool>(
      valueListenable: SkillTreeSpotlightTour.isTourActive,
      builder: (context, tourActive, child) => KeyedSubtree(
        key: tourActive ? SkillTreeSpotlightTour.overflowMenuKey : null,
        child: child!,
      ),
      child: PopupMenuButton<String>(
        key: const Key('skillTreeV2AppBarOverflowMenu'),
        tooltip: foreground == null ? 'More options' : 'Skill Tree menu',
        iconColor: foreground,
        style: foreground == null
            ? null
            : IconButton.styleFrom(
                minimumSize: const Size.square(AppTokens.minTouchTarget),
              ),
        onSelected: (value) async {
          if (!mounted) return;
          final appState = context.read<AppCubit>().state;
          final publishedState = _cubit.state;
          final effectiveState = _effectiveState(publishedState);
          if (value == 'browse_activity') {
            await _showActivityFilterDialog(effectiveState);
          } else if (value == 'share_skill') {
            await _shareCurrentSkill();
          } else if (value == 'suggest') {
            await _suggestForArea(effectiveState);
          } else if (value == 'my_suggestions' &&
              !appState.isGuest &&
              appState.user.emailVerified) {
            await showMySuggestionsDialog(context);
          } else if (value == 'admin_edit_draft' &&
              _isVerifiedAdmin(appState)) {
            await _toggleAdminEditMode(publishedState);
          }
        },
        itemBuilder: (_) {
          final appState = context.read<AppCubit>().state;
          final effectiveState = _effectiveState(_cubit.state);
          final hasActivities =
              effectiveState.sportLensRegistry?.activities.isNotEmpty ?? false;
          final showingReaderOnly =
              effectiveState.viewMode == SkillTreeV2ViewMode.browse &&
              effectiveState.browseStep == SkillTreeV2BrowseStep.skill &&
              effectiveState.selectedSkill != null;
          return [
            if (hasActivities &&
                !showingReaderOnly &&
                !_isSearchOpen &&
                effectiveState.viewMode == SkillTreeV2ViewMode.browse)
              PopupMenuItem<String>(
                key: const Key('skillTreeV2MenuActivityFilter'),
                value: 'browse_activity',
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.explore_outlined, size: 18),
                    const SizedBox(width: AppTokens.spaceSm),
                    Flexible(
                      child: Text(
                        effectiveState.selectedActivity == null
                            ? 'Browse by activity'
                            : 'Activity: ${effectiveState.selectedActivity!.label}',
                      ),
                    ),
                  ],
                ),
              ),
            if (showingReaderOnly)
              const PopupMenuItem<String>(
                key: Key('skillTreeV2MenuShareSkill'),
                value: 'share_skill',
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.share_outlined, size: 18),
                    SizedBox(width: AppTokens.spaceSm),
                    Flexible(child: Text('Share Skill')),
                  ],
                ),
              ),
            if (!showingReaderOnly)
              const PopupMenuItem<String>(
                key: Key('skillTreeV2MenuSuggestImprovement'),
                value: 'suggest',
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.lightbulb_outline, size: 18),
                    SizedBox(width: AppTokens.spaceSm),
                    Flexible(child: Text('Suggest an Improvement')),
                  ],
                ),
              ),
            if (!appState.isGuest && appState.user.emailVerified)
              const PopupMenuItem<String>(
                key: Key('skillTreeV2MenuMySuggestions'),
                value: 'my_suggestions',
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.history_edu_outlined, size: 18),
                    SizedBox(width: AppTokens.spaceSm),
                    Flexible(child: Text('My Suggestions')),
                  ],
                ),
              ),
            if (_isVerifiedAdmin(appState))
              PopupMenuItem<String>(
                key: const Key('skillTreeV2MenuAdminEditDraft'),
                value: 'admin_edit_draft',
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _isAdminEditMode
                          ? Icons.edit_off_outlined
                          : Icons.edit_note_outlined,
                      size: 18,
                    ),
                    const SizedBox(width: AppTokens.spaceSm),
                    Flexible(
                      child: Text(
                        _isAdminEditMode
                            ? 'Exit Curriculum Draft Mode'
                            : 'Edit Curriculum (Draft)',
                      ),
                    ),
                  ],
                ),
              ),
          ];
        },
      ),
    );
  }

  Widget _buildHorseSelectorBanner(
    BuildContext context, {
    required RiderProfile userProfile,
    required void Function(String horseId) onSelectHorse,
  }) {
    final theme = Theme.of(context);
    final horsesById = <String, BaseListItem>{};
    for (final item in <BaseListItem>[
      ...?userProfile.ownedHorses,
      ...?userProfile.studentHorses,
    ]) {
      final id = item.id?.trim() ?? '';
      if (id.isNotEmpty) {
        horsesById.putIfAbsent(id, () => item);
      }
    }
    final horses = horsesById.values.toList();

    return AppSurfaceCard(
      key: const Key('skillTreeHorseSelectorCard'),
      padding: const EdgeInsets.all(AppTokens.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  horses.isEmpty
                      ? 'Add a horse profile to track Horse skills'
                      : 'Select a horse to track Horse skills',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              AppOutlinedButton(
                key: const Key('skillTreeAddHorseButton'),
                icon: Icons.add,
                label: 'Add Horse',
                onPressed: () {
                  showAppGlassDialog<void>(
                    context: context,
                    builder: (_) => AddHorseDialog(
                      editProfile: false,
                      userProfile: userProfile,
                      horseProfile: null,
                    ),
                  );
                },
              ),
            ],
          ),
          if (horses.isEmpty) ...[
            const SizedBox(height: AppTokens.spaceXs),
            Text(
              'You can browse all Horse skills now, or add a horse to record progress and training milestones.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppTokens.secondaryTextColor(context),
              ),
            ),
          ] else ...[
            const SizedBox(height: AppTokens.spaceSm),
            Wrap(
              spacing: AppTokens.spaceSm,
              runSpacing: AppTokens.spaceXs,
              children: horses
                  .map(
                    (horseItem) => ActionChip(
                      key: Key('skillTreeSelectHorse_${horseItem.id}'),
                      avatar: const Icon(
                        HorseAndRiderIcons.horseIcon,
                        size: 16,
                      ),
                      label: Text(horseItem.name ?? 'Horse'),
                      onPressed: () => onSelectHorse(horseItem.id!),
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class _CategoryFamiliesHeading extends StatelessWidget {
  const _CategoryFamiliesHeading({required this.state});

  final SkillTreeV2State state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSearching = state.searchQuery.trim().isNotEmpty;
    final activity = state.selectedActivity;
    final realm = state.realm;
    if (realm == null && !isSearching && activity == null) {
      return const SizedBox.shrink();
    }
    final visible = state.visibleSkills;
    final familyCount = state.realmFamilies
        .where((f) => visible.any((s) => s.familyId == f.id))
        .length;
    final headingTitle = isSearching
        ? 'Search Results'
        : realm == null
        ? '${activity!.label} Skills'
        : '${realmDisplayLabel(realm)} Skill Families';
    final countLabel = isSearching || realm == null
        ? '${visible.length} ${visible.length == 1 ? 'skill' : 'skills'}'
        : '$familyCount ${familyCount == 1 ? 'family' : 'families'}';

    return Padding(
      padding: const EdgeInsets.only(top: AppTokens.spaceXs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Text(
              headingTitle,
              key: const Key('skillTreeCategoryFamiliesHeading'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTokens.sectionTitleStyle(
                context,
              ).copyWith(fontSize: 20),
            ),
          ),
          const SizedBox(width: AppTokens.spaceSm),
          Text(
            countLabel,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontSize: 14,
              color: AppTokens.secondaryTextColor(context),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ContinuePracticingLink extends StatelessWidget {
  const _ContinuePracticingLink({
    required this.suggestion,
    required this.onOpen,
  });

  final SkillTreeLandingSuggestion suggestion;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final divider = isDark
        ? theme.colorScheme.outline.withValues(alpha: 0.25)
        : theme.colorScheme.outlineVariant;
    final muted = AppTokens.secondaryTextColor(context);
    final accent = isDark ? AppTokens.coralAccent : theme.colorScheme.primary;

    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: divider)),
      ),
      padding: const EdgeInsets.only(top: AppTokens.spaceXs),
      child: Semantics(
        button: true,
        child: InkWell(
          key: const Key('skillTreeV2ContinuePracticing'),
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          onTap: onOpen,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.spaceXs,
                vertical: AppTokens.spaceSm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: RichText(
                      textScaler: MediaQuery.textScalerOf(context),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      text: TextSpan(
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 15.5,
                          color: muted,
                        ),
                        children: [
                          const TextSpan(text: 'Continue practicing · '),
                          TextSpan(
                            text: suggestion.skill.name,
                            style: TextStyle(
                              color: theme.colorScheme.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTokens.spaceSm),
                  Icon(Icons.arrow_forward, size: 18, color: accent),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
