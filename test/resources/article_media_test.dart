// ignore_for_file: lines_longer_than_80_chars

import 'dart:convert';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_anchors.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_body.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_media_editor.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_media_store.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_photo.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_video.dart';
import 'package:photo_view/photo_view.dart';

final png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
);

class MediaMemory implements ArticleMediaStore {
  int reads = 0;
  @override
  Future<Uint8List> read(ArticleImage image) async {
    reads++;
    return png;
  }

  @override
  Future<ArticleImage> upload(
    String uid,
    String draftId,
    String name,
    Uint8List bytes,
  ) async => ArticleImage(
    storagePath: 'resource_drafts/$uid/$draftId/p.png',
    generation: '1',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'YouTube extracts only ID and bounded time; never propagates arbitrary query or fragments',
    () {
      final video = ArticleVideo.parse(
        'https://youtu.be/dQw4w9WgXcQ?t=1m2s&tracking=secret#junk',
      )!;
      expect(video.id, 'dQw4w9WgXcQ');
      expect(video.startSeconds, 62);
      expect(
        video.watchUri.toString(),
        'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=62s',
      );
      expect(
        ArticleVideo.parse(
          'https://www.youtube.com/watch?v=dQw4w9WgXcQ&start=86400',
        )!.startSeconds,
        86400,
      );
      for (final input in [
        'https://evil.example/watch?v=dQw4w9WgXcQ',
        'https://youtube.com/watch?v=bad',
        'https://youtu.be/dQw4w9WgXcQ?t=-1',
        'https://youtu.be/dQw4w9WgXcQ?t=86401',
        'https://youtu.be/dQw4w9WgXcQ?t=abc',
      ]) {
        expect(() => ArticleVideo.parse(input), throwsFormatException);
      }
      expect(ArticleVideo.parse(''), isNull);
    },
  );
  test(
    'paragraph fingerprints survive insertion and distinguish duplicates',
    () {
      final before = articleAnchors(
        jsonEncode([
          {'insert': 'A\nB\nA\n'},
        ]),
      );
      final after = articleAnchors(
        jsonEncode([
          {'insert': 'New\nA\nB\nA\n'},
        ]),
      );
      expect(after.keys, containsAll(before.keys));
      expect(before.length, 3);
    },
  );
  testWidgets(
    'private helper uploads processed bytes and reads authenticated bytes without a download URL',
    (tester) async {
      final calls = <Map<String, dynamic>>[];
      final store = FirebaseArticleMediaStore(
        uidOverride: () => 'owner',
        requestOverride: (request) async {
          calls.add(request);
          return request['action'] == 'upload'
              ? {
                  'storagePath': 'resource_drafts/owner/d/p.png',
                  'generation': '1',
                }
              : {'bytes': base64Encode(png)};
        },
      );
      late ArticleImage image;
      await tester.runAsync(() async {
        image = await store.upload('owner', 'd', 'photo.png', png);
        expect(await store.read(image), png);
      });
      expect(image.url, isNull);
      expect(calls.map((c) => c['action']), ['upload', 'read']);
      expect(calls.first['contentType'], 'image/png');
      expect(calls.first.keys, isNot(contains('url')));
      await expectLater(
        store.read(
          const ArticleImage(
            storagePath: 'resource_drafts/other/d/p.png',
            generation: '1',
          ),
        ),
        throwsStateError,
      );
    },
  );
  test(
    'Resource and private draft map/copy preserve media, and explicit removals work',
    () {
      const photo = ArticleImage(
        storagePath: 'resource_drafts/owner/d/p.png',
        generation: '1',
        caption: 'Halt',
        altText: 'Square stance',
      );
      const draft = ResourceDraft(
        draftId: 'd',
        draftOwnerUid: 'owner',
        coverImage: photo,
        articleImages: [photo],
        videoId: 'dQw4w9WgXcQ',
        videoStartSeconds: 3,
      );
      final restored = ResourceDraft.fromMap('d', draft.toMap());
      expect(restored.articleImages.single.altText, 'Square stance');
      expect(restored.copyWith(title: 'New').videoId, draft.videoId);
      expect(
        restored
            .copyWith(coverImage: null, videoId: null, videoStartSeconds: null)
            .coverImage,
        isNull,
      );
      final resource = Resource(
        id: 'r',
        type: ResourceType.article,
        coverImage: photo,
        articleImages: [photo],
        videoId: draft.videoId,
      );
      final round = ResourceFirestoreMapper.fromMap(
        Map<String, dynamic>.from(
          ResourceFirestoreMapper.toFirestore(resource),
        ),
      );
      expect(
        round.copyWith(name: 'Updated').articleImages.single.caption,
        'Halt',
      );
      expect(ResourceType.values.length, 6);
    },
  );
  for (final width in [390.0, 1280.0]) {
    testWidgets(
      'anchored photos, captions, alt text and zoom render at $width',
      (tester) async {
        final semantics = tester.ensureSemantics();
        await tester.binding.setSurfaceSize(Size(width, 1100));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final content = jsonEncode([
          {'insert': 'First section\n'},
          {'insert': 'Second section\n'},
        ]);
        final anchor = articleAnchors(content).keys.first;
        final photos = [
          ArticleImage(
            storagePath: 'resource_drafts/owner/d/a.png',
            generation: '1',
            caption: 'First photo caption',
            altText: 'Front legs at halt',
            anchor: anchor,
          ),
          const ArticleImage(
            storagePath: 'resource_drafts/owner/d/b.png',
            generation: '1',
            caption: 'End caption',
          ),
        ];
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ArticleBody(
                  content: content,
                  articleImages: photos,
                  privateMediaStore: MediaMemory(),
                  published: true,
                  entriesOverride: const [],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('First photo caption'), findsOneWidget);
        expect(find.text('End caption'), findsOneWidget);
        final rich = tester
            .widgetList<Text>(find.byType(Text))
            .where(
              (t) => t.textSpan?.toPlainText().contains('section') ?? false,
            )
            .toList();
        expect(rich.length, 2);
        expect(
          tester.getTopLeft(find.text('First photo caption')).dy,
          lessThan(
            tester
                .getTopLeft(
                  find.textContaining('Second section', findRichText: true),
                )
                .dy,
          ),
        );
        expect(
          tester
              .widgetList<Semantics>(find.byType(Semantics))
              .any((s) => s.properties.label == 'Front legs at halt'),
          isTrue,
        );
        await tester.tap(
          find
              .descendant(
                of: find.byType(ArticlePhoto).first,
                matching: find.byType(InkWell),
              )
              .first,
        );
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(PhotoView), findsOneWidget);
        await tester.tap(find.byTooltip('Close photo'));
        await tester.pumpAndSettle();
        semantics.dispose();
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'YouTube fallback stays visible before/after load; player at least 200px high and narrow/mobile use launch card',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 390,
              child: ArticleVideoBlock(
                video: ArticleVideo('dQw4w9WgXcQ'),
                webOverride: true,
              ),
            ),
          ),
        ),
      );
      expect(find.text('Open in YouTube'), findsOneWidget);
      await tester.tap(find.text('Load YouTube player'));
      await tester.pump();
      final player = find
          .ancestor(
            of: find.text('Open this video in YouTube.'),
            matching: find.byType(SizedBox),
          )
          .first;
      expect(tester.getSize(player).height, greaterThanOrEqualTo(200));
      expect(find.text('Open in YouTube'), findsOneWidget);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 180,
              child: ArticleVideoBlock(
                key: ValueKey('narrow'),
                video: ArticleVideo('dQw4w9WgXcQ'),
                webOverride: true,
              ),
            ),
          ),
        ),
      );
      expect(find.text('Load YouTube player'), findsNothing);
      expect(find.text('Open in YouTube'), findsOneWidget);
    },
  );
  testWidgets(
    'external launch tries HTTPS browser then copies sanitized link on failure',
    (tester) async {
      var attempts = 0;
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ArticleVideoBlock(
              video: const ArticleVideo('dQw4w9WgXcQ', 5),
              webOverride: false,
              launcher: (_, __) async {
                attempts++;
                return false;
              },
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open in YouTube'));
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(copied, 'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=5s');
      expect(find.textContaining('Link copied'), findsOneWidget);
      expect(find.text('Open in YouTube'), findsOneWidget);
    },
  );
  testWidgets(
    'ArticleMediaEditor syncs async YouTube link and respects enabled flag',
    (tester) async {
      var draft = const ResourceDraft(
        draftId: 'd',
        draftOwnerUid: 'owner',
        content: r'[{"insert":"Paragraph one\n"}]',
      );
      Widget build({required bool enabled}) => MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ArticleMediaEditor(
              draft: draft,
              enabled: enabled,
              mediaStore: MediaMemory(),
              onChanged: (next) => draft = next,
              prepareDraft: () async => true,
              onBusy: (_) {},
              onValidation: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpWidget(build(enabled: true));
      await tester.tap(find.text('Photos and YouTube'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        isEmpty,
      );
      draft = draft.copyWith(videoId: 'dQw4w9WgXcQ', videoStartSeconds: 30);
      await tester.pumpWidget(build(enabled: false));
      await tester.pumpAndSettle();
      final videoField = tester.widget<TextField>(find.byType(TextField));
      expect(
        videoField.controller?.text,
        'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=30s',
      );
      expect(videoField.enabled, isFalse);
      final coverButton = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Add cover photo'),
      );
      expect(coverButton.onPressed, isNull);
    },
  );
}
