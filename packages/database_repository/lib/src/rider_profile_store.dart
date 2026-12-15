import 'package:database_repository/src/logbook_rider_profile_repository.dart';
import 'package:database_repository/src/models/models.dart';

/// Backend-neutral interface for rider profile persistence and queries.
abstract interface class RiderProfileStore
    implements LogbookRiderProfileRepository {
  /// Creates or updates [riderProfile].
  Future<void> createOrUpdateRiderProfile({
    required RiderProfile riderProfile,
  });

  /// Adds or removes one bookmark without replacing the rest of the profile.
  Future<void> setResourceSaved({
    required String email,
    required String resourceId,
    required bool saved,
  });

  /// Associates [horseId] with [riderProfile]'s owned horses.
  Future<void> addOrUpdateOwnedHorse({
    required RiderProfile? riderProfile,
    required String? horseId,
  });

  /// Adds or removes [contact] from the rider's saved contacts.
  Future<void> saveContact({
    required String email,
    required BaseListItem contact,
    required bool add,
  });

  /// Streams the rider profile for [email].
  Stream<RiderProfile?> getRiderProfile({required String email});

  /// Streams the sanitized public rider profile projection for [email].
  Stream<RiderProfile?> getPublicRiderProfile({required String email});

  /// Streams the first rider profile matching [name].
  Stream<RiderProfile?> getProfileByName({required String name});

  /// Streams rider profiles whose name matches the [name] prefix.
  Stream<List<RiderProfile>> getProfilesByName({required String name});

  /// Streams rider profiles in [zipcode].
  Stream<List<RiderProfile>> getProfilesByZipcode({required String zipcode});

  /// Deletes the rider profile for [email].
  Future<void> deleteRiderProfile({required String email});

  /// Removes just the reviewed legacy records if they have not changed.
  Future<void> removeLegacySkillLevels({
    required String email,
    required List<SkillLevel> confirmedLevels,
  });
}
