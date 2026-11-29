// ignore_for_file: lines_longer_than_80_chars

import 'package:authentication_repository/authentication_repository.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:horseandriderscompanion/App/app.dart';
import 'package:horseandriderscompanion/CommonWidgets/gap.dart';
import 'package:horseandriderscompanion/CommonWidgets/max_width_box.dart';
import 'package:horseandriderscompanion/CommonWidgets/resource_icon.dart';
import 'package:horseandriderscompanion/CommonWidgets/skill_select_chip.dart';
import 'package:horseandriderscompanion/CommonWidgets/skill_type_icon.dart';
import 'package:horseandriderscompanion/CommonWidgets/themed_app_bar.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/cubit/create_resource_dialog_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_item.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_thumbnail_candidate_strip.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_thumbnail_helper.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Utilities/link_metadata_service.dart';
import 'package:horseandriderscompanion/Utilities/resource_urls.dart';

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
  late final titleController = TextEditingController(
    text: widget.resource?.name,
  );
  late final descController = TextEditingController(
    text: widget.resource?.description,
  );
  late final sourceController = TextEditingController(
    text: (widget.resource?.sourceName?.trim().isNotEmpty ?? false)
        ? widget.resource!.sourceName!.trim()
        : cleanResourceHost(widget.resource?.url),
  );
  late final imageController = TextEditingController(
    text: widget.resource?.thumbnail,
  );

  @override
  void initState() {
    super.initState();
    context.read<AppCubit?>()?.ensureLegacySkillsLoaded();
  }

  @override
  void dispose() {
    titleController.dispose();
    descController.dispose();
    sourceController.dispose();
    imageController.dispose();
    super.dispose();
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
      child: BlocListener<CreateResourceDialogCubit, CreateResourceDialogState>(
        listenWhen: (p, c) =>
            p.title != c.title ||
            p.imageUrl != c.imageUrl ||
            p.sourceName != c.sourceName ||
            p.description != c.description ||
            p.submitStatus != c.submitStatus ||
            p.urlFetchedStatus != c.urlFetchedStatus ||
            p.error != c.error,
        listener: (context, state) {
          final cubit = context.read<CreateResourceDialogCubit>();

          if (state.title != titleController.text) {
            titleController.text = state.title;
          }
          if (state.description != descController.text) {
            descController.text = state.description;
          }
          if (state.sourceName != sourceController.text) {
            sourceController.text = state.sourceName;
          }
          if (state.imageUrl != imageController.text) {
            imageController.text = state.imageUrl;
          }

          if (state.submitStatus == ResourceSubmitStatus.success) {
            Navigator.of(context).pop();
          }

          if (state.isError ||
              state.submitStatus == ResourceSubmitStatus.error) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  duration: const Duration(seconds: 5),
                  backgroundColor: Colors.red,
                  content: Text(
                    state.error.isEmpty ? 'Something went wrong' : state.error,
                  ),
                ),
              ).closed.then((_) {
                if (!cubit.isClosed) cubit.clearError();
              });
          }
        },
        child: BlocBuilder<CreateResourceDialogCubit, CreateResourceDialogState>(
          builder: (context, state) {
            final cubit = context.read<CreateResourceDialogCubit>();
            final canSubmit = state.inputType == ResourceInputType.link
                ? cubit.isFormValidForLink()
                : cubit.isFormValidForPdf();

            return Scaffold(
              backgroundColor: Colors.transparent,
              appBar: ThemedAppBar(
                title: Text(state.isEdit ? 'Edit Resource' : 'Add Resource'),
              ),
              // IMPORTANT:
              // Avoid AlertDialog here.
              // AlertDialog measures its child using intrinsic sizing.
              // If the content subtree contains a LayoutBuilder (or similar),
              // Flutter web can throw:
              // "Calculating the intrinsic dimensions would require running the
              // layout callback speculatively...".
              // This view already lives inside a modal bottom sheet + Scaffold,
              // so a normal scrollable surface is a better fit.
              body: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(12),
                    child: MaxWidthBox(
                      maxWidth: 700,
                      child: AppGlassSurface(
                        padding: const EdgeInsets.all(16),
                        density: AppGlassDensity.frosted,
                        highlightFocusedFields: true,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              state.isEdit
                                  ? 'Edit Resource'
                                  : 'Create New Resource',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            gap(),
                            Form(
                              autovalidateMode:
                                  AutovalidateMode.onUserInteraction,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // 1) Mode toggle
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
                                    onSelectionChanged: (s) =>
                                        cubit.inputTypeChanged(s.first),
                                  ),
                                  gap(),

                                  // 2) LINK MODE
                                  if (state.inputType ==
                                      ResourceInputType.link) ...[
                                    _UrlField(
                                      state: state,
                                      onChanged: cubit.urlChanged,
                                      onFetch: cubit.retryMetadata,
                                      onClear: () => cubit.urlChanged(''),
                                      onPasteFromClipboard: () async {
                                        final data = await Clipboard.getData(
                                          'text/plain',
                                        );
                                        final text = data?.text?.trim() ?? '';
                                        if (text.isNotEmpty) {
                                          cubit.urlChanged(text);
                                        }
                                      },
                                    ),
                                    smallGap(),
                                    if (state.urlFetchedStatus ==
                                        UrlFetchedStatus.fetching)
                                      const _InlineProgress(
                                        message:
                                            'Fetching website information...',
                                      )
                                    else if (state.urlFetchedStatus ==
                                        UrlFetchedStatus.error)
                                      const _InlineError(
                                        message:
                                            'Failed to fetch details.'
                                            ' You can fill in the fields below manually.',
                                      )
                                    else if (state
                                        .metadataStatusMessage
                                        .isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 8,
                                        ),
                                        child: Text(
                                          state.metadataStatusMessage,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color:
                                                    AppTokens.secondaryTextColor(
                                                      context,
                                                    ),
                                              ),
                                        ),
                                      ),
                                    if (state.isEdit ||
                                        state.urlFetchedStatus ==
                                            UrlFetchedStatus.fetched ||
                                        state.urlFetchedStatus ==
                                            UrlFetchedStatus.manual) ...[
                                      // Quick visual preview
                                      if (state.pickedThumbnailBytes != null)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: 10,
                                          ),
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              AppTokens.radiusMd,
                                            ),
                                            child: ConstrainedBox(
                                              constraints: const BoxConstraints(
                                                maxHeight: 180,
                                              ),
                                              child: Image.memory(
                                                state.pickedThumbnailBytes!,
                                                fit: BoxFit.contain,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ResourcesItem(
                                        isResourceList: false,
                                        resource: Resource(
                                          id: state.resource?.id,
                                          type:
                                              state.resource?.type ??
                                              ResourceType.link,
                                          url: state.url.value.trim(),
                                          name: state.title,
                                          description: state.description,
                                          sourceName:
                                              state.sourceName.trim().isEmpty
                                              ? null
                                              : state.sourceName.trim(),
                                          authorUid: state.resource?.authorUid,
                                          authorName:
                                              state.resource?.authorName ??
                                              Resource.sanitizePublicContributorName(
                                                state.usersProfile?.name,
                                              ),
                                          lastEditBy:
                                              state.resource?.lastEditBy ??
                                              Resource.sanitizePublicContributorName(
                                                state.usersProfile?.name,
                                              ) ??
                                              Resource
                                                  .defaultPublicContributorLabel,
                                          thumbnail:
                                              state.pickedThumbnailBytes != null
                                              ? ''
                                              : state.imageUrl,
                                          skillTreeIds:
                                              state.resourceSkills
                                                  ?.whereType<Skill>()
                                                  .map((s) => s.id)
                                                  .where((id) => id.isNotEmpty)
                                                  .toList() ??
                                              const [],
                                          lastEditDate: DateTime.now(),
                                        ),
                                      ),
                                      gap(),

                                      // Details expanded for edit or when title missing
                                      ExpansionTile(
                                        initiallyExpanded:
                                            state.isEdit || state.title.isEmpty,
                                        title: const Text('Details'),
                                        childrenPadding: const EdgeInsets.all(
                                          8,
                                        ),
                                        children: [
                                          TextFormField(
                                            key: const Key('editResourceTitle'),
                                            controller: titleController,
                                            minLines: 1,
                                            maxLines: 3,
                                            onChanged: cubit.titleChanged,
                                            textInputAction:
                                                TextInputAction.next,
                                            textCapitalization:
                                                TextCapitalization.sentences,
                                            decoration: const InputDecoration(
                                              labelText: 'Title',
                                              hintText: 'Resource title',
                                              icon: Icon(Icons.title),
                                            ),
                                            validator: (v) =>
                                                (v == null || v.trim().isEmpty)
                                                ? 'Title is required'
                                                : null,
                                          ),
                                          gap(),
                                          TextFormField(
                                            key: const Key(
                                              'editResourceDescription',
                                            ),
                                            controller: descController,
                                            minLines: 1,
                                            maxLines: 5,
                                            onChanged: cubit.descriptionChanged,
                                            textCapitalization:
                                                TextCapitalization.sentences,
                                            decoration: const InputDecoration(
                                              labelText: 'Description',
                                              hintText:
                                                  'Short description (optional)',
                                              icon: Icon(Icons.description),
                                            ),
                                          ),
                                          gap(),
                                          TextFormField(
                                            key: const Key(
                                              'editResourceSourceName',
                                            ),
                                            controller: sourceController,
                                            onChanged: cubit.sourceNameChanged,
                                            textCapitalization:
                                                TextCapitalization.words,
                                            decoration: const InputDecoration(
                                              labelText: 'Website / source',
                                              hintText:
                                                  'Publisher or website name (optional)',
                                              icon: Icon(Icons.public),
                                            ),
                                          ),
                                          gap(),
                                          TextFormField(
                                            key: const Key(
                                              'editResourceImageUrl',
                                            ),
                                            controller: imageController,
                                            onChanged: cubit.imageUrlChanged,
                                            keyboardType: TextInputType.url,
                                            decoration: InputDecoration(
                                              labelText: 'Image URL',
                                              hintText:
                                                  'Enter an HTTPS image URL (optional)',
                                              icon: const Icon(Icons.image),
                                              errorText:
                                                  state.imageUrlError.isEmpty
                                                  ? null
                                                  : state.imageUrlError,
                                            ),
                                          ),
                                          smallGap(),
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 6,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              OutlinedButton.icon(
                                                key: const Key(
                                                  'editRefreshMetadataButton',
                                                ),
                                                onPressed:
                                                    state.urlFetchedStatus ==
                                                            UrlFetchedStatus
                                                                .fetching ||
                                                        state.submitStatus ==
                                                            ResourceSubmitStatus
                                                                .submitting ||
                                                        state.url.isNotValid
                                                    ? null
                                                    : cubit.retryMetadata,
                                                icon:
                                                    state.urlFetchedStatus ==
                                                        UrlFetchedStatus
                                                            .fetching
                                                    ? const SizedBox.square(
                                                        dimension: 14,
                                                        child:
                                                            CircularProgressIndicator(
                                                              strokeWidth: 2,
                                                            ),
                                                      )
                                                    : const Icon(
                                                        Icons.refresh,
                                                        size: 16,
                                                      ),
                                                label: const Text(
                                                  'Refresh metadata',
                                                ),
                                              ),
                                              OutlinedButton.icon(
                                                key: const Key(
                                                  'editUploadThumbnailButton',
                                                ),
                                                onPressed:
                                                    state.thumbnailPicking ||
                                                        state.submitStatus ==
                                                            ResourceSubmitStatus
                                                                .submitting
                                                    ? null
                                                    : cubit.pickThumbnailImage,
                                                icon: state.thumbnailPicking
                                                    ? const SizedBox.square(
                                                        dimension: 14,
                                                        child:
                                                            CircularProgressIndicator(
                                                              strokeWidth: 2,
                                                            ),
                                                      )
                                                    : const Icon(
                                                        Icons
                                                            .upload_file_outlined,
                                                        size: 16,
                                                      ),
                                                label: const Text(
                                                  'Upload image',
                                                ),
                                              ),
                                              if (state.pickedThumbnailBytes !=
                                                      null ||
                                                  state.imageUrl
                                                      .trim()
                                                      .isNotEmpty)
                                                TextButton.icon(
                                                  key: const Key(
                                                    'editRemoveThumbnailButton',
                                                  ),
                                                  onPressed:
                                                      state.submitStatus ==
                                                          ResourceSubmitStatus
                                                              .submitting
                                                      ? null
                                                      : () {
                                                          imageController
                                                              .clear();
                                                          cubit
                                                              .removeThumbnail();
                                                        },
                                                  icon: const Icon(
                                                    Icons.delete_outline,
                                                    size: 16,
                                                  ),
                                                  label: const Text(
                                                    'Remove image',
                                                  ),
                                                ),
                                            ],
                                          ),
                                          if (ResourceThumbnailCandidateStrip.shouldShow(
                                            candidates: state.candidateImages,
                                            selectedImageUrl: state.imageUrl,
                                            hasPickedUpload:
                                                state.pickedThumbnailBytes !=
                                                null,
                                          )) ...[
                                            smallGap(),
                                            ResourceThumbnailCandidateStrip(
                                              candidates: state.candidateImages,
                                              selectedImageUrl: state.imageUrl,
                                              canonicalUrl: state.canonicalUrl,
                                              enabled:
                                                  state.submitStatus !=
                                                  ResourceSubmitStatus
                                                      .submitting,
                                              onSelect:
                                                  cubit.selectCandidateImage,
                                            ),
                                          ],
                                          if (state.pickedThumbnailName != null)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                top: 4,
                                              ),
                                              child: Text(
                                                'Selected upload: ${state.pickedThumbnailName}',
                                                style: Theme.of(
                                                  context,
                                                ).textTheme.bodySmall,
                                              ),
                                            ),
                                          if (state.thumbnailError.isNotEmpty)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                top: 4,
                                              ),
                                              child: Text(
                                                state.thumbnailError,
                                                style: TextStyle(
                                                  color: Theme.of(
                                                    context,
                                                  ).colorScheme.error,
                                                ),
                                              ),
                                            ),
                                          if (state.thumbnailUploading) ...[
                                            smallGap(),
                                            LinearProgressIndicator(
                                              value:
                                                  state.thumbnailUploadProgress ==
                                                      0
                                                  ? null
                                                  : state
                                                        .thumbnailUploadProgress,
                                            ),
                                          ],
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              top: 4,
                                            ),
                                            child: Text(
                                              'PNG, JPEG, WebP, or GIF up to 10 MB. '
                                              'Only upload images you created or '
                                              'have permission to share.',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    color:
                                                        AppTokens.secondaryTextColor(
                                                          context,
                                                        ),
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ],

                                  // 3) PDF MODE
                                  if (state.inputType ==
                                      ResourceInputType.pdf) ...[
                                    _PdfPicker(
                                      fileName: state.pdfName,
                                      picking: state.pdfPicking,
                                      uploading: state.pdfUploading,
                                      progress: state.pdfUploadProgress,
                                      onPickPressed: cubit.pickPdf,
                                      onClearPressed: cubit.clearPickedPdf,
                                    ),
                                    gap(),
                                    if (state.pdfBytes != null)
                                      ExpansionTile(
                                        initiallyExpanded: true,
                                        title: const Text('Details'),
                                        childrenPadding: const EdgeInsets.only(
                                          left: 8,
                                          right: 8,
                                          bottom: 8,
                                        ),
                                        children: [
                                          TextFormField(
                                            controller: titleController,
                                            minLines: 1,
                                            maxLines: 3,
                                            onChanged: cubit.titleChanged,
                                            textInputAction:
                                                TextInputAction.next,
                                            textCapitalization:
                                                TextCapitalization.sentences,
                                            decoration: const InputDecoration(
                                              labelText: 'Title',
                                              hintText: 'Document title',
                                              icon: Icon(Icons.title),
                                            ),
                                            validator: (v) =>
                                                (v == null || v.trim().isEmpty)
                                                ? 'Title is required'
                                                : null,
                                          ),
                                          gap(),
                                          TextFormField(
                                            controller: descController,
                                            minLines: 1,
                                            maxLines: 6,
                                            onChanged: cubit.descriptionChanged,
                                            textCapitalization:
                                                TextCapitalization.sentences,
                                            decoration: const InputDecoration(
                                              labelText: 'Description',
                                              hintText:
                                                  'Short description (optional)',
                                              icon: Icon(Icons.description),
                                            ),
                                          ),
                                        ],
                                      ),
                                  ],

                                  gap(),

                                  // 4) Skills (progressive disclosure)
                                  if ((state.inputType ==
                                              ResourceInputType.link &&
                                          (state.urlFetchedStatus ==
                                                  UrlFetchedStatus.fetched ||
                                              state.urlFetchedStatus ==
                                                  UrlFetchedStatus.manual)) ||
                                      (state.inputType ==
                                              ResourceInputType.pdf &&
                                          state.pdfBytes != null))
                                    ExpansionTile(
                                      title: Text(
                                        state.inputType ==
                                                ResourceInputType.link
                                            ? 'Related skills'
                                            : 'Related skills (optional)',
                                      ),
                                      childrenPadding: const EdgeInsets.only(
                                        left: 8,
                                        right: 8,
                                        bottom: 8,
                                      ),
                                      children: [
                                        SearchBar(
                                          hintText: 'Search skills',
                                          onChanged: cubit.searchSkills,
                                        ),
                                        smallGap(),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            DropdownButton<CategoryFilter>(
                                              value: state.categoryFilter,
                                              onChanged:
                                                  cubit.categoryFilterChanged,
                                              items: CategoryFilter.values
                                                  .map(
                                                    (c) => DropdownMenuItem(
                                                      value: c,
                                                      child: Text(c.name),
                                                    ),
                                                  )
                                                  .toList(),
                                            ),
                                            smallGap(),
                                            DropdownButton<DifficultyFilter>(
                                              value: state.difficultyFilter,
                                              onChanged:
                                                  cubit.difficultyFilterChanged,
                                              items: DifficultyFilter.values
                                                  .map(
                                                    (d) => DropdownMenuItem(
                                                      value: d,
                                                      child: Text(d.name),
                                                    ),
                                                  )
                                                  .toList(),
                                            ),
                                          ],
                                        ),
                                        gap(),
                                        Wrap(
                                          spacing: 8,
                                          children: state.filteredSkills!.map((
                                            Skill? skill,
                                          ) {
                                            return SkillSelectChip(
                                              key: ValueKey(skill?.id),
                                              trailingIcon: SkillTypeIcon(
                                                difficulty: skill?.difficulty,
                                                isRider: skill?.rider ?? true,
                                              ),
                                              skill: skill,
                                              leadingIcon: ResourceIcon(
                                                category: skill?.category,
                                                difficulty: skill?.difficulty,
                                              ),
                                              textLabel: skill?.skillName ?? '',
                                              isSelected:
                                                  state.resourceSkills?.any(
                                                    (s) => s?.id == skill?.id,
                                                  ) ??
                                                  false,
                                              onTap: (_) => context
                                                  .read<
                                                    CreateResourceDialogCubit
                                                  >()
                                                  .resourceSkillsChanged(
                                                    skill?.id ?? '',
                                                  ),
                                            );
                                          }).toList(),
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                            gap(),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('Close'),
                                ),
                                if (state.submitStatus ==
                                    ResourceSubmitStatus.submitting)
                                  const Padding(
                                    padding: EdgeInsets.only(right: 12),
                                    child: SizedBox(
                                      height: 26,
                                      width: 26,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  )
                                else
                                  FilledButton.icon(
                                    icon: const Icon(Icons.check),
                                    onPressed:
                                        state.isEdit &&
                                            state.inputType ==
                                                ResourceInputType.link
                                        ? cubit.editResource
                                        : canSubmit
                                        ? cubit.submit
                                        : null,
                                    label: Text(
                                      state.inputType == ResourceInputType.link
                                          ? 'Save link'
                                          : 'Upload PDF',
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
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
}

/// Compact URL field with paste/fetch/clear and inline status.
class _UrlField extends StatelessWidget {
  const _UrlField({
    required this.state,
    required this.onChanged,
    required this.onFetch,
    required this.onClear,
    required this.onPasteFromClipboard,
  });

  final CreateResourceDialogState state;
  final ValueChanged<String> onChanged;
  final VoidCallback onFetch;
  final VoidCallback onClear;
  final Future<void> Function() onPasteFromClipboard;

  @override
  Widget build(BuildContext context) {
    final isBusy = state.urlFetchedStatus == UrlFetchedStatus.fetching;
    final isError = state.urlFetchedStatus == UrlFetchedStatus.error;

    return TextFormField(
      initialValue: state.resource?.url ?? state.url.value,
      keyboardType: TextInputType.url,
      textInputAction: TextInputAction.done,
      onChanged: onChanged,
      onFieldSubmitted: (_) => onFetch(),
      decoration: InputDecoration(
        labelText: 'Resource URL',
        hintText: 'Paste a link (YouTube, article, etc.)',
        icon: const Icon(Icons.link),
        errorText: isError ? 'Please enter a valid URL' : null,
        // NOTE: Avoid putting a multi-icon Row into suffixIcon without
        // overriding constraints. The default suffixIcon constraints are sized
        // for *one* icon. On Flutter web this can contribute to broken layout
        // and follow-on "Cannot hit test a render box with no size" errors.
        suffixIconConstraints: const BoxConstraints(),
        suffixIcon: Padding(
          padding: const EdgeInsetsDirectional.only(end: 4),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (isBusy)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              IconButton(
                tooltip: 'Paste',
                onPressed: isBusy ? null : onPasteFromClipboard,
                icon: const Icon(Icons.content_paste),
              ),
              IconButton(
                tooltip: 'Refresh metadata',
                onPressed: isBusy ? null : onFetch,
                icon: const Icon(Icons.refresh),
              ),
              IconButton(
                tooltip: 'Clear',
                onPressed: isBusy ? null : onClear,
                icon: const Icon(Icons.clear),
              ),
            ],
          ),
        ),
      ),
      validator: (_) => state.url.isNotValid ? 'Enter a valid URL' : null,
    );
  }
}

class _InlineProgress extends StatelessWidget {
  const _InlineProgress({required this.message});
  final String message;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Row(
        children: [
          const SizedBox(
            height: 18,
            width: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Flexible(child: Text(message)),
        ],
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});
  final String message;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Text(message, style: const TextStyle(color: Colors.red)),
    );
  }
}

// Small PDF picker/upload UI used in PDF mode
class _PdfPicker extends StatelessWidget {
  const _PdfPicker({
    required this.fileName,
    required this.picking,
    required this.uploading,
    required this.progress,
    required this.onPickPressed,
    required this.onClearPressed,
  });

  final String? fileName;
  final bool picking;
  final bool uploading;
  final double progress;
  final VoidCallback onPickPressed;
  final VoidCallback onClearPressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            ElevatedButton.icon(
              onPressed: picking || uploading ? null : onPickPressed,
              icon: const Icon(Icons.picture_as_pdf),
              label: const Text('Choose PDF'),
            ),
            smallGap(),
            if (fileName != null && fileName!.isNotEmpty)
              Expanded(
                child: Text(
                  fileName!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            if (fileName != null && fileName!.isNotEmpty) ...[
              smallGap(),
              IconButton(
                tooltip: 'Clear',
                onPressed: picking || uploading ? null : onClearPressed,
                icon: const Icon(Icons.clear),
              ),
            ],
          ],
        ),
        if (uploading) ...[
          smallGap(),
          LinearProgressIndicator(value: progress == 0 ? null : progress),
        ],
      ],
    );
  }
}
