import 'package:database_repository/src/models/base_list_item.dart';
import 'package:database_repository/src/models/skill_level.dart';

///Model for a Rider's Profile
class RiderProfile {
  /// Creates a new instance of [RiderProfile]
  RiderProfile({
    this.bio,
    this.picUrl,
    this.homeUrl,
    this.zipCode,
    this.lastEditBy,
    this.subscribed,
    this.cityName,
    this.stateIso,
    this.stateName,
    this.countryIso,
    this.countryName,
    required this.id,
    this.locationName,
    this.lastEditDate,
    required this.name,
    required this.email,
    this.editor = false,
    List<BaseListItem>? notes = const [],
    this.subscriptionDate,
    this.isTrainer = false,
    List<BaseListItem>? students = const [],
    this.subscriptionEndDate,
    List<SkillLevel>? skillLevels = const [],
    List<BaseListItem>? ownedHorses = const [],
    this.archivedHorses,
    this.ownershipRosterVersion,
    List<BaseListItem>? instructors = const [],
    List<String>? messagesList = const [],
    List<BaseListItem>? studentHorses = const [],
    List<BaseListItem>? savedProfilesList = const [],
    List<String>? savedResourcesList = const [],
  }) : notes = notes?.toList(),
       students = students?.toList(),
       skillLevels = skillLevels?.toList(),
       ownedHorses = ownedHorses?.toList(),
       instructors = instructors?.toList(),
       messagesList = messagesList?.toList(),
       studentHorses = studentHorses?.toList(),
       savedProfilesList = savedProfilesList?.toList(),
       savedResourcesList = savedResourcesList?.toList();

  /// whether the user is an editor
  bool? editor;

  /// the rider's bio
  String? bio;

  /// the rider's name
  String name;

  /// the rider's zip code
  String? zipCode;

  /// whether the user is a trainer
  bool? isTrainer;

  /// the rider's website link
  String? homeUrl;

  /// the rider's id
  final String id;

  /// the last user to edit the profile
  String? lastEditBy;

  /// the rider's profile picture url
  String? picUrl = '';

  /// the rider's email, this as the id
  final String email;

  /// the rider's location name
  String? locationName;

  /// the rider's city name
  String? cityName = '';

  /// the rider's state iso
  String? stateIso = '';

  /// the rider's state name
  String? stateName = '';

  /// the rider's country iso
  String? countryIso = '';

  /// the rider's country name
  String? countryName = '';

  /// the last date the profile was edited
  DateTime? lastEditDate;

  /// List of notes made on the rider's profile
  List<BaseListItem>? notes;

  /// whether the user is subscribed
  bool? subscribed = false;

  /// List of messages sent to the rider
  List<String>? messagesList;

  /// the date the user subscribed
  DateTime? subscriptionDate;

  /// List of students the rider has
  List<BaseListItem>? students;

  /// the date the user's subscription ends
  DateTime? subscriptionEndDate;

  /// List of skill levels the rider has
  List<SkillLevel>? skillLevels;

  /// List of instructors the rider has
  List<BaseListItem>? instructors;

  /// List of horses the rider owns
  List<BaseListItem>? ownedHorses;

  /// Horses archived by this owner.
  final List<BaseListItem>? archivedHorses;

  /// Preserves the latest server version when the profile is saved.
  final String? ownershipRosterVersion;

  /// List of resources the rider has saved
  List<String>? savedResourcesList;

  /// List of student horses the rider has
  List<BaseListItem>? studentHorses;

  /// List of profiles the rider has saved
  List<BaseListItem>? savedProfilesList;

  /// Creates a new instance of [RiderProfile] from a backend-neutral map.
  // ignore: sort_constructors_first
  factory RiderProfile.fromMap(Map<String, dynamic> data) {
    return RiderProfile(
      id: data['id'] as String,
      bio: data['bio'] as String?,
      name: data['name'] as String,
      email: data['email'] as String,
      editor: data['editor'] as bool?,
      picUrl: data['picUrl'] as String?,
      zipCode: data['zipCode'] as String?,
      homeUrl: data['homeUrl'] as String?,
      cityName: data['cityName'] as String?,
      stateIso: data['stateIso'] as String?,
      isTrainer: data['isTrainer'] as bool?,
      subscribed: data['subscribed'] as bool?,
      stateName: data['stateName'] as String?,
      countryIso: data['countryIso'] as String?,
      lastEditBy: data['lastEditBy'] as String?,
      countryName: data['countryName'] as String?,
      locationName: data['locationName'] as String?,
      subscriptionDate: _parseNullableDateTime(data['subscriptionDate']),
      lastEditDate: _parseNullableDateTime(data['lastEditDate']),
      subscriptionEndDate: _parseNullableDateTime(data['subscriptionEndDate']),
      notes: data['notes'] == null
          ? null
          : _convertBaseListItem(data['notes'] as List),
      students: data['students'] == null
          ? null
          : _convertBaseListItem(data['students'] as List),
      skillLevels: data['skillLevels'] == null
          ? null
          : _convertSkillLevel(data['skillLevels'] as List),
      ownedHorses: data['ownedHorses'] == null
          ? null
          : _convertBaseListItem(data['ownedHorses'] as List),
      ownershipRosterVersion: data['ownershipRosterVersion'] as String?,
      archivedHorses: data['archivedHorses'] == null
          ? null
          : _convertBaseListItem(data['archivedHorses'] as List),
      instructors: data['instructors'] == null
          ? null
          : _convertBaseListItem(data['instructors'] as List),
      studentHorses: data['studentHorses'] == null
          ? null
          : _convertBaseListItem(data['studentHorses'] as List),
      savedProfilesList: data['savedProfilesList'] == null
          ? null
          : _convertBaseListItem(data['savedProfilesList'] as List),
      savedResourcesList: (data['savedResourcesList'] as List?)
          ?.map((e) => e as String)
          .toList(),
      messagesList: (data['messagesList'] as List?)
          ?.map((e) => e as String)
          .toList(),
    );
  }

  /// Converts the [RiderProfile] to a backend-neutral [Map].
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      if (bio != null) 'bio': bio,
      'email': email.toLowerCase(),
      if (editor != null) 'editor': editor,
      if (picUrl != null) 'picUrl': picUrl,
      if (zipCode != null) 'zipCode': zipCode,
      if (cityName != null) 'cityName': cityName,
      if (stateIso != null) 'stateIso': stateIso,
      if (stateName != null) 'stateName': stateName,
      if (isTrainer != null) 'isTrainer': isTrainer,
      if (countryIso != null) 'countryIso': countryIso,
      if (lastEditBy != null) 'lastEditBy': lastEditBy,
      if (subscribed != null) 'subscribed': subscribed,
      if (countryName != null) 'countryName': countryName,
      if (locationName != null) 'locationName': locationName,
      if (lastEditDate != null)
        'lastEditDate': lastEditDate!.toIso8601String(),
      if (messagesList != null)
        'messagesList': List<String>.from(messagesList!),
      if (homeUrl != null) 'homeUrl': homeUrl?.toLowerCase(),
      if (subscriptionDate != null)
        'subscriptionDate': subscriptionDate!.toIso8601String(),
      if (savedResourcesList != null)
        'savedResourcesList': List<String>.from(savedResourcesList!),
      if (notes != null)
        'notes': List<dynamic>.from(notes!.map((e) => e.toMap())),
      if (subscriptionEndDate != null)
        'subscriptionEndDate': subscriptionEndDate!.toIso8601String(),
      if (studentHorses != null)
        'studentHorses':
            List<dynamic>.from(studentHorses!.map((e) => e.toMap())),
      if (students != null)
        'students': List<dynamic>.from(students!.map((e) => e.toMap())),
      if (savedProfilesList != null)
        'savedProfilesList':
            List<dynamic>.from(savedProfilesList!.map((e) => e.toMap())),
      if (skillLevels != null)
        'skillLevels': List<dynamic>.from(skillLevels!.map((e) => e.toMap())),
      if (ownedHorses != null)
        'ownedHorses': List<dynamic>.from(ownedHorses!.map((e) => e.toMap())),
      if (ownershipRosterVersion != null)
        'ownershipRosterVersion': ownershipRosterVersion,
      if (archivedHorses != null)
        'archivedHorses': archivedHorses!.map((e) => e.toMap()).toList(),
      if (instructors != null)
        'instructors': List<dynamic>.from(instructors!.map((e) => e.toMap())),
    };
  }

  /// Returns a copy of the [RiderProfile] with the specified fields updated
  RiderProfile copyWith({
    String? id,
    String? bio,
    String? name,
    String? email,
    String? picUrl,
    bool? isTrainer,
    String? homeUrl,
    String? zipCode,
    bool? subscribed,
    String? cityName,
    String? stateIso,
    String? stateName,
    String? countryIso,
    String? lastEditBy,
    String? countryName,
    String? locationName,
    DateTime? lastEditDate,
    List<BaseListItem>? notes,
    List<String>? messagesList,
    DateTime? subscriptionDate,
    List<BaseListItem>? students,
    DateTime? subscriptionEndDate,
    List<SkillLevel>? skillLevels,
    List<BaseListItem>? instructors,
    List<BaseListItem>? ownedHorses,
    List<BaseListItem>? studentHorses,
    List<BaseListItem>? savedProfilesList,
    List<String>? savedResourcesList,
  }) {
    return RiderProfile(
      id: id ?? this.id,
      editor: editor,
      bio: bio ?? this.bio,
      name: name ?? this.name,
      notes: notes ?? this.notes,
      email: email ?? this.email,
      picUrl: picUrl ?? this.picUrl,
      homeUrl: homeUrl ?? this.homeUrl,
      zipCode: zipCode ?? this.zipCode,
      students: students ?? this.students,
      cityName: cityName ?? this.cityName,
      stateIso: stateIso ?? this.stateIso,
      stateName: stateName ?? this.stateName,
      isTrainer: isTrainer ?? this.isTrainer,
      countryIso: countryIso ?? this.countryIso,
      lastEditBy: lastEditBy ?? this.lastEditBy,
      subscribed: subscribed ?? this.subscribed,
      countryName: countryName ?? this.countryName,
      skillLevels: skillLevels ?? this.skillLevels,
      ownedHorses: ownedHorses ?? this.ownedHorses,
      archivedHorses: archivedHorses,
      ownershipRosterVersion: ownershipRosterVersion,
      instructors: instructors ?? this.instructors,
      locationName: locationName ?? this.locationName,
      lastEditDate: lastEditDate ?? this.lastEditDate,
      messagesList: messagesList ?? this.messagesList,
      studentHorses: studentHorses ?? this.studentHorses,
      subscriptionDate: subscriptionDate ?? this.subscriptionDate,
      savedProfilesList: savedProfilesList ?? this.savedProfilesList,
      savedResourcesList: savedResourcesList ?? this.savedResourcesList,
      subscriptionEndDate: subscriptionEndDate ?? this.subscriptionEndDate,
    );
  }
}

List<SkillLevel> _convertSkillLevel(List<dynamic>? skillLevelMap) {
  final skillLevels = <SkillLevel>[];

  if (skillLevelMap != null) {
    for (final skillLevel in skillLevelMap) {
      if (skillLevel is Map<String, dynamic>) {
        skillLevels.add(SkillLevel.fromMap(skillLevel));
      } else if (skillLevel is Map) {
        skillLevels.add(
          SkillLevel.fromMap(Map<String, dynamic>.from(skillLevel)),
        );
      }
    }
  }

  return skillLevels;
}

List<BaseListItem> _convertBaseListItem(List<dynamic>? itemMap) {
  final baseListItem = <BaseListItem>[];
  if (itemMap != null) {
    for (final item in itemMap) {
      if (item is Map<String, dynamic>) {
        baseListItem.add(BaseListItem.fromMap(item));
      } else if (item is Map) {
        baseListItem.add(
          BaseListItem.fromMap(Map<String, dynamic>.from(item)),
        );
      }
    }
  }

  return baseListItem;
}

DateTime? _parseNullableDateTime(Object? value) {
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
  return null;
}
