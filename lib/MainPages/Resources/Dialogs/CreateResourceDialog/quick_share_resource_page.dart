import 'package:authentication_repository/authentication_repository.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/CommonWidgets/themed_app_bar.dart';
import 'package:horseandriderscompanion/MainPages/Auth/auth_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/create_resource_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/cubit/create_resource_dialog_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_live_preview_card.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_skill_selector.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_thumbnail_candidate_strip.dart';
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
              !appState.isGuest && appState.pageStatus == AppPageStatus.loading;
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
                  final preview = ResourceLivePreviewCard(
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
        if (ResourceThumbnailCandidateStrip.shouldShow(
          candidates: state.candidateImages,
          selectedImageUrl: state.imageUrl,
          hasPickedUpload: state.pickedThumbnailBytes != null,
        )) ...[
          const SizedBox(height: 8),
          ResourceThumbnailCandidateStrip(
            candidates: state.candidateImages,
            selectedImageUrl: state.imageUrl,
            canonicalUrl: state.canonicalUrl,
            enabled: !saving,
            onSelect: cubit.selectCandidateImage,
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
        ResourceSkillSelector(
          state: state,
          enabled: !saving,
          showCategoryFilter: true,
          helperText: 'Select at least one skill.',
          onSearchChanged: cubit.searchSkills,
          onSubjectFilterChanged: cubit.skillSubjectFilterChanged,
          onCategoryFilterChanged: cubit.categoryFilterChanged,
          onToggleSkill: cubit.resourceSkillsChanged,
          onSelectSuggestedSkill: cubit.selectSuggestedSkill,
          onRetryLoadSkills: cubit.retryLoadSkills,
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
                  showAppGlassDialog<void>(
                    context: context,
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
