import 'package:database_repository/database_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_skill_catalog.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';

void main() {
  late List<CurriculumSkill> v2Skills;
  late List<Skill> availableSkills;
  late Map<String, CurriculumSkill> v2ById;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    v2Skills = (await const AssetCurriculumV2Loader().loadSkills())
        .where((s) => s.status == CurriculumSkillStatus.active)
        .toList(growable: false);
    availableSkills = ResourceSkillCatalog.toSkillList(v2Skills);
    v2ById = {for (final s in v2Skills) s.id: s};
  });

  List<String> suggestIds({
    String title = '',
    String description = '',
    String url = '',
    String siteName = '',
    Set<String> selectedIds = const {},
    ResourceType? resourceType,
    String metadataTitle = '',
    String metadataDescription = '',
    String metadataSiteName = '',
    int limit = 5,
  }) {
    final results = ResourceSkillCatalog.suggestRelatedSkills(
      availableSkills: availableSkills,
      v2ById: v2ById,
      selectedSkillIds: selectedIds,
      title: title,
      description: description,
      url: url,
      siteName: siteName,
      resourceType: resourceType,
      metadataTitle: metadataTitle,
      metadataDescription: metadataDescription,
      metadataSiteName: metadataSiteName,
      limit: limit,
    );
    return results.map((s) => s.id).toList(growable: false);
  }

  group('ResourceSkillCatalog.suggestRelatedSkills', () {
    test(
      'recommends exact Rider/Horse shoulder-in skills and excludes selected',
      () {
        final both = suggestIds(
          title: 'Shoulder-In Course - Eliza Sydnor Dressage',
          description:
              'Step-by-step exercises for teaching shoulder-in with balance.',
          url: 'https://elizasydnordressage.com/project/shoulder-in-course/',
          siteName: 'Eliza Sydnor Dressage',
        );

        expect(
          both,
          containsAll([
            'rider.mounted.shoulder_in',
            'horse.mounted.shoulder_in',
          ]),
        );
        expect(both.length, lessThanOrEqualTo(5));
        expect(both.toSet().length, both.length);

        final withRiderSelected = suggestIds(
          title: 'Shoulder-In Course',
          description: 'How to ride shoulder-in.',
          url: 'https://elizasydnordressage.com/project/shoulder-in-course/',
          selectedIds: const {'rider.mounted.shoulder_in'},
        );
        expect(withRiderSelected, isNot(contains('rider.mounted.shoulder_in')));
        expect(withRiderSelected, contains('horse.mounted.shoulder_in'));
      },
    );

    test('matches inflected Leg Yield and Half-Halt titles accurately', () {
      final legYieldIds = suggestIds(
        title: 'Leg-Yielding Exercises for Suppleness',
        description:
            'Teaching your horse to step sideways and forward smoothly.',
        url: 'https://example.com/articles/leg-yielding',
      );
      expect(
        legYieldIds,
        containsAll(['rider.mounted.leg_yield', 'horse.mounted.leg_yield']),
      );

      final halfHaltIds = suggestIds(
        title: 'Mastering Half-Halts in Everyday Riding',
        description: 'Better rebalancing before downward transitions.',
        url: 'https://example.com/half-halts',
      );
      expect(halfHaltIds, contains('rider.mounted.half_halt'));
    });

    test('matches known Skill Tree V2 aliases accurately', () {
      final frenchAlias = suggestIds(
        title: 'Épaule en dedans on a Three-Track Line',
        description: 'Classic French schooling perspective.',
        url: 'https://example.com/epaule-en-dedans',
      );
      expect(frenchAlias, contains('rider.mounted.shoulder_in'));

      final learningTheoryAlias = suggestIds(
        title: 'Timing of Pressure and Release in Horse Training',
        description: 'Understanding negative reinforcement and shaping cues.',
        url: 'https://example.com/pressure-and-release',
      );
      expect(
        learningTheoryAlias,
        contains('rider.theory.timing_reinforcement'),
      );

      final tackAlias = suggestIds(
        title: 'Checklist for Saddle Fit and Girth Comfort',
        description: 'Evaluating panel contact and shoulder freedom.',
        url: 'https://example.com/saddle-fit',
      );
      expect(tackAlias, contains('rider.theory.tack_fit_function'));

      final painAlias = suggestIds(
        title: 'Using the Ridden Horse Pain Ethogram',
        description:
            'Distinguishing physical discomfort from training resistance.',
        url: 'https://example.com/ethogram',
      );
      expect(painAlias, contains('rider.theory.pain_discomfort_fatigue'));
    });

    test('recommends existing Contact/Connection/Pyramid skills only', () {
      final contactIds = suggestIds(
        title: 'Understanding Contact and Connection on the Flat',
        description:
            'How elastic rein contact, rhythm, and relaxation build toward '
            'impulsion and straightness.',
        url: 'https://example.com/contact-connection',
      );

      expect(contactIds, contains('rider.theory.training_pyramid'));
      for (final id in contactIds) {
        expect(v2ById.containsKey(id), isTrue);
      }
    });

    test('prefers In-Hand vs Mounted counterpart based on realm context', () {
      final inHandIds = suggestIds(
        title: 'Teaching Turn on the Forehand from the Ground',
        description: 'In-hand groundwork yielding the hindquarters politely.',
        url: 'https://example.com/groundwork-turn-forehand',
      );
      expect(v2ById[inHandIds.first]!.realm, SkillCategory.In_Hand);
      expect(
        inHandIds,
        containsAll([
          'rider.in_hand.turn_on_forehand',
          'horse.in_hand.yield_hindquarters',
        ]),
      );

      final mountedIds = suggestIds(
        title: 'Mounted Turn on the Forehand Under Saddle',
        description: 'Refining quiet leg yields at the halt under saddle.',
        url: 'https://example.com/mounted-turn-forehand',
      );
      expect(v2ById[mountedIds.first]!.realm, SkillCategory.Mounted);
      expect(
        mountedIds,
        containsAll([
          'rider.mounted.turn_on_forehand',
          'horse.mounted.turn_on_forehand',
        ]),
      );
    });

    test('avoids false positives on unrelated barn posts and casual words', () {
      final barnContactPost = suggestIds(
        title: 'Summer Camp & Open House — Contact us today',
        description:
            'Come visit our barn schedule, farm tour, and registration page.',
        url: 'https://example.com/barn-tour',
        siteName: 'Tamarack Hill Farm',
      );
      expect(barnContactPost, isEmpty);

      final casualPastureNote = suggestIds(
        title: 'Morning Sunset Photo in the Pasture',
        description:
            'Took a quick walk along the fenceline to check water troughs.',
        url: 'https://facebook.com/posts/12345',
        siteName: 'Facebook',
      );
      expect(casualPastureNote, isEmpty);
    });

    test('prefers vehicle Driving while leaving Ground Driving In-Hand', () {
      final drivingIds = suggestIds(
        title: 'Rein Back with a Carriage',
        description: 'A balanced rein back with a suitable driving vehicle.',
        resourceType: ResourceType.video,
      );
      expect(drivingIds, isNotEmpty);
      expect(v2ById[drivingIds.first]!.realm, SkillCategory.Driving);
      expect(
        drivingIds,
        containsAll(['rider.driving.rein_back', 'horse.driving.rein_back']),
      );

      final groundIds = suggestIds(
        title: 'Ground Driving from the Ground',
        description: 'In-hand two-line work without a vehicle or drawn load.',
      );
      expect(groundIds, isNotEmpty);
      expect(v2ById[groundIds.first]!.realm, SkillCategory.In_Hand);
      expect(
        groundIds,
        containsAll([
          'rider.in_hand.ground_driving',
          'horse.in_hand.ground_driving',
        ]),
      );
    });

    test('ranks Driving Transitions first for a video titled in harness', () {
      final ids = suggestIds(
        title: 'Transitions in Harness',
        resourceType: ResourceType.video,
        limit: 10,
      );
      expect(ids.take(2), [
        'rider.driving.transitions',
        'horse.driving.transitions',
      ]);
      for (final id in [
        'rider.mounted.transitions',
        'horse.mounted.transitions',
      ]) {
        if (ids.contains(id)) {
          expect(
            ids.indexOf('horse.driving.transitions'),
            lessThan(ids.indexOf(id)),
          );
        }
      }
    });

    test('recognizes precise Driving phrases around canonical skill names', () {
      for (final title in [
        'Transitions for Combined Driving',
        'Transitions for Pleasure Driving',
        'Harness Driving Transitions',
        'Walk in Harness',
        'Steering & Navigation for Pleasure Driving',
      ]) {
        final ids = suggestIds(title: title, resourceType: ResourceType.video);
        expect(ids, isNotEmpty, reason: title);
        expect(v2ById[ids.first]!.realm, SkillCategory.Driving, reason: title);
      }
      final metadataIds = suggestIds(
        title: 'Saved Link',
        metadataTitle: 'Transitions in Harness',
        resourceType: ResourceType.video,
      );
      expect(metadataIds.first, 'rider.driving.transitions');
    });

    test(
      'requires harness or vehicle context for putting to and taking out',
      () {
        for (final title in [
          'Putting To: Harness Checks',
          'Putting-to a Carriage',
          'Taking Out of Harness',
          'Harnessing & Hitching for a Carriage',
        ]) {
          expect(
            suggestIds(title: title),
            contains('rider.driving.harnessing_hitching'),
            reason: title,
          );
        }
        for (final title in [
          'Putting to a Vote at the Barn',
          'Taking Out the Bins',
          'Driving to the Barn',
        ]) {
          expect(suggestIds(title: title), isEmpty, reason: title);
        }
      },
    );

    test(
      'keeps harness-only ground practice out of vehicle recommendations',
      () {
        final groundIds = suggestIds(
          title: 'Ground Driving Transitions in Harness',
          description: 'On-foot practice without a vehicle.',
          resourceType: ResourceType.video,
        );
        expect(groundIds, isNotEmpty);
        expect(v2ById[groundIds.first]!.realm, SkillCategory.In_Hand);
        expect(
          groundIds,
          containsAll([
            'rider.in_hand.ground_driving',
            'horse.in_hand.ground_driving',
          ]),
        );
        for (final title in [
          'Ground Driving Transitions in Harness',
          'Long Reining Transitions in Harness',
          'Transitions in Harness from the Ground without a Vehicle',
          'Transitions in Harness with no Cart',
          'Transitions in Harness without a Carriage, Cart or Vehicle',
          'In-Hand Harness Practice: Putting To',
        ]) {
          final ids = suggestIds(
            title: title,
            resourceType: ResourceType.video,
          );
          expect(
            ids.where((id) => v2ById[id]!.realm == SkillCategory.Driving),
            isEmpty,
            reason: title,
          );
        }
      },
    );

    test('keeps drawn-vehicle work eligible when the person is on foot', () {
      for (final title in [
        'Transitions Driving a Cart on Foot',
        'Transitions Driving a Vehicle on Foot',
        'Transitions with a Drawn Load on Foot',
        'Transitions with a Horse-Drawn Cart from the Ground',
      ]) {
        final ids = suggestIds(title: title, resourceType: ResourceType.video);
        expect(ids, isNotEmpty, reason: title);
        expect(v2ById[ids.first]!.realm, SkillCategory.Driving, reason: title);
      }
      expect(
        suggestIds(title: 'Harness Acceptance on Foot'),
        contains('horse.driving.harness_vehicle_confidence'),
      );
      final harnessOnly = suggestIds(
        title: 'Transitions in Harness from the Ground',
        resourceType: ResourceType.video,
      );
      expect(v2ById[harnessOnly.first]!.realm, isNot(SkillCategory.Driving));
    });

    test(
      'uses secondary fetched metadata hints when user title is generic',
      () {
        final fromSecondaryMeta = suggestIds(
          title: 'Saved Link Notes',
          description: 'Personal reminder link.',
          url: 'https://www.facebook.com/posts/98765',
          metadataTitle: 'Trailer Loading Confidence Tips',
          metadataDescription:
              'Helping anxious horses load calmly into the trailer.',
          metadataSiteName: 'Facebook',
        );

        expect(
          fromSecondaryMeta,
          containsAll([
            'rider.in_hand.trailer_loading',
            'horse.in_hand.trailer_loading',
          ]),
        );
      },
    );
  });
}
