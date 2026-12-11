import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:database_repository/database_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resources_floating_action_button.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/Theme/surface_gradients.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';
import 'package:horseandriderscompanion/Utilities/link_metadata_service.dart';
import 'package:mocktail/mocktail.dart';

import '../support/app_test_harness.dart';
import '../support/visual_test_helpers.dart';

class _StubImageHttpClient extends Fake implements HttpClient {
  _StubImageHttpClient(this._respond);

  final Future<HttpClientResponse> Function(Uri url) _respond;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async =>
      _StubImageHttpRequest(() => _respond(url));
}

class _StubImageHttpRequest extends Fake implements HttpClientRequest {
  _StubImageHttpRequest(this._respond);

  final Future<HttpClientResponse> Function() _respond;

  @override
  Future<HttpClientResponse> close() => _respond();
}

class _StubImageHttpResponse extends Stream<List<int>>
    implements HttpClientResponse {
  _StubImageHttpResponse(this.statusCode, [this.bytes = const []]);

  final List<int> bytes;

  @override
  final int statusCode;

  @override
  int get contentLength => bytes.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream<List<int>>.value(bytes).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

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

Future<Uint8List> _createSampleThumbnailPng() async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const size = Size(320, 180);
  final bgPaint = Paint()
    ..shader = ui.Gradient.linear(
      Offset.zero,
      Offset(size.width, size.height),
      [const Color(0xFF0F3B47), const Color(0xFF28727D)],
    );
  canvas.drawRect(Offset.zero & size, bgPaint);

  // Subtle decorative arena circle & accent bar for a crisp preview card visual
  final ringPaint = Paint()
    ..color = const Color(0x55E8836B)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 6;
  canvas.drawCircle(const Offset(160, 90), 54, ringPaint);
  final dotPaint = Paint()..color = const Color(0xFFE8836B);
  canvas.drawCircle(const Offset(160, 90), 16, dotPaint);

  final picture = recorder.endRecording();
  final image = await picture.toImage(size.width.toInt(), size.height.toInt());
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return byteData!.buffer.asUint8List();
}

void main() {
  const elizaUrl =
      'https://elizasydnordressage.com/project/shoulder-in-course/';
  const elizaImage =
      'https://elizasydnordressage.com/wp-content/uploads/2023/05/'
      'ElizaShoulderIn_lores.jpg';
  const elizaMetadata = LinkMetadataResult(
    url: elizaUrl,
    canonicalUrl: elizaUrl,
    title: 'Shoulder-In Course - Eliza Sydnor Dressage',
    description:
        'This course explains the shoulder-in, the aids for asking for this '
        'movement, and common errors made when doing a shoulder-in.',
    imageUrl: elizaImage,
    siteName: 'Eliza Sydnor Dressage',
    resourceType: ResourceType.externalArticle,
  );

  late Uint8List samplePng;
  late SkillTreeV2Repository v2Repo;
  const shotKey = Key('smartShareRepaintBoundary');

  setUpAll(() async {
    registerFallbackValue(Resource());
    await loadPortableTestFonts();
    samplePng = await _createSampleThumbnailPng();
    final store = await const AssetCurriculumV2Loader().loadInMemoryStore();
    v2Repo = SkillTreeV2Repository(store: store);
  });

  ThemeData withTestRoboto(ThemeData base) => base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: 'Roboto'),
    primaryTextTheme: base.primaryTextTheme.apply(fontFamily: 'Roboto'),
    appBarTheme: base.appBarTheme.copyWith(
      titleTextStyle: base.appBarTheme.titleTextStyle?.copyWith(
        fontFamily: 'Roboto',
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      labelStyle: (base.chipTheme.labelStyle ?? base.textTheme.labelLarge)
          ?.copyWith(fontFamily: 'Roboto'),
    ),
  );

  Future<AppTestHarness> buildAppAndOpenQuickShare(
    WidgetTester tester, {
    required LinkMetadataService metadataService,
    Size viewport = const Size(1280, 900),
    ThemeData? theme,
    List<Skill?> legacySkills = const [],
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = viewport;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final harness = await AppTestHarness.create();
    addTearDown(harness.close);
    harness.cubit.emit(
      harness.cubit.state.copyWith(
        isGuest: false,
        usersProfile: RiderProfile(
          id: 'matt',
          email: 'matt@example.com',
          name: 'Matt',
        ),
        // Intentionally empty by default to reproduce the Skill Tree 2.0
        // deferred legacy skills bug in production.
        allSkills: legacySkills,
      ),
    );
    when(harness.resources.newId).thenReturn('shared-1');
    when(
      () => harness.resources.createResourceWithServerTimestamps(
        resource: any(named: 'resource'),
      ),
    ).thenAnswer((_) async {});

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<ResourcesRepository>.value(
            value: harness.resources,
          ),
          RepositoryProvider<SkillTreeV2Repository>.value(value: v2Repo),
          RepositoryProvider<LinkMetadataService>.value(value: metadataService),
        ],
        child: BlocProvider<AppCubit>.value(
          value: harness.cubit,
          child: RepaintBoundary(
            key: shotKey,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: withTestRoboto(
                theme ?? HorseAndRidersTheme().getDarkTheme(),
              ),
              builder: (context, child) {
                final gradients = Theme.of(
                  context,
                ).extension<SurfaceGradients>();
                return DecoratedBox(
                  decoration: BoxDecoration(gradient: gradients?.background),
                  child: child ?? const SizedBox.shrink(),
                );
              },
              home: const Scaffold(
                floatingActionButton: ResourcesFloatingActionButton(),
                body: SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share a link or upload a PDF'));
    await tester.pumpAndSettle();
    return harness;
  }

  testWidgets(
    'loads active Skill Tree 2.0 skills even when AppCubit legacy allSkills '
    'is empty and supports full Eliza Sydnor auto-fill + edit + submit flow',
    (tester) async {
      debugNetworkImageHttpClientProvider = () => _StubImageHttpClient(
        (_) async => _StubImageHttpResponse(200, samplePng),
      );
      try {
        final completer = Completer<LinkMetadataResult?>();
        final service = _FakeMetadataService((_) => completer.future);

        final harness = await buildAppAndOpenQuickShare(
          tester,
          metadataService: service,
        );

        // Bug fix check: never shows "Skills are unavailable." when V2 exists
        expect(find.textContaining('Skills are unavailable'), findsNothing);
        await tester.enterText(
          find.byKey(const Key('skillSearchField')),
          'Shoulder',
        );
        await tester.pump();
        expect(find.text('Shoulder-In'), findsWidgets);
        await tester.enterText(find.byKey(const Key('skillSearchField')), '');
        await tester.pump();

        // Enter URL -> normalized fetch starts and shows fetching indicator
        await tester.enterText(find.byKey(const Key('resourceUrl')), elizaUrl);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(
          find.byKey(const Key('fetchingMetadataIndicator')),
          findsOneWidget,
        );
        expect(find.text('Fetching resource details…'), findsOneWidget);

        // Complete metadata fetch
        completer.complete(elizaMetadata);
        await tester.pumpAndSettle();

        // Verify all metadata fields populated cleanly
        final titleField = tester.widget<TextField>(
          find.byKey(const Key('resourceTitle')),
        );
        expect(titleField.controller?.text, elizaMetadata.title);

        final descField = tester.widget<TextField>(
          find.byKey(const Key('resourceDescription')),
        );
        expect(descField.controller?.text, elizaMetadata.description);

        final sourceField = tester.widget<TextField>(
          find.byKey(const Key('resourceSourceName')),
        );
        expect(sourceField.controller?.text, 'Eliza Sydnor Dressage');

        expect(
          find.byKey(const Key('resourcePreviewThumbnail')),
          findsOneWidget,
        );
        final suggestedChip = find.byKey(
          const Key('suggestedSkill_rider.mounted.shoulder_in'),
        );
        expect(suggestedChip, findsOneWidget);

        // Capture Desktop Dark visual artifact
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();
        await captureBoundaryArtifact(
          tester,
          find.byKey(shotKey),
          'smart_share_desktop_dark.png',
        );

        // Explicitly select the suggested Shoulder-In skill
        await tester.ensureVisible(suggestedChip);
        await tester.tap(suggestedChip);
        await tester.pumpAndSettle();

        // Replace and remove thumbnail test
        await tester.ensureVisible(
          find.byKey(const Key('removeThumbnailButton')),
        );
        await tester.tap(find.byKey(const Key('removeThumbnailButton')));
        await tester.pumpAndSettle();
        // Fallback neutral card appears instead of Horse & Rider's logo
        expect(find.text('Eliza Sydnor Dressage'), findsWidgets);
        expect(
          find.text('Eliza Sydnor Dressage · elizasydnordressage.com'),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('toggleImageUrlButton')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('resourceImageUrl')),
          elizaImage,
        );
        await tester.pumpAndSettle();

        // Edit title and source before submitting
        await tester.enterText(
          find.byKey(const Key('resourceTitle')),
          'Shoulder-In Course — Rider Guide',
        );
        await tester.pump();

        await tester.ensureVisible(find.byKey(const Key('shareResource')));
        await tester.tap(find.byKey(const Key('shareResource')));
        await tester.pumpAndSettle();

        final saved =
            verify(
                  () => harness.resources.createResourceWithServerTimestamps(
                    resource: captureAny(named: 'resource'),
                  ),
                ).captured.single
                as Resource;
        expect(saved.name, 'Shoulder-In Course — Rider Guide');
        expect(saved.sourceName, 'Eliza Sydnor Dressage');
        expect(saved.description, elizaMetadata.description);
        expect(saved.thumbnail, elizaImage);
        expect(saved.type, ResourceType.externalArticle);
        expect(saved.skillTreeIds, ['rider.mounted.shoulder_in']);
      } finally {
        debugNetworkImageHttpClientProvider = null;
      }
    },
  );

  testWidgets('captures Desktop Light visual layout with no overflow', (
    tester,
  ) async {
    debugNetworkImageHttpClientProvider = () => _StubImageHttpClient(
      (_) async => _StubImageHttpResponse(200, samplePng),
    );
    try {
      await buildAppAndOpenQuickShare(
        tester,
        metadataService: _FakeMetadataService((_) async => elizaMetadata),
        theme: HorseAndRidersTheme().getLightTheme(),
      );

      await tester.enterText(find.byKey(const Key('resourceUrl')), elizaUrl);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await captureBoundaryArtifact(
        tester,
        find.byKey(shotKey),
        'smart_share_desktop_light.png',
      );
    } finally {
      debugNetworkImageHttpClientProvider = null;
    }
  });

  testWidgets(
    'captures Mobile Dark layout with neutral fallback on broken img',
    (tester) async {
      debugNetworkImageHttpClientProvider = () =>
          _StubImageHttpClient((_) async => _StubImageHttpResponse(404));
      try {
        await buildAppAndOpenQuickShare(
          tester,
          metadataService: _FakeMetadataService(
            (_) async => const LinkMetadataResult(
              url: elizaUrl,
              canonicalUrl: elizaUrl,
              title: 'Shoulder-In Course - Eliza Sydnor Dressage',
              description: '',
              imageUrl: elizaImage,
              siteName: 'Eliza Sydnor Dressage',
              resourceType: ResourceType.externalArticle,
            ),
          ),
          viewport: const Size(390, 844),
        );

        expect(find.byKey(const Key('quickShareNarrow')), findsOneWidget);

        await tester.enterText(find.byKey(const Key('resourceUrl')), elizaUrl);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();

        // Let network image fail & verify neutral domain fallback renders
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();
        expect(find.text('Eliza Sydnor Dressage'), findsWidgets);
        expect(
          find.text('Eliza Sydnor Dressage · elizasydnordressage.com'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await captureBoundaryArtifact(
          tester,
          find.byKey(shotKey),
          'smart_share_mobile_dark.png',
        );
      } finally {
        debugNetworkImageHttpClientProvider = null;
      }
    },
  );

  testWidgets(
    'preserves manual user edits, supports retry on timeout, and allows '
    'keyboard activation of suggested skill chips',
    (tester) async {
      var attempt = 0;
      final slowCompleter = Completer<LinkMetadataResult?>();
      final service = _FakeMetadataService((_) {
        attempt++;
        if (attempt == 1) {
          return Future<LinkMetadataResult?>.error(TimeoutException('timeout'));
        }
        return slowCompleter.future;
      });

      await buildAppAndOpenQuickShare(tester, metadataService: service);

      await tester.enterText(find.byKey(const Key('resourceUrl')), elizaUrl);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      // Timeout shows Retry action
      final retryBtn = find.byKey(const Key('retryMetadataButton'));
      expect(retryBtn, findsOneWidget);

      // User starts typing manually before retry finishes
      await tester.enterText(
        find.byKey(const Key('resourceTitle')),
        'Owner Edited Title',
      );
      await tester.tap(retryBtn);
      await tester.pump();

      slowCompleter.complete(elizaMetadata);
      await tester.pumpAndSettle();

      // Manual title preserved while missing description & source populated
      final titleField = tester.widget<TextField>(
        find.byKey(const Key('resourceTitle')),
      );
      expect(titleField.controller?.text, 'Owner Edited Title');

      final descField = tester.widget<TextField>(
        find.byKey(const Key('resourceDescription')),
      );
      expect(descField.controller?.text, elizaMetadata.description);

      // Keyboard Tab + Enter activation on suggested skill chip
      final chipFinder = find.byKey(
        const Key('suggestedSkill_rider.mounted.shoulder_in'),
      );
      await tester.ensureVisible(chipFinder);
      final chipElement = tester.element(chipFinder);
      var reachedChip = false;
      for (var i = 0; i < 12; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final focusCtx = FocusManager.instance.primaryFocus?.context;
        if (focusCtx != null) {
          focusCtx.visitAncestorElements((ancestor) {
            if (ancestor == chipElement) {
              reachedChip = true;
              return false;
            }
            return true;
          });
        }
        if (reachedChip) break;
      }
      expect(reachedChip, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      // Suggested chip moved to selected InputChip and Submit enabled
      expect(find.byType(InputChip), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'displays Choose thumbnail gallery for multiple publisher candidates '
    'and suggested title chip on restricted URLs',
    (tester) async {
      debugNetworkImageHttpClientProvider = () => _StubImageHttpClient(
        (_) async => _StubImageHttpResponse(200, samplePng),
      );
      try {
        const altImage =
            'https://elizasydnordressage.com/wp-content/uploads/2023/05/'
            'ShoulderInDiagram.jpg';
        var restrictedMode = false;
        final service = _FakeMetadataService((_) async {
          if (restrictedMode) {
            throw const LinkMetadataFetchException(
              LinkMetadataFailureReason.restricted,
              'Restricted by challenge',
            );
          }
          return const LinkMetadataResult(
            url: elizaUrl,
            canonicalUrl: elizaUrl,
            title: 'Shoulder-In Course',
            description: 'Explains shoulder-in aids.',
            imageUrl: elizaImage,
            candidateImages: [elizaImage, altImage],
            siteName: 'Eliza Sydnor Dressage',
            resourceType: ResourceType.externalArticle,
          );
        });

        await buildAppAndOpenQuickShare(tester, metadataService: service);

        await tester.enterText(find.byKey(const Key('resourceUrl')), elizaUrl);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('chooseThumbnailGallery')), findsOneWidget);
        expect(find.text('Publisher image'), findsOneWidget);

        // Select second candidate image
        await tester.ensureVisible(
          find.byKey(const Key('candidateThumbnail_1')),
        );
        await tester.tap(find.byKey(const Key('candidateThumbnail_1')));
        await tester.pumpAndSettle();

        // Switch to a restricted URL and confirm suggested title chip appears
        restrictedMode = true;
        await tester.enterText(
          find.byKey(const Key('resourceUrl')),
          'https://protected.example/course/lateral-work-basics',
        );
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();

        final suggestedTitleChip = find.byKey(
          const Key('applySuggestedTitleChip'),
        );
        expect(suggestedTitleChip, findsOneWidget);
        await tester.ensureVisible(suggestedTitleChip);
        await tester.tap(suggestedTitleChip);
        await tester.pumpAndSettle();

        final titleField = tester.widget<TextField>(
          find.byKey(const Key('resourceTitle')),
        );
        expect(titleField.controller?.text, 'Lateral Work Basics');
        expect(tester.takeException(), isNull);
      } finally {
        debugNetworkImageHttpClientProvider = null;
      }
    },
  );

  testWidgets(
    'populates Instagram fallback preview from Iframely response cleanly',
    (tester) async {
      debugNetworkImageHttpClientProvider = () => _StubImageHttpClient(
        (_) async => _StubImageHttpResponse(200, samplePng),
      );
      try {
        const igUrl = 'https://www.instagram.com/p/C9NavarroTest/';
        const igImg = 'https://scontent.igcdn.example/v/navarro.jpg';
        final service = _FakeMetadataService(
          (_) async => const LinkMetadataResult(
            url: igUrl,
            canonicalUrl: igUrl,
            title:
                'Abigail Anne Martinez on Instagram: "Matt French & Navarro"',
            description: 'Calm in-hand transitions and straightness.',
            imageUrl: igImg,
            candidateImages: [igImg],
            siteName: 'Instagram',
            resourceType: ResourceType.link,
            metadataSource: 'secondary:iframely',
          ),
        );

        await buildAppAndOpenQuickShare(tester, metadataService: service);
        await tester.enterText(find.byKey(const Key('resourceUrl')), igUrl);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();

        final titleField = tester.widget<TextField>(
          find.byKey(const Key('resourceTitle')),
        );
        expect(titleField.controller?.text, contains('Matt French & Navarro'));
        expect(find.text('Publisher image'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        debugNetworkImageHttpClientProvider = null;
      }
    },
  );
}
