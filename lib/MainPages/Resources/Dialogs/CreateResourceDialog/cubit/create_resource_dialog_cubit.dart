// ignore_for_file: public_member_api_docs, constant_identifier_names

import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:database_repository/database_repository.dart';
import 'package:equatable/equatable.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:form_inputs/form_inputs.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_skill_catalog.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_thumbnail_helper.dart';
import 'package:horseandriderscompanion/Utilities/Constants/string_constants.dart';
import 'package:horseandriderscompanion/Utilities/link_metadata_service.dart';
import 'package:horseandriderscompanion/Utilities/resource_urls.dart';

part 'create_resource_dialog_state.dart';

class CreateResourceDialogCubit extends Cubit<CreateResourceDialogState> {
  CreateResourceDialogCubit({
    required bool isEdit,
    required Resource? resource,
    required List<Skill?>? skills,
    required RiderProfile? usersProfile,
    required this._resourcesRepository,
    MediaStorageRepository? mediaStorage,
    LinkMetadataService? linkMetadataService,
    SkillTreeV2Repository? skillTreeV2Repository,
    Future<List<CurriculumSkill>> Function()? skillsLoader,
    this._thumbnailPicker,
    ResourceInputType initialInputType = ResourceInputType.link,
    SharedResourcePrefill? initialPrefill,

    /// Optional overrides (handy for emulator/local testing)
    String? previewMetaEndpoint,
    String? resolveImageEndpoint,
    Future<String?> Function()? idTokenProvider,
    this._currentUid,
    this.suggestionDebounceDuration = const Duration(milliseconds: 220),
  }) : _debounce = null,
       _storage = mediaStorage,
       _skillTreeV2Repository = skillTreeV2Repository,
       _skillsLoader = skillsLoader,
       _linkMetadataService =
           linkMetadataService ??
           CloudFunctionsLinkMetadataService(
             previewMetaEndpoint: (previewMetaEndpoint?.trim().isEmpty ?? true)
                 ? resourcePreviewMetaEndpoint
                 : previewMetaEndpoint!.trim(),
             resolveImageEndpoint:
                 (resolveImageEndpoint?.trim().isEmpty ?? true)
                 ? resourceImageResolverEndpoint
                 : resolveImageEndpoint!.trim(),
             idTokenProvider: idTokenProvider,
           ),
       super(const CreateResourceDialogState()) {
    final seedSkills = skills ?? const <Skill?>[];
    final prefillUrl = !isEdit && initialPrefill != null
        ? initialPrefill.url.trim()
        : '';
    final initialUrl = prefillUrl.isNotEmpty
        ? prefillUrl
        : (resource?.url ?? '');
    final initialTitle = !isEdit && (initialPrefill?.title.isNotEmpty ?? false)
        ? initialPrefill!.title
        : (resource?.name ?? '');
    final initialDesc =
        !isEdit && (initialPrefill?.description.isNotEmpty ?? false)
        ? initialPrefill!.description
        : (resource?.description ?? '');
    final initialImage =
        !isEdit && (initialPrefill?.imageUrl.isNotEmpty ?? false)
        ? initialPrefill!.imageUrl
        : (resource?.thumbnail ?? '');
    final initialLinkType = resource?.type == ResourceType.externalArticle
        ? ResourceType.externalArticle
        : resource?.type == ResourceType.video ||
              youtubeWatchUri(initialUrl) != null
        ? ResourceType.video
        : ResourceType.link;
    final initialSource = (resource?.sourceName?.trim().isNotEmpty ?? false)
        ? resource!.sourceName!.trim()
        : cleanResourceHost(initialUrl);

    if (isEdit) {
      // Protect saved/user-edited text, type, and existing thumbnails across
      // explicit metadata refreshes in Edit Resource.
      _userEditedTitle = true;
      _userEditedDescription = true;
      _userEditedSourceName = true;
      _userEditedLinkType = true;
      _userEditedImage = initialImage.trim().isNotEmpty;
    } else if (initialPrefill != null) {
      _userEditedTitle = initialTitle.trim().isNotEmpty;
      _userEditedDescription = initialDesc.trim().isNotEmpty;
      _userEditedImage = initialImage.trim().isNotEmpty;
    }

    final initialImageOrigin = initialImage.trim().isNotEmpty
        ? ResourceImageOrigin.publisher
        : ResourceImageOrigin.none;

    final useProvidedSyncOnly =
        seedSkills.isNotEmpty &&
        skillTreeV2Repository == null &&
        skillsLoader == null;

    emit(
      state.copyWith(
        skills: seedSkills,
        isEdit: isEdit,
        resource: resource,
        filteredSkills: seedSkills,
        skillsStatus: useProvidedSyncOnly
            ? SkillsCatalogStatus.loaded
            : SkillsCatalogStatus.loading,
        usersProfile: usersProfile,
        title: initialTitle,
        imageUrl: initialImage,
        imageOrigin: initialImageOrigin,
        suggestedTitle: !isEdit && initialUrl.isNotEmpty
            ? suggestedTitleFromUrl(initialUrl)
            : '',
        sourceName: initialSource,
        canonicalUrl: initialUrl,
        url: Url.dirty(initialUrl),
        description: initialDesc,
        linkType: initialLinkType,
        urlFetchedStatus: isEdit
            ? UrlFetchedStatus.fetched
            : UrlFetchedStatus.initial,
        inputType: resource?.type == ResourceType.pdf
            ? ResourceInputType.pdf
            : initialInputType,
      ),
    );

    final initialResourceSkills = getSkillsForResource(
      ids: resource?.skillTreeIds,
    );
    emit(
      state.copyWith(
        resourceSkills: initialResourceSkills,
        suggestedSkills: _computeSuggestions(
          state.copyWith(resourceSkills: initialResourceSkills),
        ),
      ),
    );

    if (!useProvidedSyncOnly) {
      unawaited(loadSkillsCatalog(fallbackLegacySkills: seedSkills));
    }

    if (!isEdit && prefillUrl.isNotEmpty) {
      unawaited(getMetadata(prefillUrl));
    }
  }

  Timer? _debounce;
  Timer? _suggestionDebounce;
  final Duration suggestionDebounceDuration;
  final ResourcesStore _resourcesRepository;
  final MediaStorageRepository? _storage;
  final SkillTreeV2Repository? _skillTreeV2Repository;
  final Future<List<CurriculumSkill>> Function()? _skillsLoader;
  final ResourceThumbnailPicker? _thumbnailPicker;
  int _metadataRequest = 0;
  String? _lastFetchedNormalizedUrl;

  bool _userEditedTitle = false;
  bool _userEditedDescription = false;
  bool _userEditedImage = false;
  bool _userEditedSourceName = false;
  bool _userEditedLinkType = false;

  String? _metadataTitle;
  String? _metadataImage;
  String? _metadataDescription;
  String? _metadataSourceName;
  String _lastFetchedMetaTitle = '';
  String _lastFetchedMetaDescription = '';
  String _lastFetchedMetaSiteName = '';

  final LinkMetadataService _linkMetadataService;
  final String? _currentUid;

  static int _seq = 0;
  String _newTrace() => '${DateTime.now().millisecondsSinceEpoch}-${_seq++}';
  void _d(String tag, String msg) {
    AppLogger.debug(
      LogCategory.resources,
      '[CreateResourceDialogCubit][$tag] $msg',
    );
  }

  String _clipForLog(String? s, [int max = 160]) {
    if (s == null || s.isEmpty) return '';
    return s.length <= max ? s : '${s.substring(0, max - 1)}…';
  }

  // ----------------- Skills catalog (V2) -----------------
  Future<void> loadSkillsCatalog({
    List<Skill?> fallbackLegacySkills = const [],
  }) async {
    if (isClosed) return;
    emit(
      state.copyWith(
        skillsStatus: SkillsCatalogStatus.loading,
        skillsError: '',
      ),
    );
    try {
      final v2Skills = await ResourceSkillCatalog.loadActiveSkills(
        repository: _skillTreeV2Repository,
        bundledLoader: _skillsLoader,
      );
      if (isClosed) return;

      final v2ById = {for (final s in v2Skills) s.id: s};
      final legacyFallback = fallbackLegacySkills.isNotEmpty
          ? fallbackLegacySkills
          : state.skills;
      final selectedIds = [
        ...?state.resource?.skillTreeIds,
        for (final s in state.resourceSkills ?? const <Skill?>[])
          if (s != null && s.id.isNotEmpty) s.id,
      ];
      final resolvedSelected = ResourceSkillCatalog.resolveSkillsForResource(
        skillTreeIds: selectedIds,
        v2Skills: v2Skills,
        legacySkills: legacyFallback,
      );
      final mergedCatalog = v2Skills.isNotEmpty
          ? ResourceSkillCatalog.mergeCatalogWithLegacySelection(
              v2Skills: v2Skills,
              legacySelection: [
                ...resolvedSelected,
                ...legacyFallback.whereType<Skill>(),
              ],
            )
          : legacyFallback.whereType<Skill>().toList();

      if (mergedCatalog.isEmpty) {
        emit(
          state.copyWith(
            skillsStatus: SkillsCatalogStatus.error,
            skillsError: 'Skills could not be loaded right now.',
          ),
        );
        return;
      }

      final baseNext = state.copyWith(
        skills: mergedCatalog,
        v2SkillsById: v2ById,
        skillsStatus: SkillsCatalogStatus.loaded,
        skillsError: '',
        resourceSkills: resolvedSelected,
        resource: (state.resource ?? Resource()).copyWith(
          skillTreeIds: resolvedSelected.map((s) => s.id).toList(),
        ),
      );
      final filtered = _applySkillFilters(baseNext);
      emit(
        baseNext.copyWith(
          filteredSkills: filtered,
          suggestedSkills: _computeSuggestions(baseNext),
        ),
      );
    } catch (_) {
      if (isClosed) return;
      emit(
        state.copyWith(
          skillsStatus: SkillsCatalogStatus.error,
          skillsError: 'Could not load Skill Tree skills. Retry to try again.',
        ),
      );
    }
  }

  Future<void> retryLoadSkills() => loadSkillsCatalog();

  // ----------------- Input type -----------------
  void inputTypeChanged(ResourceInputType t) {
    emit(state.copyWith(inputType: t));
  }

  // ----------------- Link mode ------------------
  void urlChanged(String value, {bool fetchImmediately = false}) {
    final trimmed = value.trim();
    final url = Url.dirty(trimmed);
    if (!fetchImmediately && url.value == state.url.value) return;

    _metadataRequest++;
    _lastFetchedNormalizedUrl = null;
    _lastFetchedMetaTitle = '';
    _lastFetchedMetaDescription = '';
    _lastFetchedMetaSiteName = '';
    _suggestionDebounce?.cancel();
    final normalized = normalizeResourceUrlInput(trimmed);
    _d('urlChanged', 'value="${_clipForLog(value)}" normalized=$normalized');

    final inferredType = !_userEditedLinkType && normalized != null
        ? (youtubeWatchUri(normalized) != null
              ? ResourceType.video
              : state.linkType)
        : state.linkType;

    final canReplaceUrlSource =
        !_userEditedSourceName &&
        (state.sourceName.trim().isEmpty ||
            state.sourceName == _metadataSourceName ||
            state.sourceName == cleanResourceHost(state.canonicalUrl));
    final nextHostSource = normalized != null
        ? cleanResourceHost(normalized)
        : '';
    if (canReplaceUrlSource) {
      _metadataSourceName = nextHostSource.isEmpty ? null : nextHostSource;
    }

    final clearedState = state.copyWith(
      url: url,
      urlFetchedStatus: UrlFetchedStatus.initial,
      metadataStatusMessage: '',
      metadataSource: '',
      canRetryMetadata: false,
      candidateImages: const [],
      suggestedTitle: normalized != null
          ? suggestedTitleFromUrl(normalized)
          : '',
      title: !_userEditedTitle && state.title == _metadataTitle
          ? ''
          : state.title,
      description:
          !_userEditedDescription && state.description == _metadataDescription
          ? ''
          : state.description,
      imageUrl: !_userEditedImage && state.imageUrl == _metadataImage
          ? ''
          : state.imageUrl,
      imageOrigin: !_userEditedImage && state.imageUrl == _metadataImage
          ? ResourceImageOrigin.none
          : state.imageOrigin,
      sourceName: canReplaceUrlSource ? nextHostSource : state.sourceName,
      canonicalUrl: normalized ?? '',
      linkType: inferredType,
      isError: false,
      error: '',
    );
    emit(
      clearedState.copyWith(suggestedSkills: _computeSuggestions(clearedState)),
    );

    _debounce?.cancel();
    if (normalized == null) {
      _d('debounce', 'skipped getMetadata (invalid/incomplete url)');
      return;
    }

    if (fetchImmediately) {
      unawaited(getMetadata(normalized));
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 450), () {
      if (!isClosed) {
        unawaited(getMetadata(normalized));
      }
    });
  }

  void pasteUrl(String value) {
    urlChanged(value, fetchImmediately: true);
  }

  void titleChanged(String value) {
    _userEditedTitle = state.isEdit || value.trim().isNotEmpty;
    if (!_userEditedTitle) _metadataTitle = null;
    emit(state.copyWith(title: value));
    _scheduleSuggestionRefresh();
  }

  void imageUrlChanged(String value) {
    final trimmed = value.trim();
    _userEditedImage = true;
    _metadataImage = null;
    final validationError = validateResourceThumbnailUrl(trimmed);
    emit(
      state.copyWith(
        imageUrl: trimmed,
        imageOrigin: trimmed.isEmpty
            ? ResourceImageOrigin.none
            : ResourceImageOrigin.customUrl,
        imageUrlError: validationError ?? '',
        thumbnailError: '',
        clearPickedThumbnail: trimmed.isNotEmpty,
      ),
    );
  }

  void selectCandidateImage(String candidateUrl) {
    final clean = imageSourceUrl(candidateUrl)?.toString() ?? '';
    if (clean.isEmpty) return;
    _userEditedImage = true;
    _metadataImage = clean;
    emit(
      state.copyWith(
        imageUrl: clean,
        imageOrigin: ResourceImageOrigin.publisher,
        imageUrlError: '',
        thumbnailError: '',
        clearPickedThumbnail: true,
      ),
    );
  }

  void applySuggestedTitle() {
    final suggestion = state.suggestedTitle.trim();
    if (suggestion.isEmpty) return;
    _userEditedTitle = true;
    _metadataTitle = suggestion;
    _suggestionDebounce?.cancel();
    final next = state.copyWith(title: suggestion);
    emit(next.copyWith(suggestedSkills: _computeSuggestions(next)));
  }

  void removeThumbnail() {
    _userEditedImage = true;
    _metadataImage = null;
    emit(
      state.copyWith(
        imageUrl: '',
        imageOrigin: ResourceImageOrigin.none,
        imageUrlError: '',
        thumbnailError: '',
        clearPickedThumbnail: true,
      ),
    );
  }

  Future<void> pickThumbnailImage() async {
    if (state.thumbnailPicking ||
        state.submitStatus == ResourceSubmitStatus.submitting) {
      return;
    }
    emit(state.copyWith(thumbnailPicking: true, thumbnailError: ''));
    try {
      ({String name, Uint8List bytes})? picked;
      if (_thumbnailPicker != null) {
        picked = await _thumbnailPicker();
      } else {
        final file = await FilePicker.pickFile(type: FileType.image);
        if (file != null) {
          final bytes = await file.readAsBytes();
          picked = (name: file.name, bytes: bytes);
        }
      }
      if (isClosed) return;
      if (picked == null) {
        emit(state.copyWith(thumbnailPicking: false));
        return;
      }

      final prepared = await prepareResourceThumbnailUpload(
        fileName: picked.name,
        bytes: picked.bytes,
      );
      if (isClosed) return;
      _userEditedImage = true;
      _metadataImage = null;
      emit(
        state.copyWith(
          thumbnailPicking: false,
          imageUrl: '',
          imageOrigin: ResourceImageOrigin.uploaded,
          imageUrlError: '',
          thumbnailError: '',
          pickedThumbnailName: prepared.fileName,
          pickedThumbnailBytes: prepared.bytes,
          pickedThumbnailContentType: prepared.contentType,
        ),
      );
    } on ResourceThumbnailValidationException catch (e) {
      if (isClosed) return;
      emit(state.copyWith(thumbnailPicking: false, thumbnailError: e.message));
    } catch (e) {
      if (isClosed) return;
      emit(
        state.copyWith(
          thumbnailPicking: false,
          thumbnailError: 'Could not read the selected image: $e',
        ),
      );
    }
  }

  void descriptionChanged(String value) {
    _userEditedDescription = state.isEdit || value.trim().isNotEmpty;
    if (!_userEditedDescription) _metadataDescription = null;
    emit(state.copyWith(description: value));
    _scheduleSuggestionRefresh();
  }

  void sourceNameChanged(String value) {
    _userEditedSourceName = state.isEdit || value.trim().isNotEmpty;
    if (!_userEditedSourceName) _metadataSourceName = null;
    emit(state.copyWith(sourceName: value));
    _scheduleSuggestionRefresh();
  }

  void recommendationChanged(String value) =>
      emit(state.copyWith(recommendation: value));

  void linkTypeChanged(ResourceType type) {
    _userEditedLinkType = true;
    _suggestionDebounce?.cancel();
    final next = state.copyWith(linkType: type);
    emit(next.copyWith(suggestedSkills: _computeSuggestions(next)));
  }

  Future<void> retryMetadata() async {
    final normalized = normalizeResourceUrlInput(state.url.value);
    if (normalized == null) return;
    await getMetadata(normalized, forceRefresh: true);
  }

  Uri? _restrictedPage;

  bool _blocksEmbedding(String? url) {
    final uri = resourceWebUri(url);
    return uri != null &&
        (uri == _restrictedPage ||
            (uri == resourceWebUri(state.resource?.url) &&
                (state.resource?.blocksEmbedding ?? false)));
  }

  Resource get linkPreview {
    final desc = state.description.trim();
    final note = state.recommendation.trim();
    final combinedDesc = desc.isEmpty
        ? note
        : note.isEmpty
        ? desc
        : '$desc\n\nRecommended because: $note';
    final effectiveUrl =
        normalizeResourceUrlInput(state.url.value) ?? state.url.value.trim();
    final cleanSource = state.sourceName.trim();
    return Resource(
      name: state.title.trim(),
      url: effectiveUrl,
      blocksEmbedding: _blocksEmbedding(effectiveUrl),
      type: state.linkType,
      thumbnail: imageSourceUrl(state.imageUrl)?.toString(),
      sourceName: cleanSource.isEmpty ? null : cleanSource,
      description: combinedDesc,
      authorUid: _resolvedAuthorUid,
      authorName: _publicContributorName,
      lastEditBy:
          _publicContributorName ?? Resource.defaultPublicContributorLabel,
      skillTreeIds: state.resourceSkills
          ?.whereType<Skill>()
          .map((skill) => skill.id)
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList(),
    );
  }

  bool _checkUrlValid(String url) => normalizeResourceUrlInput(url) != null;

  String _clip(String s, [int max = 420]) {
    final clean = s.trim();
    return clean.length <= max ? clean : '${clean.substring(0, max - 1)}…';
  }

  static bool _isProxyUrl(String? raw) {
    final uri = Uri.tryParse(raw?.trim() ?? '');
    if (uri == null) return false;
    return uri.host == 'wsrv.nl' || uri.host == 'images.weserv.nl';
  }

  Future<void> getMetadata(String rawUrl, {bool forceRefresh = false}) async {
    _debounce?.cancel();
    final trimmed = rawUrl.trim();
    final normalized = normalizeResourceUrlInput(trimmed);
    if (normalized == null || !_checkUrlValid(normalized)) {
      _d('getMetadata', 'invalid url=$rawUrl');
      emit(
        state.copyWith(
          urlFetchedStatus: UrlFetchedStatus.error,
          metadataStatusMessage: 'Enter a valid HTTP or HTTPS web URL.',
          canRetryMetadata: false,
          isError: true,
          error: 'Invalid URL',
        ),
      );
      return;
    }

    if (!forceRefresh &&
        normalized == _lastFetchedNormalizedUrl &&
        state.urlFetchedStatus == UrlFetchedStatus.fetched) {
      _d('getMetadata', 'deduped unchanged url=$normalized');
      return;
    }

    final request = ++_metadataRequest;
    bool isCurrent() => !isClosed && request == _metadataRequest;
    final trace = _newTrace();
    _d('getMetadata', 'start url=$normalized trace=$trace');

    final immediateHost = cleanResourceHost(normalized);
    final immediateType =
        !_userEditedLinkType && youtubeWatchUri(normalized) != null
        ? ResourceType.video
        : state.linkType;
    final canPrefillSource =
        !_userEditedSourceName &&
        (state.sourceName.trim().isEmpty ||
            state.sourceName == _metadataSourceName ||
            state.sourceName == cleanResourceHost(state.canonicalUrl));
    final immediateSource = canPrefillSource ? immediateHost : state.sourceName;
    if (canPrefillSource) {
      _metadataSourceName = immediateHost.isEmpty ? null : immediateHost;
    }

    emit(
      state.copyWith(
        url: Url.dirty(trimmed),
        canonicalUrl: normalized,
        sourceName: immediateSource,
        linkType: immediateType,
        suggestedTitle: suggestedTitleFromUrl(normalized),
        candidateImages: const [],
        metadataSource: '',
        urlFetchedStatus: UrlFetchedStatus.fetching,
        metadataStatusMessage: 'Fetching resource details…',
        canRetryMetadata: false,
        isError: false,
        error: '',
      ),
    );

    try {
      final result = await _linkMetadataService.fetchMetadata(
        normalized,
        forceRefresh: forceRefresh,
      );
      if (!isCurrent()) return;
      if (result == null) {
        _lastFetchedNormalizedUrl = normalized;
        emit(
          state.copyWith(
            urlFetchedStatus: UrlFetchedStatus.manual,
            metadataStatusMessage:
                'No preview details were advertised for this page. '
                'You can enter details manually.',
            canRetryMetadata: true,
          ),
        );
        return;
      }
      if (result.blocksEmbedding) {
        _restrictedPage = resourceWebUri(normalized);
      }

      final rawImg = (result.imageUrl ?? '').trim();
      var finalImg = rawImg;
      final unwrappedHint = imageSourceUrl(rawImg)?.toString() ?? rawImg;
      final shouldResolveImage =
          _linkMetadataService is! CloudFunctionsLinkMetadataService ||
          finalImg.isEmpty ||
          _isProxyUrl(finalImg);
      if (shouldResolveImage) {
        try {
          final resolved = await _linkMetadataService.resolveImage(
            normalized,
            imageHint: unwrappedHint,
          );
          if (resolved != null && resolved.isNotEmpty) {
            finalImg = resolved;
          }
        } catch (e, st) {
          _d('resolveImage', 'ERROR trace=$trace $e\n$st');
        }
      }
      if (!isCurrent()) return;

      final candidates = <String>[];
      for (final entry in result.candidateImages) {
        final clean = imageSourceUrl(entry)?.toString();
        if (clean != null && !candidates.contains(clean)) {
          candidates.add(clean);
        }
      }
      final cleanPrimary = imageSourceUrl(finalImg)?.toString() ?? '';
      if (cleanPrimary.isNotEmpty && !candidates.contains(cleanPrimary)) {
        candidates.insert(0, cleanPrimary);
      }
      if (state.isEdit &&
          state.pickedThumbnailBytes == null &&
          candidates.isNotEmpty) {
        final existingImage = imageSourceUrl(state.imageUrl)?.toString() ?? '';
        if (existingImage.isNotEmpty && !candidates.contains(existingImage)) {
          candidates.add(existingImage);
        }
      }

      _lastFetchedNormalizedUrl = normalized;
      _applyMetadata(
        url: state.url.value,
        canonicalUrl: result.canonicalUrl ?? normalized,
        title: (result.title ?? '').trim(),
        description: _clip(result.description ?? ''),
        image: finalImg,
        candidateImages: candidates,
        siteName: (result.siteName ?? '').trim(),
        metadataSource: (result.metadataSource ?? '').trim(),
        inferredType: result.resourceType,
      );
    } on LinkMetadataFetchException catch (e) {
      if (!isCurrent()) return;
      emit(
        state.copyWith(
          urlFetchedStatus: UrlFetchedStatus.manual,
          metadataStatusMessage: e.message,
          canRetryMetadata: e.reason != LinkMetadataFailureReason.invalidUrl,
        ),
      );
    } on TimeoutException {
      if (!isCurrent()) return;
      emit(
        state.copyWith(
          urlFetchedStatus: UrlFetchedStatus.manual,
          metadataStatusMessage:
              'The website took too long to respond. '
              'Retry or enter details manually.',
          canRetryMetadata: true,
        ),
      );
    } catch (e, st) {
      _d('getMetadata', 'ERROR trace=$trace $e\n$st');
      if (!isCurrent()) return;
      emit(
        state.copyWith(
          urlFetchedStatus: UrlFetchedStatus.manual,
          metadataStatusMessage:
              'Preview details are unavailable. '
              'You can retry or enter a title.',
          canRetryMetadata: true,
        ),
      );
    }
  }

  void _applyMetadata({
    required String url,
    required String canonicalUrl,
    required String title,
    required String description,
    required String image,
    List<String> candidateImages = const [],
    required String siteName,
    String metadataSource = '',
    ResourceType? inferredType,
  }) {
    _lastFetchedMetaTitle = title.trim();
    _lastFetchedMetaDescription = description.trim();
    _lastFetchedMetaSiteName = siteName.trim();
    _suggestionDebounce?.cancel();

    final canReplaceTitle =
        !_userEditedTitle &&
        (state.title.trim().isEmpty || state.title == _metadataTitle);
    if (canReplaceTitle) {
      _metadataTitle = title;
    }

    final canReplaceDescription =
        !_userEditedDescription &&
        (state.description.trim().isEmpty ||
            state.description == _metadataDescription);
    if (canReplaceDescription) {
      _metadataDescription = description;
    }

    final cleanImage = imageSourceUrl(image)?.toString() ?? '';
    final canReplaceImage =
        state.pickedThumbnailBytes == null &&
        !_userEditedImage &&
        (state.imageUrl.trim().isEmpty || state.imageUrl == _metadataImage);
    if (canReplaceImage) {
      _metadataImage = cleanImage;
    }

    final cleanSite = siteName.trim().isNotEmpty
        ? siteName.trim()
        : cleanResourceHost(canonicalUrl);
    final canReplaceSource =
        !_userEditedSourceName &&
        (state.sourceName.trim().isEmpty ||
            state.sourceName == _metadataSourceName ||
            state.sourceName == cleanResourceHost(url) ||
            state.sourceName == cleanResourceHost(canonicalUrl));
    if (canReplaceSource) {
      _metadataSourceName = cleanSite;
    }

    final nextType = !_userEditedLinkType && inferredType != null
        ? inferredType
        : state.linkType;

    final nextImageOrigin = canReplaceImage && cleanImage.isNotEmpty
        ? ResourceImageOrigin.publisher
        : state.imageOrigin;

    final sourceLabel = cleanSite.isNotEmpty
        ? cleanSite
        : cleanResourceHost(canonicalUrl);
    final nextState = state.copyWith(
      url: Url.dirty(url),
      canonicalUrl: canonicalUrl,
      title: canReplaceTitle ? title : state.title,
      description: canReplaceDescription ? description : state.description,
      imageUrl: canReplaceImage ? cleanImage : state.imageUrl,
      candidateImages: candidateImages,
      imageOrigin: nextImageOrigin,
      metadataSource: metadataSource,
      sourceName: canReplaceSource ? cleanSite : state.sourceName,
      linkType: nextType,
      urlFetchedStatus: UrlFetchedStatus.fetched,
      metadataStatusMessage: 'Loaded details from $sourceLabel',
      canRetryMetadata: true,
    );
    emit(nextState.copyWith(suggestedSkills: _computeSuggestions(nextState)));
  }

  // ----------------- Skill picking ------------------
  void resourceSkillsChanged(String skillId) {
    _suggestionDebounce?.cancel();
    final base = state.resource ?? Resource();
    final updated = List<String>.from(base.skillTreeIds);
    if (updated.contains(skillId)) {
      updated.remove(skillId);
    } else {
      updated.add(skillId);
    }
    final updatedSkills = getSkillsForResource(ids: updated);
    final nextState = state.copyWith(
      resource: base.copyWith(skillTreeIds: updated),
      resourceSkills: updatedSkills,
    );
    emit(nextState.copyWith(suggestedSkills: _computeSuggestions(nextState)));
  }

  void selectSuggestedSkill(String skillId) {
    final already =
        state.resourceSkills?.whereType<Skill>().any((s) => s.id == skillId) ??
        false;
    if (already) return;
    resourceSkillsChanged(skillId);
  }

  void searchSkills(String value) {
    final next = state.copyWith(skillSearchQuery: value);
    emit(next.copyWith(filteredSkills: _applySkillFilters(next)));
  }

  void skillSubjectFilterChanged(SkillSubject? subject) {
    final next = state.copyWith(
      skillSubjectFilter: subject,
      clearSkillSubjectFilter: subject == null,
    );
    emit(next.copyWith(filteredSkills: _applySkillFilters(next)));
  }

  void difficultyFilterChanged(DifficultyFilter? d) {
    final next = state.copyWith(difficultyFilter: d);
    emit(next.copyWith(filteredSkills: _applySkillFilters(next)));
  }

  void categoryFilterChanged(CategoryFilter? c) {
    final next = state.copyWith(categoryFilter: c);
    emit(next.copyWith(filteredSkills: _applySkillFilters(next)));
  }

  List<Skill?> _applySkillFilters(CreateResourceDialogState s) {
    var list = _sortSkillsByCategory(s.categoryFilter, s.skills);
    list = _sortSkillsByDifficulty(s.difficultyFilter, list);
    if (s.skillSubjectFilter != null) {
      final wantRider = s.skillSubjectFilter == SkillSubject.rider;
      list = list.where((skill) => skill?.rider == wantRider).toList();
    }
    final q = s.skillSearchQuery.trim();
    if (q.isNotEmpty) {
      list = list
          .whereType<Skill>()
          .where(
            (skill) => ResourceSkillCatalog.matchesSearch(
              skill,
              q,
              v2ById: s.v2SkillsById,
            ),
          )
          .toList();
    }
    return list;
  }

  void _scheduleSuggestionRefresh() {
    _suggestionDebounce?.cancel();
    if (suggestionDebounceDuration <= Duration.zero) {
      _refreshSuggestionsNow();
      return;
    }
    _suggestionDebounce = Timer(
      suggestionDebounceDuration,
      _refreshSuggestionsNow,
    );
  }

  void _refreshSuggestionsNow() {
    if (isClosed) return;
    final nextSuggestions = _computeSuggestions(state);
    if (listEquals(nextSuggestions, state.suggestedSkills)) return;
    emit(state.copyWith(suggestedSkills: nextSuggestions));
  }

  List<Skill> _computeSuggestions(CreateResourceDialogState s) {
    final available = s.skills.whereType<Skill>().toList();
    if (available.isEmpty) return const [];
    final selectedIds = {
      for (final skill in s.resourceSkills ?? const <Skill?>[])
        if (skill != null && skill.id.isNotEmpty) skill.id,
    };
    return ResourceSkillCatalog.suggestRelatedSkills(
      availableSkills: available,
      v2ById: s.v2SkillsById,
      selectedSkillIds: selectedIds,
      title: s.title,
      description: s.description,
      url: s.url.value,
      siteName: s.sourceName,
      resourceType: s.inputType == ResourceInputType.pdf
          ? ResourceType.pdf
          : s.linkType,
      metadataTitle: _lastFetchedMetaTitle,
      metadataDescription: _lastFetchedMetaDescription,
      metadataSiteName: _lastFetchedMetaSiteName,
    );
  }

  List<Skill?> _sortSkillsByCategory(CategoryFilter? c, List<Skill?> skills) {
    switch (c) {
      case CategoryFilter.All:
        return skills;
      case CategoryFilter.Husbandry:
        return skills
            .where((e) => e?.category.name == CategoryFilter.Husbandry.name)
            .toList();
      case CategoryFilter.Mounted:
        return skills
            .where((e) => e?.category.name == CategoryFilter.Mounted.name)
            .toList();
      case CategoryFilter.In_Hand:
        return skills
            .where((e) => e?.category.name == CategoryFilter.In_Hand.name)
            .toList();
      case CategoryFilter.Driving:
        return skills
            .where((e) => e?.category == SkillCategory.Driving)
            .toList();
      case CategoryFilter.Other:
        return skills
            .where((e) => e?.category.name == CategoryFilter.Other.name)
            .toList();
      case null:
        return skills;
    }
  }

  List<Skill?> _sortSkillsByDifficulty(
    DifficultyFilter? d,
    List<Skill?> skills,
  ) {
    switch (d) {
      case DifficultyFilter.All:
        return skills;
      case DifficultyFilter.Introductory:
        return skills
            .where(
              (e) => e?.difficulty.name == DifficultyFilter.Introductory.name,
            )
            .toList();
      case DifficultyFilter.Intermediate:
        return skills
            .where(
              (e) => e?.difficulty.name == DifficultyFilter.Intermediate.name,
            )
            .toList();
      case DifficultyFilter.Advanced:
        return skills
            .where((e) => e?.difficulty.name == DifficultyFilter.Advanced.name)
            .toList();
      case null:
        return skills;
    }
  }

  List<Skill?>? getSkillsForResource({required List<String?>? ids}) {
    if (ids == null) return null;
    final byId = <String, Skill>{
      for (final s in state.skills.whereType<Skill>())
        if (s.id.isNotEmpty) s.id: s,
    };
    final out = <Skill?>[];
    for (final raw in ids) {
      final id = raw?.trim();
      if (id == null || id.isEmpty) continue;
      final match = byId[id];
      if (match != null && !out.any((existing) => existing?.id == match.id)) {
        out.add(match);
      }
    }
    return out;
  }

  // ----------------- PDF mode ------------------
  Future<void> pickPdf() async {
    emit(state.copyWith(pdfPicking: true, error: '', isError: false));
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
      if (file == null) {
        emit(state.copyWith(pdfPicking: false));
        return;
      }
      final bytes = await file.readAsBytes();
      emit(
        state.copyWith(pdfPicking: false, pdfBytes: bytes, pdfName: file.name),
      );
    } catch (e) {
      emit(
        state.copyWith(
          pdfPicking: false,
          error: 'File pick failed: $e',
          isError: true,
        ),
      );
    }
  }

  void clearPickedPdf() => emit(state.copyWith(clearPdf: true));

  String? get _resolvedAuthorUid {
    final explicit = _currentUid?.trim() ?? '';
    if (explicit.isNotEmpty) return explicit;
    final profileId = state.usersProfile?.id.trim() ?? '';
    if (profileId.isNotEmpty && !Resource.looksLikeEmail(profileId)) {
      return profileId;
    }
    return null;
  }

  String? get _publicContributorName =>
      Resource.sanitizePublicContributorName(state.usersProfile?.name);

  Future<String?> _uploadThumbnailIfPicked(String resourceId) async {
    final bytes = state.pickedThumbnailBytes;
    if (bytes == null) return null;
    final uid = _resolvedAuthorUid;
    if (uid == null || uid.isEmpty) {
      throw const MediaStorageException(
        'Sign in with a verified account before uploading a thumbnail.',
        code: 'unauthenticated',
      );
    }
    final name = state.pickedThumbnailName ?? 'thumbnail.jpg';
    final contentType = state.pickedThumbnailContentType ?? 'image/jpeg';
    emit(state.copyWith(thumbnailUploading: true, thumbnailUploadProgress: 0));
    try {
      final url = await (_storage ?? CloudRepository()).uploadBytes(
        path: 'resources/thumbnails/$uid/$resourceId/$name',
        bytes: bytes,
        contentType: contentType,
        onProgress: (p) {
          if (!isClosed) {
            emit(state.copyWith(thumbnailUploadProgress: p));
          }
        },
      );
      if (!isClosed) {
        emit(
          state.copyWith(
            thumbnailUploading: false,
            imageUrl: url,
            clearPickedThumbnail: true,
          ),
        );
      }
      return url;
    } catch (_) {
      if (!isClosed) {
        emit(state.copyWith(thumbnailUploading: false));
      }
      rethrow;
    }
  }

  // ----------------- Edit Resource ------------------
  Future<void> editResource() async {
    if (state.submitStatus == ResourceSubmitStatus.submitting) return;
    if (state.imageUrlError.isNotEmpty) {
      emit(
        state.copyWith(
          isError: true,
          error: state.imageUrlError,
          submitStatus: ResourceSubmitStatus.error,
        ),
      );
      return;
    }
    emit(
      state.copyWith(
        submitStatus: ResourceSubmitStatus.submitting,
        error: '',
        isError: false,
      ),
    );
    final normalizedUrl = normalizeResourceUrlInput(state.url.value);
    if (normalizedUrl == null) {
      emit(
        state.copyWith(
          isError: true,
          error: 'Url is not valid',
          submitStatus: ResourceSubmitStatus.error,
        ),
      );
      return;
    }
    final resourceId = state.resource?.id;
    if (resourceId == null || resourceId.trim().isEmpty) {
      emit(
        state.copyWith(
          isError: true,
          error: 'This resource is no longer available.',
          submitStatus: ResourceSubmitStatus.error,
        ),
      );
      return;
    }
    try {
      final uploadedThumbnail = await _uploadThumbnailIfPicked(resourceId);
      final resolvedThumb =
          uploadedThumbnail ?? imageSourceUrl(state.imageUrl)?.toString();
      final cleanSource = state.sourceName.trim();
      final original = state.resource;
      final editorPublicName = _publicContributorName;
      final existingAuthorUid = original?.authorUid?.trim() ?? '';
      final currentEmail = state.usersProfile?.email.trim().toLowerCase() ?? '';
      final isLegacyOwner =
          original == null ||
          (currentEmail.isNotEmpty &&
              ((original.authorId?.trim().toLowerCase() == currentEmail) ||
                  (original.lastEditBy?.trim().toLowerCase() == currentEmail)));
      final resolvedUid = existingAuthorUid.isNotEmpty
          ? existingAuthorUid
          : (isLegacyOwner ? _resolvedAuthorUid : null);
      final existingAuthorName = Resource.sanitizePublicContributorName(
        original?.authorName,
      );
      final preservedLegacyAuthor = Resource.sanitizePublicContributorName(
        original?.lastEditBy,
      );
      final canAttributeToEditor =
          original == null ||
          (existingAuthorUid.isNotEmpty &&
              existingAuthorUid == _resolvedAuthorUid) ||
          isLegacyOwner;
      final effectiveAuthorName =
          existingAuthorName ??
          (canAttributeToEditor ? editorPublicName : preservedLegacyAuthor);
      final effectiveLastEditBy =
          editorPublicName ??
          existingAuthorName ??
          preservedLegacyAuthor ??
          Resource.defaultPublicContributorLabel;
      final editedResource = (original ?? Resource()).copyWith(
        id: resourceId,
        type: state.inputType == ResourceInputType.pdf
            ? ResourceType.pdf
            : state.linkType,
        comments: original?.comments ?? [],
        lastEditDate: DateTime.now(),
        name: state.title.trim().isEmpty ? original?.name : state.title.trim(),
        rating: original?.rating ?? 1,
        authorUid: resolvedUid,
        authorName: effectiveAuthorName,
        lastEditBy: effectiveLastEditBy,
        sourceName: cleanSource.isEmpty ? null : cleanSource,
        description: state.description.isEmpty
            ? original?.description
            : state.description,
        usersWhoRated:
            original?.usersWhoRated ??
            [
              BaseListItem(
                isSelected: true,
                isCollapsed: false,
                id: resolvedUid ?? state.usersProfile?.id,
              ),
            ],
        numberOfRates: original?.numberOfRates ?? 0,
        url: normalizedUrl,
        blocksEmbedding: _blocksEmbedding(normalizedUrl),
        skillTreeIds:
            state.resourceSkills
                ?.map((e) => e?.id)
                .whereType<String>()
                .toList() ??
            [],
        thumbnail: resolvedThumb,
        clearThumbnail: resolvedThumb == null,
      );
      await _resourcesRepository.updateResource(resource: editedResource);
      if (!isClosed) {
        emit(state.copyWith(submitStatus: ResourceSubmitStatus.success));
      }
    } catch (e) {
      if (isClosed) return;
      final msg = switch (e) {
        RepositoryException(kind: RepositoryFailureKind.notFound) =>
          'This resource is no longer available.',
        RepositoryException(:final message) => message,
        MediaStorageException(:final message) => message,
        _ => 'Error',
      };
      emit(
        state.copyWith(
          isError: true,
          error: msg,
          submitStatus: ResourceSubmitStatus.error,
        ),
      );
    }
  }

  // ----------------- Submit ------------------
  Future<void> submit() async {
    if (state.submitStatus == ResourceSubmitStatus.submitting) return;
    emit(
      state.copyWith(
        submitStatus: ResourceSubmitStatus.submitting,
        error: '',
        isError: false,
      ),
    );
    try {
      if (state.inputType == ResourceInputType.link) {
        if (!isFormValidForLink()) {
          emit(
            state.copyWith(
              submitStatus: ResourceSubmitStatus.error,
              error: hasSelectedSkills
                  ? 'Please provide a valid URL and title.'
                  : 'Select at least one related skill and enter '
                        'a valid URL and title.',
              isError: true,
            ),
          );
          return;
        }
        _debounce?.cancel();
        _metadataRequest++;
        await _saveLink();
      } else {
        if (!isFormValidForPdf()) {
          emit(
            state.copyWith(
              submitStatus: ResourceSubmitStatus.error,
              error: 'Please choose a PDF and enter a title.',
              isError: true,
            ),
          );
          return;
        }
        await _savePdf();
      }
      if (!isClosed) {
        emit(state.copyWith(submitStatus: ResourceSubmitStatus.success));
      }
    } catch (e) {
      if (isClosed) return;
      emit(
        state.copyWith(
          submitStatus: ResourceSubmitStatus.error,
          isError: true,
          error: switch (e) {
            RepositoryException(:final message) => message,
            MediaStorageException(:final message) => message,
            _ => '$e',
          },
        ),
      );
    }
  }

  Future<void> _saveLink() async {
    final id = state.resource?.id ?? _resourcesRepository.newId();
    final uploadedThumbnail = await _uploadThumbnailIfPicked(id);
    final resolvedThumb =
        uploadedThumbnail ?? imageSourceUrl(state.imageUrl)?.toString();
    final publicName = _publicContributorName;
    final resource = linkPreview.copyWith(
      id: id,
      thumbnail: resolvedThumb,
      clearThumbnail: resolvedThumb == null,
      createdAt: DateTime.now(),
      rating: 0,
      numberOfRates: 0,
      status: ResourceStatus.published,
      usersWhoRated: [],
      comments: [],
      lastEditDate: DateTime.now(),
      authorUid: _resolvedAuthorUid,
      lastEditBy: publicName ?? Resource.defaultPublicContributorLabel,
      authorName: publicName,
      authorPhoto: state.usersProfile?.picUrl,
    );
    await _resourcesRepository.createResourceWithServerTimestamps(
      resource: resource,
    );
  }

  Future<void> _savePdf() async {
    final bytes = state.pdfBytes!;
    final name = state.pdfName ?? 'document.pdf';
    final id = state.resource?.id ?? _resourcesRepository.newId();
    final uid = _resolvedAuthorUid;
    final publicName = _publicContributorName;
    final storagePath = (uid != null && uid.isNotEmpty)
        ? 'resources/pdfs/users/$uid/$id/$name'
        : 'resources/pdfs/$id/$name';

    emit(state.copyWith(pdfUploading: true, pdfUploadProgress: 0));

    final url = await (_storage ?? CloudRepository()).uploadBytes(
      path: storagePath,
      bytes: bytes,
      contentType: 'application/pdf',
      onProgress: (p) {
        if (!isClosed) {
          emit(state.copyWith(pdfUploadProgress: p));
        }
      },
    );

    emit(state.copyWith(pdfUploading: false));

    final resource = Resource(
      id: id,
      type: ResourceType.pdf,
      url: url,
      name: state.title,
      createdAt: DateTime.now(),
      lastEditDate: DateTime.now(),
      authorUid: uid,
      lastEditBy: publicName ?? Resource.defaultPublicContributorLabel,
      authorName: publicName,
      authorPhoto: state.usersProfile?.picUrl,
      description: state.description.isNotEmpty ? state.description : null,
      skillTreeIds:
          state.resourceSkills
              ?.map((e) => e?.id)
              .whereType<String>()
              .toList() ??
          const [],
    );
    await _resourcesRepository.createResourceWithServerTimestamps(
      resource: resource,
    );
  }

  // ------------- Validation helpers -------------
  bool get hasSelectedSkills =>
      state.resourceSkills?.whereType<Skill>().any(
        (skill) => skill.id.isNotEmpty,
      ) ??
      false;

  bool isFormValidForLink() =>
      state.title.trim().isNotEmpty &&
      normalizeResourceUrlInput(state.url.value) != null &&
      state.imageUrlError.isEmpty &&
      hasSelectedSkills;
  bool isFormValidForPdf() => state.title.isNotEmpty && state.pdfBytes != null;

  void clearMetaDataError() =>
      emit(state.copyWith(urlFetchedStatus: UrlFetchedStatus.manual));

  void clearError() => emit(
    state.copyWith(
      error: '',
      isError: false,
      submitStatus: ResourceSubmitStatus.initial,
    ),
  );

  @override
  Future<void> close() {
    _debounce?.cancel();
    _suggestionDebounce?.cancel();
    return super.close();
  }
}
