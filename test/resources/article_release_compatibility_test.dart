// ignore_for_file: lines_longer_than_80_chars

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:database_repository/database_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import '../support/app_test_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'all 18 observed legacy field sets decode and preserve modeled data without a migration',
    () {
      final data =
          jsonDecode(
                File(
                  'test/resources/legacy_resource_documents.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>;
      final docs = (data['documents'] as List).cast<Map<String, dynamic>>();
      expect(docs.length, 18);
      expect(docs.where((d) => !d.containsKey('type')).length, 13);
      expect(docs.where((d) => !d.containsKey('status')).length, 16);
      for (final doc in docs) {
        final before = jsonEncode(doc);
        final resource = ResourceFirestoreMapper.fromMap(doc);
        final round = ResourceFirestoreMapper.fromMap(
          Map<String, dynamic>.from(
            ResourceFirestoreMapper.toFirestore(resource),
          ),
        );
        expect(resource.status, anyOf(isNull, ResourceStatus.published));
        expect(round.id, resource.id);
        expect(round.url, resource.url);
        expect(round.type, resource.type);
        expect(round.status, resource.status);
        expect(round.rating, resource.rating);
        expect(round.numberOfRates, resource.numberOfRates);
        expect(round.skillTreeIds, resource.skillTreeIds);
        expect(
          round.comments?.map((c) => c.comment).toList(),
          resource.comments?.map((c) => c.comment).toList(),
        );
        expect(round.authorUid, resource.authorUid);
        expect(round.thumbnail, resource.thumbnail);
        expect(
          jsonEncode(doc),
          before,
          reason: 'Decoding must not mutate the source map',
        );
      }
    },
  );
  test(
    'all six resource types survive article additions without requiring article fields on links/PDFs',
    () {
      for (final type in ResourceType.values) {
        final resource = Resource(
          id: type.name,
          type: type,
          url: 'https://example.com/resource',
          name: 'Example',
          skillTreeIds: const ['rider.mounted.walk'],
        );
        final encoded = ResourceFirestoreMapper.toFirestore(resource);
        final loaded = ResourceFirestoreMapper.fromMap(
          Map<String, dynamic>.from(encoded),
        );
        expect(loaded.type, type);
        expect(loaded.url, resource.url);
        for (final field in [
          'contentFormat',
          'articleRevision',
          'articleImages',
          'coverImage',
          'videoId',
        ]) {
          expect(encoded.containsKey(field), isFalse);
        }
      }
    },
  );
  test(
    'catalogue refresh updates selected article content, media, video, skills and ownership',
    () async {
      final harness = await AppTestHarness.create();
      final stream = StreamController<List<Resource>>();
      when(harness.resources.getResources).thenAnswer((_) => stream.stream);
      addTearDown(() async {
        await harness.close();
        await stream.close();
      });
      var value = Resource(
        id: 'r',
        authorUid: 'original',
        type: ResourceType.article,
        name: 'Lesson',
        content: r'[{"insert":"Original\n"}]',
        contentFormat: 'quill_delta_v1',
        articleRevision: 1,
      );
      harness.cubit.loadResourcesIfNeeded();
      stream.add([value]);
      await Future<void>.delayed(Duration.zero);
      harness.cubit.selectResource(value);
      const image = ArticleImage(
        storagePath: 'resources/articles/r/v2/photo.png',
        generation: '2',
        url: 'https://example.com/photo.png',
        altText: 'A balanced halt',
      );
      final variants = [
        value.copyWith(content: r'[{"insert":"Edited\n"}]'),
        value.copyWith(coverImage: image),
        value.copyWith(articleImages: [image]),
        value.copyWith(videoId: 'M7lc1UVf-VE', videoStartSeconds: 12),
        value.copyWith(skillTreeIds: ['rider.mounted.walk']),
        value.copyWith(authorUid: 'updated-owner'),
      ];
      for (final next in variants) {
        stream.add([next]);
        await Future<void>.delayed(Duration.zero);
        expect(identical(harness.cubit.state.resources.single, next), isTrue);
        expect(identical(harness.cubit.state.resource, next), isTrue);
        value = next;
      }
      // A metadata-only ownership change must not be swallowed by equality.
      final ownerOnly = value.copyWith(authorUid: 'third-owner');
      stream.add([ownerOnly]);
      await Future<void>.delayed(Duration.zero);
      expect(harness.cubit.state.resource?.authorUid, 'third-owner');
    },
  );
}
