// ignore_for_file: lines_longer_than_80_chars, experimental_member_use
import 'dart:convert';
import 'dart:io';

import 'package:database_repository/database_repository.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_body.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_delta.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_editor_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MemoryArticles implements ArticleStore {
  ResourceDraft? draft;
  int saves = 0;
  @override
  Future<Resource?> getPublished(String id) async => null;
  @override
  Future<void> deleteDraft(String id) async {
    draft = null;
  }

  @override
  String newId() => 'draft';
  @override
  Future<ResourceDraft?> get(String id) async => draft;
  @override
  Future<void> save(
    ResourceDraft value, {
    required int expectedRevision,
  }) async {
    draft = value;
    saves++;
  }

  @override
  Stream<List<ResourceDraft>> watchMine(String uid) =>
      Stream.value(draft == null ? [] : [draft!]);
  @override
  Future<String> publish(
    String draftId,
    int revision,
    String operationId, {
    int expectedArticleRevision = 0,
  }) async => draftId;
}

MaterialApp app(Widget child) => MaterialApp(
  localizationsDelegates: const [
    quill.FlutterQuillLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  home: child,
);
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
    'strict Delta rejects malformed/embedded/unsafe styles and enforces body caps',
    () {
      for (final body in [
        '{}',
        '[]',
        'null',
        '[{"retain":1}]',
        '[{"insert":{"image":"url"}}]',
        '[{"insert":"x"}]',
        jsonEncode([
          {
            'insert': 'x\n',
            'attributes': {'color': 'red'},
          },
        ]),
        jsonEncode([
          {'insert': '<script>x</script>\n'},
        ]),
        jsonEncode([
          {
            'insert': 'x',
            'attributes': {'header': 2},
          },
          {'insert': '\n'},
        ]),
        jsonEncode([
          {
            'insert': '\n',
            'attributes': {'list': 'bullet', 'header': 2},
          },
        ]),
        jsonEncode([
          {'insert': '${'x' * 102401}\n'},
        ]),
        jsonEncode(List.filled(2049, {'insert': '\n'})),
      ]) {
        expect(() => ArticleDelta.parse(body), throwsA(isA<FormatException>()));
      }
      expect(ArticleDelta.parse(r'[{"insert":"Halt\n"}]').text, 'Halt\n');
      expect(articlePlainPaste('a\r\nb\rc\u0000'), 'a\nb\nc');
    },
  );
  test(
    'article additive fields survive mapper/copyWith while all six and legacy types stay compatible',
    () {
      for (final type in [null, ...ResourceType.values]) {
        final resource = Resource.fromMap({
          'id': 'r',
          if (type != null) 'type': type.name,
        });
        expect(resource.type, type);
        expect(resource.status, isNull);
      }
      final r = Resource(
        id: 'a',
        type: ResourceType.article,
        contentFormat: 'quill_delta_v1',
        contentSchemaVersion: 1,
        articleRevision: 1,
        publishedAt: DateTime.utc(2026),
        lastPublishOperationId: 'op',
        lastEditByUid: 'owner',
      );
      final loaded = ResourceFirestoreMapper.fromMap(
        Map<String, dynamic>.from(
          ResourceFirestoreMapper.toFirestore(r.copyWith(name: 'new')),
        ),
      );
      expect(loaded.articleRevision, 1);
      expect(loaded.contentFormat, 'quill_delta_v1');
      expect(loaded.publishedAt?.isAtSameMomentAs(DateTime.utc(2026)), isTrue);
      expect(loaded.lastEditByUid, 'owner');
    },
  );
  test(
    'all 18 observed legacy type/status shapes remain visible and round-trip',
    () {
      final shapes =
          jsonDecode(
                File(
                  'test/resources/legacy_resource_shapes.json',
                ).readAsStringSync(),
              )
              as List;
      expect(shapes, hasLength(18));
      for (final shape in shapes) {
        final r = Resource.fromMap(Map<String, dynamic>.from(shape as Map));
        final roundTrip = Resource.fromMap(
          Map<String, dynamic>.from(r.toMap()),
        );
        expect(roundTrip.type, r.type);
        expect(roundTrip.status, r.status);
        expect(r.status, isNot(ResourceStatus.pending));
      }
    },
  );
  test(
    'private repository saves/reopens with revision conflicts and owner-scoped lists',
    () async {
      final db = FakeFirebaseFirestore();
      final repo = ResourceDraftsRepository(firestore: db);
      const draft = ResourceDraft(
        draftId: 'd',
        draftOwnerUid: 'owner',
        title: 'A halt',
      );
      await repo.save(draft, expectedRevision: 0);
      expect((await repo.get('d'))?.draftRevision, 1);
      await expectLater(
        repo.save(draft, expectedRevision: 0),
        throwsStateError,
      );
      await repo.save(draft, expectedRevision: 1);
      expect((await repo.get('d'))?.draftRevision, 2);
      expect(await repo.watchMine('other').first, isEmpty);
      expect((await repo.watchMine('owner').first).single.title, 'A halt');
      await repo.delete('d');
      expect(await repo.get('d'), isNull);
      await expectLater(
        repo.save(draft, expectedRevision: 2),
        throwsStateError,
      );
    },
  );
  testWidgets(
    'styled multiword Dictionary matches cross runs and link once across the article',
    (tester) async {
      final entries = [
        DictionaryEntry({
          'id': 'half-halt',
          'slug': 'half-halt',
          'term': 'Half-Halt',
          'synonyms': ['half halt'],
          'status': 'published',
          'contextual': true,
        }),
      ];
      await tester.pumpWidget(
        app(
          Scaffold(
            body: ArticleBody(
              entriesOverride: entries,
              content: jsonEncode([
                {
                  'insert': 'Half ',
                  'attributes': {'bold': true},
                },
                {'insert': 'halt'},
                {'insert': '\n'},
                {'insert': 'Half halt again\n'},
              ]),
            ),
          ),
        ),
      );
      final rich = tester.widgetList<RichText>(find.byType(RichText));
      final spans = <TextSpan>[];
      void collect(InlineSpan span) {
        if (span is TextSpan) {
          spans.add(span);
          for (final c in span.children ?? <InlineSpan>[]) {
            collect(c);
          }
        }
      }

      for (final widget in rich) {
        collect(widget.text);
      }
      final links = spans
          .where((s) => s.recognizer is TapGestureRecognizer)
          .toList();
      expect(links.map((s) => s.text).join(), 'Half halt');
      expect(links.map((s) => s.recognizer).toSet(), hasLength(1));
      expect(links.first.style?.fontWeight, FontWeight.bold);
      expect(find.byType(SelectionArea), findsOneWidget);
    },
  );
  testWidgets('malformed and unknown format show a safe readable fallback', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        const ArticleBody(content: '<script>x</script>', entriesOverride: []),
      ),
    );
    expect(
      find.text('This article format cannot be displayed.'),
      findsOneWidget,
    );
  });
  for (final width in [390.0, 1280.0]) {
    testWidgets(
      'six-button editor reopens, pastes plain text, formats/undoes and previews at $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final store = MemoryArticles()
          ..draft = const ResourceDraft(
            draftId: 'draft',
            draftOwnerUid: 'owner',
            title: 'A halt',
            content: r'[{"insert":"A balanced halt\n"}]',
          );
        await tester.pumpWidget(
          app(
            ArticleEditorView(
              uid: 'owner',
              store: store,
              draftId: 'draft',
              skillSelector: false,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byType(quill.QuillToolbarToggleStyleButton),
          findsNWidgets(6),
        );
        final controller = tester
            .widget<quill.QuillEditor>(find.byType(quill.QuillEditor))
            .controller;
        // Exercise composing and committing non-ASCII text through Quill's
        // actual text-input client, before testing keyboard/context-menu paste.
        tester
            .widget<quill.QuillEditor>(find.byType(quill.QuillEditor))
            .focusNode
            .requestFocus();
        await tester.pump();
        tester.testTextInput.updateEditingValue(
          const TextEditingValue(
            text: '馬歩\n',
            selection: TextSelection.collapsed(offset: 2),
            composing: TextRange(start: 0, end: 2),
          ),
        );
        await tester.pump();
        tester.testTextInput.updateEditingValue(
          const TextEditingValue(
            text: '馬歩\n',
            selection: TextSelection.collapsed(offset: 2),
          ),
        );
        await tester.pump();
        expect(controller.document.toPlainText(), contains('馬歩'));
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.getData') {
                return {'text': 'Plain\r\npaste'};
              }
              return null;
            });
        addTearDown(
          () => TestDefaultBinaryMessengerBinding
              .instance
              .defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null),
        );
        controller.updateSelection(
          const TextSelection.collapsed(offset: 0),
          quill.ChangeSource.local,
        );
        await controller.clipboardPaste();
        expect(controller.document.toPlainText(), startsWith('Plain\npaste'));
        controller
          ..updateSelection(
            const TextSelection(baseOffset: 0, extentOffset: 5),
            quill.ChangeSource.local,
          )
          ..formatSelection(quill.Attribute.bold);
        expect(
          jsonEncode(controller.document.toDelta().toJson()),
          contains('bold'),
        );
        controller.undo();
        ArticleDelta.parse(jsonEncode(controller.document.toDelta().toJson()));
        await tester.pump();
        await tester.scrollUntilVisible(
          find.text('Preview'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Preview'));
        await tester.pumpAndSettle();
        expect(store.saves, 1);
        expect(find.byType(ArticleBody), findsOneWidget);
        expect(
          find.text('Preview — only you can see this draft.'),
          findsOneWidget,
        );
      },
    );
  }

  test(
    'createResourceWithServerTimestamps rejects direct article writes',
    () async {
      final repo = ResourcesRepository(firestore: FakeFirebaseFirestore());
      await expectLater(
        repo.createResourceWithServerTimestamps(
          resource: Resource(
            id: 'art',
            type: ResourceType.article,
            name: 'Test',
          ),
        ),
        throwsUnsupportedError,
      );
    },
  );

  testWidgets(
    'previewing an empty or unchanged saved draft behaves cleanly without redundant saves',
    (tester) async {
      final store = MemoryArticles();
      await tester.pumpWidget(
        app(
          ArticleEditorView(uid: 'owner', store: store, skillSelector: false),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Preview'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Preview'));
      await tester.pumpAndSettle();
      expect(store.saves, 1);
      expect(find.text('Add some article text to preview it.'), findsOneWidget);
      expect(
        find.text('This article format cannot be displayed.'),
        findsNothing,
      );
      await tester.tap(find.text('Keep writing'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Preview'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Preview'));
      await tester.pumpAndSettle();
      // Unchanged already-saved draft should not trigger a second cloud write.
      expect(store.saves, 1);
    },
  );

  testWidgets(
    'failed draft load shows recovery state instead of an editable empty form',
    (tester) async {
      final store = MemoryArticles();
      await tester.pumpWidget(
        app(
          ArticleEditorView(
            uid: 'owner',
            store: store,
            draftId: 'missing-draft',
            skillSelector: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Back to My Drafts'), findsOneWidget);
      expect(find.text('Save draft'), findsNothing);
      expect(find.text('Publish'), findsNothing);
    },
  );
}
