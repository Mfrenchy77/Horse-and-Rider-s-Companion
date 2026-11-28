// ignore_for_file: lines_longer_than_80_chars

import 'dart:async';

import 'package:authentication_repository/authentication_repository.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/CommonWidgets/smart_image.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_admin_page.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_image_contribution_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_media.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_sha256.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_suggestion_dialog.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';
import 'package:image_picker/image_picker.dart';

import '../support/app_test_harness.dart';

Uint8List _pngWithSize(int width, int height) {
  final out = Uint8List(24)
    ..setRange(0, 8, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    ..setRange(8, 12, [0x00, 0x00, 0x00, 0x0D])
    ..setRange(12, 16, [0x49, 0x48, 0x44, 0x52]); // IHDR
  ByteData.sublistView(out, 16, 24)
    ..setUint32(0, width)
    ..setUint32(4, height);
  return out;
}

Uint8List _jpegWithSize(int width, int height, {int sofMarker = 0xC0}) {
  return Uint8List.fromList([
    0xFF, 0xD8, // SOI
    0xFF, 0xE0, 0x00, 0x04, 0x00, 0x00, // APP0 segment
    0xFF, sofMarker, 0x00, 0x0B, 0x08,
    (height >> 8) & 0xFF,
    height & 0xFF,
    (width >> 8) & 0xFF,
    width & 0xFF,
    0x03, 0x01, 0x22, 0x00, 0x02, 0x11, 0x01,
    0xFF, 0xD9, // EOI
  ]);
}

Uint8List _webpVp8WithSize(int width, int height) {
  return Uint8List.fromList([
    0x52, 0x49, 0x46, 0x46, 0x16, 0x00, 0x00, 0x00, // RIFF
    0x57, 0x45, 0x42, 0x50, // WEBP
    0x56, 0x50, 0x38, 0x20, // 'VP8 '
    0x0A, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00,
    0x9D, 0x01, 0x2A, // sync code
    width & 0xFF, (width >> 8) & 0x3F,
    height & 0xFF, (height >> 8) & 0x3F,
  ]);
}

Uint8List _webpVp8lWithSize(int width, int height) {
  final packed = (width - 1) | ((height - 1) << 14);
  return Uint8List.fromList([
    0x52, 0x49, 0x46, 0x46, 0x18, 0x00, 0x00, 0x00, // RIFF
    0x57, 0x45, 0x42, 0x50, // WEBP
    0x56, 0x50, 0x38, 0x4C, // 'VP8L'
    0x09, 0x00, 0x00, 0x00,
    0x2F, // signature
    packed & 0xFF,
    (packed >> 8) & 0xFF,
    (packed >> 16) & 0xFF,
    (packed >> 24) & 0xFF,
    0x00, 0x00, 0x00, 0x00, 0x00,
  ]);
}

Uint8List _webpVp8xWithSize(int width, int height) {
  final w = width - 1;
  final h = height - 1;
  return Uint8List.fromList([
    0x52, 0x49, 0x46, 0x46, 0x16, 0x00, 0x00, 0x00, // RIFF
    0x57, 0x45, 0x42, 0x50, // WEBP
    0x56, 0x50, 0x38, 0x58, // 'VP8X'
    0x0A, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00,
    w & 0xFF,
    (w >> 8) & 0xFF,
    (w >> 16) & 0xFF,
    h & 0xFF,
    (h >> 8) & 0xFF,
    (h >> 16) & 0xFF,
  ]);
}

class _ControlledMediaStorage implements MediaStorageRepository {
  Completer<String>? pendingUpload;
  void Function(double progress)? latestOnProgress;
  bool failNextUpload = false;
  int uploadCalls = 0;
  final List<String> deletedUrls = [];

  @override
  Future<String?> addRiderPhoto({
    required XFile? file,
    required String riderId,
  }) async => null;

  @override
  Future<String?> addHorsePhoto({
    required XFile? file,
    required String horseId,
  }) async => null;

  @override
  Future<String> uploadBytes({
    required String path,
    required Uint8List bytes,
    String? contentType,
    void Function(double progress)? onProgress,
  }) async {
    uploadCalls++;
    latestOnProgress = onProgress;
    onProgress?.call(0);
    if (failNextUpload) {
      failNextUpload = false;
      throw StateError('Simulated upload failure');
    }
    if (pendingUpload != null) {
      return pendingUpload!.future;
    }
    onProgress?.call(1);
    return 'https://firebasestorage.googleapis.com/v0/b/demo/o/${Uri.encodeComponent(path)}?alt=media&token=t$uploadCalls';
  }

  @override
  Future<void> deleteByUrl(String url) async {
    deletedUrls.add(url);
  }
}

class _CountingDictionaryRepo extends DictionaryRepository {
  _CountingDictionaryRepo(this.entries);

  final List<DictionaryEntry> entries;
  int callCount = 0;
  final List<Map<String, dynamic>> payloads = [];
  Completer<void>? pendingSubmit;
  int preCallSyncBlockMs = 0;
  bool throwOnCall = false;
  VoidCallback? onCallEntered;

  @override
  Future<List<DictionaryEntry>> load() async => entries;

  @override
  Future<void> call(String function, Map<String, dynamic> data) async {
    onCallEntered?.call();
    if (preCallSyncBlockMs > 0) {
      final sw = Stopwatch()..start();
      while (sw.elapsedMilliseconds < preCallSyncBlockMs) {}
    }
    callCount++;
    payloads.add(data);
    if (throwOnCall) {
      throw StateError('Simulated submission error');
    }
    if (pendingSubmit != null) {
      await pendingSubmit!.future;
    }
  }
}

class _CountingAdminStore extends InMemoryDictionaryStore {
  _CountingAdminStore({
    super.publishedEntries,
    super.suggestions,
  });

  int loadSuggestionsCount = 0;

  @override
  Future<List<Map<String, dynamic>>> loadSuggestions({int limit = 100}) {
    loadSuggestionsCount++;
    return super.loadSuggestions(limit: limit);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<DictionaryEntry> seedEntries;
  late AppTestHarness harness;

  setUp(() async {
    DictionaryImageProcessor.clearCache();
    DictionaryRepository.invalidateCache();
    seedEntries = await DictionaryRepository.cachedEntries();
    harness = await AppTestHarness.create();
    harness.cubit.emit(
      harness.cubit.state.copyWith(
        isGuest: false,
        usersProfile: RiderProfile(
          id: 'uid-contrib',
          email: 'rider@example.com',
          name: 'Rider',
        ),
        user: const User(
          id: 'uid-contrib',
          email: 'rider@example.com',
          name: 'Rider',
          isGuest: false,
          emailVerified: true,
        ),
      ),
    );
  });

  tearDown(() => harness.close());

  Widget wrap(Widget child) => BlocProvider<AppCubit>.value(
    value: harness.cubit,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: mainThemeDark,
      home: child,
    ),
  );

  group('DictionaryImageProcessor performance optimizations', () {
    test(
      'reads PNG, JPEG (baseline & progressive), and WebP dimensions without decoding',
      () {
        expect(
          DictionaryImageProcessor.readDimensions(
            _pngWithSize(1280, 720),
            'image/png',
          ),
          (width: 1280, height: 720),
        );
        expect(
          DictionaryImageProcessor.readDimensions(
            _pngWithSize(4000, 3000),
            'image/png',
          ),
          (width: 4000, height: 3000),
        );
        expect(
          DictionaryImageProcessor.readDimensions(
            _jpegWithSize(1600, 900),
            'image/jpeg',
          ),
          (width: 1600, height: 900),
        );
        expect(
          DictionaryImageProcessor.readDimensions(
            _jpegWithSize(3200, 2400, sofMarker: 0xC2),
            'image/jpeg',
          ),
          (width: 3200, height: 2400),
        );
        expect(
          DictionaryImageProcessor.readDimensions(
            _webpVp8WithSize(1024, 768),
            'image/webp',
          ),
          (width: 1024, height: 768),
        );
        expect(
          DictionaryImageProcessor.readDimensions(
            _webpVp8lWithSize(1440, 1080),
            'image/webp',
          ),
          (width: 1440, height: 1080),
        );
        expect(
          DictionaryImageProcessor.readDimensions(
            _webpVp8xWithSize(2048, 1536),
            'image/webp',
          ),
          (width: 2048, height: 1536),
        );
        expect(
          DictionaryImageProcessor.readDimensions(
            Uint8List.fromList([0x89, 0x50, 0x4E, 0x47]),
            'image/png',
          ),
          isNull,
        );
      },
    );

    test(
      'skips decoding when <= maxDimension and caches repeated processing by hash',
      () async {
        final png = _pngWithSize(1600, 1200);
        final first = await DictionaryImageProcessor.process(
          bytes: png,
          fileName: 'Half Halt.png',
          precomputedRawHash: 'hash-1600x1200',
        );
        expect(first.wasResized, isFalse);
        expect(first.sha256, 'hash-1600x1200');
        expect(first.contentType, 'image/png');

        final second = await DictionaryImageProcessor.process(
          bytes: png,
          fileName: 'Half Halt.png',
          precomputedRawHash: 'hash-1600x1200',
        );
        expect(identical(first, second), isTrue);
      },
    );
  });

  group('DictionaryImageContributionDialog responsiveness & rebuild isolation', () {
    testWidgets(
      'upload progress updates progress bar without rebuilding dialog or using full-res thumbnails',
      (tester) async {
        final storage = _ControlledMediaStorage()
          ..pendingUpload = Completer<String>();
        final canter = DictionaryRepository.resolve(seedEntries, 'canter')!;
        final repo = _CountingDictionaryRepo([canter]);

        await tester.pumpWidget(
          wrap(
            Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      showDialog<void>(
                        context: context,
                        builder: (_) => DictionaryImageContributionDialog(
                          repository: repo,
                          entry: canter,
                          mediaStorage: storage,
                          pickImages: () async => [
                            (
                              name: 'canter_frame.jpg',
                              bytes: _jpegWithSize(1600, 900),
                            ),
                          ],
                        ),
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const Key('dictionaryPickCommunityImagesButton')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));
        await tester.pump(const Duration(milliseconds: 20));

        expect(
          find.byKey(const Key('communityPendingImage_0')),
          findsOneWidget,
        );
        expect(storage.latestOnProgress, isNotNull);

        // Verify thumbnail uses a bounded ResizeImage rather than full-res MemoryImage.
        final thumbnailWidget = tester.widget<Image>(
          find.byKey(const Key('communityImageThumbnail_0')),
        );
        expect(thumbnailWidget.image, isA<ResizeImage>());
        final resizedProvider = thumbnailWidget.image as ResizeImage;
        expect(resizedProvider.width, lessThanOrEqualTo(180));

        // Check that rapid upload progress updates leave unrelated form fields
        // and card Elements untouched without parent rebuilds.
        final noteFinder = find.byKey(const Key('imageContributionNoteField'));
        final noteRenderBefore = tester.renderObject(noteFinder);
        final cardElementBefore = tester.element(
          find.byKey(const Key('communityPendingImage_0')),
        );

        // Emit 30 rapid upload progress updates (< 60ms apart).
        for (var i = 1; i <= 30; i++) {
          storage.latestOnProgress!(i / 30);
        }
        await tester.pump();

        expect(find.text('Uploading 100%'), findsOneWidget);
        expect(tester.renderObject(noteFinder), same(noteRenderBefore));
        expect(
          tester.element(find.byKey(const Key('communityPendingImage_0'))),
          same(cardElementBefore),
        );

        // Unrelated AppCubit emission does not clear form state or crash.
        harness.cubit.emit(harness.cubit.state.copyWith(index: 2));
        await tester.pump();
        expect(
          tester.widget<TextFormField>(noteFinder).controller!.text,
          isEmpty,
        );

        storage.pendingUpload!.complete(
          'https://firebasestorage.googleapis.com/v0/b/demo/o/dictionary_submissions%2Fuid-contrib%2Fsub%2Fcanter_frame.jpg?alt=media&token=ok',
        );
        await tester.pumpAndSettle();
        expect(find.text('Uploaded and ready for review'), findsOneWidget);
      },
    );

    testWidgets('retrying a failed upload does not reprocess the image', (
      tester,
    ) async {
      final storage = _ControlledMediaStorage()..failNextUpload = true;
      final canter = DictionaryRepository.resolve(seedEntries, 'canter')!;
      final repo = _CountingDictionaryRepo([canter]);
      var processCalls = 0;

      await tester.pumpWidget(
        wrap(
          DictionaryImageContributionDialog(
            repository: repo,
            entry: canter,
            mediaStorage: storage,
            pickImages: () async => [
              (name: 'lead.png', bytes: _pngWithSize(1400, 900)),
            ],
            processImage: ({required bytes, required fileName}) async {
              processCalls++;
              return DictionaryImageProcessor.process(
                bytes: bytes,
                fileName: fileName,
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('dictionaryPickCommunityImagesButton')),
      );
      await tester.pumpAndSettle();

      expect(processCalls, 1);
      expect(
        find.byKey(const Key('communityImageUploadError_0')),
        findsOneWidget,
      );

      // Retry upload -> uses previously prepared bytes without calling processImage again.
      await tester.tap(find.text('Retry upload'));
      await tester.pumpAndSettle();

      expect(processCalls, 1);
      expect(storage.uploadCalls, 2);
      expect(find.text('Uploaded and ready for review'), findsOneWidget);
    });

    testWidgets(
      'displays immediate visual submitting state and prevents duplicate submissions',
      (tester) async {
        final storage = _ControlledMediaStorage();
        final canter = DictionaryRepository.resolve(seedEntries, 'canter')!;
        final repo = _CountingDictionaryRepo([canter])
          ..pendingSubmit = Completer<void>();

        await tester.pumpWidget(
          wrap(
            DictionaryImageContributionDialog(
              repository: repo,
              entry: canter,
              mediaStorage: storage,
              pickImages: () async => [
                (name: 'stride.png', bytes: _pngWithSize(1200, 800)),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const Key('dictionaryPickCommunityImagesButton')),
        );
        await tester.pumpAndSettle();

        final rightsCheckbox = find.byKey(
          const Key('dictionaryImageRightsCheckbox'),
        );
        await tester.ensureVisible(rightsCheckbox);
        await tester.tap(rightsCheckbox);
        await tester.pumpAndSettle();

        final submitFinder = find.byKey(
          const Key('submitImageContributionButton'),
        );
        await tester.ensureVisible(submitFinder);
        await tester.tap(submitFinder);
        await tester.pump();

        expect(find.text('Submitting…'), findsOneWidget);
        expect(
          find.descendant(
            of: submitFinder,
            matching: find.byType(CircularProgressIndicator),
          ),
          findsOneWidget,
        );
        expect(tester.widget<FilledButton>(submitFinder).onPressed, isNull);

        // Rapid second tap while submitting does not trigger another call.
        await tester.tap(submitFinder, warnIfMissed: false);
        await tester.pump();
        expect(repo.callCount, 1);

        repo.pendingSubmit!.complete();
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('dictionaryImageContributionSuccess')),
          findsOneWidget,
        );
      },
    );

    test(
      'computeSha256HexAsync matches synchronous crypto.sha256 for small and large payloads',
      () async {
        final small = Uint8List.fromList(List.generate(2048, (i) => i & 0xFF));
        final large = Uint8List.fromList(
          List.generate(150 * 1024, (i) => (i * 31) & 0xFF),
        );

        expect(
          await computeSha256HexAsync(small),
          crypto.sha256.convert(small).toString(),
        );
        expect(
          await computeSha256HexAsync(large),
          crypto.sha256.convert(large).toString(),
        );
      },
    );

    testWidgets(
      'keeps notes and checkboxes interactive and clears preparing banner while upload is pending',
      (tester) async {
        tester.view.physicalSize = const Size(900, 980);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = _ControlledMediaStorage()
          ..pendingUpload = Completer<String>();
        final canter = DictionaryRepository.resolve(seedEntries, 'canter')!;
        final repo = _CountingDictionaryRepo([canter]);

        await tester.pumpWidget(
          wrap(
            Scaffold(
              body: DictionaryImageContributionDialog(
                repository: repo,
                entry: canter,
                mediaStorage: storage,
                pickImages: () async => [
                  (name: 'stride.png', bytes: _pngWithSize(1200, 800)),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const Key('dictionaryPickCommunityImagesButton')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));
        await tester.pump(const Duration(milliseconds: 20));

        // Upload is pending: preparing indicator must already be gone, submit disabled.
        expect(
          find.byKey(const Key('dictionaryImagePreparingIndicator')),
          findsNothing,
        );
        final submitBtn = find.byKey(
          const Key('submitImageContributionButton'),
        );
        expect(tester.widget<FilledButton>(submitBtn).onPressed, isNull);
        expect(find.text('Uploading…'), findsOneWidget);

        // User can type notes and check rights/credit boxes while upload is in flight!
        final noteFinder = find.byKey(const Key('imageContributionNoteField'));
        await tester.ensureVisible(noteFinder);
        await tester.enterText(noteFinder, 'Left-lead sequence on a circle');
        expect(
          tester.widget<TextFormField>(noteFinder).controller!.text,
          'Left-lead sequence on a circle',
        );

        final rightsCheckbox = find.byKey(
          const Key('dictionaryImageRightsCheckbox'),
        );
        await tester.ensureVisible(rightsCheckbox);
        await tester.tap(rightsCheckbox);
        await tester.pump();
        expect(tester.widget<CheckboxListTile>(rightsCheckbox).value, isTrue);

        storage.pendingUpload!.complete(
          'https://firebasestorage.googleapis.com/v0/b/demo/o/dictionary_submissions%2Fuid-contrib%2Fsub%2Fstride.png?alt=media&token=done',
        );
        await tester.pumpAndSettle();
        expect(tester.widget<FilledButton>(submitBtn).onPressed, isNotNull);
      },
    );
  });

  group('DictionaryAdminPage rebuild and reload optimizations', () {
    testWidgets(
      'typing caption in Approve & Publish updates hero summary without rebuilding image widget, and Cancel skips inbox reload',
      (tester) async {
        tester.view.physicalSize = const Size(1180, 960);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        harness.cubit.emit(
          harness.cubit.state.copyWith(
            isGuest: false,
            user: const User(
              id: 'uid-admin',
              email: 'admin@example.com',
              name: 'Admin',
              isGuest: false,
              emailVerified: true,
              isAdmin: true,
            ),
          ),
        );

        final canter = DictionaryRepository.resolve(seedEntries, 'canter')!;
        final store = _CountingAdminStore(
          publishedEntries: [canter],
          suggestions: [
            {
              'id': 'sug-admin-perf-1',
              'term': 'Canter',
              'termId': 'canter',
              'kind': 'image_contribution',
              'status': 'submitted',
              'textDecision': 'rejected',
              'proposal': 'Submitted 1 educational image.',
              'contributorUid': 'uid-member-1',
              'recognitionConsent': true,
              'publicName': 'Morgan Rider',
              'rightsConfirmed': true,
              'submittedImages': [
                {
                  'id': 'img_1',
                  'url':
                      'https://firebasestorage.googleapis.com/v0/b/demo/o/dictionary_submissions%2Fuid-member-1%2Fsug-admin-perf-1%2Fcanter.png?alt=media&token=t1',
                  'caption': 'Original caption',
                  'imageType': 'diagram',
                  'reviewStatus': 'pending',
                },
              ],
            },
          ],
        );
        final repo = DictionaryRepository(store: store);

        await tester.pumpWidget(wrap(DictionaryAdminPage(repository: repo)));
        await tester.pumpAndSettle();
        expect(store.loadSuggestionsCount, 1);

        // UID metadata stays accessible cleanly via Text without allocating PlatformViews.
        expect(find.textContaining('uid-member-1'), findsOneWidget);

        await tester.tap(
          find.byKey(const Key('approveAndPublishButton_sug-admin-perf-1')),
        );
        await tester.pumpAndSettle();

        final smartImgFinder = find.descendant(
          of: find.byKey(const Key('quickImageZoom_sug-admin-perf-1_img_1')),
          matching: find.byType(SmartImage),
        );
        final smartImgElementBefore = tester.element(smartImgFinder);

        await tester.enterText(
          find.byKey(const Key('quickCaption_img_1')),
          'Updated hero caption',
        );
        await tester.pump();

        expect(find.text('Hero image: Updated hero caption'), findsOneWidget);
        expect(tester.element(smartImgFinder), same(smartImgElementBefore));

        // Cancelling dialog must not trigger an extra inbox reload.
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(store.loadSuggestionsCount, 1);

        // Publishing triggers one reload after closing.
        await tester.tap(
          find.byKey(const Key('approveAndPublishButton_sug-admin-perf-1')),
        );
        await tester.pumpAndSettle();
        final confirmBtn = find.byKey(
          const Key('confirmApproveAndPublishButton'),
        );
        await tester.ensureVisible(confirmBtn);
        await tester.tap(confirmBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('approveAndPublishSuccessView')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('closeAfterPublishButton')));
        await tester.pumpAndSettle();
        expect(store.loadSuggestionsCount, 2);
      },
    );

    testWidgets(
      'EntryEditor upload progress updates progress indicator without rebuilding unrelated fields',
      (tester) async {
        tester.view.physicalSize = const Size(1180, 960);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        harness.cubit.emit(
          harness.cubit.state.copyWith(
            isGuest: false,
            user: const User(
              id: 'uid-admin',
              email: 'admin@example.com',
              name: 'Admin',
              isGuest: false,
              emailVerified: true,
              isAdmin: true,
            ),
          ),
        );

        final storage = _ControlledMediaStorage()
          ..pendingUpload = Completer<String>();
        final canter = DictionaryRepository.resolve(seedEntries, 'canter')!;
        final store = InMemoryDictionaryStore(publishedEntries: [canter]);
        final repo = DictionaryRepository(store: store);

        await tester.pumpWidget(
          wrap(
            DictionaryAdminPage(
              repository: repo,
              mediaStorage: storage,
              pickImageFile: () async => (
                name: 'stride.png',
                bytes: _pngWithSize(1024, 768),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const Key('dictionaryAdminEditExistingButton')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Canter'));
        await tester.pumpAndSettle();

        final termFieldFinder = find.byKey(const Key('dictionaryField_term'));
        final termRenderBefore = tester.renderObject(termFieldFinder);

        final uploadBtn = find.byKey(const Key('dictionaryUploadImageButton'));
        await tester.ensureVisible(uploadBtn);
        await tester.tap(uploadBtn);
        await tester.pump();

        expect(
          find.byKey(const Key('dictionaryMediaUploadProgress')),
          findsOneWidget,
        );
        for (var i = 1; i <= 10; i++) {
          storage.latestOnProgress!(i / 10);
        }
        await tester.pump();
        expect(find.text('Uploading image… 100%'), findsOneWidget);
        expect(tester.renderObject(termFieldFinder), same(termRenderBefore));

        storage.pendingUpload!.complete(
          'https://firebasestorage.googleapis.com/v0/b/demo/o/dictionary_drafts%2Fcanter%2Fstride.png?alt=media&token=ok',
        );
        await tester.pumpAndSettle();
      },
    );
  });

  group('Dictionary submission latency, button stability & confirmation transitions', () {
    Uint8List multiMbJpeg(int width, int height, int totalBytes) {
      final base = _jpegWithSize(width, height);
      final out = Uint8List(totalBytes)
        ..setRange(0, base.length - 2, base);
      out[totalBytes - 2] = 0xFF;
      out[totalBytes - 1] = 0xD9;
      return out;
    }

    Uint8List multiMbWebp(int width, int height, int totalBytes) {
      final base = _webpVp8WithSize(width, height);
      final out = Uint8List(totalBytes)..setRange(0, base.length, base);
      return out;
    }

    test(
      'multi-megabyte JPEG and WebP (> 2 MB, > 2048 px) skip main-thread PNG re-encoding',
      () async {
        final largeJpeg = multiMbJpeg(3200, 2400, 3 * 1024 * 1024);
        final processedJpg = await DictionaryImageProcessor.process(
          bytes: largeJpeg,
          fileName: 'Large Photo.JPG',
        );
        expect(processedJpg.wasResized, isFalse);
        expect(processedJpg.contentType, 'image/jpeg');
        expect(processedJpg.bytes.length, largeJpeg.length);

        final largeWebp = multiMbWebp(3600, 2400, 3 * 1024 * 1024);
        final processedWebp = await DictionaryImageProcessor.process(
          bytes: largeWebp,
          fileName: 'Diagram.webp',
        );
        expect(processedWebp.wasResized, isFalse);
        expect(processedWebp.contentType, 'image/webp');
        expect(processedWebp.bytes.length, largeWebp.length);
      },
    );

    testWidgets(
      'paints spinner synchronously before repo call runs, keeps button & Cancel geometry exact, and dismisses immediately on confirmation',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = _ControlledMediaStorage()
          ..pendingUpload = Completer<String>();
        final canter = DictionaryRepository.resolve(seedEntries, 'canter')!;
        var callEnteredDuringSubmit = false;
        final repo = _CountingDictionaryRepo([canter])
          ..pendingSubmit = Completer<void>()
          ..preCallSyncBlockMs = 120
          ..onCallEntered = () => callEnteredDuringSubmit = true;

        await tester.pumpWidget(
          wrap(
            Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showAppGlassDialog<void>(
                      context: context,
                      builder: (_) => DictionaryImageContributionDialog(
                        repository: repo,
                        entry: canter,
                        mediaStorage: storage,
                        pickImages: () async => [
                          (
                            name: 'large_canter.jpg',
                            bytes: _jpegWithSize(1600, 900),
                          ),
                        ],
                      ),
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        final submitFinder = find.byKey(
          const Key('submitImageContributionButton'),
        );
        final cancelFinder = find.widgetWithText(TextButton, 'Cancel');
        final idleSubmitSize = tester.getSize(submitFinder);
        final idleCancelLeft = tester.getRect(cancelFinder).left;

        await tester.tap(
          find.byKey(const Key('dictionaryPickCommunityImagesButton')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));
        await tester.pump(const Duration(milliseconds: 20));

        // Uploading state: exact same button size & Cancel X position.
        final uploadingSubmitSize = tester.getSize(submitFinder);
        final uploadingCancelLeft = tester.getRect(cancelFinder).left;
        expect(uploadingSubmitSize, idleSubmitSize);
        expect(uploadingCancelLeft, closeTo(idleCancelLeft, 0.01));

        // Toggling rights checkbox while uploading does not rebuild image card.
        final cardElementBefore = tester.element(
          find.byKey(const Key('communityPendingImage_0')),
        );
        final rightsCheckbox = find.byKey(
          const Key('dictionaryImageRightsCheckbox'),
        );
        await tester.ensureVisible(rightsCheckbox);
        await tester.tap(rightsCheckbox);
        await tester.pump();
        expect(
          tester.element(find.byKey(const Key('communityPendingImage_0'))),
          same(cardElementBefore),
        );

        storage.pendingUpload!.complete(
          'https://firebasestorage.googleapis.com/v0/b/demo/o/dictionary_submissions%2Fuid-contrib%2Fsub%2Flarge_canter.jpg?alt=media&token=ok',
        );
        await tester.pumpAndSettle();

        expect(tester.getSize(submitFinder), idleSubmitSize);
        expect(tester.getRect(cancelFinder).left, closeTo(idleCancelLeft, 0.01));

        // Pointer-up updates state synchronously without running repo.call yet.
        await tester.tap(submitFinder);
        expect(callEnteredDuringSubmit, isFalse);

        // First painted frame renders spinner & disabled button before repo.call runs.
        await tester.pump();
        expect(find.text('Submitting…'), findsOneWidget);
        expect(
          find.descendant(
            of: submitFinder,
            matching: find.byType(CircularProgressIndicator),
          ),
          findsOneWidget,
        );
        expect(tester.getSize(submitFinder), idleSubmitSize);
        expect(tester.getRect(cancelFinder).left, closeTo(idleCancelLeft, 0.01));
        expect(tester.widget<FilledButton>(submitFinder).onPressed, isNull);

        // Next microtask/pump lets repo.call execute once.
        await tester.pump();
        expect(callEnteredDuringSubmit, isTrue);
        expect(repo.callCount, 1);

        // Complete submission -> confirmation is shown and Close works immediately.
        repo.pendingSubmit!.complete();
        await tester.pump();

        expect(
          find.byKey(const Key('dictionaryImageContributionSuccess')),
          findsOneWidget,
        );
        final closeBtnFinder = find.byKey(
          const Key('dictionaryContributionCloseButton'),
        );
        expect(closeBtnFinder, findsOneWidget);
        final closeBtn = tester.widget<FilledButton>(closeBtnFinder);
        expect(closeBtn.autofocus, isTrue);
        expect(closeBtn.onPressed, isNotNull);
        expect(storage.deletedUrls, isEmpty);

        await tester.tap(closeBtnFinder);
        await tester.pumpAndSettle();
        expect(find.byType(DictionaryImageContributionDialog), findsNothing);
        expect(storage.deletedUrls, isEmpty);
      },
    );

    testWidgets(
      'handles Escape dismissal and Dark/Light + Desktop/Mobile layouts cleanly without overflow',
      (tester) async {
        for (final config in [
          (theme: HorseAndRidersTheme().getDarkTheme(), size: const Size(390, 844)),
          (theme: HorseAndRidersTheme().getLightTheme(), size: const Size(1280, 900)),
        ]) {
          tester.view.physicalSize = config.size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          final storage = _ControlledMediaStorage();
          final canter = DictionaryRepository.resolve(seedEntries, 'canter')!;
          final repo = _CountingDictionaryRepo([canter]);

          await tester.pumpWidget(
            BlocProvider<AppCubit>.value(
              value: harness.cubit,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: config.theme,
                home: Builder(
                  builder: (context) => Scaffold(
                    body: Center(
                      child: ElevatedButton(
                        onPressed: () => showAppGlassDialog<void>(
                          context: context,
                          builder: (_) => DictionaryImageContributionDialog(
                            repository: repo,
                            entry: canter,
                            mediaStorage: storage,
                            pickImages: () async => [
                              (name: 'stride.png', bytes: _pngWithSize(1200, 800)),
                            ],
                          ),
                        ),
                        child: const Text('Open'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();

          await tester.tap(
            find.byKey(const Key('dictionaryPickCommunityImagesButton')),
          );
          await tester.pumpAndSettle();

          final submitFinder = find.byKey(
            const Key('submitImageContributionButton'),
          );
          final sizeIdle = tester.getSize(submitFinder);

          final rightsCheckbox = find.byKey(
            const Key('dictionaryImageRightsCheckbox'),
          );
          await tester.ensureVisible(rightsCheckbox);
          await tester.tap(rightsCheckbox);
          await tester.pumpAndSettle();

          await tester.tap(submitFinder);
          await tester.pump();
          expect(tester.getSize(submitFinder), sizeIdle);
          await tester.pumpAndSettle();

          final semantics = tester.widget<Semantics>(
            find.ancestor(
              of: find.byKey(const Key('dictionaryImageContributionSuccess')),
              matching: find.byType(Semantics),
            ).first,
          );
          expect(semantics.properties.liveRegion, isTrue);

          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
          expect(find.byType(DictionaryImageContributionDialog), findsNothing);
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'preserves submissionId and uploaded image across failed retry, and cleans up orphaned upload removed mid-flight',
      (tester) async {
        final storage = _ControlledMediaStorage()
          ..pendingUpload = Completer<String>();
        final canter = DictionaryRepository.resolve(seedEntries, 'canter')!;
        final repo = _CountingDictionaryRepo([canter])..throwOnCall = true;

        await tester.pumpWidget(
          wrap(
            Scaffold(
              body: DictionaryImageContributionDialog(
                repository: repo,
                entry: canter,
                mediaStorage: storage,
                pickImages: () async => [
                  (name: 'first.png', bytes: _pngWithSize(1200, 800)),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const Key('dictionaryPickCommunityImagesButton')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));
        await tester.pump(const Duration(milliseconds: 20));

        // Remove card while upload is still in flight.
        await tester.tap(find.byKey(const Key('communityImageRemove_0')));
        await tester.pump();
        expect(find.byKey(const Key('communityPendingImage_0')), findsNothing);

        // Late completion of removed upload must not resurrect card or crash, and deletes orphan.
        storage.pendingUpload!.complete(
          'https://firebasestorage.googleapis.com/v0/b/demo/o/orphan.png?alt=media&token=1',
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('communityPendingImage_0')), findsNothing);
        expect(
          storage.deletedUrls,
          contains(
            'https://firebasestorage.googleapis.com/v0/b/demo/o/orphan.png?alt=media&token=1',
          ),
        );

        // Upload another image normally, fail Submit, and verify retry preserves submissionId.
        storage.pendingUpload = null;
        await tester.tap(
          find.byKey(const Key('dictionaryPickCommunityImagesButton')),
        );
        await tester.pumpAndSettle();

        final rightsCheckbox = find.byKey(
          const Key('dictionaryImageRightsCheckbox'),
        );
        await tester.ensureVisible(rightsCheckbox);
        await tester.tap(rightsCheckbox);
        await tester.pumpAndSettle();

        final submitFinder = find.byKey(
          const Key('submitImageContributionButton'),
        );
        await tester.tap(submitFinder);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('dictionaryContributionError')),
          findsOneWidget,
        );
        expect(find.text('Uploaded and ready for review'), findsOneWidget);

        repo.throwOnCall = false;
        await tester.tap(submitFinder);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('dictionaryImageContributionSuccess')),
          findsOneWidget,
        );
        expect(repo.payloads, hasLength(2));
        expect(
          repo.payloads[0]['submissionId'],
          repo.payloads[1]['submissionId'],
        );
      },
    );

    testWidgets(
      'DictionarySuggestionDialog keeps submit button stable and renders Close immediately on submit',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = _ControlledMediaStorage();
        final repo = _CountingDictionaryRepo(seedEntries)
          ..pendingSubmit = Completer<void>();

        await tester.pumpWidget(
          wrap(
            Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showAppGlassDialog<void>(
                      context: context,
                      builder: (_) => DictionarySuggestionDialog(
                        repository: repo,
                        mediaStorage: storage,
                      ),
                    ),
                    child: const Text('Suggest'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Suggest'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('newTermField_term')),
          'Neck rein',
        );
        await tester.enterText(
          find.byKey(const Key('newTermField_definition')),
          'Guiding a horse sideways by laying the indirect rein lightly against the neck.',
        );

        final submitFinder = find.byKey(
          const Key('dictionarySubmitSuggestionButton'),
        );
        final idleSize = tester.getSize(submitFinder);

        await tester.ensureVisible(submitFinder);
        await tester.tap(submitFinder);
        await tester.pump();
        expect(find.text('Submitting…'), findsOneWidget);
        expect(tester.getSize(submitFinder), idleSize);

        await tester.pump();
        repo.pendingSubmit!.complete();
        await tester.pump();

        expect(
          find.byKey(const Key('dictionarySuggestionSuccess')),
          findsOneWidget,
        );
        final closeFinder = find.byKey(
          const Key('dictionarySuggestionCloseButton'),
        );
        expect(tester.widget<FilledButton>(closeFinder).autofocus, isTrue);
        await tester.tap(closeFinder);
        await tester.pumpAndSettle();
        expect(find.byType(DictionarySuggestionDialog), findsNothing);
      },
    );
  });
}
