// ignore_for_file: constant_identifier_names, lines_longer_than_80_chars

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:database_repository/database_repository.dart';

/// Repository for Accessing Elements of the SkillTree
class SkillTreeRepository implements SkillTreeStore {
  /// Constructor for SkillTreeRepository
  SkillTreeRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  /* ****
                  ****   Skills   ****

**** */

  /// Constant for Accessing the Skills on the Skill Tree
  static const String SKILLS = 'Skills';

  CollectionReference<Skill> _skills() => _firestore
      .collection(SKILLS)
      .withConverter<Skill>(
        fromFirestore: SkillFirestoreMapper.fromFirestore,
        toFirestore: SkillFirestoreMapper.toFirestore,
      );

  /// create or update [skill]
  @override
  Future<void> createOrEditSkill({required Skill skill}) {
    return _skills().doc(skill.id).set(skill);
  }

  /// Retrieve Skills by a category string stored under 'category'.
  /// The expected values are 'Husbandry', 'In_Hand', 'Mounted', 'Driving', or 'Other'.
  @override
  Stream<List<Skill>> getSkillsFromCategory({required String id}) {
    return _skills()
        .where('category', isEqualTo: id)
        .snapshots()
        .map((snap) => snap.docs.map((d) => d.data()).toList());
  }

  /// Retreive all Skills
  @override
  Stream<List<Skill>> getSkills() {
    return _skills().snapshots().map(
      (snap) => snap.docs.map((d) => d.data()).toList(),
    );
  }

  ///  Retreives all Skills for Rider SKill Tree
  @override
  Stream<List<Skill>> getSkillsForRiderSkillTree() {
    return _skills()
        .where('rider', isEqualTo: true)
        .snapshots()
        .map((snap) => snap.docs.map((d) => d.data()).toList());
  }

  ///  Retreives all Skills for Horse SKill Tree
  @override
  Stream<List<Skill>> getSkillsForHorseSkillTree() {
    return _skills()
        .where('rider', isEqualTo: false)
        .snapshots()
        .map((snap) => snap.docs.map((d) => d.data()).toList());
  }

  /// delete Skill
  @override
  void deleteSkill({required Skill? skill}) {
    _skills().doc(skill?.id).delete();
  }
}
