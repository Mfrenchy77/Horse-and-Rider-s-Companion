import 'package:authentication_repository/authentication_repository.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:horseandriderscompanion/App/app.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/cubit/create_resource_dialog_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_live_preview_card.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_skill_selector.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_thumbnail_candidate_strip.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_thumbnail_helper.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Utilities/link_metadata_service.dart';
import 'package:horseandriderscompanion/Utilities/resource_urls.dart';

const _resourceLinkTypes = {
  ResourceType.link: 'Website',
  ResourceType.externalArticle: 'Article',
  ResourceType.video: 'Video',
};

class CreateResourcDialog extends StatefulWidget {
  const CreateResourcDialog({
    super.key,
    required this.skills,
    required this.resource,
    required this.userProfile,
    this.initialInputType = ResourceInputType.link,
    this.thumbnailPicker,
    this.linkMetadataService,
  });

  final Resource? resource;
  final List<Skill?>? skills;
  final RiderProfile userProfile;
  final ResourceInputType initialInputType;
  final ResourceThumbnailPicker? thumbnailPicker;
  final LinkMetadataService? linkMetadataService;

  @override
  State<CreateResourcDialog> createState() => _CreateResourcDialogState();
}

class _CreateResourcDialogState extends State<CreateResourcDialog> {
  late final TextEditingController urlController = TextEditingController(
    text: widget.resource?.url,
  );
  late final TextEditingController titleController = TextEditingController(
    text: widget.resource?.name,
  );
  late final TextEditingController descController = TextEditingController(
    text: widget.resource?.description,
  );
  late final TextEditingController sourceController = TextEditingController(
    text: (widget.resource?.sourceName?.trim().isNotEmpty ?? false)
        ? widget.resource!.sourceName!.trim()
        : cleanResourceHost(widget.resource?.url),
  );
  late final TextEditingController imageController = TextEditingController(
    text: widget.resource?.thumbnail,
  );

  bool _showImageUrlField = false;

  @override
  void initState() {
    super.initState();
    _showImageUrlField = widget.resource != null;
    context.read<AppCubit?>()?.ensureLegacySkillsLoaded();
  }

  @override
  void dispose() {
    urlController.dispose();
    titleController.dispose();
    descController.dispose();
    sourceController.dispose();
    imageController.dispose();
    super.dispose();
  }

  void _syncController(TextEditingController controller, String next) {
    if (controller.text == next) return;
    controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
  }

  Resource _buildPreviewResource(CreateResourceDialogState state) {
    final normalized = normalizeResourceUrlInput(state.url.value);
    final url = normalized ?? state.url.value.trim();
    final source = state.sourceName.trim();
    final original = state.resource;
    final sanitizedProfileName = Resource.sanitizePublicContributorName(
      state.usersProfile?.name,
    );
    return Resource(
      id: original?.id,
      type: state.inputType == ResourceInputType.pdf
          ? ResourceType.pdf
          : state.linkType,
      url: url,
      name: state.title.trim(),
      description: state.description.trim(),
      sourceName: source.isEmpty ? null : source,
      authorUid: original?.authorUid,
      authorName: original?.authorName ?? sanitizedProfileName,
      lastEditBy:
          original?.lastEditBy ??
          sanitizedProfileName ??
          Resource.defaultPublicContributorLabel,
      thumbnail: state.pickedThumbnailBytes != null ? '' : state.imageUrl,
      skillTreeIds:
          state.resourceSkills
              ?.whereType<Skill>()
              .map((s) => s.id)
              .where((id) => id.isNotEmpty)
              .toList() ??
          const [],
      lastEditDate: DateTime.now(),
    );
  }

  Future<void> _pasteUrl(CreateResourceDialogCubit cubit) async {
    ClipboardData? data;
    try {
      data = await Clipboard.getData(Clipboard.kTextPlain);
    } on PlatformException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Paste directly into the web link field.'),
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
    _syncController(urlController, text);
    cubit.urlChanged(text, fetchImmediately: true);
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) {
        SkillTreeV2Repository? v2Repo;
        try {
          v2Repo = context.read<SkillTreeV2Repository?>();
        } on ProviderNotFoundException {
          v2Repo = null;
        }
        return CreateResourceDialogCubit(
          skills: widget.skills,
          resource: widget.resource,
          isEdit: widget.resource != null,
          initialInputType: widget.initialInputType,
          usersProfile: widget.userProfile,
          skillTreeV2Repository: v2Repo,
          linkMetadataService: widget.linkMetadataService,
          thumbnailPicker: widget.thumbnailPicker,
          resourcesRepository:
              context.read<ResourcesStore?>() ??
              context.read<ResourcesRepository>(),
          mediaStorage:
              context.read<MediaStorageRepository?>() ??
              context.read<CloudRepository?>(),
          idTokenProvider: () =>
              context.read<AuthGateway?>()?.getAccessToken() ??
              context.read<AuthenticationRepository?>()?.getAccessToken() ??
              Future<String?>.value(),
          currentUid:
              context.read<AuthGateway?>()?.currentUser.id ??
              context.read<AuthenticationRepository?>()?.currentUser.id,
        );
      },
      child: BlocConsumer<CreateResourceDialogCubit, CreateResourceDialogState>(
        listenWhen: (p, c) =>
            p.url.value != c.url.value ||
            p.title != c.title ||
            p.imageUrl != c.imageUrl ||
            p.sourceName != c.sourceName ||
            p.description != c.description ||
            p.submitStatus != c.submitStatus ||
            p.error != c.error ||
            p.isError != c.isError,
        listener: (context, state) {
          final cubit = context.read<CreateResourceDialogCubit>();
          _syncController(urlController, state.url.value);
          _syncController(titleController, state.title);
          _syncController(descController, state.description);
          _syncController(sourceController, state.sourceName);
          _syncController(imageController, state.imageUrl);

          if (state.submitStatus == ResourceSubmitStatus.success) {
            Navigator.of(context).pop();
            return;
          }

          if (state.isError ||
              state.submitStatus == ResourceSubmitStatus.error) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  duration: const Duration(seconds: 5),
                  backgroundColor: Theme.of(context).colorScheme.error,
                  content: Text(
                    state.error.isEmpty ? 'Something went wrong' : state.error,
                  ),
                ),
              ).closed.then((_) {
                if (!cubit.isClosed) cubit.clearError();
              });
          }
        },
        builder: (context, state) {
          final cubit = context.read<CreateResourceDialogCubit>();
          final theme = Theme.of(context);
          final secondary = AppTokens.secondaryTextColor(context);
          final saving = state.submitStatus == ResourceSubmitStatus.submitting;
          final isDesktopScreen = MediaQuery.sizeOf(context).width >= 840;
          final canSubmit = state.inputType == ResourceInputType.link
              ? (state.isEdit
                    ? !state.url.isNotValid && state.imageUrlError.isEmpty
                    : cubit.isFormValidForLink())
              : cubit.isFormValidForPdf();

          return PopScope(
            canPop: !saving,
            child: AppGlassDialog(
              maxWidth: isDesktopScreen ? 1040 : 620,
              density: AppGlassDensity.dense,
              highlightFocusedFields: true,
              insetPadding: isDesktopScreen
                  ? const EdgeInsets.symmetric(horizontal: 28, vertical: 24)
                  : const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
              padding: EdgeInsets.all(
                isDesktopScreen ? AppTokens.spaceXl : AppTokens.spaceMd,
              ),
              title: Row(
                children: [
                  const SizedBox(width: 48),
                  Expanded(
                    child: Text(
                      state.isEdit ? 'Edit Resource' : 'Add Resource',
                      style: AppTokens.sectionTitleStyle(context),
                    ),
                  ),
                  IconButton(
                    key: const Key('editResourceCloseIcon'),
                    tooltip: 'Close',
                    onPressed: saving
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              content: Form(
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: Padding(
                  padding: const EdgeInsets.only(top: AppTokens.spaceXs + 2),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final wide =
                          constraints.maxWidth >= 760 &&
                          state.inputType == ResourceInputType.link;
                      final editingColumn = _buildEditingColumn(
                        context,
                        cubit,
                        state,
                        saving,
                      );

                      if (state.inputType == ResourceInputType.pdf) {
                        return editingColumn;
                      }

                      final previewColumn = ResourceLivePreviewCard(
                        headerTitle: state.isEdit
                            ? 'Live preview'
                            : 'Community preview',
                        resource: _buildPreviewResource(state),
                        pickedThumbnailBytes: state.pickedThumbnailBytes,
                        skills:
                            state.resourceSkills?.whereType<Skill>() ??
                            const [],
                        isFetchingMetadata:
                            state.urlFetchedStatus == UrlFetchedStatus.fetching,
                      );

                      if (wide) {
                        return Row(
                          key: const Key('editResourceWide'),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 3, child: editingColumn),
                            const SizedBox(width: AppTokens.spaceXl),
                            Expanded(
                              flex: 2,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  previewColumn,
                                  const SizedBox(height: AppTokens.spaceSm),
                                  Text(
                                    'Changes are saved only when you choose '
                                    'Save link.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: secondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      }

                      return Column(
                        key: const Key('editResourceNarrow'),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          editingColumn,
                          const SizedBox(height: AppTokens.spaceLg),
                          previewColumn,
                        ],
                      );
                    },
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
                AppPrimaryButton(
                  label: saving
                      ? 'Saving…'
                      : state.inputType == ResourceInputType.link
                      ? 'Save link'
                      : 'Upload PDF',
                  icon: saving ? Icons.hourglass_top_rounded : Icons.check,
                  onPressed: saving || !canSubmit
                      ? null
                      : state.isEdit &&
                            state.inputType == ResourceInputType.link
                      ? cubit.editResource
                      : cubit.submit,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildEditingColumn(
    BuildContext context,
    CreateResourceDialogCubit cubit,
    CreateResourceDialogState state,
    bool saving,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final secondary = AppTokens.secondaryTextColor(context);
    final fetching = state.urlFetchedStatus == UrlFetchedStatus.fetching;
    final hasThumb =
        state.pickedThumbnailBytes != null ||
        imageSourceUrl(state.imageUrl) != null;
    final showLinkDetails =
        state.isEdit ||
        state.urlFetchedStatus == UrlFetchedStatus.fetched ||
        state.urlFetchedStatus == UrlFetchedStatus.manual;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!state.isEdit) ...[
          SegmentedButton<ResourceInputType>(
            segments: const [
              ButtonSegment(
                value: ResourceInputType.link,
                label: Text('Link'),
                icon: Icon(Icons.link),
              ),
              ButtonSegment(
                value: ResourceInputType.pdf,
                label: Text('PDF'),
                icon: Icon(Icons.picture_as_pdf),
              ),
            ],
            selected: {state.inputType},
            onSelectionChanged: saving
                ? null
                : (s) => cubit.inputTypeChanged(s.first),
          ),
          const SizedBox(height: AppTokens.spaceMd),
        ],
        if (state.inputType == ResourceInputType.pdf)
          ..._buildPdfFields(context, cubit, state, saving)
        else ...[
          TextFormField(
            key: const Key('editResourceUrl'),
            controller: urlController,
            enabled: !saving,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.done,
            autocorrect: false,
            onChanged: cubit.urlChanged,
            onFieldSubmitted: (_) => cubit.retryMetadata(),
            decoration: InputDecoration(
              labelText: 'Web link',
              hintText: 'https://',
              prefixIcon: const Icon(Icons.link),
              errorText: state.urlFetchedStatus == UrlFetchedStatus.error
                  ? 'Please enter a valid web link'
                  : null,
              suffixIcon: IconButton(
                tooltip: 'Paste link',
                onPressed: saving || fetching ? null : () => _pasteUrl(cubit),
                icon: const Icon(Icons.content_paste, size: 18),
              ),
            ),
            validator: (_) =>
                state.url.isNotValid ? 'Enter a valid web link' : null,
          ),
          if (fetching)
            Padding(
              padding: const EdgeInsets.only(top: AppTokens.spaceSm),
              child: Row(
                children: [
                  const SizedBox.square(
                    dimension: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: AppTokens.spaceSm),
                  Expanded(
                    child: Text(
                      'Refreshing website details…',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: secondary,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else if (state.urlFetchedStatus == UrlFetchedStatus.error)
            const Padding(
              padding: EdgeInsets.only(top: AppTokens.spaceSm),
              child: AppFeedbackBanner(
                tone: AppStatusTone.error,
                message:
                    'Enter a valid web link or fill in the details below '
                    'manually.',
              ),
            )
          else if (state.metadataStatusMessage.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppTokens.spaceSm),
              child: AppFeedbackBanner(
                tone: state.urlFetchedStatus == UrlFetchedStatus.fetched
                    ? AppStatusTone.coral
                    : AppStatusTone.info,
                message: state.metadataStatusMessage,
              ),
            ),
          if (showLinkDetails) ...[
            const SizedBox(height: AppTokens.spaceMd),
            Wrap(
              spacing: AppTokens.spaceSm,
              runSpacing: AppTokens.spaceXs,
              children: [
                for (final entry in _resourceLinkTypes.entries)
                  ChoiceChip(
                    key: Key('editResourceType_${entry.key.name}'),
                    label: Text(entry.value),
                    selected: state.linkType == entry.key,
                    onSelected: saving
                        ? null
                        : (_) => cubit.linkTypeChanged(entry.key),
                  ),
              ],
            ),
            const SizedBox(height: AppTokens.spaceMd),
            TextFormField(
              key: const Key('editResourceTitle'),
              controller: titleController,
              enabled: !saving,
              minLines: 1,
              maxLines: 3,
              onChanged: cubit.titleChanged,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Title',
                hintText: 'Resource title',
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Title is required' : null,
            ),
            const SizedBox(height: AppTokens.spaceMd),
            TextFormField(
              key: const Key('editResourceDescription'),
              controller: descController,
              enabled: !saving,
              minLines: 2,
              maxLines: 5,
              onChanged: cubit.descriptionChanged,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Description',
                hintText: 'Short summary (optional)',
              ),
            ),
            const SizedBox(height: AppTokens.spaceMd),
            TextFormField(
              key: const Key('editResourceSourceName'),
              controller: sourceController,
              enabled: !saving,
              onChanged: cubit.sourceNameChanged,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Website or publisher',
                hintText: 'Website or publisher name (optional)',
              ),
            ),
            const SizedBox(height: AppTokens.spaceLg),
            Text('Preview image', style: theme.textTheme.titleMedium),
            const SizedBox(height: 2),
            Text(
              state.pickedThumbnailName != null
                  ? 'Selected upload: ${state.pickedThumbnailName}'
                  : hasThumb
                  ? switch (state.imageOrigin) {
                      ResourceImageOrigin.customUrl => 'Custom image link',
                      ResourceImageOrigin.uploaded => 'Uploaded image',
                      _ => 'Publisher image',
                    }
                  : 'No preview image',
              style: theme.textTheme.bodySmall?.copyWith(color: secondary),
            ),
            const SizedBox(height: AppTokens.spaceSm),
            Wrap(
              spacing: AppTokens.spaceSm,
              runSpacing: AppTokens.spaceSm,
              children: [
                AppOutlinedButton(
                  key: const Key('editRefreshMetadataButton'),
                  label: fetching ? 'Refreshing…' : 'Refresh link details',
                  icon: Icons.refresh,
                  onPressed: saving || fetching || state.url.isNotValid
                      ? null
                      : cubit.retryMetadata,
                ),
                AppOutlinedButton(
                  key: const Key('editUploadThumbnailButton'),
                  label: state.thumbnailPicking ? 'Selecting…' : 'Upload image',
                  icon: Icons.upload_file_outlined,
                  onPressed: saving || state.thumbnailPicking
                      ? null
                      : cubit.pickThumbnailImage,
                ),
                if (hasThumb)
                  TextButton.icon(
                    key: const Key('editRemoveThumbnailButton'),
                    onPressed: saving
                        ? null
                        : () {
                            imageController.clear();
                            cubit.removeThumbnail();
                          },
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Remove image'),
                  ),
                if (!_showImageUrlField && state.imageUrlError.isEmpty)
                  TextButton.icon(
                    onPressed: saving
                        ? null
                        : () => setState(() => _showImageUrlField = true),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: Text(hasThumb ? 'Replace image' : 'Add image link'),
                  ),
              ],
            ),
            if (ResourceThumbnailCandidateStrip.shouldShow(
              candidates: state.candidateImages,
              selectedImageUrl: state.imageUrl,
              hasPickedUpload: state.pickedThumbnailBytes != null,
            )) ...[
              const SizedBox(height: AppTokens.spaceMd),
              ResourceThumbnailCandidateStrip(
                candidates: state.candidateImages,
                selectedImageUrl: state.imageUrl,
                canonicalUrl: state.canonicalUrl,
                enabled: !saving,
                onSelect: cubit.selectCandidateImage,
              ),
            ],
            if (_showImageUrlField || state.imageUrlError.isNotEmpty) ...[
              const SizedBox(height: AppTokens.spaceSm),
              TextFormField(
                key: const Key('editResourceImageUrl'),
                controller: imageController,
                enabled: !saving,
                onChanged: cubit.imageUrlChanged,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: 'Image link',
                  hintText: 'https://example.com/preview.jpg',
                  errorText: state.imageUrlError.isEmpty
                      ? null
                      : state.imageUrlError,
                ),
              ),
            ],
            if (state.thumbnailError.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: AppTokens.spaceSm),
                child: Text(
                  state.thumbnailError,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.error,
                  ),
                ),
              ),
            if (state.thumbnailUploading) ...[
              const SizedBox(height: AppTokens.spaceSm),
              LinearProgressIndicator(
                value: state.thumbnailUploadProgress == 0
                    ? null
                    : state.thumbnailUploadProgress,
              ),
            ],
            Padding(
              padding: const EdgeInsets.only(top: AppTokens.spaceXs),
              child: Text(
                'PNG, JPEG, WebP, or GIF up to 10 MB. Only upload images you '
                'created or have permission to share.',
                style: theme.textTheme.bodySmall?.copyWith(color: secondary),
              ),
            ),
            const SizedBox(height: AppTokens.spaceLg),
            ResourceSkillSelector(
              state: state,
              enabled: !saving,
              showCategoryFilter: true,
              helperText: state.isEdit
                  ? 'Search, filter, or tap skills to update links.'
                  : 'Select at least one skill.',
              onSearchChanged: cubit.searchSkills,
              onSubjectFilterChanged: cubit.skillSubjectFilterChanged,
              onCategoryFilterChanged: cubit.categoryFilterChanged,
              onToggleSkill: cubit.resourceSkillsChanged,
              onSelectSuggestedSkill: cubit.selectSuggestedSkill,
              onRetryLoadSkills: cubit.retryLoadSkills,
            ),
          ],
        ],
      ],
    );
  }

  List<Widget> _buildPdfFields(
    BuildContext context,
    CreateResourceDialogCubit cubit,
    CreateResourceDialogState state,
    bool saving,
  ) {
    final secondary = AppTokens.secondaryTextColor(context);
    return [
      Row(
        children: [
          AppOutlinedButton(
            label: 'Choose PDF',
            icon: Icons.picture_as_pdf,
            onPressed: state.pdfPicking || state.pdfUploading || saving
                ? null
                : cubit.pickPdf,
          ),
          const SizedBox(width: AppTokens.spaceSm),
          if (state.pdfName != null && state.pdfName!.isNotEmpty)
            Expanded(
              child: Text(
                state.pdfName!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: secondary),
              ),
            ),
          if (state.pdfName != null && state.pdfName!.isNotEmpty)
            IconButton(
              tooltip: 'Clear PDF',
              onPressed: state.pdfPicking || state.pdfUploading || saving
                  ? null
                  : cubit.clearPickedPdf,
              icon: const Icon(Icons.clear),
            ),
        ],
      ),
      if (state.pdfUploading) ...[
        const SizedBox(height: AppTokens.spaceSm),
        LinearProgressIndicator(
          value: state.pdfUploadProgress == 0 ? null : state.pdfUploadProgress,
        ),
      ],
      if (state.pdfBytes != null) ...[
        const SizedBox(height: AppTokens.spaceMd),
        TextFormField(
          controller: titleController,
          enabled: !saving,
          minLines: 1,
          maxLines: 3,
          onChanged: cubit.titleChanged,
          textInputAction: TextInputAction.next,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Title',
            hintText: 'Document title',
          ),
          validator: (v) =>
              (v == null || v.trim().isEmpty) ? 'Title is required' : null,
        ),
        const SizedBox(height: AppTokens.spaceMd),
        TextFormField(
          controller: descController,
          enabled: !saving,
          minLines: 1,
          maxLines: 5,
          onChanged: cubit.descriptionChanged,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Description',
            hintText: 'Short summary (optional)',
          ),
        ),
        const SizedBox(height: AppTokens.spaceLg),
        ResourceSkillSelector(
          state: state,
          enabled: !saving,
          showCategoryFilter: true,
          helperText: 'Related skills (optional)',
          onSearchChanged: cubit.searchSkills,
          onSubjectFilterChanged: cubit.skillSubjectFilterChanged,
          onCategoryFilterChanged: cubit.categoryFilterChanged,
          onToggleSkill: cubit.resourceSkillsChanged,
          onSelectSuggestedSkill: cubit.selectSuggestedSkill,
          onRetryLoadSkills: cubit.retryLoadSkills,
        ),
      ],
    ];
  }
}
