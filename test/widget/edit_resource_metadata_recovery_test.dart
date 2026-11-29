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
                  body: Center(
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
}
