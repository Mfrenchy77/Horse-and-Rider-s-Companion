// ignore_for_file: cast_nullable_to_non_nullable

import 'dart:async';

import 'package:authentication_repository/authentication_repository.dart';
import 'package:bloc/bloc.dart';
import 'package:collection/collection.dart';
import 'package:database_repository/database_repository.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:form_inputs/form_inputs.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/known_terms_repository.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/onboarding_prefs.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/Connections/connection_failure.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_draft_session.dart';
import 'package:horseandriderscompanion/Utilities/Constants/string_constants.dart';
import 'package:horseandriderscompanion/Utilities/SharedPreferences/shared_prefs.dart';
import 'package:horseandriderscompanion/Utilities/notifications/fcm_service.dart';
import 'package:horseandriderscompanion/Utilities/notifications/push_notification_service.dart';
import 'package:horseandriderscompanion/Utilities/resource_urls.dart';
import 'package:horseandriderscompanion/Utilities/view_utils.dart';
import 'package:url_launcher/url_launcher.dart';

part 'app_state.dart';

class AppCubit extends Cubit<AppState> {
  AppCubit({
    MessagesStore? messagesRepository,
    ConnectionRequestStore? connectionRequestRepository,
    required this._skillTreeRepository,
    required this._resourcesRepository,
    required this._riderProfileRepository,
    required this._horseProfileRepository,
    required AuthGateway authenticationRepository,
    this._accountDeletionRepository,
    PushNotificationService? pushNotificationService,
    KnownTermsRepository? knownTermsRepository,
    this._submitCoachingAction,
    this._fetchConnection,
  }) : _connectionRequestRepository =
           connectionRequestRepository ??
           (messagesRepository != null
               ? FirebaseConnectionRequestStore(
                   messagesStore: messagesRepository,
                 )
               : FirestoreConnectionRequestStore()),
       _authenticationRepository = authenticationRepository,
       _pushNotificationService = pushNotificationService ?? const FcmService(),
       _knownTermsRepository =
           knownTermsRepository ?? KnownTermsRepository.instance,
       super(
         authenticationRepository.currentUser.isNotEmpty
             ? AppState.authenticated(authenticationRepository.currentUser)
             : const AppState.unauthenticated(),
       ) {
    unawaited(
      _knownTermsRepository.setActiveUserId(
        _knownTermsUidFor(authenticationRepository.currentUser),
      ),
    );
    _beginListeningForUserChanges();
  }

  /// Repositories
  final ConnectionRequestStore _connectionRequestRepository;
  final SkillTreeStore _skillTreeRepository;
  final ResourcesStore _resourcesRepository;
  final RiderProfileStore _riderProfileRepository;
  final HorseProfileStore _horseProfileRepository;
  final AuthGateway _authenticationRepository;
  final AccountDeletionRepository? _accountDeletionRepository;
  final PushNotificationService _pushNotificationService;
  final KnownTermsRepository _knownTermsRepository;
  final Future<Map<String, dynamic>> Function(Map<String, Object?>)?
  _submitCoachingAction;
  final Future<Map<String, dynamic>?> Function(String connectionId)?
  _fetchConnection;

  ///Streams
  late final StreamSubscription<User?> _userSubscription;
  StreamSubscription<List<Resource>>? _resourcesStream;
  final _deletingResourceIds = <String>{};
  StreamSubscription<List<Skill>>? _skillsSubscription;
  StreamSubscription<List<ConnectionRequest>>? _conversationsStream;
  StreamSubscription<RiderProfile?>? _usersProfileSubscription;
  StreamSubscription<HorseProfile?>? _horseProfileSubscription;
  String? _requestsSubscriptionEmail;

  Timer? _emailVerificationTimer;

  User? _lastAuthUser;
  bool _verificationReloadInProgress = false;

  static String? _knownTermsUidFor(User user) {
    if (user.isEmpty || user.isGuest || !user.emailVerified) return null;
    final uid = user.id.trim();
    return uid.isEmpty ? null : uid;
  }

  void _beginListeningForUserChanges() {
    _userSubscription = _authenticationRepository.user.listen(
      (user) => _handleAuthUser(user ?? User.empty),
    );
  }

  void _handleAuthUser(User user) {
    final previous = _lastAuthUser;
    if (user == previous) return;
    _lastAuthUser = user;
    if (previous != null && previous.id != user.id && previous.id.isNotEmpty) {
      unawaited(
        ArticleDraftAccounts.clearAccount(previous.id).catchError((Object _) {
          // External auth changes cannot be delayed; editors are invalidated
          // synchronously and account-scoped
          // keys can never restore across UIDs.
        }),
      );
    }
    unawaited(_knownTermsRepository.setActiveUserId(_knownTermsUidFor(user)));
    if (previous != null &&
        previous.id == user.id &&
        previous.email == user.email &&
        previous.isGuest == user.isGuest &&
        previous.emailVerified == user.emailVerified) {
      // Name and photo changes do not require a new profile listener.
      emit(state.copyWith(user: user));
      return;
    }

    _emailVerificationTimer?.cancel();
    unawaited(_usersProfileSubscription?.cancel());
    _usersProfileSubscription = null;
    final priorUser = previous ?? state.user;
    if (priorUser.isNotEmpty &&
        (priorUser.id != user.id ||
            priorUser.email != user.email ||
            priorUser.isGuest != user.isGuest ||
            (priorUser.emailVerified && !user.emailVerified))) {
      _clearAccountState();
    }
    _checkFirstLaunch();
    _checkOnboarding();
    if (user.isEmpty) {
      emit(state.copyWith(pageStatus: AppPageStatus.loaded));
      return;
    }
    _getUsersProfile(user: user);
  }

  void _clearAccountState() {
    _emailVerificationTimer?.cancel();
    unawaited(_usersProfileSubscription?.cancel());
    unawaited(_conversationsStream?.cancel());
    unawaited(_horseProfileSubscription?.cancel());
    _usersProfileSubscription = null;
    _conversationsStream = null;
    _requestsSubscriptionEmail = null;
    _horseProfileSubscription = null;
    emit(
      const AppState.unauthenticated().copyWith(
        allSkills: state.allSkills,
        sortedSkills: state.sortedSkills,
        resources: state.resources,
        hasResourceCatalogue: state.hasResourceCatalogue,
        index: state.index,
      ),
    );
  }

  /// Checks if the user is a first time user and launces the About Page
  void _checkFirstLaunch() {
    final firstTime = SharedPrefs().isFirstLaunch();
    if (firstTime) {
      emit(state.copyWith(showFirstLaunch: true));
    }
  }

  /// Sets the First Launch to false
  Future<void> setFirstLaunch() async {
    SharedPrefs().setFirstLaunch(isFirst: false);
    emit(state.copyWith(showFirstLaunch: false));
  }

  /// Checks if the users has viewed the Onboarding
  void _checkOnboarding() {
    emit(state.copyWith(showOnboarding: SharedPrefs().showOnboarding()));
  }

  /// Sets the Onboarding to false
  void completeOnboarding() {
    SharedPrefs().setShowOnboarding(show: false);
    emit(state.copyWith(showOnboarding: false));
  }

  /// Forces onboarding presentation immediately depending on auth state.
  void showOnboardingNow() {
    if (state.status == AppStatus.authenticated) {
      emit(state.copyWith(showOnboarding: true));
    } else {
      emit(state.copyWith(showFirstLaunch: true, showOnboarding: true));
    }
  }

  /// Called from onboarding when the user completes the small profile form.
  /// Persists the rider profile and marks profile setup as complete.
  Future<void> completeProfileFromOnboarding(Map<String, String> data) async {
    final name = data['name'] ?? '';
    final email = data['email'] ?? state.user.email;
    final id = (state.user.id.isNotEmpty) ? state.user.id : email;

    final profile = RiderProfile(id: id, name: name, email: email);

    try {
      await _riderProfileRepository.createOrUpdateRiderProfile(
        riderProfile: profile,
      );
      emit(state.copyWith(usersProfile: profile, isProfileSetup: true));
      // Also dismiss onboarding
      completeOnboarding();
    } catch (e, stackTrace) {
      AppLogger.error(
        LogCategory.profile,
        'Error saving profile from onboarding',
        error: e,
        stackTrace: stackTrace,
      );
      emit(
        state.copyWith(isError: true, errorMessage: 'Failed to save profile'),
      );
    }
  }

  void _getUsersProfile({required User user}) {
    if (user.isGuest) {
      emit(
        state.copyWith(
          status: AppStatus.authenticated,
          pageStatus: AppPageStatus.loaded,
          isGuest: true,
          user: user,
        ),
      );
    } else if (!user.emailVerified) {
      _checkEmailVerificationStatus();
      emit(
        state.copyWith(
          user: user,
          isGuest: true,
          showEmailVerification: true,
          pageStatus: AppPageStatus.loaded,
          status: AppStatus.unauthenticated,
        ),
      );
    } else {
      emit(
        state.copyWith(
          user: user,
          isGuest: false,
          showEmailVerification: false,
          pageStatus: AppPageStatus.loading,
        ),
      );
      var registeredForNotifications = false;
      unawaited(_usersProfileSubscription?.cancel());
      _usersProfileSubscription = _riderProfileRepository
          .getRiderProfile(email: user.email)
          .listen((profile) {
            if (profile != null && !registeredForNotifications) {
              registeredForNotifications = true;
              unawaited(
                _pushNotificationService.ensureRegistered(profile.email),
              );
            }
            emit(
              state.copyWith(
                usersProfile: profile,
                clearUsersProfile: profile == null,
                isProfileSetup: profile != null,
                status: AppStatus.authenticated,
                pageStatus: AppPageStatus.loaded,
              ),
            );
            if (profile != null) {
              getConversations();
            }
          });
    }
  }

  /// Method to fetch rider profile from the database.
  ///
  /// Attempts the authorized private `Rider_Profile` document first (succeeds
  /// for the owner, accepted instructors, and admins) and falls back to the
  /// sanitized `Public_Rider_Profile` projection for unrelated viewers.
  Future<RiderProfile?> _fetchRiderProfile(String email) async {
    try {
      final profile = await _riderProfileRepository
          .getRiderProfile(email: email)
          .first;
      if (profile != null) return profile;
    } catch (e) {
      AppLogger.debug(
        LogCategory.profile,
        'Private rider profile unavailable; falling back to public profile',
        error: e,
      );
    }
    try {
      return await _riderProfileRepository
          .getPublicRiderProfile(email: email)
          .first;
    } catch (e, stackTrace) {
      AppLogger.warning(
        LogCategory.profile,
        'Error fetching public rider profile',
        error: e,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  /// Resend the email verification
  Future<void> resendEmailVerification() async {
    await _authenticationRepository.resendEmailVerification();
    emit(
      state.copyWith(isMessage: true, errorMessage: 'Email Verification Sent'),
    );
    await openEmail(state.user.email);
  }

  void clearProfileSetup() {
    emit(state.copyWith(isProfileSetup: false));
  }

  Future<void> openEmail(String email) async {
    final emailProvider = email.split('@').last;
    final urlString = 'https://$emailProvider';

    // Correct way to parse the URL
    final url = Uri.parse(urlString);

    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } else {
      AppLogger.warning(LogCategory.app, 'Could not launch email provider URL');
      // Handle the case where the URL could not be launched.
    }
  }

  /// Triggers an immediate email verification refresh check.
  Future<void> refreshEmailVerificationStatus() async {
    if (_verificationReloadInProgress) return;
    _verificationReloadInProgress = true;
    try {
      await _authenticationRepository.reloadCurrentUser();
    } catch (error, stackTrace) {
      AppLogger.warning(
        LogCategory.auth,
        'Unable to refresh email verification',
        error: error,
        stackTrace: stackTrace,
      );
    } finally {
      _verificationReloadInProgress = false;
    }
  }

  /// Peroiodically checks the email verification status.
  void _checkEmailVerificationStatus() {
    _emailVerificationTimer = Timer.periodic(const Duration(seconds: 10), (
      _,
    ) async {
      await refreshEmailVerificationStatus();
    });
  }

  bool canWriteProfileRecords() {
    final rider = state.usersProfile;
    if (state.isGuest || rider == null) return false;
    if (state.isViewing && state.viewingProfile != null) {
      return state.viewingProfile?.email == rider.email;
    }
    return state.isForRider ||
        state.horseProfile?.currentOwnerId == rider.email;
  }

  /// Determines if the user is authorized to edit a viewing profile
  /// or a horse profile
  bool isAuthorized() {
    final usersProfile = state.usersProfile;
    final horseProfile = state.horseProfile;
    final viewingProfile = state.viewingProfile;

    // Early exit for guest users to avoid unnecessary checks
    if (state.isGuest) {
      return false;
    }

    // Check ownership of the profile being viewed
    if (state.isViewing && viewingProfile != null) {
      if (usersProfile != null) {
        // Profile owner check
        if (viewingProfile.email == usersProfile.email) {
          return true;
        }
        // Instructor check for the viewing profile
        if (viewingProfile.instructors?.any(
              (instructor) => instructor.id == usersProfile.email,
            ) ??
            false) {
          return true;
        }
      }
      // If no conditions met for viewingProfile, not authorized
      return false;
    }

    // If the state is focused on a horse and the horseProfile exists
    if (!state.isForRider && horseProfile != null && usersProfile != null) {
      // Owner check for horse
      if (horseProfile.currentOwnerId.toLowerCase() ==
          usersProfile.email.toLowerCase()) {
        return true;
      }
      // Instructor check for horse
      if (horseProfile.instructors?.any(
            (instructor) => instructor.id == usersProfile.email,
          ) ??
          false) {
        return true;
      }
    }

    // A loaded rider profile does not authorize edits to an unrelated horse.
    if (!state.isForRider) return false;

    // Default authorization based on user profile availability
    if (usersProfile != null) {
      return true;
    }

    return false;
  }

  /// Reloads the viewed rider without changing the current screen or skill.
  Future<void> refreshViewedRider(String email) async {
    final session = state.user;
    RiderProfile? profile;
    try {
      profile = await _riderProfileRepository.getRiderProfileByEmail(
        email: email,
        serverOnly: true,
      );
    } catch (error, stackTrace) {
      AppLogger.warning(
        LogCategory.profile,
        'Could not refresh viewed rider',
        error: error,
        stackTrace: stackTrace,
      );
    }
    if (isClosed ||
        state.user != session ||
        !state.isViewing ||
        state.viewingProfile?.email != email) {
      return;
    }
    if (profile == null) {
      createError('Saved, but the student’s progress could not be refreshed.');
      return;
    }
    emit(state.copyWith(viewingProfile: profile));
  }

  /// Opens a Rider Profile Page for  [email]
  void getProfileToBeViewed({required String email}) {
    final isSameViewingProfile = state.viewingProfile?.email == email;
    emit(
      state.copyWith(
        isViewing: true,
        isForRider: true,
        viewingProfielEmail: email,
        clearViewingProfile: !isSameViewingProfile,
        isError: false,
        errorMessage: '',
      ),
    );
    if (state.usersProfile?.email != email) {
      _fetchRiderProfile(email).then((value) {
        if (isClosed) return;
        if (value != null) {
          final viewingProfile = value;

          emit(
            state.copyWith(
              isViewing: true,
              isForRider: true,
              viewingProfielEmail: email,
              viewingProfile: viewingProfile,
              pageStatus: AppPageStatus.loaded,
              isError: false,
              errorMessage: '',
            ),
          );
        } else {
          emit(
            state.copyWith(
              isError: true,
              errorMessage: 'Profile Not Found',
              pageStatus: AppPageStatus.error,
            ),
          );
        }
      });
    } else {
      // goBackToUsersProfile(context);
    }
  }

  /// Back Button Pressed in the Viewing Profile or Horse Profile
  void profileBackButtonPressed() {
    if (!state.isForRider) {
      resetFromHorseProfile();
    } else if (state.isViewing) {
      resetFromViewingProfile();
    }
  }

  void _updateRiderSkillLevel(
    RiderProfile? riderProfile,
    LevelState levelState,
    BaseListItem note,
  ) {
    if (riderProfile == null) {
      AppLogger.warning(
        LogCategory.skillTree,
        'Cannot update rider skill level: rider profile is null',
      );
      return;
    }
    if (state.skill == null) {
      AppLogger.warning(
        LogCategory.skillTree,
        'Cannot update rider skill level: selected skill is null',
      );
      return;
    }

    final updatedSkillLevels = List<SkillLevel>.of(
      riderProfile.skillLevels ?? const [],
    );
    final existingIndex = updatedSkillLevels.indexWhere(
      (element) => element.skillId == state.skill!.id,
    );
    final updatedSkillLevel = SkillLevel(
      levelState: levelState,
      lastEditDate: DateTime.now(),
      skillId: state.skill!.id,
      skillName: state.skill!.skillName,
      lastEditBy: state.usersProfile?.name,
      verified: riderProfile.email != state.usersProfile?.email,
    );

    if (existingIndex != -1) {
      updatedSkillLevels[existingIndex] = updatedSkillLevel;
    } else {
      updatedSkillLevels.add(updatedSkillLevel);
    }

    final updatedProfile = riderProfile.copyWith(
      skillLevels: updatedSkillLevels,
      notes: <BaseListItem>[...?riderProfile.notes, note],
    );
    _persistRiderProfileChanges(updatedProfile);
  }

  /// Adds a note to the rider's profile
  void _addNoteToProfile(RiderProfile riderProfile, BaseListItem note) {
    final updatedProfile = riderProfile.copyWith(
      notes: <BaseListItem>[...?riderProfile.notes, note],
    );
    _persistRiderProfileChanges(updatedProfile);
  }

  /// Persists the changes to the rider profile to the repository
  Future<void> _persistRiderProfileChanges(RiderProfile riderProfile) async {
    try {
      await _riderProfileRepository.createOrUpdateRiderProfile(
        riderProfile: riderProfile,
      );
    } catch (error, stackTrace) {
      AppLogger.error(
        LogCategory.profile,
        'Failed to update rider profile',
        error: error,
        stackTrace: stackTrace,
      );
      emit(
        state.copyWith(
          isError: true,
          errorMessage: "Failed to update ${riderProfile.name}'s profile  ",
        ),
      );
    }
  }

  /// Called when User finishes setting up their profile
  void resetProfileSetup() {
    emit(state.copyWith(pageStatus: AppPageStatus.profile, isForRider: true));
  }

  void test(String test) {}

  /// Returns the current profile being viewed
  RiderProfile? determineCurrentProfile() {
    if (state.isViewing && state.viewingProfile != null) {
      return state.viewingProfile!;
    } else if (state.usersProfile != null) {
      return state.usersProfile!;
    } else {
      return null;
    }
  }

  Future<void> logOutRequested() async {
    try {
      final uid = _lastAuthUser?.id ?? '';
      if (uid.isNotEmpty) await ArticleDraftAccounts.clearAccount(uid);
      await _authenticationRepository.logOut();
      if (isClosed) return;
      _handleAuthUser(User.empty);
      navigateToAuth();
    } on LogOutFailure {
      if (isClosed) return;
      emit(state.copyWith(isError: true, errorMessage: 'Unable to sign out'));
    } on Object {
      if (!isClosed) {
        emit(
          state.copyWith(
            isError: true,
            errorMessage:
                'Could not clear article recovery on this device.'
                ' Please try signing out again.',
          ),
        );
      }
    }
  }

  bool _hasPendingOutgoingRequest({
    required ConnectionRequestKind kind,
    required String recipientEmail,
    String? horseId,
  }) {
    final sender = state.usersProfile?.email.toLowerCase();
    if (sender == null) return false;
    final target = recipientEmail.toLowerCase();
    return (state.connectionRequests ?? const <ConnectionRequest>[]).any(
      (r) =>
          r.status == 'pending' &&
          !r.isAccepted &&
          r.kind == kind &&
          r.senderEmail.toLowerCase() == sender &&
          r.recipientEmail.toLowerCase() == target &&
          (horseId == null || r.horseId == horseId),
    );
  }

  /// sends a message to the a riderProfile with a
  /// request to add them as your instructor
  Future<void> createInstructorRequest({
    required RiderProfile instructorProfile,
  }) async {
    final user = state.usersProfile;
    if (state.isGuest || user == null) return;
    if (user.email.toLowerCase() == instructorProfile.email.toLowerCase() ||
        !(instructorProfile.isTrainer ?? false)) {
      return;
    }
    if (_hasPendingOutgoingRequest(
      kind: ConnectionRequestKind.instructor,
      recipientEmail: instructorProfile.email,
    )) {
      emit(
        state.copyWith(
          isMessage: true,
          errorMessage:
              'Instructor request already sent to ${instructorProfile.name}',
        ),
      );
      return;
    }
    final now = DateTime.now();
    final messageId = now.millisecondsSinceEpoch.toString();
    final sortedEmails = <String>[
      user.email.toLowerCase(),
      instructorProfile.email.toLowerCase(),
    ]..sort();

    final conversationId = convertEmailToPath(sortedEmails.join('_'));
    final request = ConnectionRequest(
      id: conversationId,
      messageId: messageId,
      kind: ConnectionRequestKind.instructor,
      senderEmail: user.email.toLowerCase(),
      senderName: user.name,
      senderPicUrl: user.picUrl,
      recipientEmail: instructorProfile.email.toLowerCase(),
      recipientName: instructorProfile.name,
      title: 'Instructor Request',
      summary:
          '${user.name} has requested '
          '${instructorProfile.name} to be their Instructor',
      parties: [user.name, instructorProfile.name],
      partiesIds: [
        user.email.toLowerCase(),
        instructorProfile.email.toLowerCase(),
      ],
      createdAt: now,
    );

    try {
      await _connectionRequestRepository.sendRequest(request);
      emit(
        state.copyWith(
          isMessage: true,
          errorMessage: 'Instructor request sent to ${instructorProfile.name}',
        ),
      );
    } catch (e, stackTrace) {
      AppLogger.error(
        LogCategory.profile,
        'Failed to send instructor request',
        error: e,
        stackTrace: stackTrace,
      );
      emit(
        state.copyWith(isError: true, errorMessage: 'Failed to send request'),
      );
    }
  }

  /// sends a message to a Viewing Profile with a
  /// request to add them as your student
  Future<void> createStudentRequest({
    required RiderProfile studentProfile,
  }) async {
    final user = state.usersProfile;
    if (state.isGuest || user == null) return;
    if (user.email.toLowerCase() == studentProfile.email.toLowerCase() ||
        !(user.isTrainer ?? false)) {
      return;
    }
    if (_hasPendingOutgoingRequest(
      kind: ConnectionRequestKind.student,
      recipientEmail: studentProfile.email,
    )) {
      emit(
        state.copyWith(
          isMessage: true,
          errorMessage:
              'Student request already sent to ${studentProfile.name}',
        ),
      );
      return;
    }
    final now = DateTime.now();
    final emails = <String>[
      user.email.toLowerCase(),
      studentProfile.email.toLowerCase(),
    ]..sort();

    final conversationId = convertEmailToPath(emails.join('_'));
    final request = ConnectionRequest(
      id: conversationId,
      messageId: now.millisecondsSinceEpoch.toString(),
      kind: ConnectionRequestKind.student,
      senderEmail: user.email.toLowerCase(),
      senderName: user.name,
      senderPicUrl: user.picUrl,
      recipientEmail: studentProfile.email.toLowerCase(),
      recipientName: studentProfile.name,
      title: 'Student Request',
      summary:
          '${user.name} has requested '
          '${studentProfile.name} to be their Student',
      parties: [user.name, studentProfile.name],
      partiesIds: [
        user.email.toLowerCase(),
        studentProfile.email.toLowerCase(),
      ],
      createdAt: now,
    );

    try {
      await _connectionRequestRepository.sendRequest(request);
      emit(
        state.copyWith(
          isMessage: true,
          errorMessage: 'Student request sent to ${studentProfile.name}',
        ),
      );
    } catch (e, stackTrace) {
      AppLogger.error(
        LogCategory.profile,
        'Failed to send student request',
        error: e,
        stackTrace: stackTrace,
      );
      emit(
        state.copyWith(isError: true, errorMessage: 'Failed to send request'),
      );
    }
  }

  ///  removes a student from the your student list
  ///  and removes the your from the their instructor list
  ///  and adds a note to both users
  Future<void> removeStudent({required RiderProfile studentProfile}) async {
    final user = state.usersProfile!;

    // Add notes about the removal to both profiles
    final userNote = BaseListItem(
      message: user.name,
      date: DateTime.now(),
      id: DateTime.now().toString(),
      imageUrl: LogTag.Edit.toString(),
      name: 'Removed ${studentProfile.name} as Student',
    );

    final studentNote = BaseListItem(
      message: user.name,
      date: DateTime.now(),
      id: DateTime.now().toString(),
      imageUrl: LogTag.Edit.toString(),
      name: '${user.name} removed you as Instructor',
    );

    final updatedUser = user.copyWith(
      students: user.students
          ?.where((student) => student.id != studentProfile.email.toLowerCase())
          .toList(),
      notes: <BaseListItem>[...?user.notes, userNote],
    );
    final updatedStudent = studentProfile.copyWith(
      instructors: studentProfile.instructors
          ?.where((instructor) => instructor.id != user.email.toLowerCase())
          .toList(),
      notes: <BaseListItem>[...?studentProfile.notes, studentNote],
    );

    try {
      await _riderProfileRepository.createOrUpdateRiderProfile(
        riderProfile: updatedUser,
      );
      await _riderProfileRepository.createOrUpdateRiderProfile(
        riderProfile: updatedStudent,
      );
      emit(
        state.copyWith(
          usersProfile: updatedUser,
          isMessage: true,
          errorMessage: 'Removed ${studentProfile.name} as a Student',
        ),
      );
    } catch (e, stackTrace) {
      AppLogger.error(
        LogCategory.profile,
        'Failed to remove student',
        error: e,
        stackTrace: stackTrace,
      );
      emit(
        state.copyWith(isError: true, errorMessage: 'Failed to remove student'),
      );
    }
  }

  ///  removes a Viewing Profile from your Instructor list
  ///  and removes you from their student list and adds a note to both users
  Future<void> removeInstructor({
    required RiderProfile instructorProfile,
  }) async {
    final user = state.usersProfile!;

    // Add notes about the removal to both profiles
    final userNote = BaseListItem(
      message: user.name,
      date: DateTime.now(),
      id: DateTime.now().toString(),
      imageUrl: LogTag.Edit.toString(),
      name: 'Removed ${instructorProfile.name} as Instructor',
    );

    final instructorNote = BaseListItem(
      message: user.name,
      date: DateTime.now(),
      id: DateTime.now().toString(),
      imageUrl: LogTag.Edit.toString(),
      name: '${user.name} removed you as Student',
    );

    final updatedUser = user.copyWith(
      instructors: user.instructors
          ?.where(
            (instructor) =>
                instructor.id != instructorProfile.email.toLowerCase(),
          )
          .toList(),
      notes: <BaseListItem>[...?user.notes, userNote],
    );
    final updatedInstructor = instructorProfile.copyWith(
      students: instructorProfile.students
          ?.where((student) => student.id != user.email.toLowerCase())
          .toList(),
      notes: <BaseListItem>[...?instructorProfile.notes, instructorNote],
    );

    try {
      await _riderProfileRepository.createOrUpdateRiderProfile(
        riderProfile: updatedUser,
      );
      await _riderProfileRepository.createOrUpdateRiderProfile(
        riderProfile: updatedInstructor,
      );
      emit(
        state.copyWith(
          usersProfile: updatedUser,
          isMessage: true,
          errorMessage: 'Removed ${instructorProfile.name} as an Instructor',
        ),
      );
    } catch (e, stackTrace) {
      AppLogger.error(
        LogCategory.profile,
        'Failed to remove instructor',
        error: e,
        stackTrace: stackTrace,
      );
      emit(
        state.copyWith(
          isError: true,
          errorMessage: 'Failed to remove instructor',
        ),
      );
    }
  }

  Future<void> addToContact({required RiderProfile riderProfile}) =>
      _saveContact(riderProfile, add: true);

  Future<void> removeFromContacts({required RiderProfile riderProfile}) =>
      _saveContact(riderProfile, add: false);

  Future<void> _saveContact(RiderProfile profile, {required bool add}) async {
    final rider = state.usersProfile;
    if (state.isGuest || rider == null) return;
    try {
      await _riderProfileRepository.saveContact(
        email: rider.email,
        contact: BaseListItem(
          id: profile.email.toLowerCase(),
          name: profile.name,
          imageUrl: profile.picUrl,
          isCollapsed: true,
          isSelected: false,
        ),
        add: add,
      );
      if (isClosed || state.usersProfile?.email != rider.email) return;
      emit(
        state.copyWith(
          isMessage: true,
          errorMessage: add
              ? 'Added ${profile.name} to contacts'
              : 'Removed ${profile.name} from contacts',
        ),
      );
    } catch (e) {
      if (isClosed || state.usersProfile?.email != rider.email) return;
      createError('Could not update your contacts. Try again.');
    }
  }

  /// Returns true if the viewingProfile is in the userProfile contacts
  bool isContact() {
    return state.usersProfile?.savedProfilesList?.any(
          (element) => element.id == state.viewingProfile?.email,
        ) ??
        false;
  }

  ///  Returns true if the userProfile is an instructor of the viewingProfile
  bool isInstuctor() {
    return state.viewingProfile?.instructors?.any(
          (element) => element.id == state.usersProfile?.email,
        ) ??
        false;
  }

  /// Email changed in the delete account dialog
  void emailChanged(String email) {
    emit(state.copyWith(deleteEmail: Email.dirty(email)));
  }

  /// Resets transient account deletion status when opening/closing the dialog.
  void resetAccountDeletionStatus() {
    emit(
      state.copyWith(
        deleteEmail: const Email.pure(),
        accountDeletionStatus: AccountDeletionUiStatus.initial,
        accountDeletionError: '',
      ),
    );
  }

  /// Reauthenticates with [password] and retries account deletion.
  Future<void> reauthenticateForDeletionWithPassword(String password) async {
    emit(
      state.copyWith(
        accountDeletionStatus: AccountDeletionUiStatus.inProgress,
        accountDeletionError: '',
      ),
    );
    try {
      await _authenticationRepository.reauthenticateWithPassword(
        password: password,
      );
      await deleteAccount();
    } on ReauthenticationFailure catch (e) {
      emit(
        state.copyWith(
          accountDeletionStatus: AccountDeletionUiStatus.requiresRecentLogin,
          accountDeletionError: e.message,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          accountDeletionStatus: AccountDeletionUiStatus.requiresRecentLogin,
          accountDeletionError: 'Reauthentication failed: $e',
        ),
      );
    }
  }

  /// Reauthenticates with Google and retries account deletion.
  Future<void> reauthenticateForDeletionWithGoogle() async {
    emit(
      state.copyWith(
        accountDeletionStatus: AccountDeletionUiStatus.inProgress,
        accountDeletionError: '',
      ),
    );
    try {
      await _authenticationRepository.reauthenticateWithGoogle();
      await deleteAccount();
    } on ReauthenticationFailure catch (e) {
      emit(
        state.copyWith(
          accountDeletionStatus: AccountDeletionUiStatus.requiresRecentLogin,
          accountDeletionError: e.message,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          accountDeletionStatus: AccountDeletionUiStatus.requiresRecentLogin,
          accountDeletionError: 'Reauthentication failed: $e',
        ),
      );
    }
  }

  /// Deletes the user's account via the backend-authorized deletion pipeline.
  Future<void> deleteAccount() async {
    final user = state.usersProfile;
    final authEmail = state.user.email;
    final expectedEmail = user != null ? user.email : authEmail;
    final email = state.deleteEmail;
    final normalizedInput = email.value.trim().toLowerCase();
    final normalizedExpected = expectedEmail.trim().toLowerCase();
    if (expectedEmail.isEmpty ||
        !email.isValid ||
        normalizedInput != normalizedExpected) {
      emit(
        state.copyWith(
          accountDeletionStatus: AccountDeletionUiStatus.failure,
          accountDeletionError:
              'Confirmation email does not match your signed-in account.',
          isError: true,
          errorMessage: 'Failed to delete account',
        ),
      );
      return;
    }

    final deletionRepo = _accountDeletionRepository;
    if (deletionRepo == null) {
      emit(
        state.copyWith(
          accountDeletionStatus: AccountDeletionUiStatus.failure,
          accountDeletionError: 'Account deletion service is not configured.',
          isError: true,
          errorMessage: 'Account deletion service is not configured.',
        ),
      );
      return;
    }

    emit(
      state.copyWith(
        accountDeletionStatus: AccountDeletionUiStatus.inProgress,
        accountDeletionError: '',
      ),
    );

    try {
      final result = await deletionRepo.deleteCurrentAccount();
      if (result.status == AccountDeletionStatus.requiresRecentLogin) {
        emit(
          state.copyWith(
            accountDeletionStatus: AccountDeletionUiStatus.requiresRecentLogin,
            accountDeletionError:
                result.message ??
                'Please reauthenticate before deleting your account.',
          ),
        );
        return;
      }

      unawaited(_usersProfileSubscription?.cancel());
      unawaited(_horseProfileSubscription?.cancel());
      _usersProfileSubscription = null;
      _horseProfileSubscription = null;
      try {
        await OnboardingPrefs.clearForUser(expectedEmail);
      } catch (_) {
        // Preferences may not be initialized in headless unit tests.
      }
      try {
        await _authenticationRepository.logOut();
      } catch (_) {
        // Backend already deleted/revoked the identity; clear local session.
      }
      final uiStatus = result.status == AccountDeletionStatus.scheduled
          ? AccountDeletionUiStatus.scheduled
          : AccountDeletionUiStatus.completed;
      unawaited(_knownTermsRepository.setActiveUserId(null));
      emit(
        state.copyWith(
          status: AppStatus.unauthenticated,
          user: User.empty,
          clearUsersProfile: true,
          clearHorseProfile: true,
          clearViewingProfile: true,
          clearOwnersProfile: true,
          horseId: '',
          viewingProfielEmail: '',
          isViewing: false,
          isForRider: true,
          isProfileSetup: false,
          deleteEmail: const Email.pure(),
          isGuest: true,
          accountDeletionStatus: uiStatus,
          accountDeletionError: '',
          isMessage: true,
          errorMessage: result.message ?? 'Account Deleted',
        ),
      );
    } on AccountDeletionFailure catch (e) {
      emit(
        state.copyWith(
          accountDeletionStatus: AccountDeletionUiStatus.failure,
          accountDeletionError: e.message,
          isError: true,
          errorMessage: e.message,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          accountDeletionStatus: AccountDeletionUiStatus.failure,
          accountDeletionError: 'Failed to delete account: $e',
          isError: true,
          errorMessage: 'Failed to delete account: $e',
        ),
      );
    }
  }

  /* ***************************************************************************

******************************* Horse Profile**********************************

***************************************************************************** */

  /// Retrieves the Horse Profile from the database if needed
  Future<void> getHorseProfile({required String id}) async {
    if (state.horseProfile?.id == id) {
      // Already loaded
    } else {
      // Cancel any existing listener before subscribing to a new horse
      await _horseProfileSubscription?.cancel();

      void subscribePublicFallback() {
        _horseProfileSubscription?.cancel();
        _horseProfileSubscription = _horseProfileRepository
            .getPublicHorseProfileById(id: id)
            .listen(
              (publicHorse) {
                if (isClosed) return;
                if (publicHorse != null) {
                  emit(
                    state.copyWith(
                      horseId: publicHorse.id,
                      horseProfile: publicHorse,
                      pageStatus: AppPageStatus.loaded,
                    ),
                  );
                } else {
                  emit(
                    state.copyWith(
                      pageStatus: AppPageStatus.error,
                      errorMessage: 'Failed to retrieve horse profile',
                    ),
                  );
                }
              },
              onError: (Object error, StackTrace stackTrace) {
                if (isClosed) return;
                AppLogger.error(
                  LogCategory.profile,
                  'Failed to retrieve public horse profile',
                  error: error,
                  stackTrace: stackTrace,
                );
                emit(
                  state.copyWith(
                    pageStatus: AppPageStatus.error,
                    errorMessage: 'Failed to retrieve horse profile',
                  ),
                );
              },
            );
      }

      if (state.isGuest) {
        subscribePublicFallback();
        return;
      }

      _horseProfileSubscription = _horseProfileRepository
          .getHorseProfileById(id: id)
          .listen(
            (horseProfile) {
              if (isClosed) return;
              if (horseProfile != null) {
                _checkAndSetOwnerProfile(horseProfile);
                emit(
                  state.copyWith(
                    horseId: horseProfile.id,
                    horseProfile: horseProfile,
                    pageStatus: AppPageStatus.loaded,
                  ),
                );
              } else {
                subscribePublicFallback();
              }
            },
            onError: (Object error) {
              if (isClosed) return;
              AppLogger.debug(
                LogCategory.profile,
                'Private horse profile unavailable; falling back to public',
                error: error,
              );
              subscribePublicFallback();
            },
          );
    }
  }

  /// Checks and sets the owner profile
  Future<void> _checkAndSetOwnerProfile(HorseProfile horseProfile) async {
    if (!isOwner() &&
        state.ownersProfile?.email != horseProfile.currentOwnerId) {
      final ownerProfile = await _fetchRiderProfile(
        horseProfile.currentOwnerId,
      );
      emit(state.copyWith(ownersProfile: ownerProfile));
    }
  }

  Future<void> _persistHorseProfileChanges(HorseProfile horseProfile) async {
    try {
      await _horseProfileRepository.createOrUpdateHorseProfile(
        horseProfile: horseProfile,
      );
    } catch (error, stackTrace) {
      AppLogger.error(
        LogCategory.profile,
        'Error updating horse profile',
        error: error,
        stackTrace: stackTrace,
      );
      emit(
        state.copyWith(
          isError: true,
          errorMessage: "Error updating ${state.horseProfile?.name}'s profile",
        ),
      );
    }
  }

  /// Updates whether [horseProfile] is publicly shareable.
  ///
  /// When enabling public sharing, waits for the sanitized
  /// `Public_Horse_Profile` document to become available before returning
  /// `true`. Returns `false` and emits an error state if updating or
  /// publishing fails.
  Future<bool> setHorsePublicSharing(
    HorseProfile horseProfile, {
    required bool isPublic,
  }) async {
    final updatedHorseProfile = horseProfile.copyWith(
      isPublic: isPublic,
      lastEditDate: DateTime.now(),
      lastEditBy: state.usersProfile?.name,
    );
    try {
      await _horseProfileRepository.createOrUpdateHorseProfile(
        horseProfile: updatedHorseProfile,
      );
      if (isPublic) {
        final published = await _horseProfileRepository
            .getPublicHorseProfileById(id: horseProfile.id)
            .where((profile) => profile != null && profile.isPublic)
            .first
            .timeout(const Duration(seconds: 10));
        if (published == null) {
          throw StateError('Public horse profile not available');
        }
      }
      emit(state.copyWith(horseProfile: updatedHorseProfile));
      return true;
    } catch (error, stackTrace) {
      AppLogger.warning(
        LogCategory.profile,
        'Error updating horse public sharing',
        error: error,
        stackTrace: stackTrace,
      );
      emit(
        state.copyWith(
          horseProfile: horseProfile,
          isError: true,
          errorMessage: isPublic
              ? 'Could not enable public sharing for ${horseProfile.name}. '
                    'Please try again.'
              : 'Could not update sharing settings for ${horseProfile.name}.',
        ),
      );
      return false;
    }
  }

  void _updateHorseSkillLevel(
    HorseProfile horseProfile,
    LevelState levelState,
    BaseListItem note,
  ) {
    if (state.horseProfile != null && state.skill != null) {
      final timestamp = DateTime.now();
      final updatedSkillLevels = List<SkillLevel>.of(
        horseProfile.skillLevels ?? const [],
      );

      // Attempt to find existing skill level index
      final existingIndex = updatedSkillLevels.indexWhere(
        (element) => element.skillId == state.skill?.id,
      );

      final updatedSkillLevel = SkillLevel(
        levelState: levelState,
        lastEditDate: timestamp,
        skillId: state.skill!.id,
        skillName: state.skill!.skillName,
        lastEditBy: state.usersProfile?.name,
        verified: state.usersProfile?.email != horseProfile.currentOwnerId,
      );

      // Replace or add the skill level
      if (existingIndex != -1) {
        updatedSkillLevels[existingIndex] = updatedSkillLevel;
      } else {
        updatedSkillLevels.add(updatedSkillLevel);
      }

      // Update the horse profile with a new list
      final updatedHorseProfile = horseProfile.copyWith(
        skillLevels: updatedSkillLevels,
      );
      _addNoteToHorseProfile(updatedHorseProfile, note);
    } else {
      AppLogger.warning(
        LogCategory.skillTree,
        'Cannot update horse skill level: horse profile or skill is null',
      );
    }
  }

  /// Returns if the current user is the owner of the horse profile
  bool isOwner() {
    if (state.horseProfile == null || state.usersProfile == null) {
      return false;
    } else {
      return state.usersProfile?.email == state.horseProfile?.currentOwnerId;
    }
  }

  /// Determines if the Horse Profile is a Student Horse of the current user
  bool isStudentHorse() {
    return state.horseProfile?.instructors?.any(
          (instructor) => instructor.id == state.usersProfile?.email,
        ) ??
        false;
  }

  /// Create a request to the owner of the horse
  /// to add user as trainer and add horse as student horse
  /// or remove the horse as a student horse if already added
  void requestToBeStudentHorse() {
    if (isStudentHorse()) {
      _removeStudentHorse(state.horseProfile!);
    } else {
      _addStudentHorseRequest();
    }
  }

  ///  Removes the horse from the users student horse list
  void _removeStudentHorse(HorseProfile horseProfile) {
    final currentUser = state.usersProfile;
    final updatedHorse = horseProfile.copyWith(
      instructors: horseProfile.instructors
          ?.where((element) => element.id != currentUser?.email)
          .toList(),
    );

    if (currentUser != null) {
      final updatedUser = currentUser.copyWith(
        studentHorses: currentUser.studentHorses
            ?.where((element) => element.id != horseProfile.id)
            .toList(),
      );
      try {
        _horseProfileRepository.createOrUpdateHorseProfile(
          horseProfile: updatedHorse,
        );
        _riderProfileRepository.createOrUpdateRiderProfile(
          riderProfile: updatedUser,
        );
        emit(
          state.copyWith(
            horseProfile: updatedHorse,
            usersProfile: updatedUser,
            isMessage: true,
            errorMessage: 'Removed ${horseProfile.name} as a student horse',
          ),
        );
      } on RepositoryException catch (e, stackTrace) {
        AppLogger.error(
          LogCategory.profile,
          'Failed to remove student horse',
          error: e,
          stackTrace: stackTrace,
        );
      }
    } else {
      AppLogger.warning(
        LogCategory.profile,
        'No user profile found to remove student horse',
      );
    }
  }

  ///  Creates a request to add the horse as a student horse
  void _addStudentHorseRequest() {
    final user = state.usersProfile;
    final owner = state.ownersProfile;
    final horse = state.horseProfile;
    if (state.isGuest ||
        user == null ||
        owner == null ||
        horse == null ||
        user.email.toLowerCase() == owner.email.toLowerCase() ||
        !(user.isTrainer ?? false)) {
      AppLogger.warning(
        LogCategory.profile,
        'Cannot request student horse: '
        'missing required profile or trainer role',
      );
      return;
    } else {
      if (_hasPendingOutgoingRequest(
        kind: ConnectionRequestKind.studentHorse,
        recipientEmail: owner.email,
        horseId: horse.id,
      )) {
        emit(
          state.copyWith(
            isMessage: true,
            errorMessage:
                'Request to add ${horse.name} as a student horse has already '
                'been sent to ${owner.name}',
          ),
        );
        return;
      }
      final now = DateTime.now();
      final id = _createHorseConversationId();
      final request = ConnectionRequest(
        id: id,
        messageId: now.millisecondsSinceEpoch.toString(),
        kind: ConnectionRequestKind.studentHorse,
        senderEmail: user.email.toLowerCase(),
        senderName: user.name,
        senderPicUrl: user.picUrl,
        recipientEmail: owner.email.toLowerCase(),
        recipientName: owner.name,
        title: 'Student Horse Request',
        summary:
            '${user.name} has requested to add '
            '${horse.name} as a student horse.',
        parties: [user.name, owner.name],
        partiesIds: [user.email.toLowerCase(), owner.email.toLowerCase()],
        createdAt: now,
        horseId: horse.id,
        horseName: horse.name,
        horsePicUrl: horse.picUrl,
        horseOwnerId: horse.currentOwnerId,
        horseOwnerName: horse.currentOwnerName,
      );

      unawaited(_connectionRequestRepository.sendRequest(request));
      emit(
        state.copyWith(
          isMessage: true,
          errorMessage:
              'Request to add '
              '${state.horseProfile?.name} as a student horse has been sent to '
              '${state.ownersProfile?.name}',
        ),
      );

      // navigateToMessagesPage(context, group);
    }
  }

  /// Creates a unique group id for the message
  String _createHorseConversationId() {
    // Create a list of the two emails, converted to paths and in lowercase
    final emails = <String>[
      state.usersProfile?.email.toLowerCase() as String,
      state.ownersProfile?.email.toLowerCase() as String,
    ]..sort();

    // Join the emails with an underscore
    final idbuff = emails.join('_');
    return convertEmailToPath(idbuff);
  }

  /// Adds a note to the horse's profile and persists the changes
  void _addNoteToHorseProfile(HorseProfile horseProfile, BaseListItem note) {
    final updatedHorseProfile = horseProfile.copyWith(
      notes: <BaseListItem>[...?horseProfile.notes, note],
    );
    _persistHorseProfileChanges(updatedHorseProfile);
  }

  Future<void> setHorseArchive(String archiveStatus) async {
    final horse = state.horseProfile;
    final email = state.usersProfile?.email;
    final submit = _submitCoachingAction;
    if (state.isGuest ||
        horse == null ||
        email == null ||
        horse.currentOwnerId.toLowerCase() != email.toLowerCase()) {
      return;
    }
    if (submit == null) {
      createError('Horse archive is unavailable. Try again.');
      return;
    }
    try {
      await submit({
        'action': 'setHorseArchive',
        'horseId': horse.id,
        'archiveStatus': archiveStatus,
      });
      if (isClosed || state.usersProfile?.email != email) return;
      final message = switch (archiveStatus) {
        'active' => '${horse.name} is back in your active horses.',
        'deceased' => '${horse.name} was archived as deceased.',
        _ => '${horse.name} was archived.',
      };
      emit(state.copyWith(isMessage: true, errorMessage: message));
    } catch (error) {
      if (isClosed || state.usersProfile?.email != email) return;
      createError(
        error is ConnectionFailure
            ? error.message
            : 'Could not update the horse archive. Try again.',
      );
    }
  }

  /// Performs horse-management side effects (sale listing / transfer / trainer
  /// invite) via the coaching connection backend.
  ///
  /// UI should only collect user input (dialogs) then call this single method.
  Future<void> submitHorseManageAction({
    required HorseProfile horse,
    required String action,
    Map<String, Object?>? listing,
    String? recipientEmail,
  }) async {
    final email = state.usersProfile?.email;
    final submit = _submitCoachingAction;
    if (state.isGuest || email == null) return;

    // Must be current owner.
    if (horse.currentOwnerId.toLowerCase() != email.toLowerCase()) return;
    if (submit == null) {
      createError('This action is unavailable. Try again.');
      return;
    }
    if (state.horseManageInProgress) return;

    emit(
      state.copyWith(horseManageInProgress: true, horseManageHorseId: horse.id),
    );

    try {
      final request = switch (action) {
        'listing' => {'action': 'setSaleListing', 'listing': listing},
        'unlist' => {'action': 'setSaleListing', 'listing': null},
        'transfer' => {
          'action': 'sendTransfer',
          'recipientEmail': recipientEmail,
        },
        'invite' => {
          'action': 'send',
          'kind': 'horse',
          'coachEmail': recipientEmail,
        },
        _ => null,
      };

      if (request == null) return;
      if ((action == 'listing') && (listing == null)) return;
      if ((action == 'transfer' || action == 'invite') &&
          (recipientEmail == null || recipientEmail.trim().isEmpty)) {
        return;
      }

      final result = await submit({'horseId': horse.id, ...request});

      if (isClosed || state.usersProfile?.email != email) return;

      final message = switch (action) {
        'listing' => 'Sale listing saved.',
        'unlist' => 'Sale listing removed.',
        'transfer' => 'Transfer request sent.',
        _ when result['incoming'] == true =>
          'Review the existing incoming request.',
        _ when result['status'] == 'accepted' =>
          'This connection is already active.',
        _ => 'Request sent.',
      };

      createMessage(message);
    } on ConnectionFailure catch (error) {
      if (isClosed || state.usersProfile?.email != email) return;
      final message = switch ((action, error.message)) {
        ('listing' || 'unlist', 'Invalid connection ID.') =>
          'Sale listings require an updated Firebase service.',
        ('transfer', 'Invalid connection ID.') =>
          'Ownership transfers are unavailable in '
              'this version of the Firebase service.',
        _ => error.message,
      };
      createError(message);
    } catch (_) {
      if (isClosed || state.usersProfile?.email != email) return;
      createError('The change could not be saved. Try again.');
    } finally {
      if (!isClosed && state.usersProfile?.email == email) {
        emit(
          state.copyWith(
            horseManageInProgress: false,
            clearHorseManageHorseId: true,
          ),
        );
      }
    }
  }

  /* **************************************************************************

******************************* Skill Tree **********************************

***************************************************************************** */

  /// Loads the legacy `Skills` collection stream on demand when legacy
  /// Skill Tree or skill-link editing UI requires it.
  void ensureLegacySkillsLoaded() => _getSkills();

  void _getSkills() {
    if (_skillsSubscription != null) return;
    _skillsSubscription = _skillTreeRepository.getSkills().listen(
      (skillsList) {
        final next = skillsList.toList()
          ..sort((a, b) => a.position.compareTo(b.position));
        if (_sameSkills(next, state.allSkills)) return;
        emit(state.copyWith(allSkills: next));
        _sortSkills(state.categorySortState, state.difficultySortState);
      },
      onError: (Object error, StackTrace stackTrace) {
        AppLogger.error(
          LogCategory.skillTree,
          'Failed to listen for skill catalogue',
          error: error,
          stackTrace: stackTrace,
        );
      },
    );
  }

  void loadResourcesIfNeeded() {
    if (_resourcesStream != null) return;
    if (state.isError) {
      emit(state.copyWith(isError: false));
    }
    _resourcesStream = _resourcesRepository.getResources().listen(
      (resources) {
        if (state.hasResourceCatalogue &&
            _sameResources(resources, state.resources)) {
          return;
        }
        final selected = resources.firstWhereOrNull(
          (resource) => resource.id == state.resource?.id,
        );
        final savedIds = state.usersProfile?.savedResourcesList?.toSet();
        emit(
          state.copyWith(
            resources: resources,
            hasResourceCatalogue: true,
            isError: false,
            savedResources: [
              for (final item in resources)
                if (savedIds?.contains(item.id) ?? false) item,
            ],
            resource: selected,
            clearResource: selected == null,
            resourceComments: List<Comment>.of(selected?.comments ?? const []),
          ),
        );
      },
      onError: (Object error, StackTrace stackTrace) {
        _resourcesStream = null;
        emit(
          state.copyWith(
            hasResourceCatalogue: false,
            isError: true,
            errorMessage: 'Unable to load resources.',
          ),
        );
        AppLogger.error(
          LogCategory.resources,
          'Failed to listen for resource updates',
          error: error,
          stackTrace: stackTrace,
        );
      },
      cancelOnError: true,
    );
  }

  /// get the selected Skill id
  String? getSelectedSkillId() {
    return state.skill?.id;
  }

  /// Refreshes the authenticated user's custom role claims from the auth
  /// backend and updates [AppState] if roles changed.
  Future<void> refreshUserRoles({bool forceRefresh = true}) async {
    final refreshedUser = await _authenticationRepository.refreshRoles(
      forceRefresh: forceRefresh,
    );
    if (refreshedUser != null && !isClosed) {
      _handleAuthUser(refreshedUser);
    }
  }

  /// Whether or not a user can edit a skill or not. Based on the `editor`
  /// custom claim, whether they last edited it, or legacy email allowlist.
  bool canEditSkill(Skill? skill) {
    if (state.isEditor) return true;
    final profileEmail = state.usersProfile?.email.toLowerCase();
    return state.usersProfile != null &&
        profileEmail != null &&
        (profileEmail == skill?.lastEditBy?.toLowerCase() ||
            AuthorizedEmails.emails.contains(profileEmail));
  }

  /// Whether or not a user can edit a resource or not. Based on the `admin` or
  /// `editor` custom claim, `authorUid`, legacy email, or legacy allowlist.
  bool canEditResource(Resource resource) {
    if (state.isAdmin || state.isEditor) return true;
    final authUid = _authenticationRepository.currentUser.id.trim();
    final profileId = state.usersProfile?.id.trim() ?? '';
    final currentUid = authUid.isNotEmpty
        ? authUid
        : (!Resource.looksLikeEmail(profileId) ? profileId : '');
    final authorUid = resource.authorUid?.trim() ?? '';
    if (authorUid.isNotEmpty) {
      return currentUid.isNotEmpty && currentUid == authorUid;
    }
    final profileEmail = state.usersProfile?.email.toLowerCase();
    return state.usersProfile != null &&
        profileEmail != null &&
        (profileEmail == resource.authorId?.toLowerCase() ||
            profileEmail == resource.lastEditBy?.toLowerCase() ||
            AuthorizedEmails.emails.contains(profileEmail));
  }

  /// Mirrors the delete rule. A legacy editing allowlist alone does not grant
  /// permission to remove a Resource.
  bool canDeleteResource(Resource resource) {
    if (!state.isSignedInUser || (resource.id?.trim().isEmpty ?? true)) {
      return false;
    }
    if (state.isAdmin || state.isEditor) return true;
    final uid = resource.authorUid;
    if (uid != null && uid.isNotEmpty) return uid == state.user.id;
    final email = state.user.email.toLowerCase();
    return email.isNotEmpty &&
        (email == resource.authorId?.toLowerCase() ||
            email == resource.lastEditBy?.toLowerCase());
  }

  /// Returns the full Skill object from the id
  Skill? _getSkillFromId(String id) {
    final skill = state.allSkills.firstWhereOrNull(
      (element) => element?.id == id,
    );
    return skill;
  }

  /// Return a Skill item from the id
  Skill? getSkillFromId(String id) {
    return _getSkillFromId(id);
  }

  bool skillExists(String id) {
    return state.allSkills.any((skill) => skill?.id == id);
  }

  /// set the selected Skill from the id
  void setSkill(String? id) {
    if (id == null || id.isEmpty) {
      emit(state.copyWith(clearSkill: true));
      return;
    }
    final skill = _getSkillFromId(id);
    if (skill != null) {
      emit(state.copyWith(skill: skill));
    } else {
      emit(state.copyWith(clearSkill: true));
    }
  }

  Skill? getSkillFromSkillName(String skillName) {
    return state.allSkills.firstWhereOrNull(
      (element) => element?.skillName == skillName,
    );
  }

  /// Adds a Resource to the selected Skill
  Future<void> addResourceToSkill({
    required Resource? resource,
    required Skill? skill,
  }) async {
    if (resource != null) {
      if (skill != null) {
        final skillTreeIds = List<String>.of(resource.skillTreeIds);

        // Toggle the presence of skill.id in skillTreeIds
        if (skillTreeIds.contains(skill.id)) {
          skillTreeIds.remove(skill.id);
        } else {
          skillTreeIds.add(skill.id);
        }

        try {
          await _resourcesRepository.updateSkillLinks(
            id: resource.id!,
            added: skillTreeIds.contains(skill.id) ? {skill.id} : {},
            removed: skillTreeIds.contains(skill.id) ? {} : {skill.id},
          );
        } catch (e, stackTrace) {
          AppLogger.error(
            LogCategory.resources,
            'Failed to link resource to skill',
            error: e,
            stackTrace: stackTrace,
          );
          emit(state.copyWith(errorMessage: e.toString(), isError: true));
        }
      } else {
        AppLogger.warning(
          LogCategory.skillTree,
          'Cannot link resource: skill is null',
        );
        emit(state.copyWith(errorMessage: 'skill is null', isError: true));
      }
    } else {
      AppLogger.warning(
        LogCategory.resources,
        'Cannot link resource: resource is null',
      );
      emit(state.copyWith(errorMessage: 'resource is null', isError: true));
    }
  }

  /// Search icon pressed and initiating a search
  Future<void> search() async {
    final isResourcesScope =
        state.index == 2 ||
        state.pageStatus == AppPageStatus.resource ||
        state.pageStatus == AppPageStatus.resourceList;
    final list = isResourcesScope
        ? state.resources.map((e) => e.name).whereType<String>().toList()
        : _getSearchList();
    emit(state.copyWith(isSearch: true, searchList: list));
  }

  /// Toggle the Edit State
  void toggleIsEditState() {
    emit(state.copyWith(isEdit: !state.isEdit));
  }

  // /// Difficulty Filter Changed
  // void difficultyFilterChanged({required DifficultyState difficultyState}) {
  //   emit(state.copyWith(difficultyState: difficultyState));
  // }

  /// Category Filter Changed
  void categorySortChanged(CategorySortState categorySortState) {
    emit(state.copyWith(categorySortState: categorySortState));
    _sortSkills(categorySortState, state.difficultySortState);
  }

  /// Difficulty Filter Changed
  void difficultySortChanged(DifficultySortState difficultySortState) {
    emit(state.copyWith(difficultySortState: difficultySortState));
    _sortSkills(state.categorySortState, difficultySortState);
  }

  ///    Called when a [level] is selected and we
  ///    want to change the [levelState] of the SkillLevel in the
  ///    Rider or Horse's profile
  void levelSelected({required LevelState levelState}) {
    if (state.isForRider) {
      if (state.viewingProfile != null && state.isViewing) {
        // process the level change for the viewing profile
        // and add a note to the user's
        final note = BaseListItem(
          date: DateTime.now(),
          imageUrl: LogTag.Edit.toString(),
          message: state.usersProfile?.name,
          parentId: state.usersProfile?.email,
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          name:
              '${state.usersProfile?.name} changed ${state.skill?.skillName} '
              'level to ${levelState.name} ',
        );
        final newViewingProfile = state.viewingProfile;
        _updateRiderSkillLevel(newViewingProfile, levelState, note);
        final newUsersProfile = state.usersProfile;
        _addNoteToProfile(
          newUsersProfile!,
          BaseListItem(
            date: DateTime.now(),
            imageUrl: LogTag.Edit.toString(),
            message: state.usersProfile?.name,
            parentId: state.usersProfile?.email,
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            name:
                '${state.usersProfile?.name} verified '
                '${state.skill?.skillName} to'
                ' ${levelState.name} for ${state.viewingProfile?.name}',
          ),
        );
      } else {
        // process the level change for the user's profile
        // add a note to the user's profile
        final newUsersProfile = state.usersProfile;
        final note = BaseListItem(
          date: DateTime.now(),
          imageUrl: LogTag.Edit.toString(),
          message: state.usersProfile?.name,
          parentId: state.usersProfile?.email,
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          name:
              'Changed their ${state.skill?.skillName} level '
              'to ${levelState.name}',
        );
        _updateRiderSkillLevel(newUsersProfile, levelState, note);
      }
    } else {
      // process the level change for the horse's profile
      // add a note to the horse's profile and the user's profile
      final newHorseProfile = state.horseProfile;
      final horseNote =
          state.usersProfile?.email != newHorseProfile?.currentOwnerId
          ? '${state.usersProfile?.name} verified '
                '${state.skill?.skillName} to ${levelState.name}'
          : '${state.usersProfile?.name} changed '
                '${state.skill?.skillName} to ${levelState.name}';
      final note = BaseListItem(
        name: horseNote,
        date: DateTime.now(),
        imageUrl: LogTag.Edit.toString(),
        message: state.usersProfile?.name,
        parentId: state.usersProfile?.email,
        id: DateTime.now().millisecondsSinceEpoch.toString(),
      );
      _updateHorseSkillLevel(newHorseProfile!, levelState, note);
      final newUsersProfile = state.usersProfile;
      final userNote =
          state.usersProfile?.email != newHorseProfile.currentOwnerId
          ? '${state.usersProfile?.name} verified '
                '${state.skill?.skillName} to $levelState '
                'for ${state.horseProfile?.name}'
          : '${state.usersProfile?.name} changed '
                '${state.skill?.skillName} to $levelState'
                ' for ${state.horseProfile?.name}';
      _addNoteToProfile(
        newUsersProfile!,
        BaseListItem(
          name: userNote,
          date: DateTime.now(),
          imageUrl: LogTag.Edit.toString(),
          message: state.usersProfile?.name,
          parentId: state.usersProfile?.email,
          id: DateTime.now().millisecondsSinceEpoch.toString(),
        ),
      );
    }
  }

  ///Returns the difficuty of a skill from it's name
  DifficultyState getDifficulty(String id) {
    final skill = getSkillFromId(id);
    return skill?.difficulty ?? DifficultyState.All;
  }

  /// returns the category of a skill from it's name
  SkillCategory getSkillCategory(String id) {
    final skill = getSkillFromId(id);
    return skill?.category ?? SkillCategory.Other;
  }

  /// Check if a skill from [skillId] has unmet prerequisites
  bool hasUnmetPrerequisites(String skillId) {
    // Prerequisites disabled: skill progress is independent of other skills.
    return false;

    // Original prerequisite check retained for possible restoration.
    //     final skill = getSkillFromId(skillId);
    //     if (skill == null) return false;
    //
    //     // Check if the skill has prerequisites
    //     if (skill.prerequisites.isEmpty) return false;
    //
    //     // Get the current profile's skill levels
    //     final currentProfile = state.isForRider
    //         ? determineCurrentProfile()
    //         : state.horseProfile;
    //     final skillLevels = currentProfile is RiderProfile
    //         ? currentProfile.skillLevels
    //         : (currentProfile as HorseProfile?)?.skillLevels;
    //
    //     // Check if all prerequisites are met
    //     return skill.prerequisites.any((prerequisiteId) {
    //       final prerequisiteLevel = skillLevels?.firstWhereOrNull(
    //         (level) => level.skillId == prerequisiteId,
    //       );
    //       return prerequisiteLevel == null ||
    //           prerequisiteLevel.levelState != LevelState.PROFICIENT;
    //     });
  }

  /// Returns the color for the level of the skill based on the [levelState]
  Color levelColor({required Skill skill, required LevelState levelState}) {
    final currentProfile = state.isForRider
        ? determineCurrentProfile()
        : state.horseProfile;

    final skillLevels = currentProfile is RiderProfile
        ? currentProfile.skillLevels
        : (currentProfile as HorseProfile?)?.skillLevels;

    final level = skillLevels?.firstWhereOrNull((e) => e.skillId == skill.id);

    if (level == null) return Colors.transparent;

    final isVerified = level.verified;

    return level.levelState.index >= levelState.index
        ? (isVerified ? Colors.yellow : Colors.blue)
        : Colors.transparent;
  }

  Gradient? levelGradient({required Skill skill}) {
    final currentProfile = state.isForRider
        ? determineCurrentProfile()
        : state.horseProfile;

    final skillLevels = currentProfile is RiderProfile
        ? currentProfile.skillLevels
        : (currentProfile as HorseProfile?)?.skillLevels;

    final level = skillLevels?.firstWhereOrNull((e) => e.skillId == skill.id);

    if (level == null || level.levelState != LevelState.LEARNING) {
      return null;
    }

    final fillColor = level.verified ? Colors.yellow : Colors.blue;

    return LinearGradient(
      stops: const [0.48, 0.52],
      colors: [fillColor, Colors.transparent],
    );
  }

  Gradient? horizontalGradient({required Skill skill}) {
    final currentProfile = state.isForRider
        ? determineCurrentProfile()
        : state.horseProfile;

    final skillLevels = currentProfile is RiderProfile
        ? currentProfile.skillLevels
        : (currentProfile as HorseProfile?)?.skillLevels;

    final level = skillLevels?.firstWhereOrNull((e) => e.skillId == skill.id);

    if (level == null || level.levelState != LevelState.LEARNING) {
      return null;
    }

    final fillColor = level.verified ? Colors.yellow : Colors.blue;

    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: const [0.48, 0.52],
      colors: [fillColor, Colors.transparent],
    );
  }

  Future<void> removeDeprecatedSkillLevels({
    required RiderProfile profile,
    required List<SkillLevel> deprecatedLevels,
    required SkillTreeV2Repository curriculum,
  }) async {
    if (deprecatedLevels.isEmpty) return;
    final uid = state.user.id;
    final email = profile.email.toLowerCase();
    final ids = deprecatedLevels.map((level) => level.skillId).toSet();
    // A legacy record can still supply progress or verification on the V2
    // dashboard even when its original skill has left the old catalog.
    final v2 = await curriculum.fetchSkills();
    final current = state.usersProfile;
    if (isClosed ||
        !state.isSignedInUser ||
        state.user.id != uid ||
        state.user.email.toLowerCase() != email ||
        current == null ||
        current.id != profile.id ||
        current.email.toLowerCase() != email ||
        state.isViewing) {
      throw StateError('The rider profile changed.');
    }
    final catalog = state.allSkills.whereType<Skill>();
    final levels = current.skillLevels ?? const <SkillLevel>[];
    if (catalog.isEmpty ||
        catalog.any((skill) => ids.contains(skill.id)) ||
        v2.isEmpty ||
        v2.any((s) => ids.contains(s.id) || s.legacyIds.any(ids.contains)) ||
        !const DeepCollectionEquality().equals(
          levels.where((l) => ids.contains(l.skillId)).map((l) => l.toMap()),
          deprecatedLevels.map((l) => l.toMap()),
        )) {
      throw StateError('The legacy skill levels changed.');
    }
    await _riderProfileRepository.removeLegacySkillLevels(
      email: email,
      confirmedLevels: deprecatedLevels,
    );
    // A newer profile snapshot may have arrived while the write was pending.
    if (!isClosed &&
        state.user.id == uid &&
        identical(state.usersProfile, current)) {
      emit(
        state.copyWith(
          usersProfile: current.copyWith(
            skillLevels: levels.where((l) => !ids.contains(l.skillId)).toList(),
          ),
        ),
      );
    }
  }

  /// Returns the learningDescription for the current skill or the
  /// proficientDescription for the current skill
  /// depending on the current levelState null if rider is guest
  String getLevelProgressDescription() {
    final skill = state.skill;
    final riderProfile = determineCurrentProfile();
    if (skill != null) {
      if (riderProfile != null) {
        if (riderProfile.skillLevels != null &&
            riderProfile.skillLevels!.isNotEmpty) {
          final skillLevel = riderProfile.skillLevels?.firstWhere(
            (element) => element.skillId == skill.id,
            orElse: () => SkillLevel(
              skillName: skill.skillName,
              skillId: skill.id,
              lastEditBy: state.usersProfile?.name,
              lastEditDate: DateTime.now(),
            ),
          );
          if (skillLevel?.levelState == LevelState.NO_PROGRESS) {
            return skill.learningDescription ??
                'To be considered "Learning"'
                    ' you should be actively working on this skill and '
                    'trying to improve';
          } else if (skillLevel?.levelState == LevelState.LEARNING) {
            return skill.proficientDescription ??
                'To be considered '
                    '"Proficient" you should be able to do ${skill.skillName} '
                    'with out assistance';
          } else if (skillLevel?.levelState == LevelState.PROFICIENT) {
            return 'You should be able to do ${skill.skillName} without'
                ' assistance anymore';
          } else {
            return '';
          }
        } else {
          return '';
        }
      } else {
        return '';
      }
    } else {
      return '';
    }
  }

  ///Sort skills by state.isForRider and return the sorted list
  List<Skill?> _sortSkillsByType(List<Skill?> skills) {
    return skills
        .where((element) => element?.rider == state.isForRider)
        .toList();
  }

  void sortForHorse() {
    emit(state.copyWith(sortedSkills: _sortSkillsByType(state.allSkills)));
  }

  /// Changed the Difficulty sort

  ///Sorts the Skills based on the SkillTreeSortState
  void _sortSkills(
    CategorySortState categorySort,
    DifficultySortState difficultySort,
  ) {
    // Do NOT mutate state's list in-place. Work on a copy.
    var sortedSkills = List<Skill?>.from(state.allSkills)
      ..sort((a, b) => a!.skillName.compareTo(b!.skillName));

    // First, sort by category
    sortedSkills = _sortSkillsByCategory(categorySort, sortedSkills);

    // Then, sort by difficulty within the filtered category
    sortedSkills = _sortSkillsByDifficulty(difficultySort, sortedSkills);

    // Emit the sorted skills
    emit(state.copyWith(sortedSkills: _sortSkillsByType(sortedSkills)));
  }

  // --------- List equality guards (by id + version-ish fields) ---------
  bool _sameSkills(List<Skill> a, List<Skill?> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final ai = a[i];
      final bi = b[i];
      if (bi == null) return false;
      if (ai.id != bi.id) return false;
      if (ai.position != bi.position) return false;
      // If both have lastEditDate, compare; otherwise ignore.
      final ad = ai.lastEditDate?.millisecondsSinceEpoch;
      final bd = bi.lastEditDate?.millisecondsSinceEpoch;
      if (ad != null || bd != null) {
        if (ad != bd) return false;
      }
    }
    return true;
  }

  bool _sameResources(List<Resource> a, List<Resource> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_sameResource(a[i], b[i])) return false;
    }
    return true;
  }

  bool _sameResource(Resource a, Resource b) {
    if (identical(a, b)) return true;
    if (a.id != b.id ||
        a.url != b.url ||
        a.name != b.name ||
        a.rating != b.rating ||
        a.numberOfRates != b.numberOfRates ||
        a.type != b.type ||
        a.status != b.status ||
        a.blocksEmbedding != b.blocksEmbedding ||
        a.coverImageUrl != b.coverImageUrl ||
        a.coverImage?.toMap().toString() != b.coverImage?.toMap().toString() ||
        a.articleImages.map((i) => i.toMap()).toString() !=
            b.articleImages.map((i) => i.toMap()).toString() ||
        a.videoId != b.videoId ||
        a.videoStartSeconds != b.videoStartSeconds ||
        a.thumbnail != b.thumbnail ||
        a.description != b.description ||
        a.content != b.content ||
        a.contentFormat != b.contentFormat ||
        a.contentSchemaVersion != b.contentSchemaVersion ||
        a.articleRevision != b.articleRevision ||
        a.lastPublishOperationId != b.lastPublishOperationId ||
        a.publishedAt != b.publishedAt ||
        a.lastEditByUid != b.lastEditByUid ||
        a.lastEditBy != b.lastEditBy ||
        a.lastEditDate != b.lastEditDate ||
        a.authorUid != b.authorUid ||
        a.authorId != b.authorId ||
        a.authorName != b.authorName ||
        a.authorPhoto != b.authorPhoto ||
        a.createdAt != b.createdAt) {
      return false;
    }
    if ((a.comments?.length ?? 0) != (b.comments?.length ?? 0) ||
        (a.usersWhoRated?.length ?? 0) != (b.usersWhoRated?.length ?? 0)) {
      return false;
    }
    if (!_sameStringList(a.skillTreeIds, b.skillTreeIds) ||
        !_sameStringList(a.tags, b.tags)) {
      return false;
    }
    final ar = a.usersWhoRated;
    final br = b.usersWhoRated;
    if (ar != null && br != null) {
      for (var i = 0; i < ar.length; i++) {
        if (ar[i].id != br[i].id || ar[i].isSelected != br[i].isSelected) {
          return false;
        }
      }
    }
    final ac = a.comments;
    final bc = b.comments;
    if (ac != null && bc != null) {
      for (var i = 0; i < ac.length; i++) {
        if (ac[i].id != bc[i].id ||
            ac[i].comment != bc[i].comment ||
            ac[i].rating != bc[i].rating ||
            ac[i].date != bc[i].date) {
          return false;
        }
      }
    }
    return true;
  }

  bool _sameStringList(List<String>? a, List<String>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return a == null && b == null;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  List<Skill?> _sortSkillsByCategory(
    CategorySortState categorySort,
    List<Skill?> skills,
  ) {
    switch (categorySort) {
      case CategorySortState.All:
        return skills;
      case CategorySortState.Husbandry:
        return skills
            .where(
              (element) =>
                  element?.category.name == CategorySortState.Husbandry.name,
            )
            .toList();
      case CategorySortState.Mounted:
        return skills
            .where(
              (element) =>
                  element?.category.name == CategorySortState.Mounted.name,
            )
            .toList();
      case CategorySortState.In_Hand:
        return skills
            .where(
              (element) =>
                  element?.category.name == CategorySortState.In_Hand.name,
            )
            .toList();
      case CategorySortState.Driving:
        return skills
            .where((element) => element?.category == SkillCategory.Driving)
            .toList();
      case CategorySortState.Other:
        return skills
            .where(
              (element) =>
                  element?.category.name == CategorySortState.Other.name,
            )
            .toList();
    }
  }

  List<Skill?> _sortSkillsByDifficulty(
    DifficultySortState difficultySort,
    List<Skill?> skills,
  ) {
    switch (difficultySort) {
      case DifficultySortState.All:
        return skills;
      case DifficultySortState.Introductory:
        return skills
            .where(
              (element) =>
                  element?.difficulty.name ==
                  DifficultySortState.Introductory.name,
            )
            .toList();
      case DifficultySortState.Intermediate:
        return skills
            .where(
              (element) =>
                  element?.difficulty.name ==
                  DifficultySortState.Intermediate.name,
            )
            .toList();
      case DifficultySortState.Advanced:
        return skills
            .where(
              (element) =>
                  element?.difficulty.name == DifficultySortState.Advanced.name,
            )
            .toList();
    }
  }

  /// Returns the Search List for the SkillTree state
  List<String?> _getSearchList() {
    switch (state.skillTreeNavigation) {
      case SkillTreeNavigation.SkillList:
        return state.sortedSkills.map((e) => e?.skillName).toList();
      case SkillTreeNavigation.SkillLevel:
        return state.resources.map((e) => e.name).toList();
    }
  }

  // ---------- helpers ----------
  String _norm(String s) => s.trim().toLowerCase();

  List<Skill> _sortSkillsByName(List<Skill> list) {
    final out =
        list
            .whereType<Skill>()
            .toList() // drop nulls defensively
          ..sort((a, b) => _norm(a.skillName).compareTo(_norm(b.skillName)));
    return out;
  }

  // Optional: quick reset you can call after loading skills, etc.
  void resetSkillSearchToAll() {
    final all = state.allSkills.whereType<Skill>().toList();
    final sortedAll = _sortSkillsByName(all);
    emit(
      state.copyWith(
        sortedSkills: sortedAll,
        searchList: sortedAll.map((s) => s.skillName).toList(),
      ),
    );
  }

  // ---------- SKILLS ----------
  void skillSearchQueryChanged({required String searchQuery}) {
    final q = _norm(searchQuery);
    final all = state.allSkills.whereType<Skill>().toList();

    if (q.isEmpty) {
      final sortedAll = _sortSkillsByName(all);
      emit(
        state.copyWith(
          sortedSkills: sortedAll,
          searchList: sortedAll.map((s) => s.skillName).toList(),
        ),
      );
      return;
    }

    final filtered = all.where((s) => _norm(s.skillName).contains(q)).toList();
    final sortedFiltered = _sortSkillsByName(filtered);

    emit(
      state.copyWith(
        sortedSkills: sortedFiltered,
        searchList: sortedFiltered.map((s) => s.skillName).toList(),
      ),
    );
  }

  // ---------- RESOURCES ----------
  bool matchesResourceQuery(Resource resource, String query) {
    final q = _norm(query);
    if (q.isEmpty) return true;
    final contributor = resource.publicContributorLabel;
    final candidates = <String?>[
      resource.name,
      resource.description,
      resource.sourceName,
      if (contributor != Resource.defaultPublicContributorLabel &&
          contributor != 'Anonymous')
        contributor,
    ];
    for (final candidate in candidates) {
      if (candidate != null && _norm(candidate).contains(q)) {
        return true;
      }
    }
    return false;
  }

  List<Resource> filterResourcesByQuery(
    List<Resource?> resources,
    String query,
  ) {
    final nonNull = resources.whereType<Resource>().toList();
    final q = _norm(query);
    if (q.isEmpty) return nonNull;
    return nonNull.where((r) => matchesResourceQuery(r, q)).toList();
  }

  void resourceSearchQueryChanged({required String searchQuery}) {
    final q = _norm(searchQuery);
    final ordered = sortResources(state.resources);
    final matching = filterResourcesByQuery(ordered, q)
        .map((r) => r.name)
        .whereType<String>()
        .toList();

    emit(
      state.copyWith(
        searchList: matching,
        resourceSearchQuery: searchQuery,
      ),
    );
  }

  /// Close the resource search input field while preserving the active query.
  void closeResourceSearchInput() {
    if (!state.isSearch) return;
    emit(state.copyWith(isSearch: false));
  }

  /// Clear the active resource search query and close the search field.
  void clearResourceSearch() {
    final names = state.resources
        .map((r) => r.name)
        .whereType<String>()
        .toList();
    emit(
      state.copyWith(
        isSearch: false,
        resourceSearchQuery: '',
        searchList: names,
      ),
    );
  }

  /// Toggle the search state
  void toggleSearch() {
    if (!state.isSearch &&
        state.skillTreeNavigation == SkillTreeNavigation.SkillLevel) {
      loadResourcesIfNeeded();
    }
    emit(state.copyWith(isSearch: !state.isSearch));
  }

  /* **************************************************************************

******************************* Resources **********************************

***************************************************************************** */
  /// Determines if the resource is new
  bool isNewResource(Resource resource) {
    final now = DateTime.now();
    final difference = now.difference(resource.lastEditDate!);
    return difference.inDays < 10;
  }

  ///   Open Resource in External Browser
  Future<void> openResource({required String? url}) async {
    final uri = youtubeWatchUri(url) ?? resourceWebUri(url);
    if (uri == null) {
      createError('No valid resource link');
      return;
    }
    try {
      if (await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      )) {
        return;
      }
    } catch (error, stackTrace) {
      AppLogger.warning(
        LogCategory.resources,
        'Unable to open resource',
        error: error,
        stackTrace: stackTrace,
      );
    }
    if (!isClosed) createError('Unable to open resource link');
  }

  /// Gets the resources Comments
  void getResourceComments(Resource resource) {
    final comments = List<Comment>.of(resource.comments ?? const []);
    emit(state.copyWith(resourceComments: comments));
  }

  /// Returns only the base comments
  List<Comment> getBaseComments(Resource resource) {
    return resource.comments
            ?.where((element) => element.parentId == null)
            .toList() ??
        <Comment>[];
  }

  /// returns a list of child comments for a parent comment
  List<Comment> getChildComments({required Comment parentComment}) {
    final childComments = List<Comment>.empty(growable: true);
    final commentResource = state.resources.firstWhereOrNull(
      (element) => element.id == parentComment.resourceId,
    );
    for (final comment in commentResource?.comments ?? <Comment>[]) {
      if (comment.parentId == parentComment.id) {
        childComments.add(comment);
      }
    }
    return childComments;
  }

  void sortComments(CommentSortState sortState) {
    final sortedList = List<Comment>.of(state.resourceComments);
    switch (sortState) {
      case CommentSortState.Recent:
        sortedList.sort((a, b) => b.date.compareTo(a.date));
        break;
      case CommentSortState.Oldest:
        sortedList.sort((a, b) => a.date.compareTo(b.date));
        break;
      case CommentSortState.Best:
        sortedList.sort((a, b) => (b.rating ?? 0).compareTo(a.rating ?? 0));
        break;
      case CommentSortState.Worst:
        sortedList.sort((a, b) => (a.rating ?? 0).compareTo(b.rating ?? 0));
        break;
    }
    emit(
      state.copyWith(commentSortState: sortState, resourceComments: sortedList),
    );
  }

  /// Returns a resource based on the [id]
  Resource? getResourceById(String id) {
    if (state.resource?.id == id) {
      return state.resource; // Return the already set resource
    }

    final resource = state.resources.firstWhereOrNull(
      (element) => element.id == id,
    );

    if (resource != null) {
      selectResource(resource);
    }

    return resource;
  }

  void selectResource(Resource resource) {
    emit(
      state.copyWith(
        resource: resource,
        resourceComments: List<Comment>.of(resource.comments ?? const []),
      ),
    );
  }

  Future<Resource?> fetchResource(String id) =>
      _resourcesRepository.getResourceById(id);

  /// Gets the user rating for the [resource] or creates a new one
  BaseListItem? getUserRatingForResource(Resource resource) {
    final newRatingUser = BaseListItem(
      id: state.usersProfile?.email ?? '',
      isCollapsed: false,
      isSelected: false,
    );

    final usersRating = resource.usersWhoRated?.firstWhere(
      (element) => element.id == state.usersProfile?.email,
      orElse: BaseListItem.new,
    );
    if (resource.usersWhoRated == null) {
      return newRatingUser;
    } else {
      return usersRating;
    }
  }

  /// Returns a sorted list of resources based on the
  /// [ResourcesSortStatus]
  List<Resource> sortResources(List<Resource?> resources) {
    final sortedList = resources.whereType<Resource>().toList();
    switch (state.resourcesSortStatus) {
      case ResourcesSortStatus.leastRecommended:
        sortedList.sort((a, b) => (a.rating ?? 0).compareTo(b.rating ?? 0));
        break;
      case ResourcesSortStatus.mostRecommended:
        sortedList.sort((a, b) => (b.rating ?? 0).compareTo(a.rating ?? 0));
        break;
      case ResourcesSortStatus.recent:
        sortedList.sort((a, b) => _resourceDate(b).compareTo(_resourceDate(a)));
        break;
      case ResourcesSortStatus.oldest:
        sortedList.sort((a, b) => _resourceDate(a).compareTo(_resourceDate(b)));
        break;
      case ResourcesSortStatus.saved:
        final savedResources = <Resource>[];
        if (state.usersProfile != null) {
          if (state.usersProfile?.savedResourcesList != null) {
            for (final resource in sortedList) {
              if (state.usersProfile!.savedResourcesList!.contains(
                resource.id,
              )) {
                savedResources.add(resource);
              }
            }
          }
        }
        return savedResources;
    }

    return sortedList;
  }

  DateTime _resourceDate(Resource resource) =>
      resource.lastEditDate ?? resource.createdAt ?? DateTime(1970);

  void updateResourceSortStatus(ResourcesSortStatus status) {
    switch (status) {
      case ResourcesSortStatus.leastRecommended:
        _sortByLeastRecommended();
        break;
      case ResourcesSortStatus.mostRecommended:
        _sortMostRecommended();
        break;
      case ResourcesSortStatus.recent:
        _sortByNew();
        break;
      case ResourcesSortStatus.oldest:
        _sortByOld();
        break;
      case ResourcesSortStatus.saved:
        _sortBySaved();
        break;
    }
  }

  /// Sort the resources by the ones with the highest rating
  void _sortMostRecommended() {
    final sortedList = List<Resource>.of(state.resources)
      ..sort((a, b) => (b.rating ?? 0).compareTo(a.rating ?? 0));
    emit(
      state.copyWith(
        resources: sortedList,
        resourcesSortStatus: ResourcesSortStatus.mostRecommended,
      ),
    );
  }

  /// Sort the resources by the ones with the lowest rating
  void _sortByLeastRecommended() {
    final sortedList = List<Resource>.of(state.resources)
      ..sort((a, b) => (a.rating ?? 0).compareTo(b.rating ?? 0));
    emit(
      state.copyWith(
        resources: sortedList,
        resourcesSortStatus: ResourcesSortStatus.leastRecommended,
      ),
    );
  }

  ///  Sort the resources by the newest last edit date
  void _sortByNew() {
    final sortedList = List<Resource>.of(state.resources)
      ..sort((a, b) => _resourceDate(b).compareTo(_resourceDate(a)));
    emit(
      state.copyWith(
        resources: sortedList,
        resourcesSortStatus: ResourcesSortStatus.recent,
      ),
    );
  }

  /// Sort the resources by the ones that have the oldest
  /// last edit date
  void _sortByOld() {
    final sortedList = List<Resource>.of(state.resources)
      ..sort((a, b) => _resourceDate(a).compareTo(_resourceDate(b)));
    emit(
      state.copyWith(
        resources: sortedList,
        resourcesSortStatus: ResourcesSortStatus.oldest,
      ),
    );
  }

  /// Sort the resources by the ones that have been saved
  /// by the user
  void _sortBySaved() {
    final savedResources = <Resource>[];
    if (state.usersProfile != null) {
      if (state.usersProfile?.savedResourcesList != null) {
        for (final resource in state.resources) {
          if (state.usersProfile!.savedResourcesList!.contains(resource.id)) {
            savedResources.add(resource);
          }
        }
      }
    }
    emit(
      state.copyWith(
        savedResources: savedResources,
        resourcesSortStatus: ResourcesSortStatus.saved,
      ),
    );
  }

  /// Apply a single bookmark change to the rider's latest profile.
  Future<void> saveResource({required Resource resource}) async {
    final profile = state.usersProfile;
    final uid = state.user.id;
    final id = resource.id;
    if (!state.isSignedInUser ||
        profile == null ||
        profile.email.toLowerCase() != state.user.email.toLowerCase()) {
      createError('Sign in and open your profile to save resources.');
      return;
    }
    if (id == null || id.trim().isEmpty) {
      createError('This resource is no longer available.');
      return;
    }
    if (state.pendingResourceSaves.contains(id)) return;
    final save = !(profile.savedResourcesList?.contains(id) ?? false);
    emit(
      state.copyWith(pendingResourceSaves: {...state.pendingResourceSaves, id}),
    );

    String? failure;
    try {
      await _riderProfileRepository.setResourceSaved(
        email: profile.email,
        resourceId: id,
        saved: save,
      );
    } on Object {
      failure = save
          ? 'Could not save this resource. Try again.'
          : 'Could not remove this resource from Saved. Try again.';
    }
    if (isClosed || state.user.id != uid) return;
    final next = state.copyWith(
      pendingResourceSaves: {...state.pendingResourceSaves}..remove(id),
    );
    final latest = state.usersProfile;
    if (latest == null || latest.email != profile.email || state.isGuest) {
      emit(next);
      return;
    }
    if (failure != null) {
      emit(
        next.copyWith(isError: true, isMessage: false, errorMessage: failure),
      );
      return;
    }

    // Other profile changes may have arrived while the write was in flight.
    final ids = <String>{...?latest.savedResourcesList};
    if (save) {
      ids.add(id);
    } else {
      ids.remove(id);
    }
    final name = resource.name?.trim();
    final label = name == null || name.isEmpty ? 'Resource' : '"$name"';
    emit(
      next.copyWith(
        usersProfile: latest.copyWith(savedResourcesList: ids.toList()),
        savedResources: [
          for (final item in state.resources)
            if (ids.contains(item.id)) item,
        ],
        isError: false,
        isMessage: true,
        errorMessage: save
            ? 'Added $label to saved resources'
            : 'Removed $label from saved resources',
      ),
    );
  }

  /// Determines if user has rated the [resource] positively or not
  bool isRatingPositive(Resource resource) {
    final rating = getUserRatingForResource(resource);
    return rating?.isSelected ?? false;
  }

  /// Determines if user has rated the [resource] negatively or not
  bool isRatingNegative(Resource resource) {
    final rating = getUserRatingForResource(resource);
    return rating?.isCollapsed ?? false;
  }

  ///  User has clicked the recommend [resource] button
  Future<void> reccomendResource({required Resource resource}) async {
    final editedresource = _setNewPositiveRating(resource: resource);
    if (!await _saveResourceRating(editedresource)) return;
    final message = isRatingPositive(editedresource)
        ? 'Added a positive Rating to "${resource.name}"'
        : 'Removed positive Rating from "${resource.name}"';
    emit(state.copyWith(isMessage: true, errorMessage: message));
  }

  ///  User has clicked the dont recommend [resource] button
  Future<void> dontReccomendResource({required Resource resource}) async {
    final editedresource = _setNewNegativeRating(resource: resource);
    if (!await _saveResourceRating(editedresource)) return;
    final message = isRatingNegative(editedresource)
        ? 'Negatively Rated "${resource.name}"'
        : 'Removed negative Rating from "${resource.name}"';
    emit(state.copyWith(isMessage: true, errorMessage: message));
  }

  Future<bool> _saveResourceRating(Resource resource) async {
    try {
      await _resourcesRepository.updateResource(resource: resource);
      return !isClosed;
    } on Object catch (error) {
      if (!isClosed) {
        createError(
          error is RepositoryException &&
                  error.kind == RepositoryFailureKind.notFound
              ? 'This resource is no longer available.'
              : "We couldn't save your rating. Please try again.",
        );
      }
      return false;
    }
  }

  ///   Sets the new Rating on the [resource] based on whether or not they rated
  Resource _setNewPositiveRating({required Resource resource}) {
    final userEmail = state.usersProfile?.email as String;

    //   List item with user and rated is true
    final newuser = BaseListItem(
      id: userEmail,
      isSelected: true,
      isCollapsed: false,
    );

    final baseRating = resource.rating ?? 0;
    final newPositiveRating = baseRating + 1;
    final newDoublePositveRating = baseRating + 2;
    final newNegativeRating = baseRating - 1;

    final existingUsers = List<BaseListItem>.of(
      resource.usersWhoRated ?? const [],
    );
    if (existingUsers.isNotEmpty) {
      final index = existingUsers.indexWhere(
        (element) => element.id == userEmail,
      );
      if (index != -1) {
        final user = existingUsers[index];
        if (user.isSelected == null && user.isCollapsed == null) {
          existingUsers.add(newuser);
          return resource.copyWith(
            usersWhoRated: existingUsers,
            rating: newPositiveRating,
          );
          // ignore: use_if_null_to_convert_nulls_to_bools
        } else if (user.isSelected == true && user.isCollapsed == false) {
          existingUsers[index] = BaseListItem(
            id: userEmail,
            isSelected: false,
            isCollapsed: false,
          );
          return resource.copyWith(
            usersWhoRated: existingUsers,
            rating: newNegativeRating,
          );
        } else if (user.isSelected == false && user.isCollapsed == false) {
          existingUsers[index] = BaseListItem(
            id: userEmail,
            isSelected: true,
            isCollapsed: false,
          );
          return resource.copyWith(
            usersWhoRated: existingUsers,
            rating: newPositiveRating,
          );
          // ignore: use_if_null_to_convert_nulls_to_bools
        } else if (user.isSelected == false && user.isCollapsed == true) {
          existingUsers[index] = BaseListItem(
            id: userEmail,
            isSelected: true,
            isCollapsed: false,
          );
          return resource.copyWith(
            usersWhoRated: existingUsers,
            rating: newDoublePositveRating,
          );
        } else {
          return resource;
        }
      } else {
        existingUsers.add(newuser);
        return resource.copyWith(
          usersWhoRated: existingUsers,
          rating: newPositiveRating,
        );
      }
    } else {
      return resource.copyWith(
        usersWhoRated: <BaseListItem>[newuser],
        rating: newPositiveRating,
      );
    }
  }

  ///   Sets the new Rating on the [resource] based on whether or not they rated
  Resource _setNewNegativeRating({required Resource resource}) {
    final userEmail = state.usersProfile!.email;

    //   List item with user and rated is true
    final newuser = BaseListItem(
      id: userEmail,
      isSelected: false,
      isCollapsed: true,
    );

    final baseRating = resource.rating ?? 0;
    final newPositiveRating = baseRating + 1;
    final newNegativeRating = baseRating - 1;
    final newDoubleNegativeRating = baseRating - 2;

    final existingUsers = List<BaseListItem>.of(
      resource.usersWhoRated ?? const [],
    );
    if (existingUsers.isNotEmpty) {
      final index = existingUsers.indexWhere(
        (element) => element.id == userEmail,
      );
      if (index != -1) {
        final user = existingUsers[index];
        if (user.isSelected == null && user.isCollapsed == null) {
          existingUsers.add(newuser);
          return resource.copyWith(
            usersWhoRated: existingUsers,
            rating: newNegativeRating,
          );
          // ignore: use_if_null_to_convert_nulls_to_bools
        } else if (user.isSelected == false && user.isCollapsed == true) {
          existingUsers[index] = BaseListItem(
            id: userEmail,
            isSelected: false,
            isCollapsed: false,
          );
          return resource.copyWith(
            usersWhoRated: existingUsers,
            rating: newPositiveRating,
          );
        } else if (user.isSelected == false && user.isCollapsed == false) {
          existingUsers[index] = BaseListItem(
            id: userEmail,
            isSelected: false,
            isCollapsed: true,
          );
          return resource.copyWith(
            usersWhoRated: existingUsers,
            rating: newNegativeRating,
          );
          // ignore: use_if_null_to_convert_nulls_to_bools
        } else if (user.isSelected == true && user.isCollapsed == false) {
          existingUsers[index] = BaseListItem(
            id: userEmail,
            isSelected: false,
            isCollapsed: true,
          );
          return resource.copyWith(
            usersWhoRated: existingUsers,
            rating: newDoubleNegativeRating,
          );
        } else {
          return resource;
        }
      } else {
        existingUsers.add(newuser);
        return resource.copyWith(
          usersWhoRated: existingUsers,
          rating: newNegativeRating,
        );
      }
    } else {
      return resource.copyWith(
        usersWhoRated: <BaseListItem>[newuser],
        rating: newNegativeRating,
      );
    }
  }

  /// Only remove local copies once the repository acknowledges the deletion.
  Future<void> deleteResource(Resource resource) async {
    if (!canDeleteResource(resource)) {
      throw const RepositoryException(
        kind: RepositoryFailureKind.permissionDenied,
        message: 'You do not have permission to delete this resource.',
      );
    }
    final id = resource.id!;
    if (!_deletingResourceIds.add(id)) {
      throw StateError('Deletion is already in progress.');
    }
    try {
      await _resourcesRepository.deleteResource(resource: resource);
      if (isClosed) return;
      final selected = state.resource?.id == id;
      emit(
        state.copyWith(
          resources: state.resources.where((r) => r.id != id).toList(),
          savedResources: state.savedResources
              .where((r) => r?.id != id)
              .toList(),
          clearResource: selected,
          resourceComments: selected ? const [] : null,
        ),
      );
      if (!state.hasResourceCatalogue) loadResourcesIfNeeded();
    } finally {
      _deletingResourceIds.remove(id);
    }
  }

  /* **************************************************************************

******************************* Messagees **********************************

***************************************************************************** */

  ///monitors the message entered into the message support dialog
  void messageToSupportChanged(String value) {
    emit(state.copyWith(errorMessage: value));
  }

  Future<void> sendMessageToSupport() async {
    final body = state.errorMessage.trim();
    if (body.isEmpty) {
      emit(
        state.copyWith(
          messageToSupportStatus: MessageToSupportStatus.initial,
          isError: true,
          errorMessage: 'Message is empty',
        ),
      );
      return;
    }
    emit(
      state.copyWith(messageToSupportStatus: MessageToSupportStatus.sending),
    );
    final senderName = state.usersProfile?.name.trim();
    final subject = (senderName != null && senderName.isNotEmpty)
        ? 'Support Request from $senderName'
        : 'Support Request';
    final mailto = Uri(
      scheme: 'mailto',
      path: StringConstants.HORSEANDRIDERCOMPANIONEMAIL,
      queryParameters: {'subject': subject, 'body': body},
    );
    var launched = false;
    try {
      launched = await launchUrl(mailto);
    } catch (_) {
      launched = false;
    }
    emit(
      state.copyWith(
        messageToSupportStatus: MessageToSupportStatus.success,
        isMessage: true,
        errorMessage: launched
            ? 'Opened your email app to contact Support.'
            : 'Please email support at '
                  '${StringConstants.HORSEANDRIDERCOMPANIONEMAIL}.',
      ),
    );
  }

  /// Loads the connection/transfer requests for the user.
  void getConversations() {
    final profile = state.usersProfile;
    final email = profile?.email.trim().toLowerCase() ?? '';
    if (email.isEmpty) {
      return;
    }
    if (_conversationsStream != null && _requestsSubscriptionEmail == email) {
      return;
    }
    unawaited(_conversationsStream?.cancel());
    _conversationsStream = null;
    _requestsSubscriptionEmail = email;
    emit(state.copyWith(conversationsState: ConversationsState.loading));
    try {
      _conversationsStream = _connectionRequestRepository
          .watchRequests(userEmail: profile!.email)
          .listen(
            (requestsList) {
              final requests = requestsList.toList()
                ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
              emit(
                state.copyWith(
                  connectionRequests: requests,
                  conversationsState: ConversationsState.loaded,
                ),
              );
            },
            onError: (Object error, StackTrace stackTrace) {
              AppLogger.error(
                LogCategory.profile,
                'Requests stream error',
                error: error,
                stackTrace: stackTrace,
              );
              _conversationsStream = null;
              _requestsSubscriptionEmail = null;
              emit(
                state.copyWith(conversationsState: ConversationsState.error),
              );
            },
          );
    } catch (error, stackTrace) {
      AppLogger.error(
        LogCategory.profile,
        'Failed to watch requests',
        error: error,
        stackTrace: stackTrace,
      );
      _conversationsStream = null;
      _requestsSubscriptionEmail = null;
      emit(state.copyWith(conversationsState: ConversationsState.error));
    }
  }

  /// Retries loading the user's connection and transfer requests stream.
  void retryRequests() {
    unawaited(_conversationsStream?.cancel());
    _conversationsStream = null;
    _requestsSubscriptionEmail = null;
    getConversations();
  }

  /// Reissues a legacy message as a connection requiring fresh consent.
  Future<void> acceptRequest({required Message message}) async {
    final request = ConnectionRequest.fromLegacyMessage(message);
    if (request == null) return;
    await acceptConnectionRequest(request);
  }

  /// Accepts or reissues a [ConnectionRequest] via CoachingConnections.
  Future<void> acceptConnectionRequest(ConnectionRequest request) async {
    if (request.isAccepted || request.status != 'pending') return;
    if (request.kind == ConnectionRequestKind.transferHorse) {
      await _acceptTransferRequest(request);
      return;
    }
    final email = state.usersProfile?.email;
    final sender = request.senderEmail;
    final submit = _submitCoachingAction;
    if (state.isGuest ||
        email == null ||
        sender.isEmpty ||
        submit == null ||
        sender.toLowerCase() == email.toLowerCase() ||
        state.acceptStatus == AcceptStatus.loading) {
      return;
    }

    final payload = switch (request.kind) {
      ConnectionRequestKind.instructor => {
        'kind': 'rider',
        'learnerEmail': sender,
        'coachEmail': email,
      },
      ConnectionRequestKind.student => {
        'kind': 'rider',
        'learnerEmail': email,
        'coachEmail': sender,
      },
      ConnectionRequestKind.studentHorse => {
        'kind': 'horse',
        'learnerEmail': email,
        'coachEmail': sender,
        'horseId': request.horseId,
      },
      ConnectionRequestKind.transferHorse => null,
    };
    if (payload == null) return;
    emit(state.copyWith(acceptStatus: AcceptStatus.loading));
    try {
      final fallbackIds = _fallbackRequestDocIds(request);
      final result = await submit({
        'action': 'send',
        ...payload,
        if (request.id.isNotEmpty) 'requestDocId': request.id,
        if (fallbackIds.isNotEmpty) 'fallbackRequestDocIds': fallbackIds,
      });
      if (isClosed || state.usersProfile?.email != email) return;
      emit(
        state.copyWith(
          acceptStatus: AcceptStatus.submitted,
          isMessage: true,
          errorMessage: switch (result['status']) {
            'accepted' => 'This connection is already active.',
            _ when result['incoming'] == true =>
              'Open Connections and requests to respond.',
            _ => 'Connection request sent. The other rider needs to accept it.',
          },
        ),
      );
    } catch (_) {
      if (isClosed || state.usersProfile?.email != email) return;
      emit(
        state.copyWith(
          acceptStatus: AcceptStatus.waiting,
          isError: true,
          errorMessage: 'Could not send the connection request. Try again.',
        ),
      );
    }
  }

  static List<String> _fallbackRequestDocIds(ConnectionRequest request) {
    if (request.id.isEmpty ||
        request.messageId.isEmpty ||
        request.id.endsWith('_${request.messageId}')) {
      return const <String>[];
    }
    return <String>[
      '${request.id}_${request.messageId}',
      'legacy_${request.id}_${request.messageId}',
    ];
  }

  Future<void> _acceptTransferRequest(ConnectionRequest request) async {
    final email = state.usersProfile?.email;
    final submit = _submitCoachingAction;
    final fetch = _fetchConnection;
    final connectionId = request.connectionId;
    if (state.isGuest ||
        email == null ||
        submit == null ||
        fetch == null ||
        connectionId == null ||
        connectionId.isEmpty ||
        request.senderEmail.toLowerCase() == email.toLowerCase() ||
        state.acceptStatus == AcceptStatus.loading) {
      _handleTransferHorseRequest();
      return;
    }
    emit(state.copyWith(acceptStatus: AcceptStatus.loading));
    try {
      final link = await fetch(connectionId);
      final version = link?['version'] as String?;
      if (version == null || version.isEmpty) {
        if (isClosed || state.usersProfile?.email != email) return;
        emit(
          state.copyWith(
            acceptStatus: AcceptStatus.waiting,
            isError: true,
            errorMessage: 'This transfer is no longer available.',
          ),
        );
        return;
      }
      final fallbackIds = _fallbackRequestDocIds(request);
      await submit({
        'action': 'accept',
        'id': connectionId,
        'version': version,
        if (request.id.isNotEmpty) 'requestDocId': request.id,
        if (fallbackIds.isNotEmpty) 'fallbackRequestDocIds': fallbackIds,
      });
      if (isClosed || state.usersProfile?.email != email) return;
      emit(
        state.copyWith(
          acceptStatus: AcceptStatus.submitted,
          isMessage: true,
          errorMessage:
              'Horse transfer accepted for ${request.horseName ?? 'horse'}.',
        ),
      );
    } catch (_) {
      if (isClosed || state.usersProfile?.email != email) return;
      emit(
        state.copyWith(
          acceptStatus: AcceptStatus.waiting,
          isError: true,
          errorMessage: 'Could not accept the horse transfer. Try again.',
        ),
      );
    }
  }

  /// Deny/Decline a pending legacy request via [ConnectionRequestStore].
  Future<void> denyRequest({required Message message}) async {
    final request = ConnectionRequest.fromLegacyMessage(message);
    if (request != null) {
      await denyConnectionRequest(request);
      return;
    }
    emit(
      state.copyWith(
        isError: true,
        errorMessage: 'Legacy message replies are no longer supported.',
      ),
    );
  }

  /// Denies/dismisses a pending [ConnectionRequest].
  Future<void> denyConnectionRequest(ConnectionRequest request) async {
    if (state.isGuest ||
        state.usersProfile == null ||
        state.acceptStatus == AcceptStatus.loading ||
        request.isAccepted ||
        request.status != 'pending') {
      return;
    }
    try {
      final denialText = switch (request.kind) {
        ConnectionRequestKind.instructor =>
          'Denied instructor request from ${request.senderName}',
        ConnectionRequestKind.student =>
          'Denied student request from ${request.senderName}',
        ConnectionRequestKind.studentHorse =>
          'Denied student horse request for '
              '${request.horseName ?? 'horse'} from ${request.senderName}',
        ConnectionRequestKind.transferHorse => 'Denied horse transfer request',
      };

      final isSender =
          request.senderEmail.toLowerCase() ==
          state.usersProfile?.email.toLowerCase();
      final connectionId = request.connectionId;
      if ((request.kind == ConnectionRequestKind.transferHorse ||
              request.kind == ConnectionRequestKind.student) &&
          connectionId != null &&
          connectionId.isNotEmpty &&
          _submitCoachingAction != null) {
        String? version;
        if (_fetchConnection != null) {
          final link = await _fetchConnection(connectionId);
          version = link?['version'] as String?;
        }
        final fallbackIds = _fallbackRequestDocIds(request);
        await _submitCoachingAction({
          'action': isSender ? 'cancel' : 'decline',
          'id': connectionId,
          if (version != null && version.isNotEmpty) 'version': version,
          if (request.id.isNotEmpty) 'requestDocId': request.id,
          if (fallbackIds.isNotEmpty) 'fallbackRequestDocIds': fallbackIds,
        });
      }
      await _connectionRequestRepository.dismissRequest(
        request: request,
        dismissalNote: denialText,
        status: isSender ? 'cancelled' : 'declined',
      );
      emit(
        state.copyWith(
          isMessage: true,
          errorMessage: 'Request denied',
          acceptStatus: AcceptStatus.waiting,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          isError: true,
          errorMessage: 'Failed to deny request: $e',
        ),
      );
    }
  }

  /// Returns true if the message is a pending request for the current user
  bool _isPendingRequestForUser(Message? m) {
    if (m == null) return false;
    final isFromCurrentUser = m.sender == state.usersProfile?.name;
    final isRequestType =
        m.messageType == MessageType.INSTRUCTOR_REQUEST ||
        m.messageType == MessageType.STUDENT_HORSE_REQUEST ||
        m.messageType == MessageType.STUDENT_REQUEST ||
        m.messageType == MessageType.TRANSFER_HORSE_REQUEST;
    final notAccepted = !(m.requestItem?.isSelected ?? false);
    return !isFromCurrentUser && isRequestType && notAccepted;
  }

  /// Pending connection requests for the current user.
  List<ConnectionRequest> pendingConnectionRequests() {
    final requests = state.connectionRequests;
    if (requests != null) {
      final myEmail = state.usersProfile?.email.toLowerCase();
      return requests.where((r) {
        if (r.isAccepted || r.status != 'pending') return false;
        if (myEmail != null && r.senderEmail.isNotEmpty) {
          return r.senderEmail.toLowerCase() != myEmail;
        }
        return r.senderName != state.usersProfile?.name;
      }).toList();
    }
    return [
      for (final conversation in pendingRequestConversations())
        if (ConnectionRequest.fromLegacyMessage(
              conversation.recentMessage,
              conversation: conversation,
            )
            case final request?)
          request,
    ];
  }

  /// Outgoing pending connection requests sent by the current user.
  List<ConnectionRequest> outgoingConnectionRequests() {
    final requests = state.connectionRequests;
    final myEmail = state.usersProfile?.email.trim().toLowerCase();
    if (requests == null || myEmail == null || myEmail.isEmpty) {
      return const <ConnectionRequest>[];
    }
    return requests
        .where(
          (r) =>
              !r.isAccepted &&
              r.status == 'pending' &&
              r.senderEmail.trim().toLowerCase() == myEmail,
        )
        .toList();
  }

  /// All pending connection requests involving the current user
  /// (incoming first, then outgoing).
  List<ConnectionRequest> allPendingConnectionRequests() => [
    ...pendingConnectionRequests(),
    ...outgoingConnectionRequests(),
  ];

  /// Pending request conversations derived from recentMessage only.
  List<Conversation> pendingRequestConversations() {
    final cons = state.conversations ?? const <Conversation>[];
    return cons
        .where((c) => _isPendingRequestForUser(c.recentMessage))
        .toList();
  }

  /// Count of pending requests.
  int pendingRequestCount() => pendingConnectionRequests().length;

  void _handleTransferHorseRequest() {
    emit(
      state.copyWith(
        acceptStatus: AcceptStatus.waiting,
        isError: true,
        errorMessage: 'Accepting horse transfers is not implemented yet.',
      ),
    );
  }

  /* **************************************************************
   
   **************************    Navigation**************************

   **************************************************************** */

  /// Changes the [index] of the current page in the app.
  /// 0: RiderProfilePage / HorseProfilePage (Home)
  /// 1: SkillTreePage
  /// 2: ResourcesPage
  /// 3: DictionaryPage
  void changeIndex(int index) {
    switch (index) {
      case 0:
        emit(state.copyWith(index: index, pageStatus: AppPageStatus.profile));
        break;
      case 1:
        emit(state.copyWith(index: index, pageStatus: AppPageStatus.skillTree));
        break;
      case 2:
        loadResourcesIfNeeded();
        emit(
          state.copyWith(index: index, pageStatus: AppPageStatus.resourceList),
        );
        break;
      case 3:
        emit(
          state.copyWith(index: index, pageStatus: AppPageStatus.dictionary),
        );
        break;
    }
  }

  /// Skill Tree Tab Navigation
  void setSkillTreeTabIndex(int index) {
    emit(state.copyWith(skillTreeTabIndex: index));
  }

  /// Set the page status to Loading
  void setLoading() {
    emit(state.copyWith(pageStatus: AppPageStatus.loading));
  }

  void setProfile() {
    emit(state.copyWith(index: 0, pageStatus: AppPageStatus.profile));
  }

  void navigateToAuth() {
    emit(state.copyWith(index: 0, pageStatus: AppPageStatus.auth));
  }

  /// Navigate to the Horse Profile Page
  void setHorseProfile() {
    emit(
      state.copyWith(
        index: 0,
        isViewing: false,
        isForRider: false,
        pageStatus: AppPageStatus.profile,
      ),
    );
  }

  /// Resets from Horse Profile to the Rider Profile
  void resetFromHorseProfile() {
    unawaited(_horseProfileSubscription?.cancel());
    _horseProfileSubscription = null;
    emit(
      state.copyWith(
        index: 0,
        horseId: '',
        isForRider: true,
        isViewing: state.viewingProfile != null,
        clearHorseProfile: true,
        clearOwnersProfile: true,
        pageStatus: AppPageStatus.profile,
      ),
    );
  }

  void setViewingProfile() {
    emit(
      state.copyWith(
        index: 0,
        isForRider: true,
        isViewing: true,
        pageStatus: AppPageStatus.profile,
      ),
    );
  }

  /// Resets From Viewing Profile to the Users Profile
  void resetFromViewingProfile() {
    emit(
      state.copyWith(
        index: 0,
        isForRider: state.horseProfile == null,
        isViewing: false,
        clearViewingProfile: true,
        viewingProfielEmail: '',
        pageStatus: AppPageStatus.profile,
      ),
    );
  }

  /// Set the Resources List
  void setResourcesList() {
    loadResourcesIfNeeded();
    emit(state.copyWith(index: 2, pageStatus: AppPageStatus.resourceList));
  }

  void setResource() {
    loadResourcesIfNeeded();
    emit(state.copyWith(index: 2, pageStatus: AppPageStatus.resource));
  }

  /// Set the Skill Tree Page
  void setSkillTree() {
    emit(state.copyWith(index: 1, pageStatus: AppPageStatus.skillTree));
  }

  /// Set the Dictionary Page
  void setDictionary() {
    emit(state.copyWith(index: 3, pageStatus: AppPageStatus.dictionary));
  }

  void setSkillSubject({required bool isForRider}) {
    if (state.isForRider == isForRider) return;
    emit(state.copyWith(isForRider: isForRider));
  }

  ///Reset from the Resource Page to the Resource List
  void resetFromResource() {
    emit(
      state.copyWith(
        index: 2,
        pageStatus: AppPageStatus.resourceList,
        resourceComments: const [],
        clearResource: true,
      ),
    );
  }

  /// Returns directly to the Profile/Home root from any non-Home main screen
  /// (Skill Tree, Resources, Dictionary) without stepping by tab index or
  /// silently switching the active Rider/Horse profile.
  void backPressed() {
    emit(
      state.copyWith(
        index: 0,
        pageStatus: AppPageStatus.profile,
        homeReturnNonce: state.homeReturnNonce + 1,
      ),
    );
  }

  /// Navigates to the List of Skills
  void navigateToSkillsList() {
    emit(
      state.copyWith(
        pageStatus: AppPageStatus.skillTree,
        skillTreeNavigation: SkillTreeNavigation.SkillList,
        isFromProfile: state.index == 0,
      ),
    );
  }

  /// Navigates to a the Skill Level Screen in the Skill Tree

  void navigateToSkillLevel({required Skill? skill}) {
    emit(
      state.copyWith(
        skill: skill,
        clearSkill: skill == null,
        isSearch: false,
        isFromProfile: state.index == 0,
        pageStatus: AppPageStatus.skillTree,
        skillTreeNavigation: SkillTreeNavigation.SkillLevel,
      ),
    );
  }

  /// Navigates to the Settings Page
  void navigateToSettings() {
    emit(state.copyWith(pageStatus: AppPageStatus.settings));
  }

  /// Navigates to the Resources Page
  void navigateToResources(Resource resource) {
    loadResourcesIfNeeded();
    emit(
      state.copyWith(
        resource: resource,
        pageStatus: AppPageStatus.resourceList,
      ),
    );
  }

  void navigateToResourceComments(Resource resource) {
    emit(
      state.copyWith(resource: resource, pageStatus: AppPageStatus.resource),
    );
  }

  /// Create Error
  void createError(String message) {
    emit(
      state.copyWith(isError: true, isMessage: false, errorMessage: message),
    );
  }

  /// Clears the Error Message and Snackbar
  void clearErrorMessage() {
    emit(state.copyWith(isMessage: false, errorMessage: '', isError: false));
  }

  /// Create a Snackbar Message
  void createMessage(String message) {
    emit(state.copyWith(isMessage: true, errorMessage: message));
  }

  /// Clear the isMessage
  void clearMessage() {
    emit(state.copyWith(isMessage: false, errorMessage: ''));
  }

  @override
  Future<void> close() {
    _emailVerificationTimer?.cancel();
    _userSubscription.cancel();
    _conversationsStream?.cancel();
    _requestsSubscriptionEmail = null;
    _resourcesStream?.cancel();
    _skillsSubscription?.cancel();
    _horseProfileSubscription?.cancel();
    _usersProfileSubscription?.cancel();
    return super.close();
  }
}
