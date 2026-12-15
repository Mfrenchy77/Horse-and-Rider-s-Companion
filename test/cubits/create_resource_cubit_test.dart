import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:database_repository/database_repository.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:form_inputs/form_inputs.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/cubit/create_resource_dialog_cubit.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/Utilities/link_metadata_service.dart';
import 'package:horseandriderscompanion/Utilities/resource_urls.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';

class MockResources extends Mock implements ResourcesRepository {}

class MockStorage extends Mock implements FirebaseStorage {}

void main() {
  setUpAll(() {
    registerFallbackValue(Uint8List(0));
  });

  late MockResources repo;
  late CreateResourceDialogCubit cubit;
  final user = RiderProfile(id: 'u', name: 'Rider', email: 'r@example.com');
  final skills = List.generate(
    3,
    (i) => Skill(
      id: 's$i',
      skillName: 'Skill $i',
      rider: true,
      position: i,
      lastEditBy: 'editor',
      lastEditDate: DateTime.utc(2025),
      category: i == 0 ? SkillCategory.Husbandry : SkillCategory.Mounted,
      difficulty: i == 0
          ? DifficultyState.Introductory
          : DifficultyState.Advanced,
      description: '',
      learningDescription: '',
      proficientDescription: '',
    ),
  );
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    registerFallbackValue(Resource(id: 'fallback'));
  });
  setUp(() {
    repo = MockResources();
    when(repo.newId).thenReturn('new-id');
    when(
      () => repo.createResourceWithServerTimestamps(
        resource: any(named: 'resource'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => repo.updateResource(resource: any(named: 'resource')),
    ).thenAnswer((_) async {});
    cubit = CreateResourceDialogCubit(
      isEdit: false,
      resource: null,
      skills: skills,
      usersProfile: user,
      resourcesRepository: repo,
      mediaStorage: CloudRepository(storage: MockStorage()),
    );
  });
  tearDown(() => cubit.close());

  test('an editor cannot recreate a resource deleted while open', () async {
    await cubit.close();
    cubit = CreateResourceDialogCubit(
      isEdit: true,
      resource: Resource(
        id: 'gone',
        name: 'Guide',
        type: ResourceType.link,
        url: 'https://example.com',
      ),
      skills: skills,
      usersProfile: user,
      resourcesRepository: repo,
      mediaStorage: CloudRepository(storage: MockStorage()),
    )..titleChanged('Late change');
    when(() => repo.updateResource(resource: any(named: 'resource'))).thenThrow(
      const RepositoryException(
        kind: RepositoryFailureKind.notFound,
        message: 'Missing document',
      ),
    );

    await cubit.editResource();

    expect(cubit.state.submitStatus, ResourceSubmitStatus.error);
    expect(cubit.state.error, 'This resource is no longer available.');
    verifyNever(
      () => repo.createResourceWithServerTimestamps(
        resource: any(named: 'resource'),
      ),
    );
  });

  test('rejects incomplete link and PDF forms', () async {
    await cubit.submit();
    expect(cubit.state.submitStatus, ResourceSubmitStatus.error);
    cubit.inputTypeChanged(ResourceInputType.pdf);
    await cubit.submit();
    expect(cubit.state.error, contains('PDF'));
    verifyZeroInteractions(repo);
  });
  test('saves valid links with author and selected skills', () async {
    cubit.emit(
      cubit.state.copyWith(
        title: 'Guide',
        url: const Url.dirty('https://example.com'),
        resourceSkills: [skills.first],
      ),
    );
    await cubit.submit();
    final saved =
        verify(
              () => repo.createResourceWithServerTimestamps(
                resource: captureAny(named: 'resource'),
              ),
            ).captured.single
            as Resource;
    expect(saved.id, 'new-id');
    expect(saved.url, 'https://example.com');
    expect(saved.skillTreeIds, ['s0']);
    expect(saved.authorUid, user.id);
    expect(saved.authorName, user.name);
    expect(saved.authorId, isNull);
    expect(saved.lastEditBy, user.name);
    expect(saved.publicContributorLabel, user.name);
    expect(cubit.state.submitStatus, ResourceSubmitStatus.success);
  });
  test('unwraps resolver hints and saves the original image URL', () async {
    const page = 'https://example.com/guide';
    const image = 'https://cdn.example.com/horse.jpg';
    final legacy = Uri.https('wsrv.nl', '/', {'url': image}).toString();
    final nested = Uri.https('wsrv.nl', '/', {'url': legacy}).toString();

    await http.runWithClient(
      () => cubit.getMetadata(page),
      () => MockClient((request) async {
        switch (request.url.path) {
          case '/previewMeta':
            return http.Response(
              jsonEncode({'title': 'Guide', 'image': legacy}),
              200,
            );
          case '/fetchReadable':
            return http.Response('{}', 200);
          case '/resolveImage':
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            expect(body['hint'], image);
            return http.Response(jsonEncode({'proxiedUrl': nested}), 200);
          default:
            fail('Unexpected endpoint: ${request.url}');
        }
      }),
    );

    expect(cubit.state.imageUrl, image);
    expect(cubit.state.title, 'Guide');
    cubit
      ..imageUrlChanged(nested)
      ..titleChanged('My guide')
      ..recommendationChanged('  Clear examples  ')
      ..linkTypeChanged(ResourceType.externalArticle)
      ..resourceSkillsChanged('s0')
      ..resourceSkillsChanged('s1');
    await cubit.submit();
    final saved =
        verify(
              () => repo.createResourceWithServerTimestamps(
                resource: captureAny(named: 'resource'),
              ),
            ).captured.single
            as Resource;
    expect(saved.thumbnail, image);
    expect(saved.name, 'My guide');
    expect(saved.description, 'Clear examples');
    expect(saved.skillTreeIds, ['s0', 's1']);
    expect(
      Resource.fromJson(saved.toJson()).type,
      ResourceType.externalArticle,
    );
    expect(saved.isArticle, isFalse);
  });

  test(
    'requires a valid link, title and a known skill before writing',
    () async {
      cubit
        ..emit(
          cubit.state.copyWith(
            title: 'Guide',
            url: const Url.dirty('https://example.com/guide'),
          ),
        )
        ..resourceSkillsChanged('unknown');
      await cubit.submit();
      expect(cubit.state.error, contains('at least one related skill'));

      cubit
        ..resourceSkillsChanged('s0')
        ..urlChanged('not a link');
      await cubit.submit();
      expect(cubit.state.error, contains('valid URL'));
      verifyZeroInteractions(repo);
    },
  );

  test(
    'a response for a previous URL cannot replace the current draft',
    () async {
      final response = Completer<http.Response>();
      await http.runWithClient(() async {
        final pending = cubit.getMetadata('https://example.com/old');
        cubit
          ..urlChanged('https://example.com/new')
          ..titleChanged('My new title')
          ..recommendationChanged('My recommendation');
        response.complete(http.Response('{"title":"Old title"}', 200));
        await pending;
      }, () => MockClient((_) => response.future));
      expect(cubit.state.url.value, 'https://example.com/new');
      expect(cubit.linkPreview.name, 'My new title');
      expect(cubit.linkPreview.description, 'My recommendation');
    },
  );

  test('reports write failures and allows error reset', () async {
    cubit.emit(
      cubit.state.copyWith(
        title: 'Guide',
        url: const Url.dirty('https://example.com'),
        resourceSkills: [skills.first],
      ),
    );
    when(
      () => repo.createResourceWithServerTimestamps(
        resource: any(named: 'resource'),
      ),
    ).thenAnswer((_) async => throw Exception('offline'));
    await cubit.submit();
    expect(cubit.state.isError, isTrue);
    expect(cubit.state.error, contains('offline'));
    cubit.clearError();
    expect(cubit.state.isError, isFalse);
    expect(cubit.state.error, isEmpty);
  });
  test('filters skills by category, difficulty and search', () {
    cubit.categoryFilterChanged(CategoryFilter.Husbandry);
    expect(cubit.state.filteredSkills?.map((s) => s?.id), ['s0']);
    cubit.difficultyFilterChanged(DifficultyFilter.Advanced);
    expect(cubit.state.filteredSkills, isEmpty);
    cubit.categoryFilterChanged(CategoryFilter.All);
    expect(cubit.state.filteredSkills, hasLength(2));
    expect(cubit.getSkillsForResource(ids: ['s1', 'missing']), [skills[1]]);
  });
  test('clearing a selected PDF clears both bytes and filename', () {
    cubit
      ..emit(
        cubit.state.copyWith(
          pdfBytes: Uint8List.fromList([1, 2]),
          pdfName: 'guide.pdf',
        ),
      )
      ..clearPickedPdf();
    expect(cubit.state.pdfBytes, isNull);
    expect(cubit.state.pdfName, isNull);
  });
  test(
    'editing a PDF preserves resource metadata and author identity',
    () async {
      await cubit.close();
      final original = Resource(
        id: 'pdf',
        url: 'https://example.com/guide.pdf',
        name: 'Guide',
        type: ResourceType.pdf,
        status: ResourceStatus.published,
        tags: ['health'],
        authorId: user.email,
        createdAt: DateTime.utc(2025),
      );
      cubit = CreateResourceDialogCubit(
        isEdit: true,
        resource: original,
        skills: skills,
        usersProfile: user,
        resourcesRepository: repo,
        mediaStorage: CloudRepository(storage: MockStorage()),
      )..titleChanged('Updated');
      await cubit.editResource();
      final saved =
          verify(
                () => repo.updateResource(
                  resource: captureAny(named: 'resource'),
                ),
              ).captured.single
              as Resource;
      expect(saved.id, 'pdf');
      expect(saved.name, 'Updated');
      expect(saved.type, ResourceType.pdf);
      expect(saved.tags, ['health']);
      expect(saved.createdAt, original.createdAt);
      expect(saved.authorUid, user.id);
      expect(saved.authorName, user.name);
      expect(saved.lastEditBy, user.name);
    },
  );

  group('Smart Resource Sharing', () {
    const elizaUrl =
        'https://elizasydnordressage.com/project/shoulder-in-course/';
    const elizaImage =
        'https://elizasydnordressage.com/wp-content/uploads/2023/05/'
        'ElizaShoulderIn_lores.jpg';
    const elizaMeta = LinkMetadataResult(
      url: elizaUrl,
      canonicalUrl: elizaUrl,
      title: 'Shoulder-In Course - Eliza Sydnor Dressage',
      description:
          'This course explains the shoulder-in, the aids for asking for '
          'this movement, and common errors made when doing a shoulder-in.',
      imageUrl: elizaImage,
      siteName: 'Eliza Sydnor Dressage',
      resourceType: ResourceType.externalArticle,
    );

    test('normalizes scheme-less domain URLs, rejects invalid strings, and '
        'suppresses duplicate metadata fetches', () async {
      await cubit.close();
      var calls = 0;
      final service = _FakeMetadataService((url) async {
        calls++;
        return elizaMeta;
      });
      cubit = CreateResourceDialogCubit(
        isEdit: false,
        resource: null,
        skills: skills,
        usersProfile: user,
        resourcesRepository: repo,
        linkMetadataService: service,
      );

      await cubit.getMetadata('wrong');
      expect(calls, 0);
      expect(cubit.state.urlFetchedStatus, UrlFetchedStatus.error);
      expect(cubit.state.error, 'Invalid URL');

      await cubit.getMetadata(
        'elizasydnordressage.com/project/shoulder-in-course/',
      );
      expect(calls, 1);
      expect(cubit.state.canonicalUrl, elizaUrl);
      expect(cubit.state.urlFetchedStatus, UrlFetchedStatus.fetched);
      expect(cubit.state.title, elizaMeta.title);
      expect(cubit.state.description, elizaMeta.description);
      expect(cubit.state.imageUrl, elizaImage);
      expect(cubit.state.sourceName, 'Eliza Sydnor Dressage');
      expect(cubit.state.linkType, ResourceType.externalArticle);

      // Same normalized URL should not trigger a duplicate fetch unless forced
      await cubit.getMetadata(elizaUrl);
      expect(calls, 1);

      await cubit.retryMetadata();
      expect(calls, 2);
    });

    test(
      'preserves manually edited title, description, image, source, and type '
      'when delayed metadata arrives',
      () async {
        await cubit.close();
        final completer = Completer<LinkMetadataResult?>();
        final service = _FakeMetadataService((_) => completer.future);
        cubit = CreateResourceDialogCubit(
          isEdit: false,
          resource: null,
          skills: skills,
          usersProfile: user,
          resourcesRepository: repo,
          linkMetadataService: service,
        );

        final pending = cubit.getMetadata(elizaUrl);
        expect(cubit.state.urlFetchedStatus, UrlFetchedStatus.fetching);

        cubit
          ..titleChanged('My Custom Title')
          ..descriptionChanged('Custom summary notes')
          ..sourceNameChanged('Custom Blog')
          ..imageUrlChanged('https://cdn.example.com/custom.jpg')
          ..linkTypeChanged(ResourceType.video);

        completer.complete(elizaMeta);
        await pending;

        expect(cubit.state.title, 'My Custom Title');
        expect(cubit.state.description, 'Custom summary notes');
        expect(cubit.state.sourceName, 'Custom Blog');
        expect(cubit.state.imageUrl, 'https://cdn.example.com/custom.jpg');
        expect(cubit.state.linkType, ResourceType.video);
      },
    );

    test('ignores stale metadata when URL changes rapidly', () async {
      await cubit.close();
      final slowFirst = Completer<LinkMetadataResult?>();
      final fastSecond = Completer<LinkMetadataResult?>();
      var call = 0;
      final service = _FakeMetadataService((url) {
        call++;
        return call == 1 ? slowFirst.future : fastSecond.future;
      });
      cubit = CreateResourceDialogCubit(
        isEdit: false,
        resource: null,
        skills: skills,
        usersProfile: user,
        resourcesRepository: repo,
        linkMetadataService: service,
      );

      final firstFuture = cubit.getMetadata('https://first.example.com/a');
      final secondFuture = cubit.getMetadata(elizaUrl);

      fastSecond.complete(elizaMeta);
      await secondFuture;
      expect(cubit.state.title, elizaMeta.title);

      slowFirst.complete(
        const LinkMetadataResult(
          url: 'https://first.example.com/a',
          title: 'Stale First Title',
          siteName: 'First',
        ),
      );
      await firstFuture;

      expect(cubit.state.title, elizaMeta.title);
      expect(cubit.state.sourceName, 'Eliza Sydnor Dressage');
    });

    test(
      'handles timeout and restricted site gracefully and allows retry',
      () async {
        await cubit.close();
        var attempt = 0;
        final service = _FakeMetadataService((url) async {
          attempt++;
          if (attempt == 1) {
            throw TimeoutException('timed out');
          }
          if (attempt == 2) {
            throw const LinkMetadataFetchException(
              LinkMetadataFailureReason.restricted,
              'Blocked by challenge',
            );
          }
          return elizaMeta;
        });
        cubit = CreateResourceDialogCubit(
          isEdit: false,
          resource: null,
          skills: skills,
          usersProfile: user,
          resourcesRepository: repo,
          linkMetadataService: service,
        );

        await cubit.getMetadata(elizaUrl);
        expect(cubit.state.urlFetchedStatus, UrlFetchedStatus.manual);
        expect(cubit.state.canRetryMetadata, isTrue);

        await cubit.retryMetadata();
        expect(cubit.state.urlFetchedStatus, UrlFetchedStatus.manual);
        expect(cubit.state.metadataStatusMessage, 'Blocked by challenge');

        await cubit.retryMetadata();
        expect(cubit.state.urlFetchedStatus, UrlFetchedStatus.fetched);
        expect(cubit.state.title, elizaMeta.title);
      },
    );

    test('removeThumbnail clears and prevents metadata overwrite', () async {
      await cubit.close();
      final service = _FakeMetadataService((_) async => elizaMeta);
      cubit = CreateResourceDialogCubit(
        isEdit: false,
        resource: null,
        skills: skills,
        usersProfile: user,
        resourcesRepository: repo,
        linkMetadataService: service,
      );

      await cubit.getMetadata(elizaUrl);
      expect(cubit.state.imageUrl, elizaImage);

      cubit.removeThumbnail();
      expect(cubit.state.imageUrl, isEmpty);

      await cubit.retryMetadata();
      expect(cubit.state.imageUrl, isEmpty);
    });

    test(
      'loads active Skill Tree V2 skills when legacy skills are empty and '
      'suggests matching shoulder-in skills without auto-selecting them',
      () async {
        await cubit.close();
        final v2Store = await const AssetCurriculumV2Loader()
            .loadInMemoryStore();
        final v2Repo = SkillTreeV2Repository(store: v2Store);
        final service = _FakeMetadataService((_) async => elizaMeta);

        cubit = CreateResourceDialogCubit(
          isEdit: false,
          resource: null,
          skills: const [],
          usersProfile: user,
          resourcesRepository: repo,
          skillTreeV2Repository: v2Repo,
          linkMetadataService: service,
        );

        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(cubit.state.skillsStatus, SkillsCatalogStatus.loaded);
        expect(cubit.state.skills.length, greaterThanOrEqualTo(72));

        await cubit.getMetadata(elizaUrl);
        expect(
          cubit.state.suggestedSkills.map((s) => s.id),
          contains('rider.mounted.shoulder_in'),
        );
        // Suggestion is opt-in until the user explicitly selects it
        expect(cubit.state.resource?.skillTreeIds ?? const [], isEmpty);

        cubit.selectSuggestedSkill('rider.mounted.shoulder_in');
        expect(
          cubit.state.resource?.skillTreeIds,
          contains('rider.mounted.shoulder_in'),
        );

        await cubit.submit();
        final saved =
            verify(
                  () => repo.createResourceWithServerTimestamps(
                    resource: captureAny(named: 'resource'),
                  ),
                ).captured.single
                as Resource;
        expect(saved.skillTreeIds, ['rider.mounted.shoulder_in']);
        expect(saved.sourceName, 'Eliza Sydnor Dressage');
        expect(saved.description, elizaMeta.description);
        expect(saved.type, ResourceType.externalArticle);
        expect(saved.authorUid, user.id);
        expect(saved.authorId, isNull);
        expect(saved.authorName, user.name);
        expect(saved.lastEditBy, user.name);
      },
    );

    test(
      'validates thumbnail URLs, rejects non-image uploads, and uploads valid '
      'thumbnails under UID-scoped storage while editing preserves records',
      () async {
        await cubit.close();
        final mediaStorage = _MockMediaStorage();
        when(
          () => mediaStorage.uploadBytes(
            path: any(named: 'path'),
            bytes: any(named: 'bytes'),
            contentType: any(named: 'contentType'),
            onProgress: any(named: 'onProgress'),
          ),
        ).thenAnswer(
          (_) async =>
              'https://firebasestorage.googleapis.com/v0/b/app/o/thumb.gif',
        );

        var pickAttempt = 0;
        final validGif = Uint8List.fromList([
          0x47, 0x49, 0x46, 0x38, 0x39, 0x61, // GIF89a header
          0x01, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x3B,
        ]);

        final existing = Resource(
          id: '8P1lQH1CnAXU4umLzLnC',
          name: 'Shoulder-In Course',
          url: elizaUrl,
          type: ResourceType.link,
          status: ResourceStatus.published,
          authorId: user.email,
          lastEditBy: user.email,
          authorName: user.name,
          rating: 5,
          numberOfRates: 2,
          comments: [
            Comment.fromMap({
              'id': 'c1',
              'comment': 'Great drill',
              'rating': 1,
              'date': DateTime.utc(2026),
              'userId': 'u1',
              'user': user.toMap(),
            }),
          ],
          usersWhoRated: [BaseListItem(id: 'u', isSelected: true)],
          skillTreeIds: ['s0'],
          createdAt: DateTime.utc(2025, 11, 28),
        );

        cubit = CreateResourceDialogCubit(
          isEdit: true,
          resource: existing,
          skills: skills,
          usersProfile: user,
          currentUid: 'uid-matt-123',
          resourcesRepository: repo,
          mediaStorage: mediaStorage,
          thumbnailPicker: () async {
            pickAttempt++;
            if (pickAttempt == 1) {
              return (
                name: 'bad.svg',
                bytes: Uint8List.fromList('<svg/>'.codeUnits),
              );
            }
            return (name: 'Shoulder In.gif', bytes: validGif);
          },
        )..imageUrlChanged('javascript:alert(1)');
        expect(cubit.state.imageUrlError, isNotEmpty);
        await cubit.editResource();
        verifyNever(
          () => repo.updateResource(resource: any(named: 'resource')),
        );

        // Reject invalid SVG upload
        await cubit.pickThumbnailImage();
        expect(cubit.state.thumbnailError, isNotEmpty);
        expect(cubit.state.pickedThumbnailBytes, isNull);

        // Accept valid GIF upload without uploading until user saves
        await cubit.pickThumbnailImage();
        expect(cubit.state.thumbnailError, isEmpty);
        expect(cubit.state.imageUrlError, isEmpty);
        expect(cubit.state.pickedThumbnailName, 'Shoulder_In.gif');
        verifyZeroInteractions(mediaStorage);

        await cubit.editResource();
        verify(
          () => mediaStorage.uploadBytes(
            path:
                'resources/thumbnails/uid-matt-123/8P1lQH1CnAXU4umLzLnC/'
                'Shoulder_In.gif',
            bytes: validGif,
            contentType: 'image/gif',
            onProgress: any(named: 'onProgress'),
          ),
        ).called(1);

        final saved =
            verify(
                  () => repo.updateResource(
                    resource: captureAny(named: 'resource'),
                  ),
                ).captured.single
                as Resource;
        expect(
          saved.thumbnail,
          'https://firebasestorage.googleapis.com/v0/b/app/o/thumb.gif',
        );
        expect(saved.authorUid, 'uid-matt-123');
        expect(saved.authorName, user.name);
        expect(saved.lastEditBy, user.name);
        expect(saved.createdAt, existing.createdAt);
        expect(saved.comments?.single.comment, 'Great drill');
        expect(saved.rating, 5);
        expect(saved.numberOfRates, 2);
        expect(saved.skillTreeIds, ['s0']);

        // Removing thumbnail explicitly clears it on save
        cubit.removeThumbnail();
        await cubit.editResource();
        final cleared =
            verify(
                  () => repo.updateResource(
                    resource: captureAny(named: 'resource'),
                  ),
                ).captured.last
                as Resource;
        expect(cleared.thumbnail, isNull);
      },
    );

    test(
      'provides immediate partial preview, candidate image selection, '
      'URL-derived title suggestion, and Web Share prefill support',
      () async {
      expect(
        suggestedTitleFromUrl(
          'https://www.horseandhound.co.uk/dressage/how-to-ride-half-pass-40409',
        ),
        'How To Ride Half Pass',
      );
      expect(
        suggestedTitleFromUrl('https://www.youtube.com/watch?v=r4eZ2UKPLvs'),
        isEmpty,
      );

      final prefill = extractSharedResourcePrefill({
        'title': 'Shoulder-In Course',
        'text':
            'Great dressage notes '
            'https://elizasydnordressage.com/project/shoulder-in-course/',
      });
      expect(
        prefill.url,
        'https://elizasydnordressage.com/project/shoulder-in-course/',
      );
      expect(prefill.title, 'Shoulder-In Course');
      expect(prefill.description, 'Great dressage notes');

      await cubit.close();
      final completer = Completer<LinkMetadataResult?>();
      final service = _FakeMetadataService((_) => completer.future);
      cubit = CreateResourceDialogCubit(
        isEdit: false,
        resource: null,
        skills: skills,
        usersProfile: user,
        resourcesRepository: repo,
        linkMetadataService: service,
      );

      final pending = cubit.getMetadata('https://youtu.be/znawaCZDwTs');
      expect(cubit.state.urlFetchedStatus, UrlFetchedStatus.fetching);
      expect(cubit.state.sourceName, 'youtu.be');
      expect(cubit.state.linkType, ResourceType.video);

      completer.complete(
        const LinkMetadataResult(
          url: 'https://youtu.be/znawaCZDwTs',
          canonicalUrl: 'https://www.youtube.com/watch?v=znawaCZDwTs',
          title: 'Masters Dressage',
          siteName: 'YouTube',
          imageUrl: 'https://i.ytimg.com/vi/znawaCZDwTs/hqdefault.jpg',
          candidateImages: [
            'https://i.ytimg.com/vi/znawaCZDwTs/hqdefault.jpg',
            'https://i.ytimg.com/vi/znawaCZDwTs/mqdefault.jpg',
          ],
          resourceType: ResourceType.video,
          metadataSource: 'oembed',
        ),
      );
      await pending;

      expect(cubit.state.sourceName, 'YouTube');
      expect(cubit.state.metadataSource, 'oembed');
      expect(cubit.state.imageOrigin, ResourceImageOrigin.publisher);
      expect(cubit.state.candidateImages, hasLength(2));

      cubit.selectCandidateImage(
        'https://i.ytimg.com/vi/znawaCZDwTs/mqdefault.jpg',
      );
      expect(
        cubit.state.imageUrl,
        'https://i.ytimg.com/vi/znawaCZDwTs/mqdefault.jpg',
      );
      expect(cubit.state.imageOrigin, ResourceImageOrigin.publisher);

      final manualService = _FakeMetadataService(
        (_) async => throw const LinkMetadataFetchException(
          LinkMetadataFailureReason.restricted,
          'Restricted',
        ),
      );
      final manualCubit = CreateResourceDialogCubit(
        isEdit: false,
        resource: null,
        skills: skills,
        usersProfile: user,
        resourcesRepository: repo,
        linkMetadataService: manualService,
      );
      addTearDown(manualCubit.close);
      await manualCubit.getMetadata(elizaUrl);
      expect(manualCubit.state.urlFetchedStatus, UrlFetchedStatus.manual);
      expect(manualCubit.state.suggestedTitle, 'Shoulder In Course');
      manualCubit.applySuggestedTitle();
      expect(manualCubit.state.title, 'Shoulder In Course');
    });

    test(
      'accepts Iframely secondary fallback previews, fills missing thumbnail '
      'from secondary without overwriting manual edits, and preserves existing '
      'Resource records on edit',
      () async {
        const fbUrl = 'https://www.facebook.com/TamarackHillFarm/posts/123';
        const fbPhoto = 'https://scontent.fbcdn.example/tamarack-post.jpg';
        final service = _FakeMetadataService(
          (url) async => LinkMetadataResult(
            url: url,
            canonicalUrl: url,
            title: 'Tamarack Hill Farm on Facebook',
            description: 'Balanced cavaletti progressions for young horses.',
            imageUrl: fbPhoto,
            candidateImages: const [fbPhoto],
            imageValidated: false,
            siteName: 'Facebook',
            resourceType: ResourceType.link,
            metadataSource: 'secondary:iframely',
          ),
        );

        await cubit.close();
        cubit = CreateResourceDialogCubit(
          isEdit: false,
          resource: null,
          skills: skills,
          usersProfile: user,
          resourcesRepository: repo,
          linkMetadataService: service,
        )..titleChanged('User Kept Custom Title');

        await cubit.getMetadata(fbUrl);
        expect(cubit.state.urlFetchedStatus, UrlFetchedStatus.fetched);
        expect(cubit.state.title, 'User Kept Custom Title');
        expect(
          cubit.state.description,
          'Balanced cavaletti progressions for young horses.',
        );
        expect(cubit.state.imageUrl, fbPhoto);
        expect(cubit.state.metadataSource, 'secondary:iframely');
        expect(cubit.state.sourceName, 'Facebook');

        // Edit mode preserves existing Resource title/thumbnail even if edited
        final existing = Resource(
          id: 'r-fb',
          name: 'Saved Facebook Post',
          url: fbUrl,
          description: 'Original description',
          thumbnail: fbPhoto,
          sourceName: 'Facebook',
          type: ResourceType.link,
          skillTreeIds: ['s0'],
          authorUid: user.id,
          authorName: user.name,
          lastEditBy: user.name,
        );
        final editCubit = CreateResourceDialogCubit(
          isEdit: true,
          resource: existing,
          skills: skills,
          usersProfile: user,
          resourcesRepository: repo,
          linkMetadataService: service,
        );
        addTearDown(editCubit.close);
        await editCubit.editResource();
        final updated =
            verify(
                  () => repo.updateResource(
                    resource: captureAny(named: 'resource'),
                  ),
                ).captured.single
                as Resource;
        expect(updated.id, 'r-fb');
        expect(updated.name, 'Saved Facebook Post');
        expect(updated.thumbnail, fbPhoto);
      },
    );

    test(
      'refreshes skill recommendations locally with debouncing on title/desc '
      'edits without extra metadata calls, and Refresh Metadata updates '
      'recommendations while preserving existing Edit Resource fields & skills',
      () async {
        await cubit.close();
        final v2Store = await const AssetCurriculumV2Loader()
            .loadInMemoryStore();
        final v2Repo = SkillTreeV2Repository(store: v2Store);
        var metadataCallCount = 0;
        final service = _FakeMetadataService((url) async {
          metadataCallCount++;
          return LinkMetadataResult(
            url: url,
            canonicalUrl: url,
            title: 'Trailer Loading Step by Step',
            description: 'Teach a nervous horse to load into a trailer calmly.',
            siteName: 'Equine School',
            imageUrl: '',
            metadataSource: 'secondary:iframely',
          );
        });

        // 1. Quick Share debounced local refresh on title/description edits
        final quickCubit = CreateResourceDialogCubit(
          isEdit: false,
          resource: null,
          skills: const [],
          usersProfile: user,
          resourcesRepository: repo,
          skillTreeV2Repository: v2Repo,
          linkMetadataService: service,
          suggestionDebounceDuration: const Duration(milliseconds: 60),
        );
        addTearDown(quickCubit.close);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(quickCubit.state.skillsStatus, SkillsCatalogStatus.loaded);
        expect(quickCubit.state.suggestedSkills, isEmpty);

        quickCubit
          ..titleChanged('Leg Yield')
          ..titleChanged('Leg-Yielding Exercises')
          ..descriptionChanged('Moving sideways and forward smoothly.');
        expect(metadataCallCount, 0);

        await Future<void>.delayed(const Duration(milliseconds: 90));
        expect(metadataCallCount, 0);
        expect(
          quickCubit.state.suggestedSkills.map((s) => s.id),
          containsAll(['rider.mounted.leg_yield', 'horse.mounted.leg_yield']),
        );

        // Selecting a recommendation moves it out of suggestions and preserves
        // manual edits while Cancel leaves repository untouched.
        quickCubit.selectSuggestedSkill('rider.mounted.leg_yield');
        expect(quickCubit.state.resource?.skillTreeIds, [
          'rider.mounted.leg_yield',
        ]);
        expect(
          quickCubit.state.suggestedSkills.map((s) => s.id),
          isNot(contains('rider.mounted.leg_yield')),
        );
        verifyNever(
          () => repo.createResourceWithServerTimestamps(
            resource: any(named: 'resource'),
          ),
        );

        // 2. Edit Resource: Refresh Metadata updates recommendations from
        // fetched metadata without erasing user title/description or existing
        // selected skills.
        final existing = Resource(
          id: 'res-edit-1',
          name: 'Saved Clinic Notes',
          url: 'https://example.com/posts/clinic-1',
          description: 'User kept description notes.',
          type: ResourceType.externalArticle,
          skillTreeIds: ['rider.mounted.shoulder_in'],
          authorUid: user.id,
          authorName: user.name,
          lastEditBy: user.name,
        );
        final editCubit = CreateResourceDialogCubit(
          isEdit: true,
          resource: existing,
          skills: const [],
          usersProfile: user,
          resourcesRepository: repo,
          skillTreeV2Repository: v2Repo,
          linkMetadataService: service,
          suggestionDebounceDuration: const Duration(milliseconds: 40),
        );
        addTearDown(editCubit.close);
        await Future<void>.delayed(const Duration(milliseconds: 50));

        await editCubit.retryMetadata();
        expect(metadataCallCount, 1);
        expect(editCubit.state.title, 'Saved Clinic Notes');
        expect(editCubit.state.description, 'User kept description notes.');
        expect(editCubit.state.resource?.skillTreeIds, [
          'rider.mounted.shoulder_in',
        ]);
        expect(
          editCubit.state.suggestedSkills.map((s) => s.id),
          containsAll([
            'rider.in_hand.trailer_loading',
            'horse.in_hand.trailer_loading',
          ]),
        );
      },
    );
  });
}

class _MockMediaStorage extends Mock implements MediaStorageRepository {}

class _FakeMetadataService implements LinkMetadataService {
  _FakeMetadataService(this._handler);

  final Future<LinkMetadataResult?> Function(String url) _handler;

  @override
  Future<LinkMetadataResult?> fetchMetadata(
    String url, {
    bool forceRefresh = false,
  }) => _handler(url);

  @override
  Future<String?> resolveImage(String pageUrl, {String? imageHint}) async =>
      imageHint;
}
