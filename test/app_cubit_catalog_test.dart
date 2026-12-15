import 'dart:async';

import 'package:authentication_repository/authentication_repository.dart';
import 'package:database_repository/database_repository.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/Utilities/SharedPreferences/shared_prefs.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MockAuth extends Mock implements AuthenticationRepository {}

class MockSkills extends Mock implements SkillTreeRepository {}

class MockResources extends Mock implements ResourcesRepository {}

class MockRiders extends Mock implements RiderProfileRepository {}

class MockHorses extends Mock implements HorseProfileRepository {}

class MockMessages extends Mock implements MessagesRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppCubit cubit;
  late MockSkills skills;
  late MockRiders riders;
  late StreamController<List<Resource>> resources;
  final date = DateTime.utc(2025);
  Skill skill(
    String id,
    String name, {
    List<String> prerequisites = const [],
  }) => Skill(
    id: id,
    skillName: name,
    rider: true,
    position: 0,
    lastEditBy: 'r@example.com',
    description: '',
    learningDescription: '',
    proficientDescription: '',
    lastEditDate: date,
    prerequisites: prerequisites,
  );
  final rider = RiderProfile(id: 'r', name: 'Rider', email: 'r@example.com');

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefs().init();
    final auth = MockAuth();
    skills = MockSkills();
    final repo = MockResources();
    riders = MockRiders();
    resources = StreamController<List<Resource>>.broadcast();
    when(() => auth.currentUser).thenReturn(User.empty);
    when(() => auth.user).thenAnswer((_) => const Stream.empty());
    when(skills.getSkills).thenAnswer((_) => const Stream.empty());
    when(repo.getResources).thenAnswer((_) => resources.stream);
    when(
      () => riders.setResourceSaved(
        email: rider.email,
        resourceId: 'resource',
        saved: true,
      ),
    ).thenAnswer((_) async {});
    cubit = AppCubit(
      authenticationRepository: auth,
      skillTreeRepository: skills,
      resourcesRepository: repo,
      riderProfileRepository: riders,
      horseProfileRepository: MockHorses(),
      messagesRepository: MockMessages(),
    );
  });
  tearDown(() async {
    await cubit.close();
    await resources.close();
  });

  test(
    'skill search trims whitespace, ignores case and sorts alphabetically',
    () {
      cubit
        ..emit(
          cubit.state.copyWith(
            allSkills: [skill('2', 'Zebra'), skill('1', 'Basic care'), null],
          ),
        )
        ..skillSearchQueryChanged(searchQuery: ' CARE ');
      expect(cubit.state.sortedSkills.map((s) => s?.id), ['1']);
      cubit.skillSearchQueryChanged(searchQuery: '');
      expect(cubit.state.sortedSkills.map((s) => s?.id), ['1', '2']);
      cubit.skillSearchQueryChanged(searchQuery: 'missing');
      expect(cubit.state.sortedSkills, isEmpty);
    },
  );
  test('resource search tolerates unnamed legacy records', () {
    cubit
      ..emit(
        cubit.state.copyWith(
          resources: [
            Resource(id: 'old'),
            Resource(id: 'new', name: 'Training Guide'),
          ],
        ),
      )
      ..resourceSearchQueryChanged(searchQuery: ' GUIDE ');
    expect(cubit.state.searchList, ['Training Guide']);
  });
  test('guest cannot edit absent or unauthored catalog records', () {
    expect(cubit.canEditSkill(null), isFalse);
    expect(cubit.canEditResource(Resource(id: 'r')), isFalse);
  });
  test(
    'skill and resource creator can edit even when last editor is a name',
    () {
      cubit.emit(cubit.state.copyWith(usersProfile: rider));
      expect(cubit.canEditSkill(skill('s', 'Skill')), isTrue);
      expect(
        cubit.canEditResource(Resource(id: 'r', authorId: rider.email)),
        isTrue,
      );
    },
  );
  test(
    'resource stream applies rating changes without an edit timestamp change',
    () async {
      cubit.loadResourcesIfNeeded();
      resources.add([Resource(id: 'r', rating: 1, lastEditDate: date)]);
      await Future<void>.delayed(Duration.zero);
      resources.add([Resource(id: 'r', rating: 2, lastEditDate: date)]);
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.resources.single.rating, 2);
    },
  );
  test('resource stream refreshes the open comment page', () async {
    cubit.loadResourcesIfNeeded();
    Comment commentWithRating(int rating) => Comment(
      id: 'comment',
      user: BaseListItem(id: 'author@example.com'),
      date: date,
      rating: rating,
      comment: 'Helpful advice',
      parentId: null,
      editedDate: null,
      resourceId: 'resource',
      usersWhoRated: const [],
    );
    resources.add([
      Resource(id: 'resource', comments: [commentWithRating(0)]),
    ]);
    await Future<void>.delayed(Duration.zero);
    cubit.getResourceById('resource');

    resources.add([
      Resource(id: 'resource', comments: [commentWithRating(1)]),
    ]);
    await Future<void>.delayed(Duration.zero);

    expect(cubit.getResourceById('resource')?.comments?.single.rating, 1);
    expect(cubit.state.resourceComments.single.rating, 1);
  });
  for (final sort in ResourcesSortStatus.values) {
    test(
      // ignore: lines_longer_than_80_chars
      'resource sort ${sort.name} tolerates null metadata without mutating input',
      () {
        final input = <Resource?>[
          Resource(id: 'a'),
          null,
          Resource(id: 'b', rating: 5, lastEditDate: date),
        ];
        cubit.emit(
          cubit.state.copyWith(resourcesSortStatus: sort, usersProfile: rider),
        );
        final result = cubit.sortResources(input);
        expect(result, everyElement(isA<Resource>()));
        expect(input.map((r) => r?.id), ['a', null, 'b']);
      },
    );
  }
  test(
    'saving a resource works with a new profile and preserves original data',
    () async {
      final profile = RiderProfile(
        id: 'r',
        name: 'Rider',
        email: 'r@example.com',
        editor: true,
      );
      cubit.emit(
        cubit.state.copyWith(
          usersProfile: profile,
          isGuest: false,
          user: User(
            id: profile.id,
            email: profile.email,
            name: profile.name,
            isGuest: false,
            emailVerified: true,
          ),
        ),
      );
      await cubit.saveResource(
        resource: Resource(id: 'resource', name: 'Guide'),
      );
      verify(
        () => riders.setResourceSaved(
          email: rider.email,
          resourceId: 'resource',
          saved: true,
        ),
      ).called(1);
      expect(cubit.state.usersProfile!.savedResourcesList, ['resource']);
      expect(cubit.state.usersProfile!.editor, isTrue);
      expect(profile.savedResourcesList, isEmpty);
    },
  );

  test(
    'bookmark writes change one ID and never create a missing profile',
    () async {
      final db = FakeFirebaseFirestore();
      final repo = RiderProfileRepository(firestore: db);
      final doc = db
          .collection('Rider_Profile')
          .doc(RiderProfileRepository.profileDocIdForEmail(rider.email));
      Future<void> save({required bool saved}) => repo.setResourceSaved(
        email: rider.email.toUpperCase(),
        resourceId: 'guide',
        saved: saved,
      );
      await expectLater(save(saved: true), throwsA(isA<RepositoryException>()));
      expect((await doc.get()).exists, isFalse);
      final original = {
        'id': rider.id,
        'name': rider.name,
        'email': rider.email,
        'editor': true,
        'notes': [
          {'id': 'untouched'},
        ],
        'savedResourcesList': ['other'],
        'extra': 42,
      };
      await doc.set(original);
      await save(saved: true);
      await save(saved: true);
      expect((await doc.get()).data(), {
        ...original,
        'savedResourcesList': ['other', 'guide'],
      });
      await save(saved: false);
      await save(saved: false);
      expect((await doc.get()).data(), original);
    },
  );

  test(
    'resource search seeds searchList, matches duplicate titles, and clears',
    () {
      final first = Resource(
        id: 'r-1',
        name: 'Balanced Halt',
        description: 'Part one warmup',
        type: ResourceType.article,
        lastEditBy: 'Alex',
        lastEditDate: DateTime.utc(2026, 12, 2),
      );
      final duplicate = Resource(
        id: 'r-2',
        name: 'Balanced Halt',
        description: 'Part two advanced rein aid',
        type: ResourceType.pdf,
        lastEditBy: 'Sam',
        lastEditDate: DateTime.utc(2026, 12),
      );
      final other = Resource(
        id: 'r-3',
        name: 'Loose Rein Walk',
        description: 'Relaxed walk progression',
        type: ResourceType.video,
        lastEditBy: 'Alex',
        lastEditDate: DateTime.utc(2026, 11, 20),
      );

      cubit.emit(
        cubit.state.copyWith(
          index: 2,
          skillTreeNavigation: SkillTreeNavigation.SkillList,
          resources: [other, duplicate, first],
        ),
      );

      cubit.search();
      expect(cubit.state.isSearch, isTrue);
      expect(cubit.state.searchList, [
        'Loose Rein Walk',
        'Balanced Halt',
        'Balanced Halt',
      ]);

      cubit.resourceSearchQueryChanged(searchQuery: 'Balanced');
      expect(cubit.state.resourceSearchQuery, 'Balanced');
      expect(cubit.state.searchList, ['Balanced Halt', 'Balanced Halt']);
      expect(
        cubit
            .filterResourcesByQuery([first, duplicate, other], 'Balanced')
            .map((r) => r.id)
            .toList(),
        ['r-1', 'r-2'],
      );

      // Shortening query recalculates against the live catalogue.
      cubit.resourceSearchQueryChanged(searchQuery: 'Walk');
      expect(cubit.state.searchList, ['Loose Rein Walk']);

      // Closing input preserves query while hiding the input box.
      cubit.closeResourceSearchInput();
      expect(cubit.state.isSearch, isFalse);
      expect(cubit.state.resourceSearchQuery, 'Walk');

      // Clearing search resets query and closes active input.
      cubit
        ..search()
        ..clearResourceSearch();
      expect(cubit.state.isSearch, isFalse);
      expect(cubit.state.resourceSearchQuery, isEmpty);
      expect(cubit.state.searchList, [
        'Loose Rein Walk',
        'Balanced Halt',
        'Balanced Halt',
      ]);
    },
  );
  // Retained for when prerequisite checks are restored.
  //   test('prerequisites require proficiency', () {
  //     cubit.emit(
  //       cubit.state.copyWith(
  //         isForRider: true,
  //         usersProfile: rider,
  //         allSkills: [
  //           skill('s1', 'Basics'),
  //           skill('s2', 'Advanced', prerequisites: ['s1']),
  //         ],
  //       ),
  //     );
  //     expect(cubit.hasUnmetPrerequisites('s1'), isFalse);
  //     expect(cubit.hasUnmetPrerequisites('s2'), isTrue);
  //     expect(cubit.hasUnmetPrerequisites('missing'), isFalse);
  //   });
}
