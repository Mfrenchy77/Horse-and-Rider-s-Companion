import 'dart:async';

import 'package:database_repository/database_repository.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_drafts_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_recovery.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_service.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

class _Store extends Mock implements ArticleStore {}

void main() {
  const draft = ResourceDraft(
    draftId: 'first',
    draftOwnerUid: 'owner',
    title: 'Leading safely',
  );
  const edit = ResourceDraft(
    draftId: 'changes',
    draftOwnerUid: 'owner',
    linkedResourceId: 'published',
    title: 'Trail ride',
    baseArticleRevision: 3,
  );
  late _Auth auth;
  late _Store store;
  late StreamController<List<ResourceDraft>> drafts;
  final backup = PreferencesArticleRecovery.shared;
  var failRemoval = false;

  setUp(() {
    // The standard preferences fake always succeeds. Simulate a device
    // refusing a deletion even after the plugin updated its in-memory cache.
    SharedPreferences.resetStatic();
    failRemoval = false;
    final values = <String, String>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/shared_preferences'),
          (call) async {
            if (call.method == 'getAll') return values;
            final args = call.arguments as Map;
            final key = args['key'] as String;
            if (call.method == 'remove') {
              if (failRemoval) return false;
              values.remove(key);
            } else if (call.method == 'setString') {
              values[key] = args['value'] as String;
            }
            return true;
          },
        );
    auth = _Auth();
    final user = _User();
    when(() => user.uid).thenReturn('owner');
    when(() => user.emailVerified).thenReturn(true);
    when(() => auth.currentUser).thenReturn(user);
    when(auth.authStateChanges).thenAnswer((_) => const Stream.empty());
    store = _Store();
    drafts = StreamController<List<ResourceDraft>>();
    addTearDown(drafts.close);
    when(() => store.watchMine('owner')).thenAnswer((_) => drafts.stream);
  });

  Future<void> open(WidgetTester tester, List<ResourceDraft> items) async {
    drafts.add(items);
    await tester.pumpWidget(
      MaterialApp(
        home: ArticleDraftsPage(auth: auth, store: store),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('an edit stays private and feedback waits for the cloud', (
    tester,
  ) async {
    final ack = Completer<void>();
    when(() => store.deleteDraft('changes')).thenAnswer((_) => ack.future);
    await open(tester, [edit]);
    await tester.tap(find.byTooltip('Delete private edit'));
    await tester.pumpAndSettle();
    expect(find.textContaining('published article will stay'), findsOneWidget);
    await tester.tap(find.text('Delete edit'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<IconButton>(find.byType(IconButton)).onPressed,
      isNull,
    );
    drafts.add([]);
    await tester.pumpAndSettle();
    expect(find.text('Trail ride'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    ack.complete();
    await tester.pumpAndSettle();
    expect(
      find.text('Private edit deleted. The published article is unchanged.'),
      findsOneWidget,
    );
    verify(() => store.deleteDraft('changes')).called(1);
    verifyNever(() => store.deleteDraft('published'));
  });

  testWidgets('device-only unpublished draft can be kept or deleted', (
    tester,
  ) async {
    await backup.write(
      const ArticleRecoveryRecord(draft: draft, baseDraftRevision: 0),
    );
    await open(tester, []);
    await tester.tap(find.byTooltip('Delete draft'));
    await tester.pumpAndSettle();
    expect(find.textContaining('this unpublished draft'), findsOneWidget);
    expect(find.textContaining('published article'), findsNothing);
    await tester.tap(find.text('Keep draft'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    expect(await backup.read('owner', 'first'), isNotNull);
    await tester.tap(find.byTooltip('Delete draft'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete draft'));
    await tester.pumpAndSettle();
    expect(find.text('Private draft deleted.'), findsOneWidget);
    expect(find.text('Leading safely'), findsNothing);
    expect(await backup.read('owner', 'first'), isNull);
    verifyNever(() => store.deleteDraft(any()));
  });

  testWidgets('a device failure never reports the local copy as deleted', (
    tester,
  ) async {
    await backup.write(
      const ArticleRecoveryRecord(draft: draft, baseDraftRevision: 0),
    );
    failRemoval = true;
    await open(tester, []);
    await tester.tap(find.byTooltip('Delete draft'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete draft'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not remove the copy'), findsOneWidget);
    expect(find.text('Private draft deleted.'), findsNothing);
    expect(await backup.read('owner', 'first'), isNotNull);
    verifyNever(() => store.deleteDraft(any()));
  });

  testWidgets('failed deletion keeps the recovery copy and allows retry', (
    tester,
  ) async {
    await backup.write(
      const ArticleRecoveryRecord(draft: draft, baseDraftRevision: 1),
    );
    when(() => store.deleteDraft('first')).thenThrow(StateError('offline'));
    await open(tester, [draft]);
    await tester.tap(find.byTooltip('Delete draft'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete draft'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not delete this draft.'), findsOneWidget);
    expect(find.text('Private draft deleted.'), findsNothing);
    expect(await backup.read('owner', 'first'), isNotNull);
    await tester.tap(find.byTooltip('Delete draft'));
    await tester.pumpAndSettle();
    expect(find.text('Delete private draft?'), findsOneWidget);
  });

  testWidgets('an account change invalidates an open confirmation', (
    tester,
  ) async {
    await open(tester, [draft]);
    await tester.tap(find.byTooltip('Delete draft'));
    await tester.pumpAndSettle();
    when(() => auth.currentUser).thenReturn(null);
    await tester.tap(find.text('Delete draft'));
    await tester.pumpAndSettle();
    verifyNever(() => store.deleteDraft(any()));
    expect(find.byType(SnackBar), findsNothing);
  });
}
