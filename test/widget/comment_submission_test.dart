import 'dart:async';

import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/create_comment_dialog.dart';
import 'package:mocktail/mocktail.dart';

import '../support/app_test_harness.dart';

void main() {
  late MockResourcesRepository store;
  final rider = RiderProfile(
    id: 'member',
    email: 'a@example.com',
    name: 'Alex',
  );
  final original = Comment.fromMap({
    'id': 'original',
    'date': DateTime.utc(2026),
    'resourceId': 'guide',
    'comment': 'Older plain text',
    'user': {'id': rider.email, 'name': rider.name},
  });

  setUpAll(() => registerFallbackValue(original));
  setUp(() => store = MockResourcesRepository());

  Future<quill.QuillController> open(
    WidgetTester tester, {
    Comment? comment,
    bool editing = false,
    double scale = 1,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      RepositoryProvider<ResourcesStore>.value(
        value: store,
        child: MaterialApp(
          localizationsDelegates: const [
            quill.FlutterQuillLocalizations.delegate,
          ],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showAppGlassDialog<void>(
                  context: context,
                  builder: (_) => CreateCommentDialog(
                    isEdit: editing,
                    comment: comment,
                    usersProfile: rider,
                    resource: Resource(
                      id: 'guide',
                      name: 'Leading',
                      comments: [original],
                    ),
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
    return tester
        .widget<quill.QuillEditor>(find.byType(quill.QuillEditor))
        .controller;
  }

  testWidgets('a failed send keeps the same editor and retries once', (
    tester,
  ) async {
    final request = Completer<Resource>();
    var attempts = 0;
    when(
      () => store.saveComment(comment: any(named: 'comment'), isEdit: false),
    ).thenAnswer(
      (_) => ++attempts == 1
          ? request.future
          : Future.value(Resource(id: 'guide')),
    );
    final editor = await open(tester);
    editor.replaceText(0, 0, 'My note', null);
    await tester.pump();
    await tester.tap(find.text('Send Comment'));
    await tester.tap(find.text('Send Comment'));
    await tester.pumpAndSettle();
    expect(attempts, 1);
    expect(editor.readOnly, isTrue);
    expect(find.text('Sending…'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.tapAt(const Offset(1, 1));
    await tester.pumpAndSettle();
    expect(find.byType(CreateCommentDialog), findsOneWidget);
    expect(find.text('Comment posted.'), findsNothing);
    request.completeError(Exception('private debug text'));
    await tester.pumpAndSettle();
    expect(find.textContaining('private debug text'), findsNothing);
    expect(find.textContaining('Please try again.'), findsOneWidget);
    expect(editor.readOnly, isFalse);
    expect(editor.document.toPlainText(), 'My note\n');
    editor.replaceText(7, 0, ' revised', null);
    await tester.pump();
    await tester.tap(find.text('Send Comment'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.byType(CreateCommentDialog), findsNothing);
    expect(find.text('Comment posted.'), findsOneWidget);
    final writes = verify(
      () => store.saveComment(
        comment: captureAny(named: 'comment'),
        isEdit: false,
      ),
    ).captured.cast<Comment>();
    expect(writes.first.id, writes.last.id);
    expect(writes.last.comment, contains('My note revised'));
  });

  testWidgets('deleting a resource leaves the reply available to copy', (
    tester,
  ) async {
    when(
      () => store.saveComment(comment: any(named: 'comment'), isEdit: false),
    ).thenThrow(
      const RepositoryException(
        kind: RepositoryFailureKind.notFound,
        message: 'Firestore document missing',
      ),
    );
    final editor = await open(tester, comment: original, scale: 2);
    editor.replaceText(0, 0, 'Still here', null);
    await tester.pump();
    await tester.tap(find.text('Send Comment'));
    await tester.pumpAndSettle();
    expect(find.textContaining('This resource was deleted.'), findsOneWidget);
    expect(editor.document.toPlainText(), 'Still here\n');
    expect(find.text('Send Comment'), findsNothing);
    expect(find.text('Comment posted.'), findsNothing);
    final attempted =
        verify(
              () => store.saveComment(
                comment: captureAny(named: 'comment'),
                isEdit: false,
              ),
            ).captured.single
            as Comment;
    expect(attempted.parentId, original.id);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(CreateCommentDialog), findsNothing);
  });

  testWidgets('editing a legacy comment waits for acknowledgement', (
    tester,
  ) async {
    final request = Completer<Resource>();
    when(
      () => store.saveComment(comment: any(named: 'comment'), isEdit: true),
    ).thenAnswer((_) => request.future);
    final editor = await open(tester, comment: original, editing: true);
    expect(editor.document.toPlainText(), 'Older plain text\n');
    editor.replaceText(0, 5, 'New', null);
    await tester.pump();
    await tester.tap(find.text('Send Comment'));
    await tester.pumpAndSettle();
    expect(find.byType(CreateCommentDialog), findsOneWidget);
    request.complete(Resource(id: 'guide'));
    await tester.pumpAndSettle();
    expect(find.text('Comment updated.'), findsOneWidget);
    final saved =
        verify(
              () => store.saveComment(
                comment: captureAny(named: 'comment'),
                isEdit: true,
              ),
            ).captured.single
            as Comment;
    expect(saved.id, original.id);
    expect(saved.comment, contains('New plain text'));
  });
}
