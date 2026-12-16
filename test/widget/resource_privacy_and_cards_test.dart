import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:database_repository/database_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/create_resource_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_image.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_magazine_card.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resources_list_view.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/Settings/resource_layout.dart';
import 'package:horseandriderscompanion/Theme/surface_gradients.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';
import 'package:mocktail/mocktail.dart';

import '../support/app_test_harness.dart';
import '../support/visual_test_helpers.dart';

class _MockMediaStorage extends Mock implements MediaStorageRepository {}

class _StubHttpClient extends Fake implements HttpClient {
  _StubHttpClient(this._respond);

  final Future<HttpClientResponse> Function(Uri url) _respond;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async =>
      _StubHttpRequest(() => _respond(url));
}

class _StubHttpRequest extends Fake implements HttpClientRequest {
  _StubHttpRequest(this._respond);

  final Future<HttpClientResponse> Function() _respond;

  @override
  Future<HttpClientResponse> close() => _respond();
}

class _StubHttpResponse extends Stream<List<int>>
    implements HttpClientResponse {
  _StubHttpResponse(this.statusCode, [this.bytes = const []]);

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

Future<Uint8List> _buildSamplePng({
  required int width,
  required int height,
  required Color startColor,
  required Color endColor,
  required Color accentColor,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final size = Size(width.toDouble(), height.toDouble());
  canvas
    ..drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(size.width, size.height),
          [startColor, endColor],
        ),
    )
    ..drawCircle(
      Offset(size.width / 2, size.height / 2),
      size.height * 0.28,
      Paint()
        ..color = accentColor.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    )
    ..drawCircle(
      Offset(size.width / 2, size.height / 2),
      size.height * 0.1,
      Paint()..color = accentColor,
    );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

ThemeData _withTestRoboto(ThemeData base) => base.copyWith(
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

void main() {
  const shotKey = Key('resourcePrivacyCardsBoundary');
  const genuineImageUrl =
      'https://cdn.example.com/genuine-dressage-preview.png';
  const brokenImageUrl = 'https://cdn.example.com/broken-thumbnail-preview.png';

  late Uint8List genuinePng;
  late Uint8List replacementPng;
  late SkillTreeV2Repository v2Repo;

  setUpAll(() async {
    registerFallbackValue(Resource());
    registerFallbackValue(Uint8List(0));
    await loadPortableTestFonts();
    genuinePng = await _buildSamplePng(
      width: 360,
      height: 200,
      startColor: const Color(0xFF0E3944),
      endColor: const Color(0xFF236674),
      accentColor: const Color(0xFFF29A81),
    );
    replacementPng = await _buildSamplePng(
      width: 240,
      height: 160,
      startColor: const Color(0xFF1F4B57),
      endColor: const Color(0xFF3E7B88),
      accentColor: const Color(0xFFF7C873),
    );
    final store = await const AssetCurriculumV2Loader().loadInMemoryStore();
    v2Repo = SkillTreeV2Repository(store: store);
  });

  List<Resource> buildSampleCatalog() {
    final now = DateTime.utc(2026, 11, 28, 12);
    return [
      Resource(
        id: '8P1lQH1CnAXU4umLzLnC',
        name: 'Shoulder-In Course',
        url: 'https://elizasydnordressage.com/project/shoulder-in-course/',
        sourceName: 'Eliza Sydnor Dressage',
        description:
            'This course explains the shoulder-in, the aids for asking for '
            'this movement, and common errors made when doing a shoulder-in.',
        type: ResourceType.link,
        authorName: 'Matthew French',
        lastEditBy: 'mfrenchy77@gmail.com',
        lastEditDate: now.subtract(const Duration(minutes: 15)),
        rating: 4,
        skillTreeIds: [
          'rider.mounted.shoulder_in',
          'horse.mounted.shoulder_in',
        ],
      ),
      Resource(
        id: 'res-genuine-image',
        name: 'Teaching the Leg-Yields from the Ground',
        url: 'https://amelianewcombdressage.com/dressage-training/leg-yield/',
        sourceName: 'Amelia Newcomb Dressage',
        description:
            'Step-by-step in-hand cues to build lateral suppleness and '
            'relaxed forward response.',
        thumbnail: genuineImageUrl,
        type: ResourceType.externalArticle,
        authorUid: 'uid-matt-123',
        authorName: 'Matthew French',
        lastEditBy: 'Matthew French',
        lastEditDate: now.subtract(const Duration(hours: 2)),
        rating: 9,
        skillTreeIds: ['rider.mounted.leg_yield'],
      ),
      Resource(
        id: 'res-email-legacy-no-name',
        name: 'Turn on the Forehand Foundations',
        url: 'https://debbylush.co.uk/turn-on-the-forehand/',
        description:
            'Simple groundwork progression for responsive hindquarter yield.',
        type: ResourceType.link,
        lastEditBy: 'mfrenchy77@gmail.com',
        lastEditDate: now.subtract(const Duration(hours: 5)),
        rating: 2,
        skillTreeIds: ['rider.in_hand.sidepass_in_hand'],
      ),
      Resource(
        id: 'res-anonymous',
        name: 'Calm Trail Dismount Checklist',
        url: 'https://trailriding.example.org/dismount-checklist',
        description: 'Practical safety reminders for new trail partners.',
        type: ResourceType.link,
        authorName: 'Anonymous',
        lastEditBy: 'Anonymous',
        lastEditDate: now.subtract(const Duration(days: 1)),
        rating: 1,
        skillTreeIds: ['rider.husbandry.grooming_basics'],
      ),
    ];
  }

  Future<AppTestHarness> pumpResourceList(
    WidgetTester tester, {
    required List<Resource> resources,
    Size viewport = const Size(1280, 1500),
    bool isDark = true,
    bool isEdit = false,
    bool isGuest = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = viewport;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final harness = await AppTestHarness.create();
    addTearDown(harness.close);
    harness.cubit.emit(
      harness.cubit.state.copyWith(
        isGuest: isGuest,
        isEdit: isEdit,
        usersProfile: isGuest
            ? null
            : RiderProfile(
                id: 'uid-matt-123',
                email: 'mfrenchy77@gmail.com',
                name: 'Matthew French',
              ),
        resources: resources,
        hasResourceCatalogue: true,
        resourcesSortStatus: ResourcesSortStatus.mostRecommended,
      ),
    );

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<ResourcesRepository>.value(
            value: harness.resources,
          ),
          RepositoryProvider<SkillTreeV2Repository>.value(value: v2Repo),
        ],
        child: BlocProvider<AppCubit>.value(
          value: harness.cubit,
          child: RepaintBoundary(
            key: shotKey,
            child: ResourceLayoutScope(
              layout: ResourceLayout.vertical,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: _withTestRoboto(
                  isDark
                      ? HorseAndRidersTheme().getDarkTheme()
                      : HorseAndRidersTheme().getLightTheme(),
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
                  backgroundColor: Colors.transparent,
                  body: SafeArea(child: ResourcesListView()),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    return harness;
  }

  testWidgets(
    'sanitizes contributor emails across cards, keeps image-free cards '
    'compact without the app logo, and captures desktop Dark & Light visuals',
    (tester) async {
      debugNetworkImageHttpClientProvider = () => _StubHttpClient(
        (uri) async => _StubHttpResponse(
          uri.toString().contains('genuine') ? 200 : 404,
          uri.toString().contains('genuine') ? genuinePng : const [],
        ),
      );
      try {
        await pumpResourceList(tester, resources: buildSampleCatalog());

        // No private email ever appears anywhere in rendered text (collapsed
        // or expanded)
        expect(find.textContaining('mfrenchy77@gmail.com'), findsNothing);
        expect(find.textContaining('@gmail.com'), findsNothing);

        // In resting magazine mode, Shoulder-In Course (image-free)
        // stays compact and significantly shorter than the genuine-image card.
        final collapsedShoulderSize = tester.getSize(
          find.ancestor(
            of: find.text('Shoulder-In Course'),
            matching: find.byType(ResourceMagazineCard),
          ),
        );
        final collapsedImageSize = tester.getSize(
          find.ancestor(
            of: find.text('Teaching the Leg-Yields from the Ground'),
            matching: find.byType(ResourceMagazineCard),
          ),
        );
        expect(
          collapsedShoulderSize.height,
          lessThan(collapsedImageSize.height - 40),
        );

        // Open Details for each card so contributor labels & skills appear
        // without ever exposing private email addresses.
        await tester.tap(
          find.byKey(const Key('resourceDetailsToggle_res-genuine-image')),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('@gmail.com'), findsNothing);
        expect(find.text('Submitted by: Matthew French'), findsOneWidget);

        await tester.tap(
          find.byKey(const Key('resourceDetailsToggle_8P1lQH1CnAXU4umLzLnC')),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('mfrenchy77@gmail.com'), findsNothing);
        expect(find.textContaining('@gmail.com'), findsNothing);
        expect(find.text('Submitted by: Matthew French'), findsOneWidget);
        expect(find.text('Shoulder-In'), findsWidgets);

        await tester.tap(
          find.byKey(
            const Key('resourceDetailsToggle_res-email-legacy-no-name'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('@gmail.com'), findsNothing);
        expect(
          find.text('Submitted by: ${Resource.defaultPublicContributorLabel}'),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const Key('resourceDetailsToggle_res-anonymous')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Submitted by: Anonymous'), findsOneWidget);

        // App shield logo is never shown as an oversized resource fallback.
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is Image &&
                w.image is AssetImage &&
                (w.image as AssetImage).assetName == 'assets/horse_logo.png',
          ),
          findsNothing,
        );

        // Genuine image card preserves ResourceImage while Details exposes
        // the open control.
        expect(find.byType(ResourceImage), findsOneWidget);
        expect(
          find.byKey(const Key('resourceDetailsOpen_res-anonymous')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await captureBoundaryArtifact(
          tester,
          find.byKey(shotKey),
          'resources_cards_desktop_dark.png',
        );

        // Capture Light theme desktop screenshot
        await pumpResourceList(
          tester,
          resources: buildSampleCatalog(),
          isDark: false,
        );
        expect(find.textContaining('@gmail.com'), findsNothing);
        expect(tester.takeException(), isNull);

        await captureBoundaryArtifact(
          tester,
          find.byKey(shotKey),
          'resources_cards_desktop_light.png',
        );
      } finally {
        debugNetworkImageHttpClientProvider = null;
      }
    },
  );

  testWidgets(
    'collapses failed remote thumbnails gracefully to compact card and '
    'captures Mobile Dark scrolling layout without overflow',
    (tester) async {
      debugNetworkImageHttpClientProvider = () => _StubHttpClient(
        (uri) async => uri.toString().contains('broken')
            ? _StubHttpResponse(404)
            : _StubHttpResponse(200, genuinePng),
      );
      try {
        final items = [
          ...buildSampleCatalog(),
          Resource(
            id: 'res-broken-image',
            name: 'Bit Fitting Safety Checklist',
            url: 'https://horsemanship.example.org/bit-safety',
            sourceName: 'Equine Welfare Guild',
            description: 'Checking cheekpiece adjustment and rein balance.',
            thumbnail: brokenImageUrl,
            type: ResourceType.link,
            authorName: '',
            lastEditBy: '   ',
            lastEditDate: DateTime.utc(2026, 11, 27),
            rating: 0,
            skillTreeIds: ['horse.husbandry.tacking_care'],
          ),
        ];

        await pumpResourceList(
          tester,
          resources: items,
          viewport: const Size(390, 844),
        );

        // Broken remote image collapses cleanly to compact text-first card
        expect(find.byKey(const Key('ResourceImage')), findsOneWidget);
        expect(find.textContaining('mfrenchy77@gmail.com'), findsNothing);
        expect(tester.takeException(), isNull);

        await captureBoundaryArtifact(
          tester,
          find.byKey(shotKey),
          'resources_cards_mobile_dark.png',
        );
      } finally {
        debugNetworkImageHttpClientProvider = null;
      }
    },
  );

  testWidgets(
    'owner can upload or replace thumbnail in Edit Resource and preserve '
    'existing metadata while capturing dialog screenshot',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final harness = await AppTestHarness.create();
      addTearDown(harness.close);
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
            'https://firebasestorage.googleapis.com/v0/b/app/o/eliza_thumb.png',
      );
      when(
        () =>
            harness.resources.updateResource(resource: any(named: 'resource')),
      ).thenAnswer((_) async {});

      harness.cubit.emit(
        harness.cubit.state.copyWith(
          isGuest: false,
          usersProfile: RiderProfile(
            id: 'uid-matt-123',
            email: 'mfrenchy77@gmail.com',
            name: 'Matthew French',
          ),
        ),
      );

      final existingShoulderIn = buildSampleCatalog().first;

      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<ResourcesRepository>.value(
              value: harness.resources,
            ),
            RepositoryProvider<MediaStorageRepository>.value(
              value: mediaStorage,
            ),
            RepositoryProvider<SkillTreeV2Repository>.value(value: v2Repo),
          ],
          child: BlocProvider<AppCubit>.value(
            value: harness.cubit,
            child: RepaintBoundary(
              key: shotKey,
              child: ResourceLayoutScope(
                layout: ResourceLayout.vertical,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: _withTestRoboto(HorseAndRidersTheme().getDarkTheme()),
                  builder: (context, child) {
                    final gradients = Theme.of(
                      context,
                    ).extension<SurfaceGradients>();
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: gradients?.background,
                      ),
                      child: child ?? const SizedBox.shrink(),
                    );
                  },
                  home: CreateResourcDialog(
                    skills: const [],
                    userProfile: harness.cubit.state.usersProfile!,
                    resource: existingShoulderIn,
                    thumbnailPicker: () async =>
                        (name: 'shoulder_in.png', bytes: replacementPng),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Edit modal hides raw email in live preview
      expect(find.textContaining('mfrenchy77@gmail.com'), findsNothing);
      expect(find.byKey(const Key('editResourceImageUrl')), findsOneWidget);

      // Invalid URL shows inline validation error
      await tester.enterText(
        find.byKey(const Key('editResourceImageUrl')),
        'ftp://not-allowed.org/pic.png',
      );
      await tester.pump();
      expect(
        find.text('Enter a valid HTTP or HTTPS image URL.'),
        findsOneWidget,
      );

      // Pick valid authorized thumbnail file
      final uploadBtn = find.byKey(const Key('editUploadThumbnailButton'));
      await tester.ensureVisible(uploadBtn);
      await tester.tap(uploadBtn);
      await tester.pumpAndSettle();

      expect(find.text('Selected upload: shoulder_in.png'), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) => w is Image && w.image is MemoryImage),
        findsOneWidget,
      );

      await captureBoundaryArtifact(
        tester,
        find.byKey(shotKey),
        'resources_edit_thumbnail_dark.png',
      );

      // Save updated thumbnail & verify preserved records + UID ownership
      await tester.ensureVisible(find.text('Save link'));
      await tester.tap(find.text('Save link'));
      await tester.pumpAndSettle();

      final saved =
          verify(
                () => harness.resources.updateResource(
                  resource: captureAny(named: 'resource'),
                ),
              ).captured.single
              as Resource;
      expect(saved.id, '8P1lQH1CnAXU4umLzLnC');
      expect(
        saved.thumbnail,
        'https://firebasestorage.googleapis.com/v0/b/app/o/eliza_thumb.png',
      );
      expect(saved.authorUid, 'uid-matt-123');
      expect(saved.authorName, 'Matthew French');
      expect(saved.lastEditBy, 'Matthew French');
      expect(saved.skillTreeIds, [
        'rider.mounted.shoulder_in',
        'horse.mounted.shoulder_in',
      ]);
      expect(saved.rating, 4);
    },
  );

  testWidgets(
    'admin editing another contributor legacy resource preserves original '
    'attribution without claiming authorUid',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final harness = await AppTestHarness.create();
      addTearDown(harness.close);
      when(
        () =>
            harness.resources.updateResource(resource: any(named: 'resource')),
      ).thenAnswer((_) async {});

      harness.cubit.emit(
        harness.cubit.state.copyWith(
          isGuest: false,
          usersProfile: RiderProfile(
            id: 'uid-admin-999',
            email: 'admin@example.com',
            name: 'Club Admin',
          ),
        ),
      );

      final otherLegacyResource = Resource(
        id: 'legacy-alice-res',
        name: 'Groundwork Circles',
        url: 'https://horsemanship.example.org/circles',
        description: 'Relaxed lunging etiquette.',
        type: ResourceType.link,
        lastEditBy: 'Alice Rider',
        lastEditDate: DateTime.utc(2026, 11, 20),
        rating: 3,
        skillTreeIds: ['rider.mounted.shoulder_in'],
      );

      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<ResourcesRepository>.value(
              value: harness.resources,
            ),
            RepositoryProvider<SkillTreeV2Repository>.value(value: v2Repo),
          ],
          child: BlocProvider<AppCubit>.value(
            value: harness.cubit,
            child: ResourceLayoutScope(
              layout: ResourceLayout.vertical,
              child: MaterialApp(
                theme: _withTestRoboto(HorseAndRidersTheme().getDarkTheme()),
                home: CreateResourcDialog(
                  skills: const [],
                  userProfile: harness.cubit.state.usersProfile!,
                  resource: otherLegacyResource,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Save link'));
      await tester.tap(find.text('Save link'));
      await tester.pumpAndSettle();

      final saved =
          verify(
                () => harness.resources.updateResource(
                  resource: captureAny(named: 'resource'),
                ),
              ).captured.single
              as Resource;
      expect(saved.authorUid, isNull);
      expect(saved.authorName, 'Alice Rider');
      expect(saved.publicContributorLabel, 'Alice Rider');
    },
  );
}
