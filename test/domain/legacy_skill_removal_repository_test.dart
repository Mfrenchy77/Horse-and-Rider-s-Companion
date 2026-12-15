import 'package:database_repository/database_repository.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const email = 'alex@example.com';
  final path =
      'Rider_Profile/${RiderProfileRepository.profileDocIdForEmail(email)}';
  final old = SkillLevel(
    skillId: 'old',
    skillName: 'Gate',
    lastEditBy: 'Alex',
    lastEditDate: DateTime(2024),
    levelState: LevelState.LEARNING,
  );
  final keep = {'skillId': 'current', 'skillName': 'Walk', 'unknown': 42};

  test(
    'removes confirmed legacy rows only and keeps V2 and profile data',
    () async {
      final db = FakeFirebaseFirestore();
      final repository = RiderProfileRepository(firestore: db);
      final protected = {
        '$path/SkillProgress/walk': {'status': 'learning'},
        '$path/SkillVerifications/walk': {'verified': true},
        'Horse_Profile/atlas': {
          'skillLevels': [old.toMap()],
        },
      };
      for (final entry in protected.entries) {
        await db.doc(entry.key).set(entry.value);
      }
      final current = {
        'email': email,
        'notes': ['new note'],
        'editor': true,
        'savedResourcesList': ['saved'],
        'other': 42,
      };
      await db.doc(path).set({
        ...current,
        'skillLevels': [old.toMap(), keep, old.toMap()],
      });
      await repository.removeLegacySkillLevels(
        email: email,
        confirmedLevels: [old, old],
      );
      expect((await db.doc(path).get()).data(), {
        ...current,
        'skillLevels': [keep],
      });
      for (final entry in protected.entries) {
        expect((await db.doc(entry.key).get()).data(), entry.value);
      }
    },
  );

  test(
    'concurrent edits, duplicate records and stale ownership fail closed',
    () async {
      final db = FakeFirebaseFirestore();
      final repository = RiderProfileRepository(firestore: db);
      for (final profile in [
        {
          'email': email,
          'skillLevels': [keep],
        },
        {
          'email': email,
          'skillLevels': [old.toMap(), old.toMap()],
        },
        {
          'email': email,
          'skillLevels': [
            {...old.toMap(), 'verified': true},
            keep,
          ],
        },
        {
          'email': 'different@example.com',
          'skillLevels': [old.toMap()],
        },
      ]) {
        await db.doc(path).set(profile);
        await expectLater(
          repository.removeLegacySkillLevels(
            email: email,
            confirmedLevels: [old],
          ),
          throwsStateError,
        );
        expect((await db.doc(path).get()).data(), profile);
      }
    },
  );
}
