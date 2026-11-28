import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_media.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_page.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';
import 'package:photo_view/photo_view.dart';

import '../support/app_test_harness.dart';
import '../support/visual_test_helpers.dart';

class _StubDictionaryRepo extends DictionaryRepository {
  _StubDictionaryRepo(this.entries);

  final List<DictionaryEntry> entries;

  @override
  Future<Map<String, String>> skillLabels() async => {};

  @override
  Future<List<DictionaryEntry>> load() async => entries;
}

/// Builds an uncompressed-filter RGB PNG with simple geometric diagram bands
/// so tests and visual previews verify aspect ratio and centered framing.
Uint8List _buildDiagramPng(
  int width,
  int height, {
  required int bgR,
  required int bgG,
  required int bgB,
  required int accentR,
  required int accentG,
  required int accentB,
  required bool pyramidStyle,
}) {
  final rowBytes = 1 + (width * 3);
  final raw = Uint8List(rowBytes * height);
  for (var y = 0; y < height; y++) {
    final rowOffset = y * rowBytes;
    raw[rowOffset] = 0; // Filter type 0 (None)
    final ny = y / math.max(1, height - 1);
    for (var x = 0; x < width; x++) {
      final nx = x / math.max(1, width - 1);
      final isBorder = x < 6 || x >= width - 6 || y < 6 || y >= height - 6;
      var r = bgR;
      var g = bgG;
      var b = bgB;

      if (isBorder) {
        r = accentR;
        g = accentG;
        b = accentB;
      } else if (pyramidStyle) {
        final halfSpan = 0.08 + ny * 0.38;
        final dx = (nx - 0.5).abs();
        if (dx <= halfSpan && ny >= 0.08 && ny <= 0.92) {
          final band = ((ny - 0.08) / 0.14).floor();
          final isDivider = (ny - 0.08) % 0.14 < 0.015;
          if (isDivider) {
            r = 250;
            g = 247;
            b = 240;
          } else if (band.isEven) {
            r = accentR;
            g = accentG;
            b = accentB;
          } else {
            r = 44;
            g = 122;
            b = 123;
          }
        }
      } else {
        final onCross = (nx - 0.5).abs() < 0.04 || (ny - 0.5).abs() < 0.04;
        final inCenterBox = (nx - 0.5).abs() < 0.28 && (ny - 0.5).abs() < 0.28;
        if (onCross) {
          r = accentR;
          g = accentG;
          b = accentB;
        } else if (inCenterBox) {
          r = 44;
          g = 122;
          b = 123;
        }
      }

      final pxOffset = rowOffset + 1 + (x * 3);
      raw[pxOffset] = r;
      raw[pxOffset + 1] = g;
      raw[pxOffset + 2] = b;
    }
  }

  final compressed = zlib.encode(raw);
  final out = BytesBuilder()..add(const [137, 80, 78, 71, 13, 10, 26, 10]);

  final ihdr = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // bit depth
    ..setUint8(9, 2) // color type RGB
    ..setUint8(10, 0)
    ..setUint8(11, 0)
    ..setUint8(12, 0);
  _writePngChunk(out, 'IHDR', ihdr.buffer.asUint8List());
  _writePngChunk(out, 'IDAT', Uint8List.fromList(compressed));
  _writePngChunk(out, 'IEND', Uint8List(0));
  return out.toBytes();
}

void _writePngChunk(BytesBuilder out, String type, Uint8List data) {
  final length = ByteData(4)..setUint32(0, data.length);
  final typeBytes = ascii.encode(type);
  final crcBytes = Uint8List(typeBytes.length + data.length)
    ..setRange(0, typeBytes.length, typeBytes)
    ..setRange(typeBytes.length, typeBytes.length + data.length, data);
  final crc = ByteData(4)..setUint32(0, _crc32(crcBytes));
  out
    ..add(length.buffer.asUint8List())
    ..add(typeBytes)
    ..add(data)
    ..add(crc.buffer.asUint8List());
}

final List<int> _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
  }
  return c;
});

int _crc32(Uint8List bytes) {
  var crc = 0xffffffff;
  for (final byte in bytes) {
    crc = _crcTable[(crc ^ byte) & 0xff] ^ (crc >>> 8);
  }
  return crc ^ 0xffffffff;
}

class _MockImageHttpOverrides extends HttpOverrides {
  _MockImageHttpOverrides(this.imagesByUrl, {this.pendingUrls = const {}});

  final Map<String, Uint8List> imagesByUrl;
  final Set<String> pendingUrls;
  final List<Completer<HttpClientResponse>> _pendingCompleters = [];

  void releasePending() {
    for (final completer in _pendingCompleters) {
      if (!completer.isCompleted) {
        completer.complete(_MockHttpClientResponse(404, Uint8List(0)));
      }
    }
    _pendingCompleters.clear();
  }

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      _MockImageHttpClient(this);
}

class _MockImageHttpClient implements HttpClient {
  _MockImageHttpClient(this.overrides);

  final _MockImageHttpOverrides overrides;

  @override
  bool autoUncompress = true;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async =>
      _MockHttpClientRequest(url, overrides);

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _MockHttpClientRequest(url, overrides);

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpClientRequest implements HttpClientRequest {
  _MockHttpClientRequest(this.uri, this.overrides);

  @override
  final Uri uri;
  final _MockImageHttpOverrides overrides;

  @override
  final HttpHeaders headers = _MockHttpHeaders();

  @override
  Future<HttpClientResponse> close() {
    final key = uri.toString();
    if (overrides.pendingUrls.contains(key)) {
      final completer = Completer<HttpClientResponse>();
      overrides._pendingCompleters.add(completer);
      return completer.future;
    }
    final bytes = overrides.imagesByUrl[key];
    if (bytes != null) {
      return Future<HttpClientResponse>.value(
        _MockHttpClientResponse(200, bytes),
      );
    }
    return Future<HttpClientResponse>.value(
      _MockHttpClientResponse(404, Uint8List(0)),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  _MockHttpClientResponse(this.statusCode, this.bytes);

  @override
  final int statusCode;
  final Uint8List bytes;

  @override
  int get contentLength => bytes.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    final controller = StreamController<List<int>>();
    if (bytes.isNotEmpty) {
      controller.add(bytes);
    }
    controller.close();
    return controller.stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpHeaders implements HttpHeaders {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const heroUrl =
      'https://firebasestorage.googleapis.com/v0/b/demo/o/dictionary_public%2Ftraining-pyramid%2Fhero.png?alt=media&token=h';
  const pyramidUrl =
      'https://firebasestorage.googleapis.com/v0/b/demo/o/dictionary_public%2Ftraining-pyramid%2Fpyramid.jpg?alt=media&token=1';
  const landscapeUrl =
      'https://firebasestorage.googleapis.com/v0/b/demo/o/dictionary_public%2Ftraining-pyramid%2Farena.png?alt=media&token=2';
  const tallUrl =
      'https://firebasestorage.googleapis.com/v0/b/demo/o/dictionary_public%2Ftraining-pyramid%2Fposture.png?alt=media&token=3';
  const squareUrl =
      'https://firebasestorage.googleapis.com/v0/b/demo/o/dictionary_public%2Ftraining-pyramid%2Fhoof.png?alt=media&token=4';
  const secondPortraitUrl =
      'https://firebasestorage.googleapis.com/v0/b/demo/o/dictionary_public%2Ftraining-pyramid%2Frhythm.png?alt=media&token=5';
  const pendingUrl =
      'https://firebasestorage.googleapis.com/v0/b/demo/o/dictionary_public%2Ftraining-pyramid%2Fpending.png?alt=media&token=6';
  const brokenUrl =
      'https://firebasestorage.googleapis.com/v0/b/demo/o/dictionary_public%2Ftraining-pyramid%2Fmissing.png?alt=media&token=7';

  late Map<String, Uint8List> testImages;
  late List<DictionaryEntry> seedEntries;
  late AppTestHarness harness;

  setUpAll(() async {
    await loadPortableTestFonts();
    testImages = {
      heroUrl: _buildDiagramPng(
        522,
        581,
        bgR: 245,
        bgG: 241,
        bgB: 232,
        accentR: 229,
        accentG: 112,
        accentB: 82,
        pyramidStyle: true,
      ),
      pyramidUrl: _buildDiagramPng(
        500,
        549,
        bgR: 247,
        bgG: 243,
        bgB: 234,
        accentR: 229,
        accentG: 112,
        accentB: 82,
        pyramidStyle: true,
      ),
      landscapeUrl: _buildDiagramPng(
        600,
        300,
        bgR: 232,
        bgG: 242,
        bgB: 240,
        accentR: 214,
        accentG: 158,
        accentB: 46,
        pyramidStyle: false,
      ),
      tallUrl: _buildDiagramPng(
        200,
        600,
        bgR: 244,
        bgG: 236,
        bgB: 232,
        accentR: 192,
        accentG: 86,
        accentB: 33,
        pyramidStyle: false,
      ),
      squareUrl: _buildDiagramPng(
        400,
        400,
        bgR: 238,
        bgG: 245,
        bgB: 242,
        accentR: 49,
        accentG: 151,
        accentB: 149,
        pyramidStyle: false,
      ),
      secondPortraitUrl: _buildDiagramPng(
        360,
        480,
        bgR: 248,
        bgG: 244,
        bgB: 236,
        accentR: 229,
        accentG: 112,
        accentB: 82,
        pyramidStyle: true,
      ),
    };
  });

  setUp(() async {
    DictionaryRepository.invalidateCache();
    seedEntries = await DictionaryRepository.cachedEntries();
    harness = await AppTestHarness.create();
  });

  tearDown(() => harness.close());

  Widget wrap(Widget child, {ThemeData? theme}) => RepaintBoundary(
    key: const Key('screenshotRoot'),
    child: BlocProvider<AppCubit>.value(
      value: harness.cubit,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme ?? mainThemeDark,
        home: child,
      ),
    ),
  );

  Future<void> withMockImages(
    Future<void> Function() body, {
    Set<String> pendingUrls = const {},
  }) async {
    final overrides = _MockImageHttpOverrides(
      testImages,
      pendingUrls: pendingUrls,
    );
    debugNetworkImageHttpClientProvider = () =>
        overrides.createHttpClient(null);
    try {
      await HttpOverrides.runZoned(
        body,
        createHttpClient: overrides.createHttpClient,
      );
    } finally {
      debugNetworkImageHttpClientProvider = null;
      overrides.releasePending();
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    }
  }

  Future<void> pumpAndSettleImages(WidgetTester tester) async {
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await tester.pump();
  }

  test('columnCountForWidth maps widths cleanly to 1-4 columns', () {
    expect(DictionaryMediaGallery.columnCountForWidth(280), 1);
    expect(DictionaryMediaGallery.columnCountForWidth(300), 2);
    expect(DictionaryMediaGallery.columnCountForWidth(559), 2);
    expect(DictionaryMediaGallery.columnCountForWidth(560), 3);
    expect(DictionaryMediaGallery.columnCountForWidth(819), 3);
    expect(DictionaryMediaGallery.columnCountForWidth(820), 4);
    expect(DictionaryMediaGallery.columnCountForWidth(1120), 4);
  });

  testWidgets('empty media shrinks and link-only media skips thumbnail grid', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(const Scaffold(body: DictionaryMediaGallery(media: []))),
    );
    expect(find.byType(SizedBox), findsOneWidget);
    expect(tester.getSize(find.byType(DictionaryMediaGallery)), Size.zero);

    await tester.pumpWidget(
      wrap(
        const Scaffold(
          body: DictionaryMediaGallery(
            media: [
              {
                'url': 'https://example.com/study-notes',
                'label': 'External dressage & western notes',
              },
            ],
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('dictionaryInlineImage_0')), findsNothing);
    expect(find.text('External dressage & western notes'), findsOneWidget);
  });

  testWidgets(
    'single image stays compact, centered in 4:3 stage, with contain fit',
    (tester) async {
      await withMockImages(() async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          wrap(
            const Scaffold(
              body: Center(
                child: SizedBox(
                  width: 928,
                  child: DictionaryMediaGallery(
                    media: [
                      {
                        'url': pyramidUrl,
                        'label': 'Training Pyramid progression',
                        'explanation':
                            'Six steps showing how relaxation and rhythm '
                            'support collection.',
                        'imageType': 'diagram',
                        'attribution': 'Matthew French',
                      },
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        final cardRect = tester.getRect(
          find.byKey(const Key('dictionaryInlineImage_0')),
        );
        final stageRect = tester.getRect(
          find.byKey(const Key('dictionaryInlineImageStage_0')),
        );
        final imageWidget = tester.widget<Image>(find.byType(Image));
        final imageRect = tester.getRect(find.byType(Image));

        // 4-column desktop tile: (928 - 3*12) / 4 = 223.0, never full width.
        expect(cardRect.width, closeTo(223.0, 0.5));
        expect(stageRect.width / stageRect.height, closeTo(4 / 3, 0.02));
        expect(
          (imageRect.center.dx - stageRect.center.dx).abs(),
          lessThan(1.0),
        );
        expect(
          (imageRect.center.dy - stageRect.center.dy).abs(),
          lessThan(1.0),
        );
        expect(imageWidget.fit, BoxFit.contain);
        expect(imageWidget.alignment, Alignment.center);
        // Preserves natural aspect ratio during decode (no fixed cacheHeight).
        expect(imageWidget.image, isA<ResizeImage>());
        final resized = imageWidget.image as ResizeImage;
        expect(resized.width, isNotNull);
        expect(resized.height, isNull);
        expect(find.text('Technical diagram'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    },
  );

  testWidgets(
    'mixed aspect ratios wrap cleanly across breakpoints without overflow',
    (tester) async {
      const mixedMedia = [
        {
          'url': pyramidUrl,
          'label':
              'Training Pyramid Diagram With Extended Subtitle '
              'Describing Steps',
          'explanation': 'Six progressive training principles.',
          'imageType': 'diagram',
          'attribution': 'Matthew French - Classical & Western Horsemanship',
        },
        {
          'url': landscapeUrl,
          'label': 'Arena balance exercise',
          'imageType': 'photograph',
          'attribution': 'Sarah Jenkins',
        },
        {
          'url': tallUrl,
          'label': 'Vertical posture line',
          'imageType': 'diagram',
        },
        {'url': squareUrl, 'label': ''},
        {
          'url': secondPortraitUrl,
          'label': 'Cadence & tempo comparison',
          'attribution': 'Alex Rivera',
        },
      ];

      await withMockImages(() async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        // 4 columns at 928px -> item 0..3 on row 1, item 4 wraps under item 0.
        await tester.pumpWidget(
          wrap(
            const Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 928,
                  child: DictionaryMediaGallery(media: mixedMedia),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        final r0 = tester.getRect(
          find.byKey(const Key('dictionaryInlineImage_0')),
        );
        final r3 = tester.getRect(
          find.byKey(const Key('dictionaryInlineImage_3')),
        );
        final r4 = tester.getRect(
          find.byKey(const Key('dictionaryInlineImage_4')),
        );
        expect(r0.top, closeTo(r3.top, 0.5));
        expect(r4.top, greaterThan(r0.bottom));
        expect(r4.left, closeTo(r0.left, 0.5));
        expect(tester.takeException(), isNull);

        // 3 columns at 680px.
        await tester.pumpWidget(
          wrap(
            const Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 680,
                  child: DictionaryMediaGallery(media: mixedMedia),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        final t0 = tester.getRect(
          find.byKey(const Key('dictionaryInlineImage_0')),
        );
        final t2 = tester.getRect(
          find.byKey(const Key('dictionaryInlineImage_2')),
        );
        final t3 = tester.getRect(
          find.byKey(const Key('dictionaryInlineImage_3')),
        );
        expect(t0.top, closeTo(t2.top, 0.5));
        expect(t3.top, greaterThan(t0.bottom));
        expect(tester.takeException(), isNull);

        // 2 columns on mobile 358px in light theme.
        await tester.pumpWidget(
          wrap(
            const Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 358,
                  child: DictionaryMediaGallery(media: mixedMedia),
                ),
              ),
            ),
            theme: mainThemeLight,
          ),
        );
        await tester.pump();
        final m0 = tester.getRect(
          find.byKey(const Key('dictionaryInlineImage_0')),
        );
        final m1 = tester.getRect(
          find.byKey(const Key('dictionaryInlineImage_1')),
        );
        final m2 = tester.getRect(
          find.byKey(const Key('dictionaryInlineImage_2')),
        );
        expect(m0.top, closeTo(m1.top, 0.5));
        expect(m2.top, greaterThan(m0.bottom));
        expect(tester.takeException(), isNull);

        // 1 column on ultra-narrow 260px.
        await tester.pumpWidget(
          wrap(
            const Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 260,
                  child: DictionaryMediaGallery(media: mixedMedia),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        final n0 = tester.getRect(
          find.byKey(const Key('dictionaryInlineImage_0')),
        );
        final n1 = tester.getRect(
          find.byKey(const Key('dictionaryInlineImage_1')),
        );
        expect(n0.width, lessThanOrEqualTo(260));
        expect(n1.top, greaterThan(n0.bottom));
        expect(tester.takeException(), isNull);
      });
    },
  );

  testWidgets('loading and error states preserve consistent thumbnail frame', (
    tester,
  ) async {
    await withMockImages(() async {
      await tester.pumpWidget(
        wrap(
          const Scaffold(
            body: SizedBox(
              width: 680,
              child: DictionaryMediaGallery(
                media: [
                  {'url': pendingUrl, 'label': 'Loading diagram'},
                  {'url': brokenUrl, 'label': 'Missing diagram'},
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final stage0 = tester.getSize(
        find.byKey(const Key('dictionaryInlineImageStage_0')),
      );
      final stage1 = tester.getSize(
        find.byKey(const Key('dictionaryInlineImageStage_1')),
      );
      expect(stage0.width / stage0.height, closeTo(4 / 3, 0.02));
      expect(stage1.width / stage1.height, closeTo(4 / 3, 0.02));
      expect(find.byIcon(Icons.image_outlined), findsOneWidget);
      expect(find.text('Image unavailable'), findsOneWidget);
    }, pendingUrls: {pendingUrl});
  });

  testWidgets(
    'keyboard activation and tap open viewer with zoom controls without '
    'overlapping metadata',
    (tester) async {
      await withMockImages(() async {
        tester.view.physicalSize = const Size(960, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          wrap(
            const Scaffold(
              body: DictionaryMediaGallery(
                media: [
                  {
                    'url': pyramidUrl,
                    'label': 'Training Pyramid progression',
                    'explanation':
                        'Six progressive qualities guiding horse welfare.',
                    'imageType': 'diagram',
                    'attribution': 'Matthew French',
                  },
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        // Focus tile via Tab and open with Enter.
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byType(PhotoView), findsOneWidget);
        final overlayFinder = find.byKey(
          const Key('immersivePhotoMetadataOverlay'),
        );
        expect(overlayFinder, findsOneWidget);
        expect(
          find.descendant(
            of: overlayFinder,
            matching: find.text('Technical diagram'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: overlayFinder,
            matching: find.text('Contributed by Matthew French'),
          ),
          findsOneWidget,
        );

        // Verify metadata sits below PhotoView canvas (no overlap on labels).
        final photoRect = tester.getRect(find.byType(PhotoView));
        final metaRect = tester.getRect(
          find.byKey(const Key('immersivePhotoMetadataOverlay')),
        );
        expect(metaRect.top, greaterThanOrEqualTo(photoRect.bottom));

        // Exercise zoom controls + reset zoom + Escape dismissal.
        final photoView = tester.widget<PhotoView>(find.byType(PhotoView));
        final controller = photoView.controller! as PhotoViewController;
        await tester.tap(find.byKey(const Key('immersivePhotoZoomInButton')));
        await tester.pump();
        final zoomedInScale = controller.scale;
        expect(zoomedInScale, isNotNull);
        expect(zoomedInScale, greaterThan(1.0));

        await tester.tap(find.byKey(const Key('immersivePhotoZoomOutButton')));
        await tester.pump();
        expect(controller.scale, isNotNull);
        expect(controller.scale, lessThan(zoomedInScale!));

        await tester.tap(
          find.byKey(const Key('immersivePhotoResetZoomButton')),
        );
        await tester.pump();

        // Dismiss via Escape key.
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byType(PhotoView), findsNothing);
      });
    },
  );

  testWidgets('visual captures for desktop, mobile, themes, and viewer', (
    tester,
  ) async {
    final baseEntry =
        DictionaryRepository.resolve(seedEntries, 'training-pyramid') ??
        seedEntries.first;
    final singleSecondaryEntry = DictionaryEntry({
      ...baseEntry.data,
      'media': const [
        {'url': heroUrl, 'label': 'Training Pyramid overview'},
        {
          'url': pyramidUrl,
          'label': 'Training Pyramid progression',
          'explanation':
              'Six progressive levels built on rhythm and relaxation.',
          'imageType': 'diagram',
          'attribution': 'Matthew French',
        },
      ],
    });
    final richEntry = DictionaryEntry({
      ...baseEntry.data,
      'media': const [
        {'url': heroUrl, 'label': 'Training Pyramid overview'},
        {
          'url': pyramidUrl,
          'label': 'Training Pyramid progression',
          'explanation':
              'Six progressive levels built on rhythm and relaxation.',
          'imageType': 'diagram',
          'attribution': 'Matthew French',
        },
        {
          'url': landscapeUrl,
          'label': 'Arena balance exercise',
          'imageType': 'photograph',
          'attribution': 'Sarah Jenkins',
        },
        {
          'url': tallUrl,
          'label': 'Ear-shoulder-hip-heel alignment',
          'imageType': 'diagram',
          'attribution': 'Dr. Elena Rostova',
        },
        {
          'url': squareUrl,
          'label': 'Balanced hoof symmetry',
          'imageType': 'illustrative',
        },
        {
          'url': secondPortraitUrl,
          'label': 'Progressive rhythm checklist',
          'imageType': 'photograph',
          'attribution': 'Matthew French',
        },
      ],
    });

    await withMockImages(() async {
      // 0. Single secondary contributed image (Desktop Dark).
      tester.view.physicalSize = const Size(1280, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        wrap(
          DictionaryPage(
            slug: baseEntry.slug,
            repository: _StubDictionaryRepo([singleSecondaryEntry]),
          ),
          theme: mainThemeDark,
        ),
      );
      await pumpAndSettleImages(tester);
      await tester.ensureVisible(
        find.byKey(const Key('dictionaryInlineImage_0')),
      );
      await pumpAndSettleImages(tester);
      await captureBoundaryArtifact(
        tester,
        find.byKey(const Key('screenshotRoot')),
        'dict_gallery_single_dark.png',
      );

      // 1. Desktop Dark multi-image + scroll gallery into clear view.
      await tester.pumpWidget(
        wrap(
          DictionaryPage(
            key: const ValueKey('rich-dark'),
            slug: baseEntry.slug,
            repository: _StubDictionaryRepo([richEntry]),
          ),
          theme: mainThemeDark,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await pumpAndSettleImages(tester);
      await tester.ensureVisible(
        find.byKey(const Key('dictionaryInlineImage_0')),
      );
      await pumpAndSettleImages(tester);
      await captureBoundaryArtifact(
        tester,
        find.byKey(const Key('screenshotRoot')),
        'dict_gallery_desktop_dark.png',
      );

      // 2. Open Full-Size Viewer (Desktop Dark).
      await tester.tap(find.byKey(const Key('dictionaryInlineImage_0')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await pumpAndSettleImages(tester);
      await captureBoundaryArtifact(
        tester,
        find.byKey(const Key('screenshotRoot')),
        'dict_gallery_viewer_dark.png',
      );
      await tester.tap(find.byKey(const Key('immersivePhotoCloseButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // 3. Desktop Light.
      await tester.pumpWidget(
        wrap(
          DictionaryPage(
            key: const ValueKey('rich-light'),
            slug: baseEntry.slug,
            repository: _StubDictionaryRepo([richEntry]),
          ),
          theme: mainThemeLight,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await pumpAndSettleImages(tester);
      await tester.ensureVisible(
        find.byKey(const Key('dictionaryInlineImage_0')),
      );
      await pumpAndSettleImages(tester);
      await captureBoundaryArtifact(
        tester,
        find.byKey(const Key('screenshotRoot')),
        'dict_gallery_desktop_light.png',
      );

      // 4. Mobile Dark (390x844).
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpWidget(
        wrap(
          DictionaryPage(
            key: const ValueKey('rich-mobile'),
            slug: baseEntry.slug,
            repository: _StubDictionaryRepo([richEntry]),
          ),
          theme: mainThemeDark,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await pumpAndSettleImages(tester);
      await tester.ensureVisible(
        find.byKey(const Key('dictionaryInlineImage_0')),
      );
      await pumpAndSettleImages(tester);
      await captureBoundaryArtifact(
        tester,
        find.byKey(const Key('screenshotRoot')),
        'dict_gallery_mobile_dark.png',
      );
    });
  });
}
