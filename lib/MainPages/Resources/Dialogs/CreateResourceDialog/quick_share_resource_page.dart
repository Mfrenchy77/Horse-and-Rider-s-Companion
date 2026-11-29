import 'package:authentication_repository/authentication_repository.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/CommonWidgets/smart_image.dart';
import 'package:horseandriderscompanion/CommonWidgets/themed_app_bar.dart';
import 'package:horseandriderscompanion/MainPages/Auth/auth_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/create_resource_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/cubit/create_resource_dialog_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_thumbnail_helper.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resources_page.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Theme/card_gradient.dart';
import 'package:horseandriderscompanion/Theme/surface_gradients.dart';
import 'package:horseandriderscompanion/Utilities/link_metadata_service.dart';
import 'package:horseandriderscompanion/Utilities/resource_urls.dart';

class QuickShareResourcePage extends StatefulWidget {
  const QuickShareResourcePage({super.key, this.onShared});

  final VoidCallback? onShared;

  static T? _tryRead<T>(BuildContext context) {
    try {
      return context.read<T>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  static Future<void> open(
    BuildContext context, {
    required List<Skill?> skills,
    required RiderProfile profile,
    SkillTreeV2Repository? skillTreeV2Repository,
    LinkMetadataService? linkMetadataService,
    ResourceThumbnailPicker? thumbnailPicker,
    SharedResourcePrefill? initialPrefill,
  }) async {
    final repository =
        _tryRead<ResourcesStore?>(context) ??
        _tryRead<ResourcesRepository>(context)!;
    final mediaStorage =
        _tryRead<MediaStorageRepository?>(context) ??
        _tryRead<CloudRepository?>(context);
    final v2Repo =
        skillTreeV2Repository ?? _tryRead<SkillTreeV2Repository?>(context);
    final metadataSvc =
        linkMetadataService ?? _tryRead<LinkMetadataService?>(context);
    final authGateway = _tryRead<AuthGateway?>(context);
    final authRepository = _tryRead<AuthenticationRepository?>(context);
    final currentUid =
        authGateway?.currentUser.id ?? authRepository?.currentUser.id;
    final shared = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(
        builder: (_) => BlocProvider(
          create: (_) => CreateResourceDialogCubit(
            isEdit: false,
            resource: null,
            skills: skills,
            usersProfile: profile,
            resourcesRepository: repository,
            mediaStorage: mediaStorage,
            skillTreeV2Repository: v2Repo,
            linkMetadataService: metadataSvc,
            thumbnailPicker: thumbnailPicker,
            initialPrefill: initialPrefill,
            idTokenProvider: () =>
                authGateway?.getAccessToken() ??
                authRepository?.getAccessToken() ??
                Future<String?>.value(),
            currentUid: currentUid,
          ),
          child: const QuickShareResourcePage(),
        ),
      ),
    );
    if ((shared ?? false) && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Resource shared')));
    }
  }

  @override
  State<QuickShareResourcePage> createState() => _QuickShareResourcePageState();
}

/// Route wrapper backing `/Resources/share` (PWA Web Share Target and deep links).
class QuickShareRoutePage extends StatelessWidget {
  const QuickShareRoutePage({super.key, required this.prefill});

  static const path = 'share';
  static const name = 'ResourceShare';

  final SharedResourcePrefill prefill;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AppCubit, AppState>(
      builder: (context, appState) {
        final profile = appState.usersProfile;
        final repository =
            QuickShareResourcePage._tryRead<ResourcesStore?>(context) ??
            QuickShareResourcePage._tryRead<ResourcesRepository?>(context);
        if (appState.isGuest || profile == null || repository == null) {
          final isLoading =
              !appState.isGuest &&
              appState.pageStatus == AppPageStatus.loading;
          return Scaffold(
            backgroundColor:
                Theme.of(context).extension<SurfaceGradients>()?.chrome != null
                ? Colors.transparent
                : Theme.of(context).colorScheme.surface,
            appBar: ThemedAppBar(title: const Text('Share resource')),
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: GradientCard(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: isLoading
                          ? const Center(child: CircularProgressIndicator())
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.share_outlined, size: 36),
                                const SizedBox(height: 12),
                                Text(
                                  'Sign in to share this resource',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                  textAlign: TextAlign.center,
                                ),
                                if (prefill.url.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    prefill.url,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                ],
                                const SizedBox(height: 16),
                                FilledButton(
                                  onPressed: () => context.goNamed(
                                    AuthPage.name,
                                    queryParameters: {'mode': 'login'},
                                  ),
                                  child: const Text('Sign in'),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        final mediaStorage =
            QuickShareResourcePage._tryRead<MediaStorageRepository?>(context) ??
            QuickShareResourcePage._tryRead<CloudRepository?>(context);
        final v2Repo = QuickShareResourcePage._tryRead<SkillTreeV2Repository?>(
          context,
        );
        final metadataSvc =
            QuickShareResourcePage._tryRead<LinkMetadataService?>(context);
        final authGateway = QuickShareResourcePage._tryRead<AuthGateway?>(
          context,
        );
        final authRepo =
            QuickShareResourcePage._tryRead<AuthenticationRepository?>(context);
        final currentUid =
            authGateway?.currentUser.id ?? authRepo?.currentUser.id;

        return BlocProvider(
          create: (_) => CreateResourceDialogCubit(
            isEdit: false,
            resource: null,
            skills: appState.allSkills,
            usersProfile: profile,
            resourcesRepository: repository,
            mediaStorage: mediaStorage,
            skillTreeV2Repository: v2Repo,
            linkMetadataService: metadataSvc,
            initialPrefill: prefill,
            idTokenProvider: () =>
                authGateway?.getAccessToken() ??
                authRepo?.getAccessToken() ??
                Future<String?>.value(),
            currentUid: currentUid,
          ),
          child: QuickShareResourcePage(
            onShared: () {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('Resource shared')));
              context.goNamed(ResourcesPage.name);
            },
          ),
        );
      },
    );
  }
}

const _linkTypes = {
  ResourceType.externalArticle: 'Article',
  ResourceType.video: 'Video',
  ResourceType.link: 'Website',
};

class _QuickShareResourcePageState extends State<QuickShareResourcePage> {
  late final TextEditingController _url;
  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _sourceName;
  late final TextEditingController _imageUrl;
  bool _showImageField = false;

  @override
  void initState() {
    super.initState();
    final initial = context.read<CreateResourceDialogCubit>().state;
    _url = TextEditingController(text: initial.url.value);
    _title = TextEditingController(text: initial.title);
    _description = TextEditingController(text: initial.description);
    _sourceName = TextEditingController(text: initial.sourceName);
    _imageUrl = TextEditingController(text: initial.imageUrl);
  }

  @override
  void dispose() {
    _url.dispose();
    _title.dispose();
    _description.dispose();
    _sourceName.dispose();
    _imageUrl.dispose();
    super.dispose();
  }

  void _syncController(TextEditingController controller, String next) {
    if (controller.text == next) return;
    controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
  }

  Future<void> _paste(CreateResourceDialogCubit cubit) async {
    ClipboardData? data;
    try {
      data = await Clipboard.getData(Clipboard.kTextPlain);
    } on PlatformException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Paste directly into the Resource URL field.'),
        ),
      );
      return;
    }
    if (!mounted) return;
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty ||
        cubit.state.submitStatus == ResourceSubmitStatus.submitting) {
      return;
    }
    _syncController(_url, text);
    cubit.pasteUrl(text);
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CreateResourceDialogCubit>();
    return BlocConsumer<CreateResourceDialogCubit, CreateResourceDialogState>(
      listener: (context, state) {
        _syncController(_title, state.title);
        _syncController(_description, state.description);
        _syncController(_sourceName, state.sourceName);
        _syncController(_imageUrl, state.imageUrl);
        if (state.submitStatus == ResourceSubmitStatus.success) {
          if (widget.onShared != null) {
            widget.onShared!();
          } else {
            Navigator.of(context).pop(true);
          }
        }
      },
      builder: (context, state) {
        final theme = Theme.of(context);
        final saving = state.submitStatus == ResourceSubmitStatus.submitting;
        return PopScope(
          canPop: !saving,
          child: Scaffold(
            backgroundColor: theme.extension<SurfaceGradients>()?.chrome != null
                ? Colors.transparent
                : theme.colorScheme.surface,
            appBar: ThemedAppBar(title: const Text('Add resource')),
            body: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 840;
                  final form = _form(context, cubit, state, saving);
                  final preview = _CommunityPreview(
                    resource: cubit.linkPreview,
                    pickedThumbnailBytes: state.pickedThumbnailBytes,
                    skills:
                        state.resourceSkills?.whereType<Skill>() ?? const [],
                    isFetchingMetadata:
                        state.urlFetchedStatus == UrlFetchedStatus.fetching,
                  );
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1080),
                        child: wide
                            ? Row(
                                key: const Key('quickShareWide'),
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(flex: 3, child: form),
                                  const SizedBox(width: 24),
                                  Expanded(flex: 2, child: preview),
                                ],
                              )
                            : Column(
                                key: const Key('quickShareNarrow'),
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  form,
                                  const SizedBox(height: 20),
                                  preview,
                                ],
                              ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _form(
    BuildContext context,
    CreateResourceDialogCubit cubit,
    CreateResourceDialogState state,
    bool saving,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final secondary = AppTokens.secondaryTextColor(context);
    final selected = state.resourceSkills?.whereType<Skill>().toList() ?? [];
    final available =
        state.filteredSkills
            ?.whereType<Skill>()
            .where(
              (skill) =>
                  skill.id.isNotEmpty && !selected.any((s) => s.id == skill.id),
            )
            .toList() ??
        [];
    final suggested = state.suggestedSkills
        .where((skill) => !selected.any((s) => s.id == skill.id))
        .toList();
    final fetching = state.urlFetchedStatus == UrlFetchedStatus.fetching;
    final invalidUrl =
        state.url.value.isNotEmpty &&
        normalizeResourceUrlInput(state.url.value) == null;

    final urlField = TextField(
      key: const Key('resourceUrl'),
      controller: _url,
      enabled: !saving,
      keyboardType: TextInputType.url,
      textInputAction: TextInputAction.done,
      autocorrect: false,
      onChanged: cubit.urlChanged,
      onSubmitted: (_) {
        final normalized = normalizeResourceUrlInput(_url.text);
        if (normalized != null) {
          cubit.getMetadata(normalized);
        }
      },
      decoration: InputDecoration(
        labelText: 'Resource URL',
        hintText: 'https://',
        suffixIcon: _url.text.isEmpty || saving
            ? null
            : IconButton(
                key: const Key('clearResourceUrl'),
                tooltip: 'Clear URL',
                onPressed: () {
                  _url.clear();
                  cubit.urlChanged('');
                },
                icon: const Icon(Icons.close, size: 18),
              ),
        errorText: invalidUrl ? 'Enter a valid web URL' : null,
      ),
    );
    final paste = OutlinedButton.icon(
      key: const Key('pasteResourceUrl'),
      onPressed: saving ? null : () => _paste(cubit),
      icon: const Icon(Icons.content_paste),
      label: const Text('Paste'),
    );

    final hasThumb =
        state.pickedThumbnailBytes != null ||
        imageSourceUrl(state.imageUrl) != null;
    final showLimit = state.skillSearchQuery.trim().isEmpty ? 12 : 24;

    return Column(
      key: const Key('quickShareForm'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Quick share', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text(
          'Paste a web link to prefill title, summary, source, and preview '
          'image automatically.',
          style: theme.textTheme.bodySmall?.copyWith(color: secondary),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (_, constraints) => constraints.maxWidth < 420
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [urlField, const SizedBox(height: 8), paste],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: urlField),
                    const SizedBox(width: 8),
                    paste,
                  ],
                ),
        ),
        if (fetching)
          Padding(
            key: const Key('fetchingMetadataIndicator'),
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              children: [
                const SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Fetching resource details…',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: secondary,
                    ),
                  ),
                ),
              ],
            ),
          )
        else if (state.urlFetchedStatus == UrlFetchedStatus.fetched &&
            state.metadataStatusMessage.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Icon(
                  Icons.check_circle_outline,
                  size: 16,
                  color: AppTokens.accentColor(context),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    state.metadataStatusMessage,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: secondary,
                    ),
                  ),
                ),
                if (state.canRetryMetadata)
                  TextButton.icon(
                    key: const Key('refreshMetadataButton'),
                    onPressed: saving ? null : cubit.retryMetadata,
                    icon: const Icon(Icons.refresh, size: 15),
                    label: const Text('Refresh'),
                  ),
              ],
            ),
          )
        else if (state.urlFetchedStatus == UrlFetchedStatus.manual)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, size: 18, color: secondary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      state.metadataStatusMessage.isNotEmpty
                          ? state.metadataStatusMessage
                          : 'Preview details are unavailable. You can enter a '
                                'title and share the link.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  if (state.canRetryMetadata)
                    TextButton.icon(
                      key: const Key('retryMetadataButton'),
                      onPressed: saving ? null : cubit.retryMetadata,
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('Retry'),
                    ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final entry in _linkTypes.entries)
              ChoiceChip(
                label: Text(entry.value),
                selected: state.linkType == entry.key,
                onSelected: saving
                    ? null
                    : (_) => cubit.linkTypeChanged(entry.key),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('resourceTitle'),
          controller: _title,
          enabled: !saving,
          onChanged: cubit.titleChanged,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Title (required)'),
        ),
        if (state.title.trim().isEmpty &&
            state.suggestedTitle.isNotEmpty &&
            state.urlFetchedStatus == UrlFetchedStatus.manual) ...[
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: ActionChip(
              key: const Key('applySuggestedTitleChip'),
              avatar: Icon(
                Icons.auto_fix_high,
                size: 16,
                color: AppTokens.accentColor(context),
              ),
              label: Text('Use suggested title: ${state.suggestedTitle}'),
              onPressed: saving ? null : cubit.applySuggestedTitle,
            ),
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          key: const Key('resourceDescription'),
          controller: _description,
          enabled: !saving,
          minLines: 2,
          maxLines: 4,
          onChanged: cubit.descriptionChanged,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Description',
            hintText: 'Brief summary of what this resource covers (optional)',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('resourceSourceName'),
          controller: _sourceName,
          enabled: !saving,
          onChanged: cubit.sourceNameChanged,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Website / source',
            hintText: 'Publisher or site attribution (optional)',
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(Icons.image_outlined, size: 18, color: secondary),
            Text(
              state.pickedThumbnailName != null
                  ? 'Uploaded image: ${state.pickedThumbnailName}'
                  : hasThumb
                  ? switch (state.imageOrigin) {
                      ResourceImageOrigin.customUrl => 'Custom image URL',
                      ResourceImageOrigin.uploaded => 'Uploaded image',
                      _ => 'Publisher image',
                    }
                  : 'No preview image',
              style: theme.textTheme.bodySmall?.copyWith(color: secondary),
            ),
            TextButton.icon(
              key: const Key('toggleImageUrlButton'),
              onPressed: saving
                  ? null
                  : () => setState(() => _showImageField = !_showImageField),
              icon: Icon(
                _showImageField ? Icons.expand_less : Icons.edit_outlined,
                size: 16,
              ),
              label: Text(hasThumb ? 'Replace image' : 'Add image URL'),
            ),
            TextButton.icon(
              key: const Key('uploadThumbnailButton'),
              onPressed: saving || state.thumbnailPicking
                  ? null
                  : cubit.pickThumbnailImage,
              icon: state.thumbnailPicking
                  ? const SizedBox.square(
                      dimension: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.upload_file_outlined, size: 16),
              label: const Text('Upload image'),
            ),
            if (hasThumb)
              TextButton.icon(
                key: const Key('removeThumbnailButton'),
                onPressed: saving
                    ? null
                    : () {
                        _imageUrl.clear();
                        cubit.removeThumbnail();
                      },
                icon: const Icon(Icons.delete_outline, size: 16),
                label: const Text('Remove'),
              ),
          ],
        ),
        if (state.candidateImages.length > 1 &&
            state.pickedThumbnailBytes == null) ...[
          const SizedBox(height: 8),
          Text(
            'Choose thumbnail',
            style: theme.textTheme.labelMedium?.copyWith(color: secondary),
          ),
          const SizedBox(height: 6),
          SizedBox(
            key: const Key('chooseThumbnailGallery'),
            height: 60,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: state.candidateImages.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final candidate = state.candidateImages[index];
                final isSelected =
                    imageSourceUrl(state.imageUrl)?.toString() == candidate;
                return InkWell(
                  key: Key('candidateThumbnail_$index'),
                  onTap: saving
                      ? null
                      : () => cubit.selectCandidateImage(candidate),
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  child: Container(
                    width: 96,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      border: Border.all(
                        color: isSelected
                            ? AppTokens.accentColor(context)
                            : colors.outlineVariant,
                        width: isSelected ? 2 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: SmartImage(
                      candidate,
                      resourceUrl: state.canonicalUrl,
                      width: 96,
                      height: 60,
                      fit: BoxFit.contain,
                      maxLogicalWidth: 160,
                      config: const SmartImageConfig(
                        allowWebHtmlFallback: false,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
        if (state.thumbnailError.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              state.thumbnailError,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
            ),
          ),
        if (state.thumbnailUploading) ...[
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: state.thumbnailUploadProgress == 0
                ? null
                : state.thumbnailUploadProgress,
          ),
        ],
        if (_showImageField || state.imageUrlError.isNotEmpty) ...[
          const SizedBox(height: 6),
          TextField(
            key: const Key('resourceImageUrl'),
            controller: _imageUrl,
            enabled: !saving,
            keyboardType: TextInputType.url,
            autocorrect: false,
            onChanged: cubit.imageUrlChanged,
            decoration: InputDecoration(
              labelText: 'Preview image URL',
              hintText: 'https://example.com/preview.jpg',
              errorText: state.imageUrlError.isEmpty
                  ? null
                  : state.imageUrlError,
            ),
          ),
        ],
        if (_showImageField ||
            state.pickedThumbnailBytes != null ||
            state.thumbnailError.isNotEmpty ||
            state.urlFetchedStatus == UrlFetchedStatus.manual)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Optional: PNG, JPEG, WebP, or GIF up to 10 MB. Only upload '
              'images you created or have permission to share.',
              style: theme.textTheme.bodySmall?.copyWith(color: secondary),
            ),
          ),
        const SizedBox(height: 20),
        Text('Related skills', style: theme.textTheme.titleMedium),
        Text(
          'Select at least one skill.',
          style: theme.textTheme.bodySmall?.copyWith(color: secondary),
        ),
        if (suggested.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'Suggested skills',
            style: theme.textTheme.labelMedium?.copyWith(
              color: AppTokens.accentColor(context),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final skill in suggested)
                ActionChip(
                  key: Key('suggestedSkill_${skill.id}'),
                  avatar: Icon(
                    Icons.auto_awesome,
                    size: 16,
                    color: AppTokens.accentColor(context),
                  ),
                  label: Text(
                    '${skill.skillName} · ${skill.rider ? 'Rider' : 'Horse'}',
                  ),
                  onPressed: saving
                      ? null
                      : () => cubit.selectSuggestedSkill(skill.id),
                ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        TextField(
          key: const Key('skillSearchField'),
          enabled: !saving,
          onChanged: cubit.searchSkills,
          decoration: const InputDecoration(
            labelText: 'Search skills',
            hintText: 'Search by skill name, synonym, Rider, or Horse',
            prefixIcon: Icon(Icons.search),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            ChoiceChip(
              label: const Text('All'),
              selected: state.skillSubjectFilter == null,
              onSelected: saving
                  ? null
                  : (_) => cubit.skillSubjectFilterChanged(null),
            ),
            ChoiceChip(
              label: const Text('Rider'),
              selected: state.skillSubjectFilter == SkillSubject.rider,
              onSelected: saving
                  ? null
                  : (_) => cubit.skillSubjectFilterChanged(SkillSubject.rider),
            ),
            ChoiceChip(
              label: const Text('Horse'),
              selected: state.skillSubjectFilter == SkillSubject.horse,
              onSelected: saving
                  ? null
                  : (_) => cubit.skillSubjectFilterChanged(SkillSubject.horse),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (state.skillsStatus == SkillsCatalogStatus.loading &&
            state.skills.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 8),
                Text('Loading Skill Tree skills…'),
              ],
            ),
          )
        else if (state.skillsStatus == SkillsCatalogStatus.error &&
            state.skills.isEmpty)
          Row(
            children: [
              Expanded(
                child: Text(
                  state.skillsError.isNotEmpty
                      ? state.skillsError
                      : 'Skills are unavailable.',
                ),
              ),
              TextButton.icon(
                key: const Key('retrySkillsButton'),
                onPressed: saving ? null : cubit.retryLoadSkills,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Retry'),
              ),
            ],
          )
        else if (selected.isNotEmpty || available.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final skill in selected)
                InputChip(
                  label: Text(skill.skillName),
                  onDeleted: saving
                      ? null
                      : () => cubit.resourceSkillsChanged(skill.id),
                ),
              for (final skill in available.take(showLimit))
                ActionChip(
                  label: Text(skill.skillName),
                  onPressed: saving
                      ? null
                      : () => cubit.resourceSkillsChanged(skill.id),
                ),
            ],
          )
        else
          Text(
            state.skills.isEmpty
                ? 'Skills are unavailable.'
                : 'No matching skills.',
          ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('resourceRecommendation'),
          enabled: !saving,
          minLines: 2,
          maxLines: 3,
          maxLength: 280,
          textCapitalization: TextCapitalization.sentences,
          onChanged: cubit.recommendationChanged,
          decoration: const InputDecoration(
            labelText: 'Why do you recommend it?',
            hintText: 'Optional note for fellow riders & trainers',
          ),
        ),
        if (state.isError)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(state.error, style: TextStyle(color: colors.error)),
          ),
        FilledButton.icon(
          key: const Key('shareResource'),
          onPressed: saving || !cubit.isFormValidForLink()
              ? null
              : cubit.submit,
          icon: saving
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.share_outlined),
          label: Text(saving ? 'Sharing…' : 'Share resource'),
        ),
        TextButton(
          onPressed: saving || state.usersProfile == null
              ? null
              : () {
                  showAppGlassModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    builder: (_) => CreateResourcDialog(
                      skills: state.skills,
                      resource: null,
                      userProfile: state.usersProfile!,
                      initialInputType: ResourceInputType.pdf,
                    ),
                  );
                },
          child: const Text('Upload a PDF'),
        ),
      ],
    );
  }
}

class _CommunityPreview extends StatelessWidget {
  const _CommunityPreview({
    required this.resource,
    this.pickedThumbnailBytes,
    required this.skills,
    required this.isFetchingMetadata,
  });

  final Resource resource;
  final Uint8List? pickedThumbnailBytes;
  final Iterable<Skill> skills;
  final bool isFetchingMetadata;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final secondary = AppTokens.secondaryTextColor(context);
    final description = resource.description ?? '';
    final sourceLabel = (resource.sourceName?.trim().isNotEmpty ?? false)
        ? resource.sourceName!.trim()
        : cleanResourceHost(resource.url);
    final hostLabel = cleanResourceHost(resource.url);
    final attributionText =
        sourceLabel.isNotEmpty &&
            hostLabel.isNotEmpty &&
            sourceLabel.toLowerCase() != hostLabel.toLowerCase()
        ? '$sourceLabel · $hostLabel'
        : sourceLabel.isNotEmpty
        ? sourceLabel
        : hostLabel;
    final hasImagePreview =
        isFetchingMetadata ||
        pickedThumbnailBytes != null ||
        imageSourceUrl(resource.thumbnail) != null;

    return GradientCard(
      key: const Key('communityResourcePreview'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Community preview',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    _linkTypes[resource.type] ?? 'Website',
                    style: theme.textTheme.labelMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (hasImagePreview) ...[
              _ResourcePreviewThumbnail(
                thumbnailUrl: resource.thumbnail ?? '',
                pickedThumbnailBytes: pickedThumbnailBytes,
                pageUrl: resource.url ?? '',
                resourceType: resource.type ?? ResourceType.link,
                sourceLabel: sourceLabel,
                isFetching: isFetchingMetadata,
              ),
              const SizedBox(height: 10),
              Text(
                (resource.name?.trim().isEmpty ?? true)
                    ? 'Resource title'
                    : resource.name!.trim(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (attributionText.isNotEmpty) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      _iconForType(resource.type),
                      size: 14,
                      color: secondary,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        attributionText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: secondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DecoratedBox(
                    key: const Key('previewCompactTypeBadge'),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppTokens.midnightButtonFill
                          : colors.surfaceContainerHighest.withValues(
                              alpha: 0.85,
                            ),
                      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                      border: Border.all(
                        color: isDark
                            ? AppTokens.midnightButtonBorder
                            : colors.outlineVariant,
                      ),
                    ),
                    child: SizedBox.square(
                      dimension: 40,
                      child: Icon(
                        _iconForType(resource.type),
                        size: 20,
                        color: AppTokens.accentColor(context),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (resource.name?.trim().isEmpty ?? true)
                              ? 'Resource title'
                              : resource.name!.trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (attributionText.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            attributionText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: secondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            if (description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                description,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: secondary,
                  height: 1.4,
                ),
              ),
            ],
            if (skills.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final skill in skills)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(skill.skillName),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            Text(
              'Submitted by: ${resource.publicContributorLabel}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(color: secondary),
            ),
          ],
        ),
      ),
    );
  }

  static IconData _iconForType(ResourceType? type) => switch (type) {
    ResourceType.video => Icons.ondemand_video_outlined,
    ResourceType.externalArticle ||
    ResourceType.article => Icons.article_outlined,
    _ => Icons.language_rounded,
  };
}

class _ResourcePreviewThumbnail extends StatelessWidget {
  const _ResourcePreviewThumbnail({
    required this.thumbnailUrl,
    this.pickedThumbnailBytes,
    required this.pageUrl,
    required this.resourceType,
    required this.sourceLabel,
    required this.isFetching,
  });

  final String thumbnailUrl;
  final Uint8List? pickedThumbnailBytes;
  final String pageUrl;
  final ResourceType resourceType;
  final String sourceLabel;
  final bool isFetching;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    final secondary = AppTokens.secondaryTextColor(context);
    final stageColor = isDark
        ? AppTokens.midnightDeep.withValues(alpha: 0.65)
        : colors.surfaceContainerHighest.withValues(alpha: 0.55);

    final fallback = ColoredBox(
      color: stageColor,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _CommunityPreview._iconForType(resourceType),
                size: 32,
                color: secondary,
              ),
              if (sourceLabel.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  sourceLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: secondary),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    final loading = ColoredBox(
      color: stageColor,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.image_outlined,
              size: 28,
              color: secondary.withValues(alpha: 0.6),
            ),
            if (isFetching) ...[
              const SizedBox(height: 8),
              const SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ],
          ],
        ),
      ),
    );

    final Widget imageContent;
    if (pickedThumbnailBytes != null) {
      imageContent = Image.memory(
        pickedThumbnailBytes!,
        width: double.infinity,
        height: double.infinity,
        fit: BoxFit.contain,
      );
    } else if (thumbnailUrl.trim().isEmpty) {
      imageContent = isFetching ? loading : fallback;
    } else {
      imageContent = SmartImage(
        thumbnailUrl,
        resourceUrl: pageUrl,
        width: double.infinity,
        height: double.infinity,
        fit: BoxFit.contain,
        fallback: fallback,
        loadingPlaceholder: loading,
        maxLogicalWidth: 480,
        config: const SmartImageConfig(allowWebHtmlFallback: false),
      );
    }

    return RepaintBoundary(
      child: ClipRRect(
        key: const Key('resourcePreviewThumbnail'),
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: ColoredBox(color: stageColor, child: imageContent),
        ),
      ),
    );
  }
}
