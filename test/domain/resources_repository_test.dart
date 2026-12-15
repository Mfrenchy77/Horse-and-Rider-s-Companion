import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:database_repository/database_repository.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeFirebaseFirestore db;
  late ResourcesRepository repository;
  final date = DateTime.utc(2025);

  Resource article(
    String id, {
    ResourceStatus status = ResourceStatus.published,
    List<String> tags = const ['training'],
    DateTime? createdAt,
  }) => Resource(
    id: id,
    name: 'Article $id',
    type: ResourceType.article,
    status: status,
    tags: tags,
    createdAt: createdAt ?? date,
    content: 'A useful training article',
    skillTreeIds: ['s1'],
  );

  setUp(() {
    db = FakeFirebaseFirestore();
    repository = ResourcesRepository(firestore: db);
  });

  test('generates distinct nonempty document IDs', () {
    expect(repository.newId(), isNotEmpty);
    expect(repository.newId(), isNot(repository.newId()));
  });

  test('article social writes preserve newer public fields', () async {
    await db.collection('Resources').doc('live').set({
      'type': 'article',
      'authorUid': 'author',
      'content': 'new body',
      'articleRevision': 3,
      'skillTreeIds': ['new-link'],
      'unknown': 'keep',
    });
    await repository.updateResource(
      resource: Resource(
        id: 'live',
        type: ResourceType.article,
        content: 'stale body',
        articleRevision: 1,
        skillTreeIds: ['stale-link'],
        rating: 5,
      ),
    );
    final data = (await db.collection('Resources').doc('live').get()).data()!;
    expect(data['content'], 'new body');
    expect(data['articleRevision'], 3);
    expect(data['skillTreeIds'], ['new-link']);
    expect(data['unknown'], 'keep');
    expect(data['rating'], 5);
    expect(data.containsKey('blocksEmbedding'), isFalse);
  });

  test('missing resource returns null', () async {
    expect(await repository.getResourceById('missing'), isNull);
  });

  test(
    'late comment writes preserve the latest thread, votes and links',
    () async {
      final doc = db.doc('Resources/guide');
      final original = Comment.fromMap({
        'id': 'a',
        'resourceId': 'guide',
        'date': date,
        'comment': 'First',
      });
      final latest = {
        ...CommentFirestoreMapper.toJson(original),
        'rating': 3,
        'usersWhoRated': [
          {'id': 'other'},
        ],
        'extra': 'keep',
      };
      final intervening = {...latest, 'id': 'b', 'comment': 'Second'};
      await doc.set({
        'comments': [latest, intervening],
        'rating': 7,
        'skillTreeIds': ['new-link'],
        'extra': 'keep',
      });
      final before = (await doc.get()).data()!;
      final reply = original.copyWith(id: 'c', parentId: 'a', comment: 'Reply');
      await repository.saveComment(comment: reply, isEdit: false);
      await repository.saveComment(comment: reply, isEdit: false);
      final saved = await repository.saveComment(
        comment: original.copyWith(comment: 'Updated', editedDate: date),
        isEdit: true,
      );
      expect(saved.comments!.map((c) => c.id), ['a', 'b', 'c']);
      expect(saved.comments!.first.rating, 3);
      expect(saved.skillTreeIds, ['new-link']);
      final after = (await doc.get()).data()!;
      final comments = after.remove('comments') as List;
      final previous = before.remove('comments') as List;
      expect(after, before);
      expect(comments[0], {
        ...previous[0] as Map,
        'comment': 'Updated',
        'editedDate': Timestamp.fromDate(date),
      });
      expect(comments[1], previous[1]);
      expect((comments[2] as Map)['parentId'], 'a');
    },
  );

  test('a missing edit or reply target cannot be revived', () async {
    final doc = db.doc('Resources/guide');
    await doc.set({'comments': <Object>[]});
    final deleted = Comment.fromMap({
      'id': 'gone',
      'resourceId': 'guide',
      'date': date,
      'comment': 'Text',
    });
    for (final edit in [true, false]) {
      await expectLater(
        repository.saveComment(
          comment: edit
              ? deleted
              : deleted.copyWith(id: 'reply', parentId: 'gone'),
          isEdit: edit,
        ),
        throwsA(
          isA<RepositoryException>().having(
            (e) => e.code,
            'code',
            'comment-not-found',
          ),
        ),
      );
    }
    expect((await doc.get()).data()!['comments'], isEmpty);
    await doc.delete();
    await expectLater(
      repository.saveComment(comment: deleted, isEdit: false),
      throwsA(
        isA<RepositoryException>().having(
          (e) => e.kind,
          'kind',
          RepositoryFailureKind.notFound,
        ),
      ),
    );
    expect((await doc.get()).exists, isFalse);
  });

  test('updates only requested skill links on the latest resource', () async {
    final doc = db.collection('Resources').doc('guide');
    await doc.set({
      'name': 'Latest title',
      'skillTreeIds': ['remove', 'other-editor'],
      'content': 'Latest content',
    });
    await repository.updateSkillLinks(
      id: 'guide',
      added: {'leading'},
      removed: {'remove'},
    );
    expect((await doc.get()).data(), {
      'name': 'Latest title',
      'skillTreeIds': ['other-editor', 'leading'],
      'content': 'Latest content',
    });
  });

  test('loads only resources linked to the selected skill', () async {
    final linked = article(
      'linked',
      tags: const ['care'],
    ).copyWith(skillTreeIds: ['s1', 's3']);
    final unrelated = article('unrelated').copyWith(skillTreeIds: ['s2']);
    await db
        .collection('Resources')
        .doc(linked.id)
        .set(ResourceFirestoreMapper.toFirestore(linked));
    await db
        .collection('Resources')
        .doc(unrelated.id)
        .set(ResourceFirestoreMapper.toFirestore(unrelated));

    final results = await repository.getResourcesForSkill(skillId: 's1').first;

    expect(results.map((resource) => resource.id), ['linked']);
    final otherSkill = await repository
        .getResourcesForSkill(skillId: 's3')
        .first;
    expect(otherSkill.map((resource) => resource.id), ['linked']);
  });

  test('create, read, update and delete a link resource', () async {
    final value = Resource(
      id: 'r1',
      name: 'Guide',
      url: 'https://example.com',
      type: ResourceType.link,
      rating: 2,
    );
    await repository.createResourceWithServerTimestamps(resource: value);
    expect((await repository.getResources().first).single.name, 'Guide');
    await repository.updateResource(resource: value.copyWith(name: 'Updated'));
    expect((await repository.getResourceById('r1'))?.name, 'Updated');
    // The first cached snapshot can precede a transaction's delete event.
    final cleared = expectLater(
      repository.getResources(),
      emitsThrough(isEmpty),
    );
    await repository.deleteResource(resource: value);
    await cleared;
    expect(await repository.getResourceById('r1'), isNull);
  });

  test(
    'deleting linked resources leaves skills and other links intact',
    () async {
      final protected = {
        'SkillsV2/leading': {'name': 'Leading'},
        'SkillsV2/walk': {'name': 'Walk'},
        'SkillProgress/p': {'skillId': 'leading', 'status': 'learning'},
        'SkillVerifications/v': {'skillId': 'walk', 'verified': true},
      };
      for (final entry in protected.entries) {
        await db.doc(entry.key).set(entry.value);
      }
      final resources = [
        for (final id in ['broken-one', 'broken-two', 'remaining'])
          Resource(
            id: id,
            type: ResourceType.link,
            skillTreeIds: id == 'remaining' ? ['leading'] : ['leading', 'walk'],
          ),
      ];
      for (final resource in resources) {
        await repository.createResourceWithServerTimestamps(resource: resource);
      }
      Future<List<String?>> linked(String skillId) async {
        final items = await repository
            .getResourcesForSkill(skillId: skillId)
            .first;
        return items.map((item) => item.id).toList();
      }

      expect(await linked('leading'), hasLength(3));
      expect(await linked('walk'), hasLength(2));
      for (final resource in resources.take(2)) {
        await repository.deleteResource(resource: resource);
      }
      await repository.deleteResource(resource: resources.first);
      expect(await linked('leading'), ['remaining']);
      expect(await linked('walk'), isEmpty);
      for (final entry in protected.entries) {
        expect((await db.doc(entry.key).get()).data(), entry.value);
      }
    },
  );

  test(
    'late resource edits, ratings and link changes cannot restore a deletion',
    () async {
      final resource = Resource(
        id: 'gone',
        type: ResourceType.link,
        name: 'Old guide',
        skillTreeIds: ['leading'],
      );
      await repository.createResourceWithServerTimestamps(resource: resource);
      await repository.deleteResource(resource: resource);
      for (final edit in [
        resource.copyWith(name: 'Stale edit'),
        resource.copyWith(rating: 1),
        resource.copyWith(comments: []),
      ]) {
        await expectLater(
          repository.updateResource(resource: edit),
          throwsA(
            isA<RepositoryException>().having(
              (e) => e.kind,
              'kind',
              RepositoryFailureKind.notFound,
            ),
          ),
        );
      }
      await expectLater(
        repository.updateSkillLinks(id: 'gone', added: {'walk'}, removed: {}),
        throwsStateError,
      );
      expect(await repository.getResourceById('gone'), isNull);
    },
  );

  test('deleting requires a single nonempty resource ID', () async {
    for (final id in [null, '', '   ', 'guide/usersWhoRated/rider']) {
      await expectLater(
        repository.deleteResource(resource: Resource(id: id)),
        throwsArgumentError,
      );
    }
  });

  test('rejects writes without an ID', () async {
    await expectLater(
      repository.updateResource(resource: Resource()),
      throwsArgumentError,
    );
    await expectLater(
      repository.createResourceWithServerTimestamps(resource: Resource()),
      throwsArgumentError,
    );
  });

  test(
    'clears the last skill and tag when updating an existing resource',
    () async {
      final value = article('r1').copyWith(type: ResourceType.link);
      await repository.createResourceWithServerTimestamps(resource: value);
      await repository.updateResource(
        resource: value.copyWith(skillTreeIds: [], tags: []),
      );
      final saved = await repository.getResourceById('r1');
      expect(saved?.skillTreeIds, isEmpty);
      expect(saved?.tags, isEmpty);
    },
  );

  test('server timestamps are set and creation date is preserved', () async {
    await repository.createResourceWithServerTimestamps(
      resource: article('r1').copyWith(type: ResourceType.link),
    );
    final data = (await db.collection('Resources').doc('r1').get()).data()!;
    expect(data['createdAt'], Timestamp.fromDate(date));
    expect(data['updatedAt'], isA<Timestamp>());
    await repository.createResourceWithServerTimestamps(
      resource: Resource(id: 'r2'),
    );
    expect((await repository.getResourceById('r2'))?.createdAt, isNotNull);
  });

  test('legacy article mutations cannot bypass server publication', () async {
    await expectLater(
      repository.createArticle(resource: Resource(id: 'r1')),
      throwsUnsupportedError,
    );
    await expectLater(
      repository.updateArticleContent(id: 'r1', title: 'forged'),
      throwsUnsupportedError,
    );
    await expectLater(
      repository.setArticleStatus(id: 'r1', status: ResourceStatus.published),
      throwsUnsupportedError,
    );
    expect(await repository.getResourceById('r1'), isNull);
  });

  test(
    'published query excludes drafts and filters tags newest first',
    () async {
      for (final value in [
        article('old'),
        article('new', createdAt: date.add(const Duration(days: 1))),
        article('draft', status: ResourceStatus.pending),
        article('other', tags: ['health']),
        Resource(
          id: 'link',
          type: ResourceType.link,
          status: ResourceStatus.published,
        ),
      ]) {
        await db
            .collection('Resources')
            .doc(value.id)
            .set(ResourceFirestoreMapper.toFirestore(value));
      }
      final results = await repository
          .getPublishedArticles(tagsFilter: ['training'])
          .first;
      expect(results.map((r) => r.id), ['new', 'old']);
    },
  );

  test('article pagination advances without duplicate results', () async {
    for (var i = 0; i < 5; i++) {
      final value = article('r$i', createdAt: date.add(Duration(days: i)));
      await db
          .collection('Resources')
          .doc(value.id)
          .set(ResourceFirestoreMapper.toFirestore(value));
    }
    final first = await repository.fetchPublishedArticlesPage(limit: 2);
    final second = await repository.fetchPublishedArticlesPage(
      limit: 2,
      startAfter: first.lastDoc,
    );
    final third = await repository.fetchPublishedArticlesPage(
      limit: 2,
      startAfter: second.lastDoc,
    );
    final end = await repository.fetchPublishedArticlesPage(
      limit: 2,
      startAfter: third.lastDoc,
    );
    expect([...first.items, ...second.items, ...third.items].map((r) => r.id), [
      'r4',
      'r3',
      'r2',
      'r1',
      'r0',
    ]);
    expect(end.items, isEmpty);
    expect(end.lastDoc, isNull);
  });

  test('ratings persist independently from publication status', () async {
    final value = article('r1');
    await db
        .collection('Resources')
        .doc(value.id)
        .set(ResourceFirestoreMapper.toFirestore(value));

    expect(
      (await repository.getResourceById('r1'))?.status,
      ResourceStatus.published,
    );
    await repository.editResourceRating(
      resource: value,
      userWhoRated: BaseListItem(id: 'rider', isSelected: true),
    );
    final ratings = await db
        .collection('Resources')
        .doc('r1')
        .collection('usersWhoRated')
        .get();
    expect(ratings.docs.single.id, 'rider');
    expect(ratings.docs.single.data()['isSelected'], isTrue);
  });

  test('repository instances use their injected database', () async {
    await db
        .collection('Resources')
        .doc('r1')
        .set(ResourceFirestoreMapper.toFirestore(article('r1')));
    final other = ResourcesRepository(firestore: FakeFirebaseFirestore());
    expect(await other.getResources().first, isEmpty);
  });

  group('Resource serialization', () {
    test('legacy records tolerate missing new fields', () {
      final value = Resource.fromMap({
        'name': 'Legacy',
        'rating': '3',
      }, idFromDoc: 'doc');
      expect(value.id, 'doc');
      expect(value.rating, 3);
      expect(value.type, isNull);
      expect(value.skillTreeIds, isEmpty);
    });
    for (final type in ResourceType.values) {
      test('round trips type ${type.name}', () {
        final value = Resource(id: 'r1', type: type);
        expect(Resource.fromJson(value.toJson()).type, type);
      });
    }
    for (final status in ResourceStatus.values) {
      test('round trips status ${status.name}', () {
        final value = Resource(id: 'r1', status: status);
        expect(Resource.fromJson(value.toJson()).status, status);
      });
    }
    test('parses timestamp, date and ISO date inputs', () {
      for (final input in [
        Timestamp.fromDate(date),
        date,
        date.toIso8601String(),
      ]) {
        expect(
          ResourceFirestoreMapper.fromMap({
            'createdAt': input,
          }).createdAt?.isAtSameMomentAs(date),
          isTrue,
        );
      }
      expect(Resource.fromMap({'createdAt': 'bad'}).createdAt, isNull);
    });
    test('constructor and copy isolate skill lists', () {
      final skills = ['s1'];
      final value = Resource(id: 'r1', skillTreeIds: skills);
      skills.add('s2');
      final copy = value.copyWith(name: 'Edited');
      copy.skillTreeIds.add('s3');
      expect(value.skillTreeIds, ['s1']);
    });
    test('Comment.toFirestore serializes user as JSON map and round-trips '
        'through Firestore', () async {
      final comment = Comment(
        id: 'c1',
        user: BaseListItem(
          id: 'rider@example.com',
          name: 'Rider One',
          imageUrl: 'https://example.com/pic.png',
        ),
        date: date,
        editedDate: date.add(const Duration(hours: 1)),
        rating: 4,
        comment: 'Great resource',
        parentId: null,
        resourceId: 'r1',
        usersWhoRated: [
          BaseListItem(id: 'other@example.com', isSelected: true),
        ],
      );

      final firestoreMap = CommentFirestoreMapper.toFirestore(comment);
      expect(firestoreMap['user'], isA<Map<String, dynamic>>());
      expect(
        (firestoreMap['user']! as Map<String, dynamic>)['id'],
        'rider@example.com',
      );

      final commentsRef = db
          .collection('Comments')
          .withConverter<Comment>(
            fromFirestore: CommentFirestoreMapper.fromFirestore,
            toFirestore: CommentFirestoreMapper.toFirestore,
          );
      await commentsRef.doc('c1').set(comment);
      final loaded = (await commentsRef.doc('c1').get()).data();
      expect(loaded, isNotNull);
      expect(loaded?.id, 'c1');
      expect(loaded?.user?.id, 'rider@example.com');
      expect(loaded?.user?.name, 'Rider One');
      expect(loaded?.rating, 4);
    });
  });
}
