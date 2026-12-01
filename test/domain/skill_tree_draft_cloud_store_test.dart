import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:database_repository/database_repository.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';

class _Auth extends Mock implements FirebaseAuth {}

const _draftPath = 'SkillTreeCurriculumDrafts/default';
const _family = {
  'id': 'rider.husbandry.care',
  'schemaVersion': 2,
  'subject': 'rider',
  'realm': 'Husbandry',
  'name': 'Horse care',
  'description': 'Notice your horse’s everyday needs.',
  'sortOrder': 1,
};

http.Response _result(Map<String, dynamic> data) => http.Response(
  jsonEncode({'result': data}),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  late FakeFirebaseFirestore firestore;
  late DocumentReference<Map<String, dynamic>> draftRef;
  late Uri fetchEndpoint;

  setUp(() {
    firestore = FakeFirebaseFirestore();
    draftRef = firestore.doc(_draftPath);
    fetchEndpoint = Uri.parse('https://example.test/fetch');
  });

  CloudSkillTreeDraftStore makeStore(MockClient client) =>
      CloudSkillTreeDraftStore(
        firestore: firestore,
        auth: _Auth(),
        httpClient: client,
        tokenProvider: () async => 'test-admin-token',
        fetchEndpoint: fetchEndpoint,
        saveEndpoint: Uri.parse('https://example.test/save'),
        discardEndpoint: Uri.parse('https://example.test/discard'),
        publishEndpoint: Uri.parse('https://example.test/publish'),
      );

  test(
    'reads missing and legacy inline drafts without calling the service',
    () async {
      final store = makeStore(
        MockClient((_) async => fail('Unexpected callable')),
      );
      expect(await store.fetchDraft(), isNull);

      final now = DateTime.utc(2026, 11, 30);
      await draftRef.set({
        'schemaVersion': 2,
        'families': [_family],
        'skills': <Map<String, dynamic>>[],
        'updatedAt': Timestamp.fromDate(now),
        'updatedByName': 'Legacy admin',
      });

      final draft = await store.fetchDraft();
      expect(draft?.families.single.name, 'Horse care');
      expect(draft?.updatedAt?.toUtc(), now);
      expect(draft?.updatedByName, 'Legacy admin');
    },
  );

  test(
    'loads and decodes a chunked draft through the authenticated callable',
    () async {
      await draftRef.set({'storageFormat': 'chunked-v1', 'chunkCount': 2});
      final now = DateTime.utc(2026, 11, 30);
      final store = makeStore(
        MockClient((request) async {
          expect(request.method, 'POST');
          expect(request.url, fetchEndpoint);
          expect(request.headers['authorization'], 'Bearer test-admin-token');
          expect(jsonDecode(request.body), {'data': <String, dynamic>{}});
          return _result({
            'draft': {
              'schemaVersion': 2,
              'families': [_family],
              'skills': <Map<String, dynamic>>[],
              'updatedByUid': 'admin-1',
              'updatedByName': 'Test admin',
              'updatedAt': now.toIso8601String(),
            },
          });
        }),
      );

      final draft = await store.fetchDraft();
      expect(draft?.families.single.description, _family['description']);
      expect(draft?.updatedAt, now);
      expect(draft?.updatedByUid, 'admin-1');
    },
  );

  test(
    'accepts a concurrent discard and rejects a malformed response',
    () async {
      await draftRef.set({'storageFormat': 'chunked-v1', 'chunkCount': 2});
      final discardedStore = makeStore(
        MockClient((_) async => _result({'draft': null})),
      );
      expect(await discardedStore.fetchDraft(), isNull);

      final malformedStore = makeStore(
        MockClient((_) async => _result({'draft': <String, dynamic>{}})),
      );
      await expectLater(
        malformedStore.fetchDraft(),
        throwsA(
          isA<SkillTreeDraftException>().having(
            (e) => e.code,
            'code',
            'data-loss',
          ),
        ),
      );
    },
  );

  test('rejects an unknown storage format before reading the draft', () async {
    await draftRef.set({'storageFormat': 'unknown'});
    final store = makeStore(
      MockClient((_) async => fail('Unexpected callable')),
    );
    await expectLater(
      store.fetchDraft(),
      throwsA(
        isA<SkillTreeDraftException>().having(
          (e) => e.code,
          'code',
          'failed-precondition',
        ),
      ),
    );
  });

  test('advertises chunked storage support on draft mutations', () async {
    final calls = <String>[];
    final store = makeStore(
      MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final data = body['data'] as Map<String, dynamic>;
        expect(data['draftStorageVersion'], 1);
        final path = request.url.path;
        calls.add(path);
        return switch (path) {
          '/save' => _result({
            'draft': {'families': data['families'], 'skills': data['skills']},
          }),
          '/discard' => _result({'discarded': true}),
          '/publish' => _result({
            'revision': {'id': 'rev_000001'},
          }),
          _ => fail('Unexpected callable'),
        };
      }),
    );

    final draft = SkillTreeCurriculumDraft(
      families: [SkillFamily.fromMap(_family)],
      skills: const [],
    );
    expect((await store.saveDraft(draft)).families.single.id, _family['id']);
    await store.discardDraft();
    expect((await store.publishDraft()).id, 'rev_000001');
    expect(calls, ['/save', '/discard', '/publish']);
  });
}
