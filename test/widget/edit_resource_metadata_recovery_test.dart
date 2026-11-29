import 'dart:async';
import 'dart:io';

import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/CommonWidgets/smart_image.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/create_resource_dialog.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/Settings/resource_layout.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';
import 'package:horseandriderscompanion/Utilities/link_metadata_service.dart';
import 'package:mocktail/mocktail.dart';

import '../support/app_test_harness.dart';
import '../support/visual_test_helpers.dart';

class _MockMediaStorage extends Mock implements MediaStorageRepository {}

class _StubImageClient extends Fake implements HttpClient {
  _StubImageClient(this._bytes);

  final Uint8List _bytes;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _StubImageRequest(_bytes);
}

class _StubImageRequest extends Fake implements HttpClientRequest {
  _StubImageRequest(this._bytes);

  final Uint8List _bytes;

  @override
  Future<HttpClientResponse> close() async => _StubImageResponse(_bytes);
}

class _StubImageResponse extends Stream<List<int>>
    implements HttpClientResponse {
  _StubImageResponse(this._bytes);

  final Uint8List _bytes;

  @override
  int get statusCode => 200;

  @override
  int get contentLength => _bytes.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream<List<int>>.value(_bytes).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _samplePngBytes = Uint8List.fromList([
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x60,
  0x00,
  0x02,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

class _FakeMetadataService implements LinkMetadataService {
  _FakeMetadataService(this.handler);

  final Future<LinkMetadataResult?> Function(
    String url, {
    required bool forceRefresh,
  })
  handler;
  final calls = <(String url, bool forceRefresh)>[];

  @override
  Future<LinkMetadataResult?> fetchMetadata(
    String url, {
    bool forceRefresh = false,
  }) {
    calls.add((url, forceRefresh));
    return handler(url, forceRefresh: forceRefresh);
  }

  @override
  Future<String?> resolveImage(String pageUrl, {String? imageHint}) async =>
      null;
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

Future<void> _pumpEditDialog(
  WidgetTester tester, {
  required AppTestHarness harness,
  required MediaStorageRepository mediaStorage,
  required SkillTreeV2Repository v2Repo,
  required Resource resource,
  required LinkMetadataService metadataService,
  Future<({String name, Uint8List bytes})?> Function()? thumbnailPicker,
  Size viewport = const Size(1280, 900),
  Brightness brightness = Brightness.dark,
  Key? boundaryKey,
  bool busyBackground = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = viewport;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);

  final userProfile = RiderProfile(
    id: 'uid-matt-123',
    email: 'mfrenchy77@gmail.com',
    name: 'Matthew French',
  );
  harness.cubit.emit(
    harness.cubit.state.copyWith(isGuest: false, usersProfile: userProfile),
  );

  final theme = _withTestRoboto(
    brightness == Brightness.dark
        ? HorseAndRidersTheme().getDarkTheme()
        : HorseAndRidersTheme().getLightTheme(),
  );

  final isDark = brightness == Brightness.dark;
  final busyBackdropContent = ListView(
    padding: const EdgeInsets.all(24),
    children: [
      for (var i = 0; i < 6; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: AppSurfaceCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 96,
                  height: 64,
                  decoration: BoxDecoration(
                    color: AppTokens.coralAccent.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'High-Contrast Underlying Resource Card #${i + 1}',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : Colors.black,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Busy background card text should remain softly '
                        'behind the frosted glass surface without bleeding '
                        'through the Edit Resource form controls.',
                        style: TextStyle(
                          fontSize: 14,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  );

  await tester.pumpWidget(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<ResourcesStore>.value(value: harness.resources),
        RepositoryProvider<ResourcesRepository>.value(value: harness.resources),
        RepositoryProvider<MediaStorageRepository>.value(value: mediaStorage),
        RepositoryProvider<SkillTreeV2Repository>.value(value: v2Repo),
      ],
      child: BlocProvider<AppCubit>.value(
        value: harness.cubit,
        child: ResourceLayoutScope(
          layout: ResourceLayout.vertical,
          child: RepaintBoundary(
            key: boundaryKey,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: theme,
              builder: (context, child) =>
                  AppScaffoldBackdrop(child: child ?? const SizedBox.shrink()),
              home: Builder(
                builder: (context) => Scaffold(
                  backgroundColor: Colors.transparent,
                  body: Stack(
                    children: [
                      if (busyBackground)
                        Positioned.fill(child: busyBackdropContent),
                      Center(
                        child: ElevatedButton(
                          key: const Key('openEditDialog'),
                          onPressed: () {
                            showAppGlassDialog<void>(
                              context: context,
                              builder: (_) => CreateResourcDialog(
                                skills: const [],
                                resource: resource,
                                userProfile: userProfile,
                                linkMetadataService: metadataService,
                                thumbnailPicker: thumbnailPicker,
                              ),
                            );
                          },
                          child: const Text('Open Edit'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('openEditDialog')));
  await tester.pumpAndSettle();
}

void main() {
  late SkillTreeV2Repository v2Repo;

  setUpAll(() async {
    registerFallbackValue(Resource());
    await loadPortableTestFonts();
    final store = await const AssetCurriculumV2Loader().loadInMemoryStore();
    v2Repo = SkillTreeV2Repository(store: store);
  });

  const fbPostUrl =
      'https://www.facebook.com/TamarackHillFarm/posts/pfbid02abc';
  const oldFbLogo = 'https://lookaside.fbsbx.com/assets/facebook-logo-huge.png';
  const grazingHorsePhoto =
      'https://scontent.xx.fbcdn.net/v/t39.30808-6/grazing-horse-pasture.jpg';
  const secondHorsePhoto =
      'https://scontent.xx.fbcdn.net/v/t39.30808-6/arena-walk.jpg';
  const firebaseStorageThumb =
      'https://firebasestorage.googleapis.com/v0/b/'
      'horse-and-riders-compani-d2bd4.appspot.com/o/'
      'resource_thumbnails%2Ffb1%2Fcustom.png?alt=media';

  Resource buildFacebookResource({String thumbnail = oldFbLogo}) => Resource(
    id: 'res-fb-1',
    type: ResourceType.link,
    url: fbPostUrl,
    name: 'Shoulder-In Turnout Notes',
    description: 'Saved notes about shoulder-in balance and turnout.',
    sourceName: 'Facebook',
    thumbnail: thumbnail,
    authorUid: 'uid-matt-123',
    authorName: 'Matthew French',
    lastEditBy: 'Matthew French',
    skillTreeIds: const ['rider.mounted.shoulder_in'],
  );

  testWidgets('desktop wide Edit Resource modernizes skills, updates live '
      'preview, recovers thumbnail, supports keyboard nav, and saves', (
    tester,
  ) async {
    debugNetworkImageHttpClientProvider = () =>
        _StubImageClient(_samplePngBytes);
    try {
      const boundaryKey = Key('editResourceDesktopDarkBoundary');
      final harness = await AppTestHarness.create();
      addTearDown(harness.close);
      final mediaStorage = _MockMediaStorage();
      when(
        () => harness.resources.createOrUpdateResource(
          resource: any(named: 'resource'),
        ),
      ).thenAnswer((_) async {});

      final metadataService = _FakeMetadataService((
        url, {
        required forceRefresh,
      }) async {
        expect(url, fbPostUrl);
        expect(forceRefresh, isTrue);
        return const LinkMetadataResult(
          url: fbPostUrl,
          canonicalUrl: fbPostUrl,
          title: 'New Overwriting Title From Facebook',
          description: 'New overwriting description from Facebook post.',
          siteName: 'Tamarack Hill Farm',
          imageUrl: grazingHorsePhoto,
          candidateImages: [grazingHorsePhoto, secondHorsePhoto],
          metadataSource: 'secondary:iframely',
        );
      });

      await _pumpEditDialog(
        tester,
        harness: harness,
        mediaStorage: mediaStorage,
        v2Repo: v2Repo,
        resource: buildFacebookResource(),
        metadataService: metadataService,
        boundaryKey: boundaryKey,
      );

      // Uses AppGlassDialog + desktop two-column layout.
      expect(find.byType(AppGlassDialog), findsOneWidget);
      expect(find.byKey(const Key('editResourceWide')), findsOneWidget);
      expect(find.text('Web link'), findsOneWidget);
      expect(find.text('Website or publisher'), findsOneWidget);
      expect(find.text('Preview image'), findsOneWidget);
      expect(find.text('Refresh link details'), findsOneWidget);
      expect(find.byKey(const Key('communityResourcePreview')), findsOneWidget);

      await captureBoundaryArtifact(
        tester,
        find.byKey(boundaryKey),
        'edit_resource_modern_desktop_dark_top.png',
      );

      // Existing selected skill appears as removable InputChip.
      expect(
        find.byKey(const Key('selectedSkill_rider.mounted.shoulder_in')),
        findsOneWidget,
      );

      // Suggested skill is distinct from already selected rider skill.
      final suggestedHorse = find.byKey(
        const Key('suggestedSkill_horse.mounted.shoulder_in'),
      );
      expect(suggestedHorse, findsOneWidget);
      await tester.ensureVisible(suggestedHorse);
      await tester.tap(suggestedHorse);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('selectedSkill_horse.mounted.shoulder_in')),
        findsOneWidget,
      );

      // Rider/Horse + Category filter + Search work together.
      await tester.ensureVisible(find.byKey(const Key('skillFilter_horse')));
      await tester.tap(find.byKey(const Key('skillFilter_horse')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('skillCategory_Mounted')));
      await tester.pump();
      await tester.enterText(
        find.byKey(const Key('skillSearchField')),
        'travers',
      );
      await tester.pumpAndSettle();

      final traversChip = find.byKey(
        const Key('availableSkill_horse.mounted.travers'),
      );
      expect(traversChip, findsOneWidget);
      await tester.ensureVisible(traversChip);
      await tester.tap(traversChip);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('selectedSkill_horse.mounted.travers')),
        findsOneWidget,
      );

      // Remove a selected skill chip cleanly.
      final removeTravers = find.descendant(
        of: find.byKey(const Key('selectedSkill_horse.mounted.travers')),
        matching: find.byIcon(Icons.close),
      );
      await tester.ensureVisible(removeTravers);
      await tester.tap(removeTravers);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('selectedSkill_horse.mounted.travers')),
        findsNothing,
      );

      // Clear search and edit title & description; verify live preview updates.
      await tester.enterText(find.byKey(const Key('skillSearchField')), '');
      await tester.enterText(
        find.byKey(const Key('editResourceTitle')),
        'Custom Edited Turnout Title',
      );
      await tester.enterText(
        find.byKey(const Key('editResourceDescription')),
        'Unsaved user description edit.',
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('communityResourcePreview')),
          matching: find.text('Custom Edited Turnout Title'),
        ),
        findsOneWidget,
      );

      // Refresh metadata keeps manual edits, skills, and URL untouched.
      final refreshBtn = find.byKey(const Key('editRefreshMetadataButton'));
      await tester.ensureVisible(refreshBtn);
      await tester.tap(refreshBtn);
      await tester.pumpAndSettle();

      expect(metadataService.calls, [(fbPostUrl, true)]);
      final titleField = tester.widget<TextFormField>(
        find.byKey(const Key('editResourceTitle')),
      );
      final descField = tester.widget<TextFormField>(
        find.byKey(const Key('editResourceDescription')),
      );
      final imageField = tester.widget<TextFormField>(
        find.byKey(const Key('editResourceImageUrl')),
      );
      expect(titleField.controller?.text, 'Custom Edited Turnout Title');
      expect(descField.controller?.text, 'Unsaved user description edit.');
      expect(imageField.controller?.text, oldFbLogo);
      expect(
        find.byKey(const Key('selectedSkill_rider.mounted.shoulder_in')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('selectedSkill_horse.mounted.shoulder_in')),
        findsOneWidget,
      );

      // Choose thumbnail displays CORS-aware external candidates.
      expect(find.byKey(const Key('chooseThumbnailGallery')), findsOneWidget);
      final candidate0Widget = tester.widget<SmartImage>(
        find.descendant(
          of: find.byKey(const Key('candidateThumbnail_0')),
          matching: find.byType(SmartImage),
        ),
      );
      expect(candidate0Widget.url, grazingHorsePhoto);
      expect(
        SmartImage.resolveWebHtmlElementStrategy(
          Uri.parse(grazingHorsePhoto),
          candidate0Widget.config,
        ),
        WebHtmlElementStrategy.prefer,
      );

      final candidate0 = find.byKey(const Key('candidateThumbnail_0'));
      await tester.ensureVisible(candidate0);
      await tester.tap(candidate0);
      await tester.pumpAndSettle();

      expect(imageField.controller?.text, grazingHorsePhoto);
      final previewThumb = tester.widget<SmartImage>(
        find.descendant(
          of: find.byKey(const Key('resourcePreviewThumbnail')),
          matching: find.byType(SmartImage),
        ),
      );
      expect(previewThumb.url, grazingHorsePhoto);

      await captureBoundaryArtifact(
        tester,
        find.byKey(boundaryKey),
        'edit_resource_modern_desktop_dark.png',
      );

      // Keyboard focus traversal moves cleanly without exceptions.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();

      final saveBtn = find.text('Save link');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      final saved =
          verify(
                () => harness.resources.createOrUpdateResource(
                  resource: captureAny(named: 'resource'),
                ),
              ).captured.single
              as Resource;
      expect(saved.id, 'res-fb-1');
      expect(saved.url, fbPostUrl);
      expect(saved.name, 'Custom Edited Turnout Title');
      expect(saved.description, 'Unsaved user description edit.');
      expect(saved.thumbnail, grazingHorsePhoto);
      expect(saved.skillTreeIds, const [
        'rider.mounted.shoulder_in',
        'horse.mounted.shoulder_in',
      ]);
      expect(tester.takeException(), isNull);
    } finally {
      debugNetworkImageHttpClientProvider = null;
    }
  });

  testWidgets(
    'desktop light and mobile single-column render cleanly with zero overflow '
    'and cancel preserves original Resource',
    (tester) async {
      debugNetworkImageHttpClientProvider = () =>
          _StubImageClient(_samplePngBytes);
      try {
        // Desktop Light
        const lightKey = Key('editResourceDesktopLightBoundary');
        final harness = await AppTestHarness.create();
        addTearDown(harness.close);
        final mediaStorage = _MockMediaStorage();
        final metadataService = _FakeMetadataService(
          (url, {required forceRefresh}) async => const LinkMetadataResult(
            url: fbPostUrl,
            title: 'Fetched Title',
            description: 'Fetched Description',
            imageUrl: grazingHorsePhoto,
            candidateImages: [grazingHorsePhoto, secondHorsePhoto],
            metadataSource: 'secondary:iframely',
          ),
        );

        await _pumpEditDialog(
          tester,
          harness: harness,
          mediaStorage: mediaStorage,
          v2Repo: v2Repo,
          resource: buildFacebookResource(),
          metadataService: metadataService,
          brightness: Brightness.light,
          boundaryKey: lightKey,
        );

        expect(find.byKey(const Key('editResourceWide')), findsOneWidget);
        await captureBoundaryArtifact(
          tester,
          find.byKey(lightKey),
          'edit_resource_modern_desktop_light.png',
        );

        // Refresh, pick candidate, then Close -> must not persist.
        await tester.ensureVisible(
          find.byKey(const Key('editRefreshMetadataButton')),
        );
        await tester.tap(find.byKey(const Key('editRefreshMetadataButton')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('candidateThumbnail_0')),
        );
        await tester.tap(find.byKey(const Key('candidateThumbnail_0')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        verifyNever(
          () => harness.resources.createOrUpdateResource(
            resource: any(named: 'resource'),
          ),
        );

        // Mobile Dark single-column layout (390x844) + scrolling + capture.
        const mobileKey = Key('editResourceMobileDarkBoundary');
        await _pumpEditDialog(
          tester,
          harness: harness,
          mediaStorage: mediaStorage,
          v2Repo: v2Repo,
          resource: buildFacebookResource(),
          metadataService: metadataService,
          viewport: const Size(390, 844),
          boundaryKey: mobileKey,
        );

        expect(find.byKey(const Key('editResourceNarrow')), findsOneWidget);
        await captureBoundaryArtifact(
          tester,
          find.byKey(mobileKey),
          'edit_resource_modern_mobile_dark.png',
        );

        await tester.ensureVisible(
          find.byKey(const Key('communityResourcePreview')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      } finally {
        debugNetworkImageHttpClientProvider = null;
      }
    },
  );

  testWidgets(
    'existing uploaded Firebase Storage image and locally picked uploads '
    'stay protected from automatic overwrite',
    (tester) async {
      debugNetworkImageHttpClientProvider = () =>
          _StubImageClient(_samplePngBytes);
      try {
        final harness = await AppTestHarness.create();
        addTearDown(harness.close);
        final mediaStorage = _MockMediaStorage();
        final metadataService = _FakeMetadataService(
          (url, {required forceRefresh}) async => const LinkMetadataResult(
            url: fbPostUrl,
            title: 'Fetched Title',
            description: 'Fetched Description',
            imageUrl: grazingHorsePhoto,
            candidateImages: [grazingHorsePhoto],
            metadataSource: 'secondary:iframely',
          ),
        );

        await _pumpEditDialog(
          tester,
          harness: harness,
          mediaStorage: mediaStorage,
          v2Repo: v2Repo,
          resource: buildFacebookResource(thumbnail: firebaseStorageThumb),
          metadataService: metadataService,
          thumbnailPicker: () async =>
              (name: 'custom.png', bytes: _samplePngBytes),
        );

        expect(
          SmartImage.resolveWebHtmlElementStrategy(
            Uri.parse(firebaseStorageThumb),
            const SmartImageConfig(forceWebP: true),
          ),
          WebHtmlElementStrategy.never,
        );

        final refreshBtn = find.byKey(const Key('editRefreshMetadataButton'));
        await tester.ensureVisible(refreshBtn);
        await tester.tap(refreshBtn);
        await tester.pumpAndSettle();

        final imageField = tester.widget<TextFormField>(
          find.byKey(const Key('editResourceImageUrl')),
        );
        expect(imageField.controller?.text, firebaseStorageThumb);

        final uploadBtn = find.byKey(const Key('editUploadThumbnailButton'));
        await tester.ensureVisible(uploadBtn);
        await tester.tap(uploadBtn);
        await tester.pumpAndSettle();
        expect(find.text('Selected upload: custom.png'), findsOneWidget);

        await tester.ensureVisible(refreshBtn);
        await tester.tap(refreshBtn);
        await tester.pumpAndSettle();

        expect(find.text('Selected upload: custom.png'), findsOneWidget);
        expect(find.byKey(const Key('chooseThumbnailGallery')), findsNothing);
      } finally {
        debugNetworkImageHttpClientProvider = null;
      }
    },
  );

  testWidgets(
    'displays 3-section Associated Skills UX, dense glass contrast over busy '
    'cards, empty-recommendation fallback, and light/dark captures',
    (tester) async {
      debugNetworkImageHttpClientProvider = () =>
          _StubImageClient(_samplePngBytes);
      try {
        final harness = await AppTestHarness.create();
        addTearDown(harness.close);
        final mediaStorage = _MockMediaStorage();
        final metadataService = _FakeMetadataService(
          (url, {required forceRefresh}) async => null,
        );

        // 1. Desktop Dark over busy Resource cards + Leg-Yield recommendation
        const desktopDarkKey = Key('editResourceContrastDesktopDark');
        await _pumpEditDialog(
          tester,
          harness: harness,
          mediaStorage: mediaStorage,
          v2Repo: v2Repo,
          resource: buildFacebookResource().copyWith(
            name: 'Understanding Leg-Yielding Balance',
            description: 'Helping horses yield laterally calmly.',
            skillTreeIds: const ['rider.mounted.leg_yield'],
          ),
          metadataService: metadataService,
          boundaryKey: desktopDarkKey,
          busyBackground: true,
        );

        final glassDialog = tester.widget<AppGlassDialog>(
          find.byType(AppGlassDialog),
        );
        expect(glassDialog.density, AppGlassDensity.dense);

        expect(find.text('Selected skills (1)'), findsOneWidget);
        expect(find.text('Suggested skills'), findsOneWidget);
        expect(find.text('Browse all skills'), findsOneWidget);
        expect(
          find.byKey(const Key('selectedSkill_rider.mounted.leg_yield')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('suggestedSkill_horse.mounted.leg_yield')),
          findsOneWidget,
        );

        // Expand Show all -> Show fewer works smoothly
        final showAllBtn = find.byKey(const Key('showMoreSkillsButton'));
        await tester.ensureVisible(showAllBtn);
        await tester.tap(showAllBtn);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('showFewerSkillsButton')), findsOneWidget);
        await tester.ensureVisible(
          find.byKey(const Key('showFewerSkillsButton')),
        );
        await tester.tap(find.byKey(const Key('showFewerSkillsButton')));
        await tester.pumpAndSettle();

        await captureBoundaryArtifact(
          tester,
          find.byKey(desktopDarkKey),
          'edit_resource_contrast_desktop_dark.png',
        );

        // 2. Desktop Light over busy Resource cards + unrelated Resource shows
        // subtle no-matches message rather than fake suggestions.
        const desktopLightKey = Key('editResourceContrastDesktopLight');
        await _pumpEditDialog(
          tester,
          harness: harness,
          mediaStorage: mediaStorage,
          v2Repo: v2Repo,
          resource: buildFacebookResource().copyWith(
            name: 'Barn Tour & Open House Schedule',
            description: 'Contact us for summer camp dates and directions.',
            url: 'https://example.com/barn-tour',
            skillTreeIds: const <String>[],
          ),
          metadataService: metadataService,
          brightness: Brightness.light,
          boundaryKey: desktopLightKey,
          busyBackground: true,
        );

        expect(find.text('Selected skills (0)'), findsOneWidget);
        expect(find.text('No skills selected yet.'), findsOneWidget);
        expect(
          find.byKey(const Key('noRecommendedSkillsMessage')),
          findsOneWidget,
        );
        await captureBoundaryArtifact(
          tester,
          find.byKey(desktopLightKey),
          'edit_resource_contrast_desktop_light.png',
        );

        // 3. Mobile Dark over busy Resource cards
        const mobileDarkKey = Key('editResourceContrastMobileDark');
        await _pumpEditDialog(
          tester,
          harness: harness,
          mediaStorage: mediaStorage,
          v2Repo: v2Repo,
          resource: buildFacebookResource().copyWith(
            name: 'Understanding Contact and Connection',
            description:
                'Elastic rein contact, rhythm, and relaxation in the '
                'Training Pyramid.',
            skillTreeIds: const ['rider.mounted.shoulder_in'],
          ),
          metadataService: metadataService,
          viewport: const Size(390, 844),
          boundaryKey: mobileDarkKey,
          busyBackground: true,
        );

        expect(
          find.byKey(const Key('suggestedSkill_rider.theory.training_pyramid')),
          findsOneWidget,
        );
        await captureBoundaryArtifact(
          tester,
          find.byKey(mobileDarkKey),
          'edit_resource_contrast_mobile_dark.png',
        );
        expect(tester.takeException(), isNull);
      } finally {
        debugNetworkImageHttpClientProvider = null;
      }
    },
  );
}
