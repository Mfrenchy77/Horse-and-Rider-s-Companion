// lib/Resources/articles/create_article_cubit.dart
// ignore_for_file: public_member_api_docs

import 'package:bloc/bloc.dart';
import 'package:database_repository/database_repository.dart';
import 'package:equatable/equatable.dart';
import 'package:file_picker/file_picker.dart';

part 'create_article_state.dart';

class CreateArticleCubit extends Cubit<ArticleCreateState> {
  CreateArticleCubit({
    ResourcesStore? resourcesRepository,
    MediaStorageRepository? mediaStorage,
    this._user,
    this._currentUid,
  }) : _repo = resourcesRepository ?? ResourcesRepository(),
       _storage = mediaStorage ?? CloudRepository(),
       super(const ArticleCreateState());

  final ResourcesStore _repo;
  final MediaStorageRepository _storage;
  final RiderProfile? _user;
  final String? _currentUid;

  // ------------------ Field updates ------------------

  void titleChanged(String v) => emit(state.copyWith(title: v));
  void descriptionChanged(String v) => emit(state.copyWith(description: v));

  void addTag(String v) {
    final t = v.trim();
    if (t.isEmpty || state.tags.contains(t)) return;
    if (state.tags.length >= 6) {
      emit(state.copyWith(errorMessage: 'You can add up to 6 tags.'));
      return;
    }
    emit(state.copyWith(tags: [...state.tags, t]));
  }

  void removeTag(String v) =>
      emit(state.copyWith(tags: [...state.tags]..remove(v)));

  /// Called by the view when the Quill document changes.
  void editorUpdated({
    required String deltaJson,
    required int plainTextLength,
  }) {
    emit(state.copyWith(content: deltaJson, contentChars: plainTextLength));
  }

  // ------------------ Cover upload ------------------

  Future<void> pickAndUploadCover() async {
    emit(state.copyWith(status: ArticleCreateStatus.pickingCover));
    try {
      final file = await FilePicker.pickFile(type: FileType.image);
      if (file == null) {
        emit(state.copyWith(status: ArticleCreateStatus.idle));
        return;
      }

      final bytes = await file.readAsBytes();
      final filename = file.name;

      if (_user == null) {
        emit(
          state.copyWith(
            status: ArticleCreateStatus.failure,
            errorMessage: 'You must be signed in to upload a cover.',
          ),
        );
        return;
      }

      // Use repo to mint an ID (no direct Firestore access here)
      final tempId = state.createdResourceId ?? _repo.newId();

      emit(state.copyWith(status: ArticleCreateStatus.uploadingCover));

      final downloadUrl = await _storage.uploadBytes(
        path: 'covers/${_user.email.toLowerCase()}/$tempId/$filename',
        bytes: bytes,
        contentType: _guessContentType(filename),
      );

      emit(
        state.copyWith(
          coverImageUrl: downloadUrl,
          createdResourceId: tempId,
          status: ArticleCreateStatus.idle,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: ArticleCreateStatus.failure,
          errorMessage: 'Cover upload failed: $e',
        ),
      );
    }
  }

  String _guessContentType(String name) {
    final n = name.toLowerCase();
    if (n.endsWith('.png')) return 'image/png';
    if (n.endsWith('.jpg') || n.endsWith('.jpeg')) return 'image/jpeg';
    if (n.endsWith('.webp')) return 'image/webp';
    if (n.endsWith('.gif')) return 'image/gif';
    return 'image/jpeg';
  }

  // ------------------ Submit ------------------

  Future<void> submit({bool publishNow = false}) async {
    if (!state.isFormValid) {
      emit(
        state.copyWith(
          errorMessage:
              'Please fix validation: title ≥ 3 chars,'
              ' content ≥ 20 chars, ≤ 6 tags.',
        ),
      );
      return;
    }

    if (_user == null) {
      emit(
        state.copyWith(
          errorMessage: 'You must be signed in to publish an article.',
        ),
      );
      return;
    }

    emit(state.copyWith(status: ArticleCreateStatus.submitting));
    try {
      final id = state.createdResourceId ?? _repo.newId();
      final explicitUid = _currentUid?.trim() ?? '';
      final profileId = _user.id.trim();
      final resolvedUid = explicitUid.isNotEmpty
          ? explicitUid
          : (profileId.isNotEmpty && !Resource.looksLikeEmail(profileId)
                ? profileId
                : null);
      final publicName = Resource.sanitizePublicContributorName(_user.name);

      final resource = Resource(
        id: id,
        rating: 0,
        lastEditBy: publicName ?? Resource.defaultPublicContributorLabel,
        lastEditDate: DateTime.now(),
        thumbnail: state.coverImageUrl,
        type: ResourceType.article,
        status: publishNow ? ResourceStatus.published : ResourceStatus.pending,
        name: state.title.trim(),
        description: state.description.trim().isEmpty
            ? null
            : state.description.trim(),
        content: state.content,
        tags: state.tags,
        coverImageUrl: state.coverImageUrl,
        authorUid: resolvedUid,
        authorName: publicName,
        authorPhoto: _user.picUrl,
      );

      await _repo.createArticle(resource: resource);

      emit(
        state.copyWith(
          status: ArticleCreateStatus.success,
          createdResourceId: id,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: ArticleCreateStatus.failure,
          errorMessage: 'Could not save article: $e',
        ),
      );
    }
  }
}
