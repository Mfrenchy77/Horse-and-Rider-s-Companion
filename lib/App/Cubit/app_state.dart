// ignore_for_file: constant_identifier_names

part of 'app_cubit.dart';

/// The current status of the app.
enum AppStatus { authenticated, unauthenticated }

/// The Status of the Message to Support
enum MessageToSupportStatus { initial, sending, success }

/// The UI status for account deletion requests.
enum AccountDeletionUiStatus {
  initial,
  inProgress,
  requiresRecentLogin,
  completed,
  scheduled,
  failure,
}

/// The Sort State of the Resources
enum ResourcesSortStatus {
  saved,
  recent,
  oldest,
  mostRecommended,
  leastRecommended,
}

/// The Sort State of the Comments
enum CommentSortState { Best, Recent, Oldest, Worst }

/// The Sorting of Conversations
enum ConversationsSort { unread, oldest, createdDate, lastupdatedDate }

/// The State of the Conversation
enum ConversationState { error, loaded, loading }

/// The state of the Conversations
enum ConversationsState { error, loaded, loading }

/// The Status of the Accept Request
enum AcceptStatus { loading, waiting, accepted, submitted }

/// The Navigation within the SkillTree Section
enum SkillTreeNavigation { SkillList, SkillLevel }

/// The Sort State of the Skills
enum CategorySortState { Husbandry, Mounted, In_Hand, Other, All, Driving }

///  The Difficulty Sort State of the SKills
enum DifficultySortState { Introductory, Intermediate, Advanced, All }

/// Tag for the Log Entry
enum LogTag { Show, Edit, Other, Health, Training }

/// The Page Status of the App
enum AppPageStatus {
  auth,
  error,
  loaded,
  profile,
  loading,
  settings,
  messages,
  resource,
  skillTree,
  dictionary,
  resourceList,
  profileSetup,
  awitingEmailVerification,
}

class AppState extends Equatable {
  const AppState._({
    this.skill,
    this.message,
    this.messages,
    this.resource,
    this.messageId,
    this.index = 0,
    this.homeReturnNonce = 0,
    this.horseId = '',
    this.usersProfile,
    this.conversation,
    this.horseProfile,
    this.isEdit = true,
    this.conversations,
    this.ownersProfile,
    this.isGuest = true,
    this.viewingProfile,
    required this.status,
    this.isError = false,
    this.isSearch = false,
    this.resourceSearchQuery = '',
    this.messageText = '',
    this.isMessage = false,
    this.errorMessage = '',
    this.isViewing = false,
    this.isForRider = true,
    this.user = User.empty,
    this.connectionRequests,
    this.horseManageHorseId,
    this.allSkills = const [],
    this.resources = const [],
    this.skillTreeTabIndex = 0,
    this.isFromProfile = false,
    this.searchList = const [],
    this.showOnboarding = false,
    this.isProfileSetup = false,
    this.sortedSkills = const [],
    this.showFirstLaunch = false,
    this.viewingProfielEmail = '',
    this.savedResources = const [],
    this.pendingResourceSaves = const {},
    this.resourceComments = const [],
    this.hasResourceCatalogue = false,
    this.showEmailVerification = false,
    this.horseManageInProgress = false,
    this.deleteEmail = const Email.pure(),
    this.pageStatus = AppPageStatus.loading,
    this.acceptStatus = AcceptStatus.waiting,
    this.commentSortState = CommentSortState.Best,
    this.categorySortState = CategorySortState.All,
    this.conversationsSort = ConversationsSort.unread,
    this.conversationState = ConversationState.loaded,
    this.difficultySortState = DifficultySortState.All,
    this.conversationsState = ConversationsState.loading,
    this.resourcesSortStatus = ResourcesSortStatus.recent,
    this.skillTreeNavigation = SkillTreeNavigation.SkillList,
    this.messageToSupportStatus = MessageToSupportStatus.initial,
    this.accountDeletionStatus = AccountDeletionUiStatus.initial,
    this.accountDeletionError = '',
  });

  const AppState.authenticated(User user)
    : this._(status: AppStatus.authenticated, user: user);

  const AppState.unauthenticated() : this._(status: AppStatus.unauthenticated);

  /// The index of the current page in the app.
  final int index;
  final int homeReturnNonce;

  /// The current user of the app.
  final User user;

  /// Whether the user has selcted to edit.
  final bool isEdit;

  /// The current skill being viewed.
  final Skill? skill;

  /// Whether the user is a guest or not.
  final bool isGuest;

  /// Whether the current session belongs to a signed-in, verified,
  /// non-guest user with a non-empty UID.
  bool get isSignedInUser =>
      !isGuest &&
      !user.isGuest &&
      user.emailVerified &&
      user.id.trim().isNotEmpty;

  /// Whether the authenticated, verified user has the `admin: true` claim.
  bool get isAdmin =>
      !isGuest && !user.isGuest && user.emailVerified && user.isAdmin;

  /// Whether the authenticated, verified user has the `moderator: true` claim.
  bool get isModerator =>
      !isGuest && !user.isGuest && user.emailVerified && user.isModerator;

  /// Whether the authenticated, verified user has the `editor: true` claim.
  bool get isEditor =>
      !isGuest && !user.isGuest && user.emailVerified && user.isEditor;

  /// Whether the authenticated, verified user can access Administration tools.
  bool get canAccessAdministration => isAdmin || isModerator;

  /// Set when an Error snackbar needs to be shown
  final bool isError;

  /// Whether the state for the app bar is set to search.
  final bool isSearch;

  /// Set when a message snackbar needs to be shown
  final bool isMessage;

  /// The Id of the horse being viewed.
  final String horseId;

  /// Whether the use is viewing a profile or not.
  final bool isViewing;

  /// Whether we are viewing a rider or a horse profile.
  final bool isForRider;

  /// The message being viewed
  final Message? message;

  /// The current status of the app(whether the user is authenticated or not).
  final AppStatus status;

  /// The Id of a conversation to open
  final String? messageId;

  /// The email to delete the account
  final Email deleteEmail;

  /// The message the user is typing
  final String messageText;

  /// The Resource being viewed.
  final Resource? resource;

  /// Whether Navigation is coming from Profile.
  final bool isFromProfile;

  /// A String used to display an error message a snackbar
  /// message or a message to support
  final String errorMessage;

  /// Whether the user need to finish setting up their profile
  final bool isProfileSetup;

  /// Wheter or not we need to show the onboarding screens
  final bool showOnboarding;

  /// Whether the app is in the first launch state
  final bool showFirstLaunch;

  /// Index of the Skill Tree Tabs
  final int skillTreeTabIndex;

  /// The Unsorted list of Skills from the database
  final List<Skill?> allSkills;

  /// The list of messages in a conversation
  final List<Message>? messages;

  /// The status of the accept request
  final AcceptStatus acceptStatus;

  /// The current page status of the app.
  final AppPageStatus pageStatus;

  /// The List to populate the search field.
  final List<String?> searchList;

  /// Active typed Resources search query so search text survives layout swaps.
  final String resourceSearchQuery;

  /// The database resources
  final List<Resource> resources;

  /// Whether the full resource query has delivered its first snapshot.
  final bool hasResourceCatalogue;

  /// Whether we want to display the email verification dialog
  final bool showEmailVerification;

  /// The conversation being viewed
  final Conversation? conversation;

  /// The List of Skills that are sorted by difficulty and isForRider
  final List<Skill?> sortedSkills;

  /// The email of the profile to be viewed.
  final String viewingProfielEmail;

  /// The current user's RiderProfile.
  final RiderProfile? usersProfile;

  /// The Profile of the owner of the horse being viewed
  /// if not the current user.
  final RiderProfile? ownersProfile;

  /// The HorseProfile being viewed.
  final HorseProfile? horseProfile;

  /// Whether a horse-management action (sale listing / transfer / invite) is
  /// currently in progress.
  ///
  /// This lets UI disable controls without local setState.
  final bool horseManageInProgress;

  /// The horse ID currently being managed when [horseManageInProgress] is true.
  final String? horseManageHorseId;

  /// The RiderProfile being viewed.
  final RiderProfile? viewingProfile;

  /// List of Saved Resources
  final List<Resource?> savedResources;

  /// Bookmark writes awaiting acknowledgement for the current account.
  final Set<String> pendingResourceSaves;

  /// The List of Comments for a Resource:
  final List<Comment> resourceComments;

  /// The sort state of the resources comments
  final CommentSortState commentSortState;

  /// The list of conversations for the user
  final List<Conversation>? conversations;

  /// The state of the conversation
  final ConversationState conversationState;

  /// The sort status for the messages list
  final ConversationsSort conversationsSort;

  /// The sort state for the Skills
  final CategorySortState categorySortState;

  /// The state of the conversations
  final ConversationsState conversationsState;

  /// The list of connection/transfer requests for the current user.
  final List<ConnectionRequest>? connectionRequests;

  /// The Difficulty Sort State of the Skills
  final DifficultySortState difficultySortState;

  /// The sort state of the resources
  final ResourcesSortStatus resourcesSortStatus;

  /// The current navigation within the SkillTree section.
  final SkillTreeNavigation skillTreeNavigation;

  /// The Status of the messages to support
  final MessageToSupportStatus messageToSupportStatus;

  /// Current account deletion workflow status.
  final AccountDeletionUiStatus accountDeletionStatus;

  /// Actionable error or guidance message for account deletion.
  final String accountDeletionError;

  AppState copyWith({
    int? index,
    int? homeReturnNonce,
    User? user,
    Skill? skill,
    bool? isEdit,
    bool? isGuest,
    bool? isError,
    bool? isSearch,
    bool? isMessage,
    String? horseId,
    Message? message,
    bool? isViewing,
    bool? isForRider,
    String? messageId,
    AppStatus? status,
    Resource? resource,
    Email? deleteEmail,
    String? messageText,
    bool? isFromProfile,
    bool? isProfileSetup,
    bool? showOnboarding,
    String? errorMessage,
    bool? showFirstLaunch,
    int? skillTreeTabIndex,
    List<Message>? messages,
    List<Skill?>? allSkills,
    bool clearSkill = false,
    List<String?>? searchList,
    String? resourceSearchQuery,
    AppPageStatus? pageStatus,
    List<Resource>? resources,
    bool? hasResourceCatalogue,
    bool clearResource = false,
    List<Skill?>? sortedSkills,
    HorseProfile? horseProfile,
    String? horseManageHorseId,
    RiderProfile? usersProfile,
    AcceptStatus? acceptStatus,
    Conversation? conversation,
    bool? showEmailVerification,
    RiderProfile? ownersProfile,
    String? viewingProfielEmail,
    bool? horseManageInProgress,
    String? accountDeletionError,
    RiderProfile? viewingProfile,
    bool clearHorseProfile = false,
    bool clearUsersProfile = false,
    List<Comment>? resourceComments,
    List<Resource?>? savedResources,
    Set<String>? pendingResourceSaves,
    bool clearOwnersProfile = false,
    bool clearViewingProfile = false,
    List<Conversation>? conversations,
    CommentSortState? commentSortState,
    bool clearHorseManageHorseId = false,
    ConversationState? conversationState,
    ConversationsSort? conversationsSort,
    CategorySortState? categorySortState,
    ConversationsState? conversationsState,
    ResourcesSortStatus? resourcesSortStatus,
    SkillTreeNavigation? skillTreeNavigation,
    DifficultySortState? difficultySortState,
    List<ConnectionRequest>? connectionRequests,
    MessageToSupportStatus? messageToSupportStatus,
    AccountDeletionUiStatus? accountDeletionStatus,
  }) {
    return AppState._(
      user: user ?? this.user,
      index: index ?? this.index,
      homeReturnNonce: homeReturnNonce ?? this.homeReturnNonce,
      isEdit: isEdit ?? this.isEdit,
      status: status ?? this.status,
      isError: isError ?? this.isError,
      horseId: horseId ?? this.horseId,
      isGuest: isGuest ?? this.isGuest,
      message: message ?? this.message,
      messages: messages ?? this.messages,
      isSearch: isSearch ?? this.isSearch,
      messageId: messageId ?? this.messageId,
      isMessage: isMessage ?? this.isMessage,
      isViewing: isViewing ?? this.isViewing,
      resources: resources ?? this.resources,
      allSkills: allSkills ?? this.allSkills,
      pageStatus: pageStatus ?? this.pageStatus,
      isForRider: isForRider ?? this.isForRider,
      searchList: searchList ?? this.searchList,
      resourceSearchQuery: resourceSearchQuery ?? this.resourceSearchQuery,
      deleteEmail: deleteEmail ?? this.deleteEmail,
      messageText: messageText ?? this.messageText,
      skill: clearSkill ? null : skill ?? this.skill,
      conversation: conversation ?? this.conversation,
      acceptStatus: acceptStatus ?? this.acceptStatus,
      sortedSkills: sortedSkills ?? this.sortedSkills,
      errorMessage: errorMessage ?? this.errorMessage,
      conversations: conversations ?? this.conversations,
      isFromProfile: isFromProfile ?? this.isFromProfile,
      showOnboarding: showOnboarding ?? this.showOnboarding,
      isProfileSetup: isProfileSetup ?? this.isProfileSetup,
      savedResources: savedResources ?? this.savedResources,
      pendingResourceSaves: pendingResourceSaves ?? this.pendingResourceSaves,
      showFirstLaunch: showFirstLaunch ?? this.showFirstLaunch,
      resource: clearResource ? null : resource ?? this.resource,
      resourceComments: resourceComments ?? this.resourceComments,
      commentSortState: commentSortState ?? this.commentSortState,
      skillTreeTabIndex: skillTreeTabIndex ?? this.skillTreeTabIndex,
      conversationState: conversationState ?? this.conversationState,
      conversationsSort: conversationsSort ?? this.conversationsSort,
      categorySortState: categorySortState ?? this.categorySortState,
      connectionRequests: connectionRequests ?? this.connectionRequests,
      conversationsState: conversationsState ?? this.conversationsState,
      difficultySortState: difficultySortState ?? this.difficultySortState,
      viewingProfielEmail: viewingProfielEmail ?? this.viewingProfielEmail,
      skillTreeNavigation: skillTreeNavigation ?? this.skillTreeNavigation,
      resourcesSortStatus: resourcesSortStatus ?? this.resourcesSortStatus,
      accountDeletionError: accountDeletionError ?? this.accountDeletionError,
      hasResourceCatalogue: hasResourceCatalogue ?? this.hasResourceCatalogue,
      horseProfile: clearHorseProfile
          ? null
          : horseProfile ?? this.horseProfile,
      horseManageInProgress:
          horseManageInProgress ?? this.horseManageInProgress,
      horseManageHorseId: clearHorseManageHorseId
          ? null
          : horseManageHorseId ?? this.horseManageHorseId,
      usersProfile: clearUsersProfile
          ? null
          : usersProfile ?? this.usersProfile,
      ownersProfile: clearOwnersProfile
          ? null
          : ownersProfile ?? this.ownersProfile,
      viewingProfile: clearViewingProfile
          ? null
          : viewingProfile ?? this.viewingProfile,
      showEmailVerification:
          showEmailVerification ?? this.showEmailVerification,
      accountDeletionStatus:
          accountDeletionStatus ?? this.accountDeletionStatus,
      messageToSupportStatus:
          messageToSupportStatus ?? this.messageToSupportStatus,
    );
  }

  @override
  List<Object?> get props => [
    user,
    skill,
    index,
    homeReturnNonce,
    status,
    isEdit,
    isGuest,
    message,
    horseId,
    isError,
    messages,
    resource,
    isSearch,
    messageId,
    isMessage,
    isViewing,
    resources,
    allSkills,
    isForRider,
    pageStatus,
    searchList,
    resourceSearchQuery,
    deleteEmail,
    messageText,
    conversation,
    acceptStatus,
    sortedSkills,
    errorMessage,
    horseProfile,
    usersProfile,
    conversations,
    ownersProfile,
    isFromProfile,
    savedResources,
    pendingResourceSaves,
    showOnboarding,
    viewingProfile,
    isProfileSetup,
    showFirstLaunch,
    resourceComments,
    commentSortState,
    skillTreeTabIndex,
    conversationState,
    conversationsSort,
    categorySortState,
    horseManageHorseId,
    connectionRequests,
    conversationsState,
    skillTreeNavigation,
    resourcesSortStatus,
    viewingProfielEmail,
    difficultySortState,
    hasResourceCatalogue,
    accountDeletionError,
    horseManageInProgress,
    accountDeletionStatus,
    showEmailVerification,
    messageToSupportStatus,
  ];
}
