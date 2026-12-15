import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/CommonWidgets/adaptive_app_bar_actions.dart';
import 'package:horseandriderscompanion/CommonWidgets/appbar_title.dart';
import 'package:horseandriderscompanion/CommonWidgets/hero_header.dart';
import 'package:horseandriderscompanion/CommonWidgets/shimmer_skeleton.dart';
import 'package:horseandriderscompanion/CommonWidgets/themed_app_bar.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_admin_page.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_compose_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_models.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_section.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_contribution_auth.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_image_contribution_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_media.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_moderator_page.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_my_contributions_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_suggestion_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_term_requests_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_text.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/firebase_dictionary_community_store.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/known_terms_repository.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/term_of_the_week_card.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/term_of_the_week_repository.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_shell_scope.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/HorseProfile/horse_profile_page.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/RiderProfile/profile_page.dart';
import 'package:horseandriderscompanion/MainPages/SkillTree/skill_tree_page.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/sport_lenses/sport_lens_calculator.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/sport_lenses/sport_lens_models.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/sport_lenses/sport_lens_repository.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/explore_by_activity_bar.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Utilities/share_helper.dart';

class DictionaryPage extends StatefulWidget {
  const DictionaryPage({
    super.key,
    this.slug,
    this.initialQuery = '',
    this.initialActivityId,
    this.repository,
    this.communityStore,
    this.knownTermsRepository,
    this.termOfTheWeekRepository,
    this.sportLensRepository,
  });
  static const path = '/Dictionary';
  static const name = 'Dictionary';
  final String? slug;
  final String initialQuery;
  final String? initialActivityId;
  final DictionaryRepository? repository;
  final DictionaryCommunityStore? communityStore;
  final KnownTermsRepository? knownTermsRepository;
  final TermOfTheWeekRepository? termOfTheWeekRepository;
  final SportLensRepository? sportLensRepository;

  @override
  State<DictionaryPage> createState() => _DictionaryPageState();
}

class _DictionaryPageState extends State<DictionaryPage>
    with WidgetsBindingObserver {
  late final repository = widget.repository ?? DictionaryRepository();
  late final DictionaryCommunityStore _communityStore =
      widget.communityStore ?? FirebaseDictionaryCommunityStore();
  late final _termOfTheWeekRepository =
      widget.termOfTheWeekRepository ?? const TermOfTheWeekRepository();
  late final _sportLensRepository =
      widget.sportLensRepository ?? const SportLensRepository();
  late Future<List<DictionaryEntry>> _entries = _load();
  late final Future<TermOfTheWeekEdition?> _termOfTheWeek =
      _termOfTheWeekRepository.fetchCurrent();
  SportLensRegistry? _sportLensRegistry = SportLensRepository.cachedRegistry;
  Map<String, String> _skillLabels = {};
  DictionaryCommunityConfig _communityConfig =
      const DictionaryCommunityConfig();
  final Map<String, ResolvedPrimaryDefinition> _resolvedPrimaryByMeaningId = {};
  final Map<String, StreamSubscription<ResolvedPrimaryDefinition>>
  _primarySubs = {};
  StreamSubscription<DictionaryCommunityConfig>? _configSub;

  final Object _headerSlotToken = Object();
  ShellTopBarController? _shellController;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = NavigationShellScope.controllerOf(context);
    if (!identical(next, _shellController)) {
      _shellController?.unregisterHeaderSlot(_headerSlotToken);
      _shellController = next;
    }
  }

  void _syncHeaderActions(AdaptiveAppBarActions actions, Object revision) {
    // The index and a pushed definition can both remain mounted. Register on
    // the page's own route so Back restores its tools and permissions.
    _shellController?.registerHeaderSlot(
      _headerSlotToken,
      ShellHeaderSlotConfig(
        preferredWidth: 48.0 * actions.actions.length.clamp(1, 5),
        compactWidth: 48,
        semanticHeading: 'Dictionary',
        revisionKey: revision,
        builder: (_, _, colors) => IconTheme.merge(
          data: IconThemeData(color: colors.foreground),
          child: IconButtonTheme(
            // An old overflow index must never target a replacement action.
            key: ValueKey(revision),
            data: IconButtonThemeData(
              style: IconButton.styleFrom(
                foregroundColor: colors.foreground,
                hoverColor: colors.hoverFill,
                focusColor: colors.hoverFill,
                fixedSize: const Size.square(48),
                visualDensity: VisualDensity.standard,
              ),
            ),
            child: actions,
          ),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    DictionaryRepository.groupsNotifier.addListener(_onWordGroupsChanged);
    if (widget.repository == null && repository.usesDefaultBackend) {
      unawaited(DictionaryRepository.cachedWordGroups());
    }
    unawaited(_loadCommunityConfig());
    _configSub = _communityStore.watchConfig().listen(
      (cfg) {
        if (!mounted) return;
        setState(() => _communityConfig = cfg);
      },
      onError: (_) {},
    );
    unawaited(_loadSkillLabels());
    if (_sportLensRegistry == null) {
      _sportLensRepository.load().then((registry) {
        if (!mounted) return;
        setState(() => _sportLensRegistry = registry);
      }, onError: (_) {});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_loadCommunityConfig());
      for (final meaningId in _primarySubs.keys.toList()) {
        unawaited(_refreshPrimaryForMeaning(meaningId));
      }
    }
  }

  Future<void> _loadCommunityConfig() async {
    try {
      final cfg = await _communityStore.loadConfig();
      if (!mounted) return;
      setState(() => _communityConfig = cfg);
    } catch (_) {
      // Fall back quietly to default config when offline or uninitialized.
    }
  }

  void _ensurePrimaryWatched(String meaningId) {
    if (_primarySubs.containsKey(meaningId)) return;
    _primarySubs[meaningId] = _communityStore
        .watchPrimaryForMeaning(meaningId)
        .listen(
          (resolved) {
            if (!mounted) return;
            setState(() {
              _resolvedPrimaryByMeaningId[meaningId] = resolved;
            });
          },
          onError: (_) {},
        );
  }

  void _cancelPrimaryWatchers() {
    for (final sub in _primarySubs.values) {
      unawaited(sub.cancel());
    }
    _primarySubs.clear();
  }

  Future<void> _refreshPrimaryForMeaning(String meaningId) async {
    try {
      final cfg = await _communityStore.loadConfig();
      final resolved = await _communityStore.loadPrimaryForMeaning(
        meaningId,
        config: cfg,
      );
      if (!mounted) return;
      setState(() {
        _communityConfig = cfg;
        _resolvedPrimaryByMeaningId[meaningId] = resolved;
      });
    } catch (_) {
      // Ignore transient load failures; baseline stays rendered.
    }
  }

  Future<void> _loadSkillLabels() async {
    try {
      final labels = await repository.skillLabels();
      if (!mounted) return;
      setState(() => _skillLabels = labels);
    } catch (_) {
      // Optional skill labels never block Dictionary browsing.
    }
  }

  Future<List<DictionaryEntry>> _load() async {
    if (widget.repository == null && repository.usesDefaultBackend) {
      return DictionaryRepository.cachedEntries();
    }
    return repository.load();
  }

  late final _search = TextEditingController(text: widget.initialQuery);
  String? _category;
  String? _letter;
  late String? _activityId = widget.initialActivityId;
  bool _showBrowseFilters = false;
  bool _detailsExpanded = false;
  String? _selectedSenseId;

  @override
  void didUpdateWidget(covariant DictionaryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.slug != widget.slug) {
      _detailsExpanded = false;
      _selectedSenseId = null;
      _cancelPrimaryWatchers();
      _resolvedPrimaryByMeaningId.clear();
      unawaited(_loadCommunityConfig());
    }
    if (oldWidget.initialActivityId != widget.initialActivityId) {
      _activityId = widget.initialActivityId;
    }
  }

  void _onWordGroupsChanged() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    _shellController?.unregisterHeaderSlot(_headerSlotToken);
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_configSub?.cancel());
    _cancelPrimaryWatchers();
    DictionaryRepository.groupsNotifier.removeListener(_onWordGroupsChanged);
    _search.dispose();
    super.dispose();
  }

  List<String> _categoriesFor(List<DictionaryEntry> entries) =>
      entries.expand((entry) => entry.strings('categories')).toSet().toList()
        ..sort();

  Future<void> _suggest(
    DictionaryEntry? entry, {
    List<String> categories = const [],
  }) => showAppGlassDialog<void>(
    context: context,
    builder: (_) => DictionarySuggestionDialog(
      repository: repository,
      entry: entry,
      availableCategories: categories,
    ),
  );

  Future<void> _contributeImages(DictionaryEntry entry) =>
      showAppGlassDialog<void>(
        context: context,
        builder: (_) => DictionaryImageContributionDialog(
          repository: repository,
          entry: entry,
        ),
      );

  Future<void> _openMyContributions() => showAppGlassDialog<void>(
    context: context,
    builder: (_) => DictionaryMyContributionsDialog(
      repository: repository,
      communityStore: _communityStore,
    ),
  );

  Future<void> _openSuggestNewTerm(
    List<String> categories, {
    String initialTerm = '',
  }) async {
    if (_communityConfig.enabled) {
      await showAppGlassDialog<bool>(
        context: context,
        builder: (_) => DictionaryCommunityComposeDialog(
          communityStore: _communityStore,
          mode: CommunityComposeMode.newTerm,
          initialProposedTerm: initialTerm,
          onSendPrivately: () => _suggest(null, categories: categories),
        ),
      );
      return;
    }
    await _suggest(null, categories: categories);
  }

  Future<void> _openTermRequests(
    List<String> categories, {
    String initialQuery = '',
  }) => showAppGlassDialog<void>(
    context: context,
    builder: (_) => DictionaryTermRequestsDialog(
      communityStore: _communityStore,
      config: _communityConfig,
      initialQuery: initialQuery,
      onSendPrivately: () => _suggest(null, categories: categories),
    ),
  );

  String? _matchedSynonym(DictionaryEntry entry, String rawQuery) {
    final needle = rawQuery.trim().toLowerCase();
    if (needle.isEmpty || entry.term.toLowerCase().contains(needle)) {
      return null;
    }
    for (final syn in entry.strings('synonyms')) {
      if (syn.toLowerCase().contains(needle)) return syn;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final usesTopNavigation = NavigationShellScope.usesTopNavigationOf(context);
    final admin = context.select((AppCubit cubit) => cubit.state.isAdmin);
    final canModerate = context.select(
      (AppCubit cubit) => cubit.state.canAccessAdministration,
    );
    final identity = DictionaryContributorIdentity.watch(context);
    final initialEntries =
        widget.repository == null && repository.usesDefaultBackend
        ? DictionaryRepository.peekCachedEntries
        : null;
    return FutureBuilder<List<DictionaryEntry>>(
      future: _entries,
      initialData: initialEntries,
      builder: (context, snapshot) {
        final entries = snapshot.data ?? [];
        final categories = _categoriesFor(entries);
        final resolvedEntry = widget.slug == null
            ? null
            : DictionaryRepository.resolve(entries, widget.slug!);
        final activeGroup = resolvedEntry == null
            ? null
            : dictionaryWordGroupForEntryId(resolvedEntry.id);
        final groupSenses = activeGroup == null
            ? const <ResolvedDictionarySense>[]
            : resolvePublishedGroupSenses(activeGroup, entries);
        final entry = (groupSenses.length > 1 && _selectedSenseId != null)
            ? groupSenses
                      .where((s) => s.spec.entryId == _selectedSenseId)
                      .firstOrNull
                      ?.entry ??
                  resolvedEntry
            : resolvedEntry;
        final actions = AdaptiveAppBarActions(
          key: const Key('dictionaryHeaderActions'),
          actions: [
            AdaptiveAppBarAction(
              label: entry == null
                  ? 'Suggest a new term'
                  : 'Suggest improvement',
              icon: Icons.add_comment_outlined,
              priority: 2,
              onPressed: () => _suggest(entry, categories: categories),
            ),
            if (entry != null)
              AdaptiveAppBarAction(
                label: 'Contribute images',
                icon: Icons.add_photo_alternate_outlined,
                priority: 2,
                onPressed: () => _contributeImages(entry),
              ),
            if (identity.canContribute)
              AdaptiveAppBarAction(
                label: 'My contributions',
                icon: Icons.history_edu_outlined,
                priority: 1,
                onPressed: _openMyContributions,
              ),
            if (entry != null)
              AdaptiveAppBarAction(
                label: 'Share definition',
                icon: Icons.share_outlined,
                priority: 3,
                onPressed: () => shareAppLink(
                  context,
                  title: entry.term,
                  dialogTitle: 'Share definition',
                  url: '${resolveShareOrigin()}/Dictionary/${entry.slug}',
                  text: entry.definition,
                ),
              ),
            if (canModerate)
              AdaptiveAppBarAction(
                label: 'Moderate community',
                icon: Icons.shield_outlined,
                onPressed: () => context.push(DictionaryModeratorPage.path),
              ),
            if (admin)
              AdaptiveAppBarAction(
                label: 'Review Dictionary',
                icon: Icons.fact_check_outlined,
                onPressed: () => context.push(DictionaryAdminPage.path),
              ),
          ],
        );
        _syncHeaderActions(actions, (
          snapshot.data,
          entry,
          identity.uid,
          identity.canContribute,
          canModerate,
          admin,
        ));
        return Scaffold(
          appBar: usesTopNavigation
              ? null
              : ThemedAppBar(
                  centerTitle: true,
                  title: const _ResponsiveDictionaryAppBarTitle(),
                  leading: BackButton(
                    onPressed: () {
                      if (context.canPop()) {
                        context.pop();
                        return;
                      }
                      if (widget.slug != null) {
                        context.go(DictionaryPage.path);
                        return;
                      }
                      AppCubit? cubit;
                      try {
                        cubit = context.read<AppCubit>();
                      } on ProviderNotFoundException {
                        cubit = null;
                      }
                      cubit?.backPressed();
                      final appState = cubit?.state;
                      if (appState != null &&
                          !appState.isForRider &&
                          appState.horseProfile != null &&
                          appState.horseId.isNotEmpty) {
                        context.goNamed(
                          HorseProfilePage.name,
                          pathParameters: {
                            HorseProfilePage.pathParams: appState.horseId,
                          },
                        );
                      } else {
                        context.go(ProfilePage.path);
                      }
                    },
                  ),
                  actions: [actions],
                ),
          body: SizedBox.expand(
            child: AppScaffoldBackdrop(
              child: snapshot.hasError
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppTokens.spaceLg),
                        child: AppEmptyState(
                          icon: Icons.error_outline,
                          title: 'Could not load the Dictionary.',
                          description:
                              'Check your connection and try loading the '
                              'glossary again.',
                          actionLabel: 'Try again',
                          onAction: () => setState(() => _entries = _load()),
                        ),
                      ),
                    )
                  : !snapshot.hasData &&
                        snapshot.connectionState != ConnectionState.done
                  ? const _DictionaryLoadingSkeleton()
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(AppTokens.spaceMd),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 960),
                          child: widget.slug != null
                              ? entry == null
                                    ? AppSurfaceCard(
                                        child: Column(
                                          spacing: 8,
                                          children: [
                                            const Text(
                                              'This definition is unavailable.',
                                            ),
                                            TextButton(
                                              onPressed: () =>
                                                  context.go('/Dictionary'),
                                              child: const Text(
                                                'Browse the Dictionary',
                                              ),
                                            ),
                                          ],
                                        ),
                                      )
                                    : _detail(
                                        entry,
                                        entries,
                                        group: groupSenses.length > 1
                                            ? activeGroup
                                            : null,
                                        groupSenses: groupSenses.length > 1
                                            ? groupSenses
                                            : const [],
                                      )
                              : _browse(entries),
                        ),
                      ),
                    ),
            ),
          ),
        );
      },
    );
  }

  List<_DictionaryBrowseItem> _buildBrowseItems(
    List<DictionaryEntry> matches, {
    Map<String, DictionaryEntry>? eligibleById,
    Set<String>? sharedIds,
    Set<String>? consumedGroupSlugs,
    Set<String>? consumedEntryIds,
  }) {
    final items = <_DictionaryBrowseItem>[];
    final seenGroups = consumedGroupSlugs ?? <String>{};
    final poolById =
        eligibleById ?? {for (final entry in matches) entry.id: entry};
    for (final entry in matches) {
      if (consumedEntryIds != null && consumedEntryIds.contains(entry.id)) {
        continue;
      }
      final group = dictionaryWordGroupForEntryId(entry.id);
      if (group != null) {
        if (seenGroups.contains(group.slug)) continue;
        final matchingSenses = <DictionaryEntry>[
          for (final sense in group.senses)
            if (poolById[sense.entryId] case final matched?) matched,
        ];
        if (matchingSenses.length > 1) {
          seenGroups.add(group.slug);
          for (final matched in matchingSenses) {
            consumedEntryIds?.add(matched.id);
          }
          final includesShared =
              sharedIds != null &&
              matchingSenses.any((m) => sharedIds.contains(m.id));
          items.add(
            _DictionaryBrowseItem(
              title: group.headword,
              slug: group.slug,
              entry: matchingSenses.first,
              senseCount: matchingSenses.length,
              includesSharedSense: includesShared,
            ),
          );
          continue;
        }
      }
      consumedEntryIds?.add(entry.id);
      items.add(
        _DictionaryBrowseItem(
          title: entry.term,
          slug: entry.slug,
          entry: entry,
          senseCount: 1,
        ),
      );
    }
    return items;
  }

  ({
    List<_DictionaryBrowseItem> aboutItems,
    List<_DictionaryBrowseItem> sharedItems,
    int foldedSharedMeaningCount,
  })
  _buildActivityBrowseSections(
    List<DictionaryEntry> aboutMatches,
    List<DictionaryEntry> sharedMatches,
  ) {
    final eligibleById = <String, DictionaryEntry>{
      for (final entry in aboutMatches) entry.id: entry,
      for (final entry in sharedMatches) entry.id: entry,
    };
    final sharedIds = {for (final entry in sharedMatches) entry.id};
    final seenGroups = <String>{};
    final consumedEntryIds = <String>{};

    final aboutItems = _buildBrowseItems(
      aboutMatches,
      eligibleById: eligibleById,
      sharedIds: sharedIds,
      consumedGroupSlugs: seenGroups,
      consumedEntryIds: consumedEntryIds,
    );
    final foldedSharedMeaningCount = sharedIds
        .where(consumedEntryIds.contains)
        .length;
    final sharedItems = _buildBrowseItems(
      sharedMatches,
      eligibleById: eligibleById,
      consumedGroupSlugs: seenGroups,
      consumedEntryIds: consumedEntryIds,
    );
    return (
      aboutItems: aboutItems,
      sharedItems: sharedItems,
      foldedSharedMeaningCount: foldedSharedMeaningCount,
    );
  }

  Widget _browse(List<DictionaryEntry> entries) {
    final identity = DictionaryContributorIdentity.watch(context);
    final categories = _categoriesFor(entries);
    final selectedActivity = _sportLensRegistry?.activityById(_activityId);

    final activityFilter = selectedActivity == null
        ? null
        : filterDictionaryForActivity(
            entries: entries,
            activity: selectedActivity,
          );

    final aboutMatches = activityFilter == null
        ? DictionaryRepository.search(
            entries,
            query: _search.text,
            category: _category,
            letter: _letter,
          )
        : DictionaryRepository.search(
            activityFilter.aboutActivity,
            query: _search.text,
            category: _category,
            letter: _letter,
          );
    final sharedMatches = activityFilter == null
        ? const <DictionaryEntry>[]
        : DictionaryRepository.search(
            activityFilter.sharedSkills,
            query: _search.text,
            category: _category,
            letter: _letter,
          );

    final activitySections = activityFilter == null
        ? null
        : _buildActivityBrowseSections(aboutMatches, sharedMatches);
    final aboutItems = activitySections == null
        ? _buildBrowseItems(aboutMatches)
        : activitySections.aboutItems;
    final sharedItems = activitySections == null
        ? const <_DictionaryBrowseItem>[]
        : activitySections.sharedItems;
    final foldedSharedMeaningCount =
        activitySections?.foldedSharedMeaningCount ?? 0;
    final totalMeaningMatches = aboutMatches.length + sharedMatches.length;
    final totalCardCount = aboutItems.length + sharedItems.length;
    final hasFilters =
        _search.text.trim().isNotEmpty ||
        _category != null ||
        _letter != null ||
        selectedActivity != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!hasFilters)
          FutureBuilder<TermOfTheWeekEdition?>(
            future: _termOfTheWeek,
            builder: (context, totwSnapshot) {
              final edition = totwSnapshot.data;
              if (edition == null || !edition.isValid) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: AppTokens.spaceMd),
                // A direct term link builds this page behind the detail route.
                // Wait for layout before SelectionArea registers its text.
                child: LayoutBuilder(
                  builder: (_, _) => TermOfTheWeekCard(edition: edition),
                ),
              );
            },
          ),
        AppSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Equestrian words, explained',
                          style: AppTokens.sectionTitleStyle(context),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Clear definitions for horse care, training, riding, '
                          'and driving. Free for everyone.',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: AppTokens.secondaryTextColor(context),
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _search,
                onChanged: (_) => setState(() => _letter = null),
                decoration: InputDecoration(
                  labelText: 'Search words and other names',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.clear),
                          onPressed: () => setState(_search.clear),
                        ),
                ),
              ),
              const SizedBox(height: 10),
              if (_sportLensRegistry != null)
                ExploreByActivityBar(
                  keyPrefix: 'dictionaryActivity',
                  activities: _sportLensRegistry!.discoveryActivities,
                  selectedActivityId: selectedActivity?.id,
                  onSelectActivity: (activityId) => setState(() {
                    _activityId = activityId;
                  }),
                  crossLinkLabel: 'Explore skills in Skill Tree',
                  onCrossLinkTap: selectedActivity == null
                      ? null
                      : () => SkillTreePage.openActivity(
                          GoRouter.of(context),
                          selectedActivity.id,
                        ),
                ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(
                    expanded: _showBrowseFilters,
                    child: TextButton.icon(
                      key: const Key('dictionaryBrowseFiltersToggle'),
                      onPressed: () => setState(
                        () => _showBrowseFilters = !_showBrowseFilters,
                      ),
                      icon: Icon(
                        _showBrowseFilters
                            ? Icons.expand_less
                            : Icons.expand_more,
                        size: 18,
                      ),
                      label: const Text('Browse by category or letter'),
                    ),
                  ),
                  TextButton.icon(
                    key: const Key('dictionarySuggestNewTermButton'),
                    onPressed: () => _openSuggestNewTerm(categories),
                    icon: const Icon(Icons.add_comment_outlined, size: 18),
                    label: const Text('Suggest a New Term'),
                  ),
                  TextButton.icon(
                    key: const Key('dictionaryTermRequestsButton'),
                    onPressed: () => _openTermRequests(categories),
                    icon: const Icon(Icons.quiz_outlined, size: 18),
                    label: const Text('Term Requests'),
                  ),
                  if (identity.canContribute)
                    TextButton.icon(
                      key: const Key('dictionaryMyContributionsButton'),
                      onPressed: _openMyContributions,
                      icon: const Icon(Icons.history_edu_outlined, size: 18),
                      label: const Text('My Contributions'),
                    ),
                ],
              ),
              if (_showBrowseFilters) ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('All categories'),
                      selected: _category == null,
                      onSelected: (_) => setState(() => _category = null),
                    ),
                    for (final category in categories)
                      ChoiceChip(
                        key: Key('dictionaryCategory_$category'),
                        label: Text(category),
                        selected: _category == category,
                        onSelected: (sel) =>
                            setState(() => _category = sel ? category : null),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 2,
                  runSpacing: 2,
                  children: [
                    AppSelectionHighlight(
                      selected: _letter == null,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(36, 32),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () => setState(() => _letter = null),
                        child: const Text('All'),
                      ),
                    ),
                    for (final code in List.generate(26, (i) => i + 65))
                      AppSelectionHighlight(
                        selected: _letter == String.fromCharCode(code),
                        child: TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(32, 32),
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                          ),
                          onPressed: () => setState(
                            () => _letter = String.fromCharCode(code),
                          ),
                          child: Text(String.fromCharCode(code)),
                        ),
                      ),
                  ],
                ),
              ],
              if (_category != null || _letter != null)
                Text(
                  'Showing: '
                  '${[_category, _letter].whereType<String>().join(' · ')}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              if (hasFilters) ...[
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(() {
                      _search.clear();
                      _category = null;
                      _letter = null;
                      _activityId = null;
                    }),
                    icon: const Icon(Icons.filter_alt_off_outlined, size: 16),
                    label: Text(
                      selectedActivity != null &&
                              totalMeaningMatches != totalCardCount
                          ? 'Clear filters ($totalMeaningMatches '
                                '${totalMeaningMatches == 1 ? 'meaning' : 'meanings'}' // ignore: lines_longer_than_80_chars
                                ' · $totalCardCount '
                                '${totalCardCount == 1 ? 'card' : 'cards'})'
                          : 'Clear filters ($totalCardCount '
                                '${totalCardCount == 1 ? 'term' : 'terms'})',
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (totalCardCount == 0)
          AppSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                const Text(
                  'No matching terms. Try another search or suggest a term.',
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _openSuggestNewTerm(
                        categories,
                        initialTerm: _search.text.trim(),
                      ),
                      icon: const Icon(Icons.add_comment_outlined, size: 18),
                      label: const Text('Suggest this term'),
                    ),
                    OutlinedButton.icon(
                      key: const Key('dictionaryEmptySearchRequestsButton'),
                      onPressed: () => _openTermRequests(
                        categories,
                        initialQuery: _search.text.trim(),
                      ),
                      icon: const Icon(Icons.quiz_outlined, size: 18),
                      label: const Text('Browse Community Term Requests'),
                    ),
                  ],
                ),
              ],
            ),
          )
        else if (selectedActivity != null) ...[
          if (aboutItems.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'About ${selectedActivity.label} (${aboutMatches.length})',
                key: const Key('dictionaryAboutActivityHeading'),
                style: AppTokens.sectionTitleStyle(context),
              ),
            ),
            _wordIndex(aboutItems, showLetterHeaders: false),
          ],
          if (sharedMatches.isNotEmpty)
            AppSurfaceCard(
              key: const Key('dictionarySharedSkillsExpansion'),
              padding: EdgeInsets.zero,
              child: Theme(
                data: Theme.of(
                  context,
                ).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  title: Text(
                    sharedItems.isEmpty
                        ? 'Shared skills and terms (${sharedMatches.length} grouped above)' // ignore: lines_longer_than_80_chars
                        : 'Shared skills and terms (${sharedMatches.length})',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(
                    sharedItems.isEmpty
                        ? 'Matching shared meanings are grouped into About '
                              '${selectedActivity.label} cards above.'
                        : foldedSharedMeaningCount > 0
                        ? 'Broader horsemanship definitions connected through '
                              'shared skills ($foldedSharedMeaningCount '
                              '${foldedSharedMeaningCount == 1 ? 'meaning is' : 'meanings are'} ' // ignore: lines_longer_than_80_chars
                              'grouped into About cards above).'
                        : 'Broader horsemanship definitions connected through '
                              'shared skills.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppTokens.secondaryTextColor(context),
                    ),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  children: [
                    if (sharedItems.isNotEmpty)
                      _wordIndex(sharedItems, showLetterHeaders: false)
                    else
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Every matching shared meaning for this filter is '
                          'already included inside its grouped card in '
                          'About ${selectedActivity.label} above.',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: AppTokens.secondaryTextColor(context),
                              ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ] else
          _wordIndex(
            aboutItems,
            showLetterHeaders: _search.text.trim().isEmpty && _letter == null,
          ),
      ],
    );
  }

  Widget _wordIndex(
    List<_DictionaryBrowseItem> items, {
    required bool showLetterHeaders,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 720
            ? 3
            : constraints.maxWidth >= 520
            ? 2
            : 1;

        Widget buildGrid(List<_DictionaryBrowseItem> groupItems) {
          if (columns == 1) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var idx = 0; idx < groupItems.length; idx++)
                  _termRow(
                    groupItems[idx],
                    showDivider: idx < groupItems.length - 1,
                  ),
              ],
            );
          }
          const spacing = 20.0;
          final colWidth =
              (constraints.maxWidth - spacing * (columns - 1)) / columns;
          return Wrap(
            spacing: spacing,
            runSpacing: 2,
            children: [
              for (final item in groupItems)
                SizedBox(
                  width: colWidth,
                  child: _termRow(item, showDivider: true),
                ),
            ],
          );
        }

        if (!showLetterHeaders) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: buildGrid(items),
          );
        }

        final grouped = <String, List<_DictionaryBrowseItem>>{};
        for (final item in items) {
          final first = item.title.trim().isNotEmpty
              ? item.title.trim()[0].toUpperCase()
              : '#';
          final bucket = RegExp('[A-Z]').hasMatch(first) ? first : '#';
          grouped.putIfAbsent(bucket, () => []).add(item);
        }
        final letters = grouped.keys.toList()..sort();
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;
        final letterColor = isDark
            ? AppTokens.warningDark
            : theme.colorScheme.primary;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < letters.length; i++) ...[
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 2 : 16, bottom: 8),
                child: Row(
                  children: [
                    Text(
                      letters[i],
                      key: Key('dictionaryLetterHeader_${letters[i]}'),
                      style: AppTokens.sectionTitleStyle(
                        context,
                      ).copyWith(fontSize: 18, color: letterColor),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Divider(
                        height: 1,
                        color: letterColor.withValues(alpha: 0.25),
                      ),
                    ),
                  ],
                ),
              ),
              buildGrid(grouped[letters[i]]!),
            ],
            const SizedBox(height: 12),
          ],
        );
      },
    );
  }

  Widget _termRow(_DictionaryBrowseItem item, {required bool showDivider}) {
    final matchedSyn = item.senseCount > 1
        ? null
        : _matchedSynonym(item.entry, _search.text);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hairline = isDark ? const Color(0x22A2C6CA) : const Color(0x1E203B42);

    return DecoratedBox(
      decoration: showDivider
          ? BoxDecoration(
              border: Border(bottom: BorderSide(color: hairline)),
            )
          : const BoxDecoration(),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          onTap: () {
            final activity = _sportLensRegistry?.activityById(_activityId);
            context.push(
              activity == null
                  ? '/Dictionary/${item.slug}'
                  : '/Dictionary/${item.slug}?activity=${activity.id}',
            );
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      Text(
                        item.title,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      if (item.senseCount > 1)
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            AppStatusBadge(
                              label: '${item.senseCount} meanings',
                            ),
                            if (item.includesSharedSense)
                              const AppStatusBadge(
                                label: 'Includes shared',
                                tone: AppStatusTone.coral,
                              ),
                          ],
                        )
                      else if (matchedSyn != null)
                        AppStatusBadge(
                          label: 'Also called: $matchedSyn',
                          tone: AppStatusTone.coral,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: AppTokens.secondaryTextColor(
                    context,
                  ).withValues(alpha: 0.72),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _detail(
    DictionaryEntry entry,
    List<DictionaryEntry> entries, {
    DictionaryWordGroup? group,
    List<ResolvedDictionarySense> groupSenses = const [],
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = AppTokens.accentColor(context);
    final app = context.read<AppCubit>().state;
    final categories = entry.strings('categories');
    final synonyms = entry.strings('synonyms');
    final explanation = entry.explanation.trim();
    final usage = entry.text('usage').trim();
    final regionalUsage = entry.text('regionalUsage').trim();
    final examples = entry
        .strings('examples')
        .where((item) => item.trim().isNotEmpty)
        .toList();
    final resolvedRelated = [
      for (final id in entry.strings('relatedTerms'))
        if (DictionaryRepository.resolve(entries, id) case final related?)
          related,
    ];
    final skillIds = entry.strings('skillIds');
    final resourceIds = entry.strings('resourceIds');
    final attributions = entry.strings('attributions');
    final allMedia = (entry.data['media'] as List<dynamic>? ?? [])
        .whereType<Map<dynamic, dynamic>>()
        .map((item) => item.cast<String, dynamic>())
        .toList();
    final firstImageIndex = allMedia.indexWhere(
      (item) => isDictionaryImageUrl(item['url'] as String?),
    );
    final heroItem = firstImageIndex >= 0 ? allMedia[firstImageIndex] : null;
    final heroMedia = heroItem != null
        ? DictionaryMediaItem.fromMap(heroItem)
        : null;
    final heroUrl = (heroMedia?.url.isNotEmpty ?? false)
        ? heroMedia!.url
        : null;
    final heroCaption = heroMedia?.label ?? '';
    final galleryMedia = [
      for (var i = 0; i < allMedia.length; i++)
        if (i != firstImageIndex) allMedia[i],
    ];
    final activeSense = groupSenses
        .where((s) => s.entry.id == entry.id)
        .firstOrNull;

    return AppSurfaceCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HeroHeader(
              key: const Key('dictionaryHeroHeader'),
              title: group != null ? group.headword : entry.term,
              imageUrl: heroUrl,
              imageKey: const Key('dictionaryHeroImage'),
              tapKey: const Key('dictionaryHeroTapTarget'),
              useSmartImage: true,
              imageSemanticLabel: heroCaption.isNotEmpty
                  ? heroCaption
                  : 'Illustration for ${entry.term}',
              categoryBadges: categories,
              zoomTooltip: 'View full illustration',
              heightBuilder: (maxWidth, {required hasImage}) =>
                  (maxWidth * 0.52).clamp(220.0, 380.0),
            ),
            Padding(
              padding: const EdgeInsets.all(AppTokens.spaceMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (heroUrl != null &&
                      (heroCaption.isNotEmpty ||
                          heroMedia!.explanation.isNotEmpty ||
                          heroMedia.attribution != null ||
                          heroMedia.imageType !=
                              DictionaryImageType.illustrative)) ...[
                    Column(
                      key: const Key('dictionaryHeroCaption'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        if (heroMedia!.imageType !=
                            DictionaryImageType.illustrative)
                          Text(
                            heroMedia.imageType.label,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        if (heroCaption.isNotEmpty)
                          Text(
                            heroCaption,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppTokens.secondaryTextColor(context),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        if (heroMedia.explanation.isNotEmpty)
                          Text(
                            heroMedia.explanation,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppTokens.secondaryTextColor(context),
                            ),
                          ),
                        if (heroMedia.attribution != null)
                          Text(
                            'Contributed by ${heroMedia.attribution}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppTokens.secondaryTextColor(context),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (groupSenses.length > 1)
                    Builder(
                      builder: (context) {
                        for (final s in groupSenses) {
                          _ensurePrimaryWatched(s.entry.id);
                        }
                        final selectedActivity = _sportLensRegistry
                            ?.activityById(_activityId);
                        final eligibleIds = selectedActivity == null
                            ? null
                            : filterDictionaryForActivity(
                                entries: entries,
                                activity: selectedActivity,
                              ).eligibleIds;
                        final matchingSenses = eligibleIds == null
                            ? groupSenses
                            : groupSenses
                                  .where(
                                    (s) => eligibleIds.contains(s.entry.id),
                                  )
                                  .toList();
                        final otherSenses = eligibleIds == null
                            ? const <ResolvedDictionarySense>[]
                            : groupSenses
                                  .where(
                                    (s) => !eligibleIds.contains(s.entry.id),
                                  )
                                  .toList();
                        final primarySenses = matchingSenses.isNotEmpty
                            ? matchingSenses
                            : groupSenses;
                        final secondarySenses = matchingSenses.isNotEmpty
                            ? otherSenses
                            : const <ResolvedDictionarySense>[];

                        return Column(
                          key: const Key('dictionaryGroupedSenses'),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 10,
                          children: [
                            for (final sense in primarySenses)
                              _senseCard(
                                sense,
                                selected: sense.entry.id == entry.id,
                                resolvedPrimary:
                                    _resolvedPrimaryByMeaningId[sense.entry.id],
                                onSelect: () => setState(() {
                                  _selectedSenseId = sense.spec.entryId;
                                }),
                              ),
                            if (secondarySenses.isNotEmpty) ...[
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  'Other meanings',
                                  key: const Key(
                                    'dictionaryOtherMeaningsHeading',
                                  ),
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: AppTokens.secondaryTextColor(
                                      context,
                                    ),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              for (final sense in secondarySenses)
                                _senseCard(
                                  sense,
                                  selected: sense.entry.id == entry.id,
                                  resolvedPrimary:
                                      _resolvedPrimaryByMeaningId[sense
                                          .entry
                                          .id],
                                  onSelect: () => setState(() {
                                    _selectedSenseId = sense.spec.entryId;
                                  }),
                                ),
                            ],
                          ],
                        );
                      },
                    )
                  else
                    Builder(
                      builder: (context) {
                        _ensurePrimaryWatched(entry.id);
                        return DictionaryPrimaryDefinitionCard(
                          entry: entry,
                          resolved:
                              _resolvedPrimaryByMeaningId[entry.id] ??
                              const ResolvedPrimaryDefinition(
                                source: PrimaryDefinitionSource.baseline,
                              ),
                          examples: examples,
                          onRefresh: () => _refreshPrimaryForMeaning(entry.id),
                        );
                      },
                    ),
                  if (synonyms.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        'Also called: ${synonyms.join(' · ')}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppTokens.secondaryTextColor(context),
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ),
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: AppOrnamentalDivider(height: 18, maxWidth: 320),
                  ),
                  _DictionaryDetailsDisclosure(
                    title: activeSense != null
                        ? (_resolvedPrimaryByMeaningId[entry.id]
                                      ?.showsCommunityPost ??
                                  false)
                              ? 'HRC reviewed details & related links — '
                                    '${activeSense.spec.order}. '
                                    '${activeSense.spec.label}'
                              : 'Detailed explanation & related links — '
                                    '${activeSense.spec.order}. '
                                    '${activeSense.spec.label}'
                        : (_resolvedPrimaryByMeaningId[entry.id]
                                      ?.showsCommunityPost ??
                                  false)
                        ? 'HRC reviewed details & related links'
                        : 'Detailed explanation & related links',
                    expanded: _detailsExpanded,
                    summary: _detailsSummary(
                      hasExplanation: explanation.isNotEmpty,
                      relatedCount:
                          resolvedRelated.length +
                          skillIds.length +
                          resourceIds.length,
                    ),
                    onToggle: () =>
                        setState(() => _detailsExpanded = !_detailsExpanded),
                  ),
                  if (_detailsExpanded) ...[
                    if (explanation.isNotEmpty)
                      _section(
                        'Detailed explanation',
                        DictionaryText(
                          text: explanation,
                          entries: entries,
                          excludeEntryId: entry.id,
                          knownTermsRepository: widget.knownTermsRepository,
                        ),
                      ),
                    if (examples.isNotEmpty)
                      _section(
                        examples.length == 1
                            ? 'Practical example'
                            : 'Practical examples',
                        DecoratedBox(
                          key: const Key('dictionaryPracticalExamplesCard'),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHigh
                                .withValues(alpha: isDark ? 0.28 : 0.5),
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusMd,
                            ),
                            border: Border.all(
                              color: theme.colorScheme.outlineVariant
                                  .withValues(alpha: 0.45),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: 10,
                              children: [
                                for (final example in examples)
                                  DictionaryText(
                                    text: example,
                                    entries: entries,
                                    excludeEntryId: entry.id,
                                    knownTermsRepository:
                                        widget.knownTermsRepository,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (usage.isNotEmpty)
                      _section(
                        'Discipline & usage',
                        DictionaryText(
                          text: usage,
                          entries: entries,
                          excludeEntryId: entry.id,
                          knownTermsRepository: widget.knownTermsRepository,
                        ),
                      ),
                    if (regionalUsage.isNotEmpty)
                      _section(
                        'Regional variations',
                        DictionaryText(
                          text: regionalUsage,
                          entries: entries,
                          excludeEntryId: entry.id,
                          knownTermsRepository: widget.knownTermsRepository,
                        ),
                      ),
                    if (resolvedRelated.isNotEmpty)
                      _section(
                        'Related terminology',
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final related in resolvedRelated)
                              ActionChip(
                                label: Text(related.term),
                                onPressed: () =>
                                    context.push('/Dictionary/${related.slug}'),
                              ),
                          ],
                        ),
                      ),
                    if (skillIds.isNotEmpty)
                      _section(
                        'Related skills',
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final id in skillIds)
                              ActionChip(
                                avatar: const Icon(
                                  Icons.account_tree_outlined,
                                  size: 16,
                                ),
                                label: Text(
                                  _skillLabels[id] ??
                                      app.allSkills
                                          .where((skill) => skill?.id == id)
                                          .firstOrNull
                                          ?.skillName ??
                                      'Explore related skill',
                                ),
                                onPressed: () => SkillTreePage.openSkill(
                                  GoRouter.of(context),
                                  id,
                                ),
                              ),
                          ],
                        ),
                      ),
                    if (resourceIds.isNotEmpty)
                      _section(
                        'Related Resources',
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final id in resourceIds)
                              TextButton(
                                onPressed: () => context.push(
                                  '/Resources/Comments/'
                                  '${Uri.encodeComponent(id)}',
                                ),
                                child: Text(
                                  app.resources
                                          .where(
                                            (resource) => resource.id == id,
                                          )
                                          .firstOrNull
                                          ?.name ??
                                      'Read Resource',
                                ),
                              ),
                          ],
                        ),
                      ),
                    if (galleryMedia.isNotEmpty)
                      _section(
                        'Educational media',
                        DictionaryMediaGallery(media: galleryMedia),
                      ),
                    if (attributions.isNotEmpty)
                      _section(
                        'Community contributors',
                        Text(attributions.join(', ')),
                      ),
                    KeyedSubtree(
                      key: const Key('dictionaryPageKnownTermSection'),
                      child: DictionaryKnownTermToggle(
                        entryId: entry.id,
                        repository: widget.knownTermsRepository,
                        topSpacing: 14,
                        showTopDivider: true,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  DictionaryCommunitySection(
                    communityStore: _communityStore,
                    entry: entry,
                    config: _communityConfig,
                    group: group,
                    groupSenses: groupSenses,
                    onOpenPrivateSuggestion: () => _suggest(
                      entry,
                      categories: _categoriesFor(entries),
                    ),
                    onPrimaryChanged: () {
                      if (groupSenses.isNotEmpty) {
                        for (final s in groupSenses) {
                          _refreshPrimaryForMeaning(s.entry.id);
                        }
                      } else {
                        _refreshPrimaryForMeaning(entry.id);
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        key: const Key('dictionarySuggestImprovementButton'),
                        onPressed: () => _suggest(
                          entry,
                          categories: _categoriesFor(entries),
                        ),
                        icon: const Icon(Icons.edit_note_outlined, size: 18),
                        label: const Text('Suggest an improvement'),
                      ),
                      OutlinedButton.icon(
                        key: const Key('dictionaryContributeImagesButton'),
                        onPressed: () => _contributeImages(entry),
                        icon: const Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 18,
                        ),
                        label: const Text('Contribute images'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(String title, Widget child) => Padding(
    padding: const EdgeInsets.only(top: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        child,
      ],
    ),
  );

  Widget _senseCard(
    ResolvedDictionarySense sense, {
    required bool selected,
    required VoidCallback onSelect,
    ResolvedPrimaryDefinition? resolvedPrimary,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = AppTokens.accentColor(context);
    final secondary = AppTokens.secondaryTextColor(context);
    final communityPost = resolvedPrimary?.post;
    final senseExamples = sense.entry
        .strings('examples')
        .where((item) => item.trim().isNotEmpty)
        .toList();
    final radius = BorderRadius.circular(AppTokens.radiusMd);

    return DecoratedBox(
      key: Key('dictionarySenseCard_${sense.spec.entryId}'),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh.withValues(
          alpha: selected ? (isDark ? 0.42 : 0.68) : (isDark ? 0.22 : 0.38),
        ),
        borderRadius: radius,
        border: Border(
          left: BorderSide(
            color: selected
                ? accent
                : theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
            width: 3,
          ),
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Semantics(
          button: true,
          selected: selected,
          child: InkWell(
            borderRadius: radius,
            onTap: onSelect,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${sense.spec.order}. ${sense.spec.label}',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: selected ? accent : secondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (selected)
                        const AppStatusBadge(
                          label: 'Selected',
                          tone: AppStatusTone.coral,
                        ),
                    ],
                  ),
                  if (communityPost != null) ...[
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          resolvedPrimary?.source ==
                                  PrimaryDefinitionSource.adminPinnedPost
                              ? 'HRC pinned · by '
                                    '${communityPost.authorDisplayName}'
                              : 'Top community · '
                                    '${communityPost.helpfulCount} Helpful · '
                                    'by ${communityPost.authorDisplayName}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (resolvedPrimary?.isOfflineCached ?? false)
                          const AppStatusBadge(
                            label: 'Offline · last saved',
                            tone: AppStatusTone.warning,
                          ),
                      ],
                    ),
                    Text(
                      communityPost.definition,
                      style: theme.textTheme.titleMedium?.copyWith(
                        height: 1.45,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      'HRC baseline: ${sense.entry.definition}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: secondary,
                      ),
                    ),
                  ] else ...[
                    Text(
                      sense.entry.definition,
                      style: theme.textTheme.titleMedium?.copyWith(
                        height: 1.45,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (senseExamples.isNotEmpty)
                      Text(
                        'Example: ${senseExamples.first}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: secondary,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _detailsSummary({
    required bool hasExplanation,
    required int relatedCount,
  }) {
    final parts = <String>[
      if (hasExplanation) 'Explanation & usage',
      if (relatedCount > 0) '$relatedCount related links',
      'Term preferences',
    ];
    return parts.join(' · ');
  }
}

class _DictionaryBrowseItem {
  const _DictionaryBrowseItem({
    required this.title,
    required this.slug,
    required this.entry,
    required this.senseCount,
    this.includesSharedSense = false,
  });

  final String title;
  final String slug;
  final DictionaryEntry entry;
  final int senseCount;
  final bool includesSharedSense;
}

class _DictionaryDetailsDisclosure extends StatelessWidget {
  const _DictionaryDetailsDisclosure({
    required this.expanded,
    required this.summary,
    required this.onToggle,
    this.title = 'Detailed explanation & related links',
  });

  final String title;
  final bool expanded;
  final String summary;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(AppTokens.radiusMd);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh.withValues(
          alpha: isDark ? 0.24 : 0.42,
        ),
        borderRadius: radius,
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Semantics(
          button: true,
          expanded: expanded,
          child: InkWell(
            key: const Key('dictionaryDetailsToggle'),
            borderRadius: radius,
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (!expanded)
                          Text(
                            summary,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppTokens.secondaryTextColor(context),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Icon(
                    expanded ? Icons.expand_less : Icons.expand_more,
                    color: AppTokens.secondaryTextColor(context),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ResponsiveDictionaryAppBarTitle extends StatelessWidget {
  const _ResponsiveDictionaryAppBarTitle();

  static const double _wordmarkMinWidth = 200;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: "Horse & Rider's Companion",
      child: LayoutBuilder(
        builder: (context, constraints) {
          final showFullWordmark =
              !constraints.hasBoundedWidth ||
              constraints.maxWidth >= _wordmarkMinWidth;
          if (showFullWordmark) {
            return const AppTitle(key: Key('dictionaryAppBarWordmark'));
          }
          return const Image(
            key: Key('dictionaryAppBarCompactLogo'),
            color: Colors.white,
            fit: BoxFit.contain,
            image: AssetImage('assets/horse_logo.png'),
            height: 30,
          );
        },
      ),
    );
  }
}

class _DictionaryLoadingSkeleton extends StatelessWidget {
  const _DictionaryLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hairline = isDark ? const Color(0x22A2C6CA) : const Color(0x1E203B42);
    const wordWidths = <double>[148, 196, 126, 174, 158, 212];

    return ShimmerSkeletonScope(
      semanticsLabel: 'Loading Equestrian Dictionary',
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppTokens.spaceMd),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ShimmerSkeletonBox(height: 22, width: 220),
                const SizedBox(height: 8),
                const ShimmerSkeletonBox(height: 14, width: 300, subtle: true),
                const SizedBox(height: 14),
                const ShimmerSkeletonBox(
                  height: 48,
                  radius: AppTokens.radiusMd,
                ),
                const SizedBox(height: 12),
                const Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ShimmerSkeletonBox(
                      height: 32,
                      width: 84,
                      radius: 999,
                      subtle: true,
                    ),
                    ShimmerSkeletonBox(
                      height: 32,
                      width: 102,
                      radius: 999,
                      subtle: true,
                    ),
                    ShimmerSkeletonBox(
                      height: 32,
                      width: 92,
                      radius: 999,
                      subtle: true,
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    const ShimmerSkeletonBox(height: 18, width: 18),
                    const SizedBox(width: 10),
                    Expanded(child: Divider(height: 1, color: hairline)),
                  ],
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < wordWidths.length; i++)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: hairline)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          ShimmerSkeletonBox(height: 18, width: wordWidths[i]),
                          const Spacer(),
                          const ShimmerSkeletonBox(
                            height: 14,
                            width: 14,
                            radius: 7,
                            subtle: true,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
