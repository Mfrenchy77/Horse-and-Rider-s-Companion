// ignore_for_file: lines_longer_than_80_chars
import 'dart:async';

import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_draft_session.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_editor_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_logout.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_recovery.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const content = r'[{"insert":"A balanced halt\n"}]';

class MemoryRecovery implements ArticleRecoveryStore {
  final records = <String, ArticleRecoveryRecord>{};
  String key(String uid, String id) => '$uid/$id';
  @override
  Future<ArticleRecoveryRecord?> read(String uid, String id) async =>
      records[key(uid, id)];
  @override
  Future<void> write(ArticleRecoveryRecord r) async {
    records[key(r.draft.draftOwnerUid, r.draft.draftId)] = r;
  }

  @override
  Future<void> remove(String uid, String id) async {
    records.remove(key(uid, id));
  }

  @override
  Future<void> clearAccount(String uid) async {
    records.removeWhere((_, r) => r.draft.draftOwnerUid == uid);
  }

  @override
  Future<bool> hasDirty(String uid) async =>
      records.values.any((r) => r.draft.draftOwnerUid == uid && r.isDirty);
  @override
  Future<List<ArticleRecoveryRecord>> list(String uid) async =>
      records.values.where((r) => r.draft.draftOwnerUid == uid).toList();
}

class EditingStore implements ArticleStore {
  final drafts = <String, ResourceDraft>{};
  Resource? article = Resource(
    id: 'live',
    type: ResourceType.article,
    status: ResourceStatus.published,
    authorUid: 'original',
    authorName: 'Original author',
    articleRevision: 3,
    name: 'Cloud lesson',
    description: 'Summary',
    content: content,
    skillTreeIds: ['a'],
  );
  bool offline = false;
  bool loseReply = false;
  Completer<void>? gate;
  int writes = 0;
  int concurrent = 0;
  int maxConcurrent = 0;
  int id = 0;
  Error? publishError;
  int? expectedArticle;
  @override
  String newId() => 'draft-${++id}';
  @override
  Future<ResourceDraft?> get(String id) async {
    if (offline) throw StateError('offline');
    return drafts[id];
  }

  @override
  Future<Resource?> getPublished(String id) async => article;
  @override
  Future<void> deleteDraft(String id) async {
    drafts.remove(id);
  }

  @override
  Stream<List<ResourceDraft>> watchMine(String uid) =>
      Stream.value(drafts.values.where((d) => d.draftOwnerUid == uid).toList());
  @override
  Future<void> save(ResourceDraft d, {required int expectedRevision}) async {
    concurrent++;
    if (concurrent > maxConcurrent) maxConcurrent = concurrent;
    try {
      if (offline) throw StateError('offline');
      if (gate != null) await gate!.future;
      if ((drafts[d.draftId]?.draftRevision ?? 0) != expectedRevision) {
        throw StateError('draft_changed');
      }
      drafts[d.draftId] = d.copyWith(draftRevision: expectedRevision + 1);
      writes++;
      if (loseReply) {
        loseReply = false;
        throw TimeoutException('reply lost');
      }
    } finally {
      concurrent--;
    }
  }

  @override
  Future<String> publish(
    String id,
    int revision,
    String operationId, {
    int expectedArticleRevision = 0,
  }) async {
    expectedArticle = expectedArticleRevision;
    if (publishError != null) throw publishError!;
    return 'live';
  }
}

ResourceDraft draft({
  String uid = 'owner',
  String id = 'd',
  String title = 'First',
}) => ResourceDraft(
  draftId: id,
  draftOwnerUid: uid,
  title: title,
  content: content,
);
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
    'published edit snapshots separate draft owner from original author and preserve base links',
    () async {
      final store = EditingStore();
      final d = await createArticleEditDraft(store, 'live', 'editor');
      expect(d.draftOwnerUid, 'editor');
      expect(d.linkedResourceId, 'live');
      expect(d.baseArticleRevision, 3);
      expect(d.baseSkillTreeIds, ['a']);
      expect(d.skillTreeIdsDirty, isFalse);
      expect(store.article!.authorUid, 'original');
      expect(d.toMap().containsKey('authorUid'), isFalse);
    },
  );
  test(
    'UID/draft namespaces are collision-safe and cleanup cannot clear another account',
    () async {
      final recovery = PreferencesArticleRecovery.shared;
      await recovery.write(
        ArticleRecoveryRecord(
          draft: draft(uid: 'a', id: 'b_c'),
          baseDraftRevision: 1,
        ),
      );
      await recovery.write(
        ArticleRecoveryRecord(
          draft: draft(uid: 'a_b', id: 'c'),
          baseDraftRevision: 2,
        ),
      );
      expect(
        PreferencesArticleRecovery.key('a', 'b_c'),
        isNot(PreferencesArticleRecovery.key('a_b', 'c')),
      );
      expect(await recovery.read('wrong', 'b_c'), isNull);
      final raw = ArticleRecoveryRecord(
        draft: draft(uid: 'a'),
        baseDraftRevision: 1,
      ).toMap();
      expect(ArticleRecoveryRecord.parse(raw.toString(), 'b', 'd'), isNull);
      await recovery.clearAccount('a');
      expect(await recovery.hasDirty('a'), isFalse);
      expect((await recovery.list('a_b')).single.baseDraftRevision, 2);
    },
  );
  test(
    'serialized saves coalesce edits during an in-flight save and flush the latest payload',
    () async {
      final store = EditingStore()..gate = Completer<void>();
      final local = MemoryRecovery();
      final s = ArticleDraftSession(
        draft: draft(),
        revision: 0,
        store: store,
        recovery: local,
      );
      addTearDown(s.dispose);
      s.edit(draft(title: 'one'));
      final first = s.flush();
      await Future<void>.delayed(Duration.zero);
      s.edit(draft(title: 'two'));
      final second = s.flush();
      store.gate!.complete();
      expect(await first, isTrue);
      expect(await second, isTrue);
      expect(store.maxConcurrent, 1);
      expect(store.drafts['d']!.title, 'two');
      expect(s.revision, 2);
      expect(s.dirty, isFalse);
      expect(local.records, isEmpty);
    },
  );
  test(
    'offline save keeps a device copy; retry resolves lost acknowledgements without double-saving',
    () async {
      final store = EditingStore()..offline = true;
      final local = MemoryRecovery();
      final s = ArticleDraftSession(
        draft: draft(),
        revision: 0,
        store: store,
        recovery: local,
      );
      addTearDown(s.dispose);
      s.edit(draft(title: 'offline'));
      expect(await s.flush(), isFalse);
      expect(s.status, 'Saved on this device only');
      expect((await local.read('owner', 'd'))!.isDirty, isTrue);
      store
        ..offline = false
        ..loseReply = true;
      expect(await s.flush(), isFalse);
      expect(store.writes, 1);
      expect(await s.flush(), isTrue);
      expect(store.writes, 1);
      expect(s.revision, 1);
      expect(local.records, isEmpty);
    },
  );
  test(
    'account change invalidates saves immediately and clears only the old account backups',
    () async {
      final store = EditingStore()..gate = Completer<void>();
      final local = MemoryRecovery();
      final a = ArticleDraftSession(
        draft: draft(),
        revision: 0,
        store: store,
        recovery: local,
      );
      addTearDown(a.dispose);
      final b = ArticleDraftSession(
        draft: draft(uid: 'other', id: 'b'),
        revision: 0,
        store: store,
        recovery: local,
      );
      addTearDown(b.dispose);
      a.edit(draft());
      b.edit(draft(uid: 'other', id: 'b'));
      await a.persist();
      await b.persist();
      final saving = a.flush();
      await Future<void>.delayed(Duration.zero);
      await ArticleDraftAccounts.clearAccount('owner');
      store.gate!.complete();
      expect(await saving, isFalse);
      expect(a.active, isFalse);
      expect(await local.read('owner', 'd'), isNull);
      expect(await local.read('other', 'b'), isNotNull);
      a.edit(draft(title: 'must not save'));
      expect(await a.flush(), isFalse);
    },
  );
  for (final code in ['article_changed', 'skills_changed', 'target_deleted']) {
    testWidgets(
      'published edit opens/reopens and handles $code without changing public data',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final store = EditingStore()..publishError = StateError(code);
        final local = MemoryRecovery();
        await tester.pumpWidget(
          app(
            ArticleEditorView(
              uid: 'editor',
              store: store,
              resourceId: 'live',
              skillSelector: false,
              recovery: local,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Cloud lesson'), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('articleTitle')),
          'Edited private lesson',
        );
        await tester.scrollUntilVisible(
          find.text('Publish updates'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Publish updates'));
        await tester.pumpAndSettle();
        expect(store.expectedArticle, 3);
        expect(store.article!.name, 'Cloud lesson');
        expect(find.textContaining('draft is'), findsOneWidget);
        expect(store.drafts.values.single.title, 'Edited private lesson');
        final id = store.drafts.keys.single;
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await tester.pumpWidget(
          app(
            ArticleEditorView(
              uid: 'editor',
              store: store,
              draftId: id,
              skillSelector: false,
              recovery: local,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Edited private lesson'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      },
    );
  }
  testWidgets(
    'restoring device work is explicit and Preview flushes it before rendering',
    (tester) async {
      final store = EditingStore();
      store.drafts['d'] = draft(title: 'Cloud');
      final local = MemoryRecovery();
      await local.write(
        ArticleRecoveryRecord(
          draft: draft(title: 'Recovered'),
          baseDraftRevision: 1,
        ),
      );
      await tester.pumpWidget(
        app(
          ArticleEditorView(
            uid: 'owner',
            store: store,
            draftId: 'd',
            skillSelector: false,
            recovery: local,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Restore device copy'), findsOneWidget);
      await tester.tap(find.text('Restore device copy'));
      await tester.pump();
      await tester.scrollUntilVisible(
        find.text('Preview'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Preview'));
      await tester.pumpAndSettle();
      expect(store.drafts['d']!.title, 'Recovered');
      expect(find.text('Recovered'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );
  testWidgets('logout warns before clearing unsynced account recovery', (
    tester,
  ) async {
    await PreferencesArticleRecovery.shared.write(
      ArticleRecoveryRecord(draft: draft(), baseDraftRevision: 0),
    );
    var loggedOut = false;
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => confirmArticleLogout(context, 'owner', () async {
              await ArticleDraftAccounts.clearAccount('owner');
              loggedOut = true;
            }),
            child: const Text('Sign out'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Unsynced article changes'), findsOneWidget);
    await tester.tap(find.text('Stay signed in'));
    await tester.pumpAndSettle();
    expect(loggedOut, isFalse);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear copies and sign out'));
    await tester.pumpAndSettle();
    expect(loggedOut, isTrue);
    expect(await PreferencesArticleRecovery.shared.hasDirty('owner'), isFalse);
  });

  test('PreferencesArticleRecovery.shared returns a single serialized instance', () {
    expect(
      identical(
        PreferencesArticleRecovery.shared,
        PreferencesArticleRecovery.shared,
      ),
      isTrue,
    );
  });

  testWidgets(
    'unresolved recovery disables Save/Preview; Keep cloud version resets status',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = EditingStore();
      store.drafts['d'] = draft(title: 'Cloud').copyWith(draftRevision: 2);
      final local = MemoryRecovery();
      await local.write(
        ArticleRecoveryRecord(
          draft: draft(title: 'Device edit'),
          baseDraftRevision: 2,
        ),
      );
      await tester.pumpWidget(
        app(
          ArticleEditorView(
            uid: 'owner',
            store: store,
            draftId: 'd',
            skillSelector: false,
            recovery: local,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final saveBtn = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Save draft'),
      );
      final previewBtn = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Preview'),
      );
      expect(saveBtn.onPressed, isNull);
      expect(previewBtn.onPressed, isNull);

      await tester.tap(find.text('Keep cloud version'));
      await tester.pumpAndSettle();
      expect(find.text('Private draft · Saved to cloud'), findsOneWidget);
      expect(await local.read('owner', 'd'), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets(
    'device-only draft offers Continue editing or Discard instead of Keep cloud version, and autoRestoreRecovery opens directly',
    (tester) async {
      final store = EditingStore();
      final local = MemoryRecovery();
      await local.write(
        ArticleRecoveryRecord(
          draft: draft(id: 'local-only', title: 'Offline copy'),
          baseDraftRevision: 0,
        ),
      );
      await tester.pumpWidget(
        app(
          ArticleEditorView(
            uid: 'owner',
            store: store,
            draftId: 'local-only',
            skillSelector: false,
            recovery: local,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Continue editing'), findsOneWidget);
      expect(find.text('Discard device copy'), findsOneWidget);
      expect(find.text('Keep cloud version'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();

      await tester.pumpWidget(
        app(
          ArticleEditorView(
            uid: 'owner',
            store: store,
            draftId: 'local-only',
            skillSelector: false,
            recovery: local,
            autoRestoreRecovery: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Continue editing'), findsNothing);
      expect(find.text('Offline copy'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );
}
