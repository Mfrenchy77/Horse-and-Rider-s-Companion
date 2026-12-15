// ignore_for_file: lines_longer_than_80_chars

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_groups.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Current schema version for Community Dictionary public & summary documents.
const int kDictionaryCommunitySchemaVersion = 1;

/// Public community configuration from `DictionaryConfig/community`.
class DictionaryCommunityConfig {
  const DictionaryCommunityConfig({
    this.enabled = false,
    this.minPrimaryVotes = 5,
    this.rankingConfigVersion = 1,
  });

  factory DictionaryCommunityConfig.fromJson(Map<String, dynamic>? raw) {
    if (raw == null) return const DictionaryCommunityConfig();
    final minVotes = (raw['minPrimaryVotes'] as num?)?.toInt() ?? 5;
    final configVersion = (raw['rankingConfigVersion'] as num?)?.toInt() ?? 1;
    return DictionaryCommunityConfig(
      enabled: raw['enabled'] == true,
      minPrimaryVotes: minVotes.clamp(5, 50),
      rankingConfigVersion: configVersion < 1 ? 1 : configVersion,
    );
  }

  final bool enabled;
  final int minPrimaryVotes;
  final int rankingConfigVersion;

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'minPrimaryVotes': minPrimaryVotes,
    'rankingConfigVersion': rankingConfigVersion,
  };
}

/// Active admin override state inside `DictionaryCommunitySummary`.
class DictionaryCommunityPrimaryOverride {
  const DictionaryCommunityPrimaryOverride({
    this.mode = 'auto',
    this.postId,
    this.postContentRevision,
    this.publicReason,
  });

  factory DictionaryCommunityPrimaryOverride.fromJson(
    Map<String, dynamic>? raw,
  ) {
    if (raw == null) return const DictionaryCommunityPrimaryOverride();
    final rawMode = (raw['mode'] as String?)?.trim() ?? 'auto';
    final mode = switch (rawMode) {
      'pin_baseline' || 'pin_post' => rawMode,
      _ => 'auto',
    };
    return DictionaryCommunityPrimaryOverride(
      mode: mode,
      postId: raw['postId'] as String?,
      postContentRevision: (raw['postContentRevision'] as num?)?.toInt(),
      publicReason: raw['publicReason'] as String?,
    );
  }

  final String mode;
  final String? postId;
  final int? postContentRevision;
  final String? publicReason;

  Map<String, dynamic> toJson() => {
    'mode': mode,
    'postId': postId,
    'postContentRevision': postContentRevision,
    'publicReason': publicReason,
  };
}

/// Per-meaning Model C ranking projection stored at
/// `DictionaryCommunitySummary/{meaningId}`.
class DictionaryCommunitySummary {
  const DictionaryCommunitySummary({
    required this.meaningId,
    this.summaryRevision = 0,
    this.rankingConfigVersion = 1,
    this.minPrimaryVotes = 5,
    this.primaryOverride = const DictionaryCommunityPrimaryOverride(),
    this.activePrimaryPostId,
    this.activePrimaryPostRevision,
    this.activePrimaryHelpfulCount = 0,
    this.baselineRevisionConsidered = 0,
    this.updatedAtMs,
  });

  factory DictionaryCommunitySummary.fromJson(
    Map<String, dynamic> raw, {
    String? docId,
  }) {
    return DictionaryCommunitySummary(
      meaningId: (raw['meaningId'] as String?) ?? docId ?? '',
      summaryRevision: (raw['summaryRevision'] as num?)?.toInt() ?? 0,
      rankingConfigVersion: (raw['rankingConfigVersion'] as num?)?.toInt() ?? 1,
      minPrimaryVotes: (raw['minPrimaryVotes'] as num?)?.toInt() ?? 5,
      primaryOverride: DictionaryCommunityPrimaryOverride.fromJson(
        (raw['primaryOverride'] as Map?)?.cast<String, dynamic>(),
      ),
      activePrimaryPostId: raw['activePrimaryPostId'] as String?,
      activePrimaryPostRevision: (raw['activePrimaryPostRevision'] as num?)
          ?.toInt(),
      activePrimaryHelpfulCount:
          (raw['activePrimaryHelpfulCount'] as num?)?.toInt() ?? 0,
      baselineRevisionConsidered:
          (raw['baselineRevision'] as num?)?.toInt() ??
          (raw['baselineRevisionConsidered'] as num?)?.toInt() ??
          0,
      updatedAtMs: _parseTimestampMs(raw['updatedAtMs'] ?? raw['updatedAt']),
    );
  }

  final String meaningId;
  final int summaryRevision;
  final int rankingConfigVersion;
  final int minPrimaryVotes;
  final DictionaryCommunityPrimaryOverride primaryOverride;
  final String? activePrimaryPostId;
  final int? activePrimaryPostRevision;
  final int activePrimaryHelpfulCount;
  final int baselineRevisionConsidered;
  final int? updatedAtMs;

  /// Returns `true` when this summary matches the live ranking configuration
  /// version and vote threshold.
  bool matchesConfig(DictionaryCommunityConfig config) =>
      rankingConfigVersion == config.rankingConfigVersion &&
      minPrimaryVotes == config.minPrimaryVotes;

  Map<String, dynamic> toJson() => {
    'meaningId': meaningId,
    'summaryRevision': summaryRevision,
    'rankingConfigVersion': rankingConfigVersion,
    'minPrimaryVotes': minPrimaryVotes,
    'primaryOverride': primaryOverride.toJson(),
    'activePrimaryPostId': activePrimaryPostId,
    'activePrimaryPostRevision': activePrimaryPostRevision,
    'activePrimaryHelpfulCount': activePrimaryHelpfulCount,
    'baselineRevision': baselineRevisionConsidered,
    'baselineRevisionConsidered': baselineRevisionConsidered,
    'updatedAtMs': updatedAtMs,
  };
}

/// Public community contribution stored in `DictionaryCommunityPosts/{postId}`.
/// Contains NO `authorUid` or private account metadata.
class DictionaryCommunityPost {
  const DictionaryCommunityPost({
    required this.postId,
    required this.targetScope,
    required this.conversationKey,
    required this.kind,
    required this.authorDisplayName,
    this.meaningId,
    this.groupId,
    this.proposedTerm,
    this.definition = '',
    this.explanation = '',
    this.usage = '',
    this.regionalUsage = '',
    this.examples = const [],
    this.synonyms = const [],
    this.sourceLinks = const [],
    this.body = '',
    this.creditConsent = false,
    this.basePublishedRevision = 0,
    this.contentRevision = 1,
    this.contentLocked = false,
    this.firstEndorsedAtMs,
    this.supersedesPostId,
    this.helpfulCount = 0,
    this.replyCount = 0,
    this.visibility = 'visible',
    this.reviewStatus = 'open',
    this.incorporatedRevision,
    this.linkedEntryId,
    this.duplicateOfPostId,
    this.resolutionNote,
    this.createdAtMs = 0,
    this.updatedAtMs = 0,
  });

  factory DictionaryCommunityPost.fromJson(
    Map<String, dynamic> raw, {
    String? docId,
  }) {
    return DictionaryCommunityPost(
      postId: (raw['postId'] as String?) ?? docId ?? '',
      targetScope: (raw['targetScope'] as String?) ?? 'meaning',
      meaningId: raw['meaningId'] as String?,
      groupId: raw['groupId'] as String?,
      conversationKey: (raw['conversationKey'] as String?) ?? '',
      proposedTerm: raw['proposedTerm'] as String?,
      kind: (raw['kind'] as String?) ?? 'note',
      definition: (raw['definition'] as String?) ?? '',
      explanation: (raw['explanation'] as String?) ?? '',
      usage: (raw['usage'] as String?) ?? '',
      regionalUsage: (raw['regionalUsage'] as String?) ?? '',
      examples: _stringList(raw['examples']),
      synonyms: _stringList(raw['synonyms']),
      sourceLinks: _stringList(raw['sourceLinks']),
      body: (raw['body'] as String?) ?? '',
      authorDisplayName: (raw['authorDisplayName'] as String?) ?? '',
      creditConsent: raw['creditConsent'] == true,
      basePublishedRevision:
          (raw['basePublishedRevision'] as num?)?.toInt() ?? 0,
      contentRevision: (raw['contentRevision'] as num?)?.toInt() ?? 1,
      contentLocked: raw['contentLocked'] == true,
      firstEndorsedAtMs: _parseTimestampMs(
        raw['firstEndorsedAtMs'] ?? raw['firstEndorsedAt'],
      ),
      supersedesPostId: raw['supersedesPostId'] as String?,
      helpfulCount: (raw['helpfulCount'] as num?)?.toInt() ?? 0,
      replyCount: (raw['replyCount'] as num?)?.toInt() ?? 0,
      visibility: (raw['visibility'] as String?) ?? 'visible',
      reviewStatus: (raw['reviewStatus'] as String?) ?? 'open',
      incorporatedRevision: (raw['incorporatedRevision'] as num?)?.toInt(),
      linkedEntryId: raw['linkedEntryId'] as String?,
      duplicateOfPostId: raw['duplicateOfPostId'] as String?,
      resolutionNote: raw['resolutionNote'] as String?,
      createdAtMs: _parseTimestampMs(raw['createdAtMs'] ?? raw['createdAt']),
      updatedAtMs: _parseTimestampMs(raw['updatedAtMs'] ?? raw['updatedAt']),
    );
  }

  final String postId;
  final String targetScope;
  final String? meaningId;
  final String? groupId;
  final String conversationKey;
  final String? proposedTerm;
  final String kind;
  final String definition;
  final String explanation;
  final String usage;
  final String regionalUsage;
  final List<String> examples;
  final List<String> synonyms;
  final List<String> sourceLinks;
  final String body;
  final String authorDisplayName;
  final bool creditConsent;
  final int basePublishedRevision;
  final int contentRevision;
  final bool contentLocked;
  final int? firstEndorsedAtMs;
  final String? supersedesPostId;
  final int helpfulCount;
  final int replyCount;
  final String visibility;
  final String reviewStatus;
  final int? incorporatedRevision;
  final String? linkedEntryId;
  final String? duplicateOfPostId;
  final String? resolutionNote;
  final int createdAtMs;
  final int updatedAtMs;

  bool get isVisible => visibility == 'visible';
  bool get isDefinition => kind == 'definition';

  DictionaryCommunityPost copyWith({
    String? proposedTerm,
    String? definition,
    String? explanation,
    String? usage,
    String? regionalUsage,
    List<String>? examples,
    List<String>? synonyms,
    List<String>? sourceLinks,
    String? body,
    String? authorDisplayName,
    bool? creditConsent,
    int? contentRevision,
    bool? contentLocked,
    int? firstEndorsedAtMs,
    int? helpfulCount,
    int? replyCount,
    String? visibility,
    String? reviewStatus,
    String? linkedEntryId,
    String? duplicateOfPostId,
    String? resolutionNote,
    int? updatedAtMs,
  }) => DictionaryCommunityPost(
    postId: postId,
    targetScope: targetScope,
    meaningId: meaningId,
    groupId: groupId,
    conversationKey: conversationKey,
    proposedTerm: proposedTerm ?? this.proposedTerm,
    kind: kind,
    definition: definition ?? this.definition,
    explanation: explanation ?? this.explanation,
    usage: usage ?? this.usage,
    regionalUsage: regionalUsage ?? this.regionalUsage,
    examples: examples ?? this.examples,
    synonyms: synonyms ?? this.synonyms,
    sourceLinks: sourceLinks ?? this.sourceLinks,
    body: body ?? this.body,
    authorDisplayName: authorDisplayName ?? this.authorDisplayName,
    creditConsent: creditConsent ?? this.creditConsent,
    basePublishedRevision: basePublishedRevision,
    contentRevision: contentRevision ?? this.contentRevision,
    contentLocked: contentLocked ?? this.contentLocked,
    firstEndorsedAtMs: firstEndorsedAtMs ?? this.firstEndorsedAtMs,
    supersedesPostId: supersedesPostId,
    helpfulCount: helpfulCount ?? this.helpfulCount,
    replyCount: replyCount ?? this.replyCount,
    visibility: visibility ?? this.visibility,
    reviewStatus: reviewStatus ?? this.reviewStatus,
    incorporatedRevision: incorporatedRevision,
    linkedEntryId: linkedEntryId ?? this.linkedEntryId,
    duplicateOfPostId: duplicateOfPostId ?? this.duplicateOfPostId,
    resolutionNote: resolutionNote ?? this.resolutionNote,
    createdAtMs: createdAtMs,
    updatedAtMs: updatedAtMs ?? this.updatedAtMs,
  );

  Map<String, dynamic> toJson() => {
    'postId': postId,
    'targetScope': targetScope,
    'meaningId': meaningId,
    'groupId': groupId,
    'conversationKey': conversationKey,
    'proposedTerm': proposedTerm,
    'kind': kind,
    'definition': definition,
    'explanation': explanation,
    'usage': usage,
    'regionalUsage': regionalUsage,
    'examples': examples,
    'synonyms': synonyms,
    'sourceLinks': sourceLinks,
    'body': body,
    'authorDisplayName': authorDisplayName,
    'creditConsent': creditConsent,
    'basePublishedRevision': basePublishedRevision,
    'contentRevision': contentRevision,
    'contentLocked': contentLocked,
    'firstEndorsedAtMs': firstEndorsedAtMs,
    'supersedesPostId': supersedesPostId,
    'helpfulCount': helpfulCount,
    'replyCount': replyCount,
    'visibility': visibility,
    'reviewStatus': reviewStatus,
    'incorporatedRevision': incorporatedRevision,
    'linkedEntryId': linkedEntryId,
    'duplicateOfPostId': duplicateOfPostId,
    'resolutionNote': resolutionNote,
    'createdAtMs': createdAtMs,
    'updatedAtMs': updatedAtMs,
  };
}

/// Public one-level reply stored under `DictionaryCommunityPosts/{postId}/Replies/{replyId}`.
class DictionaryCommunityReply {
  const DictionaryCommunityReply({
    required this.replyId,
    required this.postId,
    required this.body,
    required this.authorDisplayName,
    this.visibility = 'visible',
    this.createdAtMs = 0,
    this.updatedAtMs = 0,
  });

  factory DictionaryCommunityReply.fromJson(
    Map<String, dynamic> raw, {
    String? docId,
  }) => DictionaryCommunityReply(
    replyId: (raw['replyId'] as String?) ?? docId ?? '',
    postId: (raw['postId'] as String?) ?? '',
    body: (raw['body'] as String?) ?? '',
    authorDisplayName: (raw['authorDisplayName'] as String?) ?? '',
    visibility: (raw['visibility'] as String?) ?? 'visible',
    createdAtMs: _parseTimestampMs(raw['createdAtMs'] ?? raw['createdAt']),
    updatedAtMs: _parseTimestampMs(raw['updatedAtMs'] ?? raw['updatedAt']),
  );

  final String replyId;
  final String postId;
  final String body;
  final String authorDisplayName;
  final String visibility;
  final int createdAtMs;
  final int updatedAtMs;

  bool get isVisible => visibility == 'visible';
}

/// Private owner-only activity projection from `DictionaryMemberActivity/{uid}/Items/*`.
class DictionaryMemberActivityItem {
  const DictionaryMemberActivityItem({
    required this.itemKey,
    required this.role,
    required this.targetType,
    required this.targetId,
    this.postId,
    this.meaningId,
    this.groupId,
    this.kind,
    this.visibility = 'visible',
    this.reviewStatus,
    this.resolutionNote,
    this.linkedEntryId,
    this.duplicateOfPostId,
    this.incorporatedRevision,
    this.contentRevision = 1,
    this.contentLocked = false,
    this.creditConsent = false,
    this.active,
    this.invalidated = false,
    this.supersededByPostId,
    this.updatedAtMs = 0,
  });

  factory DictionaryMemberActivityItem.fromJson(
    Map<String, dynamic> raw, {
    required String itemKey,
  }) => DictionaryMemberActivityItem(
    itemKey: itemKey,
    role: (raw['role'] as String?) ?? 'author',
    targetType: (raw['targetType'] as String?) ?? 'post',
    targetId: (raw['targetId'] as String?) ?? '',
    postId: raw['postId'] as String?,
    meaningId: raw['meaningId'] as String?,
    groupId: raw['groupId'] as String?,
    kind: raw['kind'] as String?,
    visibility: (raw['visibility'] as String?) ?? 'visible',
    reviewStatus: raw['reviewStatus'] as String?,
    resolutionNote: raw['resolutionNote'] as String?,
    linkedEntryId: raw['linkedEntryId'] as String?,
    duplicateOfPostId: raw['duplicateOfPostId'] as String?,
    incorporatedRevision: (raw['incorporatedRevision'] as num?)?.toInt(),
    contentRevision: (raw['contentRevision'] as num?)?.toInt() ?? 1,
    contentLocked: raw['contentLocked'] == true,
    creditConsent: raw['creditConsent'] == true,
    active: raw['active'] as bool?,
    invalidated: raw['invalidated'] == true,
    supersededByPostId: raw['supersededByPostId'] as String?,
    updatedAtMs: _parseTimestampMs(raw['updatedAtMs'] ?? raw['updatedAt']),
  );

  /// Returns the canonical owner activity item key for a reply (`DictionaryMemberActivity/{uid}/Items/reply_{postId}_{replyId}`).
  static String replyActivityKey(String postId, String replyId) =>
      'reply_${postId}_$replyId';

  final String itemKey;
  final String role; // 'author' | 'vote'
  final String targetType; // 'post' | 'reply'
  final String targetId;
  final String? postId;
  final String? meaningId;
  final String? groupId;
  final String? kind;
  final String visibility;
  final String? reviewStatus;
  final String? resolutionNote;
  final String? linkedEntryId;
  final String? duplicateOfPostId;
  final int? incorporatedRevision;
  final int contentRevision;
  final bool contentLocked;
  final bool creditConsent;
  final bool? active;
  final bool invalidated;
  final String? supersededByPostId;
  final int updatedAtMs;
}

/// Private report history event for staff moderation UI.
class DictionaryCommunityReportHistoryEvent {
  const DictionaryCommunityReportHistoryEvent({
    required this.eventId,
    required this.event,
    required this.status,
    this.note = '',
    this.reason,
    this.reportedContentRevision,
    this.atMs = 0,
  });

  factory DictionaryCommunityReportHistoryEvent.fromJson(
    Map<String, dynamic> raw, {
    required String eventId,
  }) => DictionaryCommunityReportHistoryEvent(
    eventId: eventId,
    event: (raw['event'] as String?) ?? '',
    status: (raw['status'] as String?) ?? '',
    note: (raw['note'] as String?) ?? '',
    reason: raw['reason'] as String?,
    reportedContentRevision: (raw['reportedContentRevision'] as num?)?.toInt(),
    atMs: _parseTimestampMs(raw['atMs'] ?? raw['at']),
  );

  final String eventId;
  final String event;
  final String status;
  final String note;
  final String? reason;
  final int? reportedContentRevision;
  final int atMs;
}

/// Staff-only report record from `DictionaryReports/{reportId}` including
/// preserved private `contentSnapshot`.
class DictionaryCommunityReport {
  const DictionaryCommunityReport({
    required this.reportId,
    required this.targetType,
    required this.targetId,
    required this.postId,
    required this.reason,
    required this.status,
    this.meaningId,
    this.details = '',
    this.reportedContentRevision,
    this.contentSnapshot = const {},
    this.retentionPolicy = '',
    this.retainUntilMs,
    this.resolutionNote = '',
    this.createdAtMs = 0,
    this.updatedAtMs = 0,
    this.history = const [],
  });

  factory DictionaryCommunityReport.fromJson(
    Map<String, dynamic> raw, {
    String? docId,
    List<DictionaryCommunityReportHistoryEvent> history = const [],
  }) => DictionaryCommunityReport(
    reportId: (raw['reportId'] as String?) ?? docId ?? '',
    targetType: (raw['targetType'] as String?) ?? 'post',
    targetId: (raw['targetId'] as String?) ?? '',
    postId: (raw['postId'] as String?) ?? '',
    meaningId: raw['meaningId'] as String?,
    reason: (raw['reason'] as String?) ?? 'other',
    details: (raw['details'] as String?) ?? '',
    reportedContentRevision: (raw['reportedContentRevision'] as num?)?.toInt(),
    contentSnapshot:
        (raw['contentSnapshot'] as Map?)?.cast<String, dynamic>() ?? const {},
    retentionPolicy: (raw['retentionPolicy'] as String?) ?? '',
    retainUntilMs: _parseTimestampMs(raw['retainUntilMs'] ?? raw['retainUntil']),
    status: (raw['status'] as String?) ?? 'open',
    resolutionNote: (raw['resolutionNote'] as String?) ?? '',
    createdAtMs: _parseTimestampMs(raw['createdAtMs'] ?? raw['createdAt']),
    updatedAtMs: _parseTimestampMs(raw['updatedAtMs'] ?? raw['updatedAt']),
    history: history,
  );

  final String reportId;
  final String targetType;
  final String targetId;
  final String postId;
  final String? meaningId;
  final String reason;
  final String details;
  final int? reportedContentRevision;
  final Map<String, dynamic> contentSnapshot;
  final String retentionPolicy;
  final int? retainUntilMs;
  final String status;
  final String resolutionNote;
  final int createdAtMs;
  final int updatedAtMs;
  final List<DictionaryCommunityReportHistoryEvent> history;

  String get snapshotText {
    final def = (contentSnapshot['definition'] as String?)?.trim() ?? '';
    final explanation =
        (contentSnapshot['explanation'] as String?)?.trim() ?? '';
    final usage = (contentSnapshot['usage'] as String?)?.trim() ?? '';
    final regional =
        (contentSnapshot['regionalUsage'] as String?)?.trim() ?? '';
    final examples = (contentSnapshot['examples'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final synonyms = (contentSnapshot['synonyms'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final links = (contentSnapshot['sourceLinks'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final body = (contentSnapshot['body'] as String?)?.trim() ?? '';
    final term = (contentSnapshot['proposedTerm'] as String?)?.trim() ?? '';
    return [
      if (term.isNotEmpty) 'Proposed term: $term',
      if (def.isNotEmpty) 'Definition: $def',
      if (explanation.isNotEmpty) 'Details: $explanation',
      if (usage.isNotEmpty) 'Usage: $usage',
      if (regional.isNotEmpty) 'Regional notes: $regional',
      if (examples.isNotEmpty) 'Examples: ${examples.join(' · ')}',
      if (synonyms.isNotEmpty) 'Also called: ${synonyms.join(', ')}',
      if (links.isNotEmpty) 'Sources: ${links.join(', ')}',
      if (body.isNotEmpty) body,
    ].join('\n');
  }
}

/// Result of saving `DictionaryConfig/community`, including bounded summary
/// recomputation progress when more than 50 summaries exist.
class DictionaryCommunityConfigUpdateResult {
  const DictionaryCommunityConfigUpdateResult({
    required this.config,
    this.recomputedCount = 0,
    this.incomplete = false,
  });

  final DictionaryCommunityConfig config;
  final int recomputedCount;
  final bool incomplete;
}

/// Result of narrow staff-author lookup (`get_post_author_ref`).
class DictionaryCommunityAuthorRef {
  const DictionaryCommunityAuthorRef({
    required this.targetType,
    required this.targetId,
    required this.postId,
    required this.authorUid,
    required this.authorDisplayName,
    required this.suspended,
  });

  factory DictionaryCommunityAuthorRef.fromJson(Map<String, dynamic> raw) =>
      DictionaryCommunityAuthorRef(
        targetType: (raw['targetType'] as String?) ?? 'post',
        targetId: (raw['targetId'] as String?) ?? '',
        postId: (raw['postId'] as String?) ?? '',
        authorUid: (raw['authorUid'] as String?) ?? '',
        authorDisplayName: (raw['authorDisplayName'] as String?) ?? '',
        suspended: raw['suspended'] == true,
      );

  final String targetType;
  final String targetId;
  final String postId;
  final String authorUid;
  final String authorDisplayName;
  final bool suspended;
}

/// Cursor-paginated page of public posts (single meaning, group aggregate, or
/// missing-term proposals).
class DictionaryCommunityPostsPage {
  const DictionaryCommunityPostsPage({
    required this.items,
    required this.hasMore,
    this.nextCursor,
  });

  final List<DictionaryCommunityPost> items;
  final bool hasMore;
  final Object? nextCursor;
}

/// Cursor-paginated page of 1-level replies on a public post.
class DictionaryCommunityRepliesPage {
  const DictionaryCommunityRepliesPage({
    required this.items,
    required this.hasMore,
    this.nextCursor,
  });

  final List<DictionaryCommunityReply> items;
  final bool hasMore;
  final Object? nextCursor;
}

/// Cursor-paginated page of a member's own community activity items.
class DictionaryMemberActivityPage {
  const DictionaryMemberActivityPage({
    required this.items,
    required this.hasMore,
    this.nextCursor,
  });

  final List<DictionaryMemberActivityItem> items;
  final bool hasMore;
  final Object? nextCursor;
}

/// Cursor-paginated page of community moderation reports.
class DictionaryCommunityReportsPage {
  const DictionaryCommunityReportsPage({
    required this.items,
    required this.hasMore,
    this.nextCursor,
  });

  final List<DictionaryCommunityReport> items;
  final bool hasMore;
  final Object? nextCursor;
}

/// Which primary definition should appear at the top of a Dictionary card.
enum PrimaryDefinitionSource {
  baseline,
  communityTop,
  adminPinnedPost,
  adminPinnedBaseline,
}

/// Resolution result for one published meaning's Model C primary slot.
class ResolvedPrimaryDefinition {
  const ResolvedPrimaryDefinition({
    required this.source,
    this.post,
    this.summary,
    this.isOfflineCached = false,
    this.savedAtMs,
    this.staleConfigWarning = false,
    this.publicReason,
  });

  final PrimaryDefinitionSource source;
  final DictionaryCommunityPost? post;
  final DictionaryCommunitySummary? summary;
  final bool isOfflineCached;
  final int? savedAtMs;
  final bool staleConfigWarning;
  final String? publicReason;

  bool get showsCommunityPost => post != null;
}

/// Persistent offline cache for last-saved top-voted community definitions.
/// Used ONLY when live server confirmation cannot be reached offline, and
/// cleared automatically whenever live server resolves back to baseline or a
/// hidden/removed winner.
class DictionaryCommunityOfflineCache {
  const DictionaryCommunityOfflineCache._();

  static const _prefix = 'dictionary_community_primary_v1_';

  static String _storageKey(String cacheScope, String meaningId) {
    final cleanScope = cacheScope.trim().toLowerCase().replaceAll(
      RegExp('[^a-z0-9._-]'),
      '_',
    );
    return '$_prefix${cleanScope}_$meaningId';
  }

  static Future<void> savePrimary({
    required String cacheScope,
    required String meaningId,
    required DictionaryCommunitySummary summary,
    required DictionaryCommunityPost post,
    int? savedAtMs,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = jsonEncode(<String, dynamic>{
        'savedAtMs': savedAtMs ?? DateTime.now().millisecondsSinceEpoch,
        'summary': summary.toJson(),
        'post': post.toJson(),
      });
      await prefs.setString(_storageKey(cacheScope, meaningId), payload);
    } catch (_) {
      // Ignore storage unavailability in headless tests.
    }
  }

  static Future<void> clearPrimary({
    required String cacheScope,
    required String meaningId,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_storageKey(cacheScope, meaningId));
    } catch (_) {
      // Ignore storage unavailability.
    }
  }

  static Future<ResolvedPrimaryDefinition?> readPrimary({
    required String cacheScope,
    required String meaningId,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey(cacheScope, meaningId));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final map = decoded.cast<String, dynamic>();
      final summaryRaw = (map['summary'] as Map?)?.cast<String, dynamic>();
      final postRaw = (map['post'] as Map?)?.cast<String, dynamic>();
      if (summaryRaw == null || postRaw == null) return null;
      final summary = DictionaryCommunitySummary.fromJson(
        summaryRaw,
        docId: meaningId,
      );
      final post = DictionaryCommunityPost.fromJson(postRaw);
      if (!post.isVisible || !post.isDefinition || post.meaningId != meaningId) {
        return null;
      }
      final source = summary.primaryOverride.mode == 'pin_post'
          ? PrimaryDefinitionSource.adminPinnedPost
          : PrimaryDefinitionSource.communityTop;
      return ResolvedPrimaryDefinition(
        source: source,
        post: post,
        summary: summary,
        isOfflineCached: true,
        savedAtMs: (map['savedAtMs'] as num?)?.toInt(),
        publicReason: summary.primaryOverride.publicReason,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Backend-neutral store contract for Community Dictionary Slice 2.
abstract interface class DictionaryCommunityStore {
  String get cacheScope;

  Future<DictionaryCommunityConfig> loadConfig();

  Stream<DictionaryCommunityConfig> watchConfig();

  Future<ResolvedPrimaryDefinition> loadPrimaryForMeaning(
    String meaningId, {
    DictionaryCommunityConfig? config,
  });

  Stream<ResolvedPrimaryDefinition> watchPrimaryForMeaning(String meaningId);

  Future<DictionaryCommunityPostsPage> loadPosts({
    List<String> meaningIds = const [],
    String? groupId,
    String? targetScope,
    int pageSize = 10,
    Object? cursor,
  });

  Future<DictionaryCommunityPost?> loadPostById(String postId);

  Stream<int> watchPostsInvalidation({
    List<String> meaningIds = const [],
    String? groupId,
    String? targetScope,
    int watchLimit = 30,
  });

  Future<DictionaryCommunityRepliesPage> loadRepliesPage(
    String postId, {
    int pageSize = 25,
    Object? cursor,
  });

  Future<List<DictionaryCommunityReply>> loadReplies(String postId);

  Future<DictionaryMemberActivityPage> loadMyActivityPage(
    String uid, {
    int pageSize = 25,
    Object? cursor,
  });

  Future<Map<String, DictionaryMemberActivityItem>> loadMyActivityByKeys(
    String uid,
    List<String> itemKeys,
  );

  Future<List<DictionaryMemberActivityItem>> loadMyActivity(String uid);

  Future<String> createPost({
    required String operationId,
    required String kind,
    required String targetScope,
    String? meaningId,
    String? groupId,
    String? proposedTerm,
    String definition = '',
    String explanation = '',
    String usage = '',
    String regionalUsage = '',
    List<String> examples = const [],
    List<String> synonyms = const [],
    List<String> sourceLinks = const [],
    String body = '',
    String? displayName,
    bool creditConsent = false,
    String? supersedesPostId,
  });

  Future<int> editPost({
    required String postId,
    required int expectedContentRevision,
    String? proposedTerm,
    String definition = '',
    String explanation = '',
    String usage = '',
    String regionalUsage = '',
    List<String> examples = const [],
    List<String> synonyms = const [],
    List<String> sourceLinks = const [],
    String body = '',
  });

  Future<void> withdrawPost(String postId);

  Future<void> updateCreditConsent({
    required String postId,
    required bool creditConsent,
  });

  Future<String> createReply({
    required String operationId,
    required String postId,
    required String body,
    String? displayName,
  });

  Future<void> withdrawReply({required String postId, required String replyId});

  Future<({int helpfulCount, bool contentLocked})> setHelpful({
    required String postId,
    required bool helpful,
    int? expectedContentRevision,
    String? displayName,
  });

  Future<String> reportContent({
    required String targetType,
    required String targetId,
    String? postId,
    required String reason,
    String details = '',
    String? displayName,
  });

  // Scoped staff moderation (moderator or admin; never accesses editorial drafts)
  Future<DictionaryCommunityReportsPage> loadReportsPage({
    String? status,
    int pageSize = 25,
    Object? cursor,
  });

  Future<List<DictionaryCommunityReport>> loadReports({String? status});

  Future<List<DictionaryCommunityReportHistoryEvent>> loadReportHistory(
    String reportId,
  );

  Future<void> hidePost({required String postId, required String reason});

  Future<void> restorePost({required String postId, String reason = ''});

  Future<void> hideReply({
    required String postId,
    required String replyId,
    required String reason,
  });

  Future<void> restoreReply({
    required String postId,
    required String replyId,
    String reason = '',
  });

  Future<void> resolveReport({
    required String reportId,
    required String resolution,
    String note = '',
  });

  Future<DictionaryCommunityAuthorRef> getPostAuthorRef({
    required String targetType,
    required String targetId,
    String? postId,
  });

  Future<void> suspendContributor({
    required String targetType,
    required String targetId,
    String? postId,
    required String reason,
  });

  Future<void> restoreContributor({required String uid, String reason = ''});

  Future<({
    String? uid,
    int invalidatedCount,
    List<String> affectedMeaningIds,
    bool incomplete,
  })>
  invalidateContributorVotes({
    String? uid,
    String? targetType,
    String? targetId,
    String? postId,
    required String reason,
    int limit = 25,
  });

  // Scoped Admin controls (verified admin claim required; Slice 3)
  Future<DictionaryCommunitySummary?> loadSummary(String meaningId);

  Future<DictionaryCommunityConfigUpdateResult> setCommunityConfig({
    required bool enabled,
    required int minPrimaryVotes,
    String reason = '',
  });

  Future<DictionaryCommunityConfigUpdateResult> recomputeCommunitySummaries();

  Future<void> setPrimaryOverride({
    required String meaningId,
    required String mode,
    String? postId,
    int? expectedContentRevision,
    String? publicReason,
  });

  Future<void> setPostOutcome({
    required String postId,
    required String reviewStatus,
    String? resolutionNote,
    String? linkedEntryId,
    String? duplicateOfPostId,
  });

  Future<({int manifestVersion, int groupCount})> publishWordGroups({
    required int expectedManifestVersion,
    required int minCatalogueVersion,
    required List<DictionaryWordGroup> groups,
    List<String> retiredGroupIds = const [],
    bool allowEmptyManifest = false,
    String? note,
  });
}

/// Deterministic in-memory implementation of [DictionaryCommunityStore] for
/// fast widget and flow tests (supports offline mode simulation, stale config
/// detection, pagination, voting, locks, and moderator actions).
class InMemoryDictionaryCommunityStore implements DictionaryCommunityStore {
  InMemoryDictionaryCommunityStore({
    DictionaryCommunityConfig? config,
    List<DictionaryCommunityPost> posts = const [],
    Map<String, DictionaryCommunitySummary> summaries = const {},
    Map<String, List<DictionaryCommunityReply>> repliesByPostId = const {},
    Map<String, String> postAuthorsByPostId = const {},
    Map<String, String> replyAuthorsByReplyId = const {},
    List<DictionaryCommunityReport> reports = const [],
    Set<String> suspendedUids = const {},
    this.activeUid,
    this.activeDisplayName = 'Member',
    this.offline = false,
    this.cacheScope = 'in_memory_comm',
    this.wordGroupsManifest,
  }) : config = config ?? const DictionaryCommunityConfig(enabled: true),
       _suspendedUids = Set<String>.from(suspendedUids) {
    for (final post in posts) {
      _posts[post.postId] = post;
      final uid = postAuthorsByPostId[post.postId];
      if (uid != null && uid.isNotEmpty) {
        _postAuthors[post.postId] = uid;
        _recordActivity(
          uid,
          DictionaryMemberActivityItem(
            itemKey: 'post_${post.postId}',
            role: 'author',
            targetType: 'post',
            targetId: post.postId,
            meaningId: post.meaningId,
            groupId: post.groupId,
            kind: post.kind,
            visibility: post.visibility,
            reviewStatus: post.reviewStatus,
            resolutionNote: post.resolutionNote,
            linkedEntryId: post.linkedEntryId,
            incorporatedRevision: post.incorporatedRevision,
            duplicateOfPostId: post.duplicateOfPostId,
            contentRevision: post.contentRevision,
            contentLocked: post.contentLocked,
            creditConsent: post.creditConsent,
            updatedAtMs: post.updatedAtMs,
          ),
        );
      }
    }
    _summaries.addAll(summaries);
    for (final entry in repliesByPostId.entries) {
      _replies[entry.key] = List<DictionaryCommunityReply>.from(entry.value);
      for (final r in entry.value) {
        final uid = replyAuthorsByReplyId[r.replyId];
        if (uid != null && uid.isNotEmpty) {
          _replyAuthors[r.replyId] = uid;
          _recordActivity(
            uid,
            DictionaryMemberActivityItem(
              itemKey: DictionaryMemberActivityItem.replyActivityKey(
                entry.key,
                r.replyId,
              ),
              role: 'author',
              targetType: 'reply',
              targetId: r.replyId,
              postId: entry.key,
              meaningId: _posts[entry.key]?.meaningId,
              groupId: _posts[entry.key]?.groupId,
              kind: 'reply',
              visibility: r.visibility,
              updatedAtMs: r.updatedAtMs,
            ),
          );
        }
      }
    }
    for (final report in reports) {
      _reports[report.reportId] = report;
    }
  }

  @override
  final String cacheScope;

  DictionaryCommunityConfig config;
  bool offline;
  String? activeUid;
  String activeDisplayName;
  int nextClockMs = DateTime(2026, 12, 14, 12).millisecondsSinceEpoch;
  int _idSeq = 0;

  final Map<String, DictionaryCommunityPost> _posts = {};
  final Map<String, DictionaryCommunitySummary> _summaries = {};
  final Map<String, List<DictionaryCommunityReply>> _replies = {};
  final Map<String, String> _postAuthors = {};
  final Map<String, String> _replyAuthors = {};
  final Map<String, Set<String>> _votersByPost = {};
  final Map<String, Set<String>> _invalidatedVotersByPost = {};
  final Map<String, Map<String, DictionaryMemberActivityItem>> _activity = {};
  final Map<String, DictionaryCommunityReport> _reports = {};
  final Set<String> _suspendedUids;
  final Map<String, ({String fingerprint, String id})> _operations = {};
  final Set<String> invalidatedVotesShouldBeIncompleteOnce = {};
  bool configRecomputeShouldBeIncompleteOnce = false;
  DictionaryWordGroupsManifest? wordGroupsManifest;
  final StreamController<void> _changes = StreamController<void>.broadcast();

  void _notify() {
    if (!_changes.isClosed) {
      _changes.add(null);
    }
  }

  /// Disposes change broadcast streams created by this in-memory store.
  void dispose() {
    _changes.close();
  }

  /// Updates [config] and notifies live watchers immediately (for S2 tests).
  void setConfigForTesting(DictionaryCommunityConfig nextConfig) {
    config = nextConfig;
    _notify();
  }

  /// Updates [offline] and notifies live watchers immediately (for S2 tests).
  void setOfflineForTesting({required bool offline}) {
    this.offline = offline;
    _notify();
  }

  int _tick() => nextClockMs += 1000;

  String _uidOrThrow() {
    final uid = activeUid?.trim() ?? '';
    if (uid.isEmpty) {
      throw StateError('Sign in with a verified account first.');
    }
    return uid;
  }

  void _requireEnabledAndNotSuspended(String uid) {
    if (!config.enabled) {
      throw StateError('Community Dictionary participation is not enabled yet.');
    }
    if (_suspendedUids.contains(uid)) {
      throw StateError(
        'Your Dictionary community privileges are currently suspended.',
      );
    }
  }

  void _recordActivity(String uid, DictionaryMemberActivityItem item) {
    _activity.putIfAbsent(uid, () => {})[item.itemKey] = item;
  }

  void _recomputeSummary(String meaningId) {
    final existing = _summaries[meaningId];
    final override =
        existing?.primaryOverride ?? const DictionaryCommunityPrimaryOverride();
    final visibleDefs =
        _posts.values
            .where(
              (p) =>
                  p.meaningId == meaningId &&
                  p.kind == 'definition' &&
                  p.visibility == 'visible',
            )
            .toList();

    DictionaryCommunityPost? winner;
    var nextOverride = override;
    if (override.mode == 'pin_baseline') {
      winner = null;
    } else if (override.mode == 'pin_post') {
      final found = visibleDefs.where(
        (p) =>
            p.postId == override.postId &&
            (override.postContentRevision == null ||
                p.contentRevision == override.postContentRevision),
      );
      if (found.isNotEmpty) {
        winner = found.first;
      } else {
        winner = null;
        nextOverride = const DictionaryCommunityPrimaryOverride(
          mode: 'pin_baseline',
          publicReason:
              'Pinned definition was removed; showing HRC baseline until reviewed.',
        );
      }
    } else {
      final qualifying =
          visibleDefs
              .where((p) => p.helpfulCount >= config.minPrimaryVotes)
              .toList()
            ..sort((a, b) {
              final votes = b.helpfulCount.compareTo(a.helpfulCount);
              if (votes != 0) return votes;
              final time = a.createdAtMs.compareTo(b.createdAtMs);
              if (time != 0) return time;
              return a.postId.compareTo(b.postId);
            });
      winner = qualifying.isEmpty ? null : qualifying.first;
    }

    _summaries[meaningId] = DictionaryCommunitySummary(
      meaningId: meaningId,
      summaryRevision: (existing?.summaryRevision ?? 0) + 1,
      rankingConfigVersion: config.rankingConfigVersion,
      minPrimaryVotes: config.minPrimaryVotes,
      primaryOverride: nextOverride,
      activePrimaryPostId: winner?.postId,
      activePrimaryPostRevision: winner?.contentRevision,
      activePrimaryHelpfulCount: winner?.helpfulCount ?? 0,
      baselineRevisionConsidered: existing?.baselineRevisionConsidered ?? 0,
      updatedAtMs: _tick(),
    );
  }

  /// Sets summary explicitly (e.g., to simulate a stale `rankingConfigVersion`).
  void setRawSummaryForTesting(DictionaryCommunitySummary summary) {
    _summaries[summary.meaningId] = summary;
    _notify();
  }

  @override
  Future<DictionaryCommunityConfig> loadConfig() async {
    if (offline) {
      return const DictionaryCommunityConfig();
    }
    return config;
  }

  @override
  Stream<DictionaryCommunityConfig> watchConfig() =>
      Stream<DictionaryCommunityConfig>.multi((controller) {
        var active = true;
        StreamSubscription<void>? sub;
        Future<void> emit() async {
          try {
            final value = await loadConfig();
            if (active && !controller.isClosed) {
              controller.add(value);
            }
          } catch (_) {}
        }

        unawaited(emit());
        sub = _changes.stream.listen((_) => unawaited(emit()));
        controller.onCancel = () async {
          active = false;
          await sub?.cancel();
        };
      });

  @override
  Future<ResolvedPrimaryDefinition> loadPrimaryForMeaning(
    String meaningId, {
    DictionaryCommunityConfig? config,
  }) async {
    if (offline) {
      final cached = await DictionaryCommunityOfflineCache.readPrimary(
        cacheScope: cacheScope,
        meaningId: meaningId,
      );
      if (cached != null) return cached;
      return const ResolvedPrimaryDefinition(
        source: PrimaryDefinitionSource.baseline,
        isOfflineCached: true,
      );
    }

    final liveConfig = config ?? this.config;
    if (!liveConfig.enabled) {
      await DictionaryCommunityOfflineCache.clearPrimary(
        cacheScope: cacheScope,
        meaningId: meaningId,
      );
      return const ResolvedPrimaryDefinition(
        source: PrimaryDefinitionSource.baseline,
      );
    }
    final summary = _summaries[meaningId];
    if (summary == null) {
      await DictionaryCommunityOfflineCache.clearPrimary(
        cacheScope: cacheScope,
        meaningId: meaningId,
      );
      return const ResolvedPrimaryDefinition(
        source: PrimaryDefinitionSource.baseline,
      );
    }
    if (!summary.matchesConfig(liveConfig)) {
      await DictionaryCommunityOfflineCache.clearPrimary(
        cacheScope: cacheScope,
        meaningId: meaningId,
      );
      return ResolvedPrimaryDefinition(
        source: PrimaryDefinitionSource.baseline,
        summary: summary,
        staleConfigWarning: true,
      );
    }
    if (summary.primaryOverride.mode == 'pin_baseline') {
      await DictionaryCommunityOfflineCache.clearPrimary(
        cacheScope: cacheScope,
        meaningId: meaningId,
      );
      return ResolvedPrimaryDefinition(
        source: PrimaryDefinitionSource.adminPinnedBaseline,
        summary: summary,
        publicReason: summary.primaryOverride.publicReason,
      );
    }
    final activeId = summary.activePrimaryPostId;
    final post = activeId == null ? null : _posts[activeId];
    if (post == null ||
        !post.isVisible ||
        !post.isDefinition ||
        post.meaningId != meaningId ||
        post.contentRevision != summary.activePrimaryPostRevision) {
      await DictionaryCommunityOfflineCache.clearPrimary(
        cacheScope: cacheScope,
        meaningId: meaningId,
      );
      return ResolvedPrimaryDefinition(
        source: PrimaryDefinitionSource.baseline,
        summary: summary,
      );
    }

    await DictionaryCommunityOfflineCache.savePrimary(
      cacheScope: cacheScope,
      meaningId: meaningId,
      summary: summary,
      post: post,
      savedAtMs: _tick(),
    );
    return ResolvedPrimaryDefinition(
      source: summary.primaryOverride.mode == 'pin_post'
          ? PrimaryDefinitionSource.adminPinnedPost
          : PrimaryDefinitionSource.communityTop,
      post: post,
      summary: summary,
      publicReason: summary.primaryOverride.publicReason,
    );
  }

  @override
  Stream<ResolvedPrimaryDefinition> watchPrimaryForMeaning(String meaningId) =>
      Stream<ResolvedPrimaryDefinition>.multi((controller) {
        var active = true;
        var requestGen = 0;
        StreamSubscription<void>? sub;
        Future<void> emit() async {
          final gen = ++requestGen;
          try {
            final value = await loadPrimaryForMeaning(meaningId);
            if (active && !controller.isClosed && gen == requestGen) {
              controller.add(value);
            }
          } catch (_) {}
        }

        unawaited(emit());
        sub = _changes.stream.listen((_) => unawaited(emit()));
        controller.onCancel = () async {
          active = false;
          await sub?.cancel();
        };
      });

  @override
  Future<DictionaryCommunityPost?> loadPostById(String postId) async {
    final post = _posts[postId];
    return post;
  }

  @override
  Stream<int> watchPostsInvalidation({
    List<String> meaningIds = const [],
    String? groupId,
    String? targetScope,
    int watchLimit = 30,
  }) => Stream<int>.multi((controller) {
    var active = true;
    var seq = 0;
    final sub = _changes.stream.listen((_) {
      if (active && !controller.isClosed) {
        controller.add(++seq);
      }
    });
    controller.onCancel = () async {
      active = false;
      await sub.cancel();
    };
  });

  @override
  Future<DictionaryCommunityPostsPage> loadPosts({
    List<String> meaningIds = const [],
    String? groupId,
    String? targetScope,
    int pageSize = 10,
    Object? cursor,
  }) async {
    if (offline) {
      throw StateError('Offline');
    }
    final matching =
        _posts.values.where((p) {
          if (!p.isVisible) return false;
          if (targetScope != null) return p.targetScope == targetScope;
          final matchGroup =
              groupId != null && p.groupId == groupId && p.targetScope == 'group';
          final matchMeaning =
              meaningIds.isNotEmpty &&
              p.meaningId != null &&
              meaningIds.contains(p.meaningId);
          if (groupId != null || meaningIds.isNotEmpty) {
            return matchGroup || matchMeaning;
          }
          return true;
        }).toList()..sort((a, b) {
          final cmp = b.createdAtMs.compareTo(a.createdAtMs);
          return cmp != 0 ? cmp : b.postId.compareTo(a.postId);
        });

    final filteredAfterCursor = cursor is ({int createdAtMs, String postId})
        ? matching
              .where(
                (p) =>
                    p.createdAtMs < cursor.createdAtMs ||
                    (p.createdAtMs == cursor.createdAtMs &&
                        p.postId.compareTo(cursor.postId) < 0),
              )
              .toList()
        : matching;
    final hasMore = filteredAfterCursor.length > pageSize;
    final slice = hasMore
        ? filteredAfterCursor.sublist(0, pageSize)
        : filteredAfterCursor;
    return DictionaryCommunityPostsPage(
      items: slice,
      hasMore: hasMore,
      nextCursor: hasMore && slice.isNotEmpty
          ? (createdAtMs: slice.last.createdAtMs, postId: slice.last.postId)
          : null,
    );
  }

  @override
  Future<DictionaryCommunityRepliesPage> loadRepliesPage(
    String postId, {
    int pageSize = 25,
    Object? cursor,
  }) async {
    if (offline) throw StateError('Offline');
    final parent = _posts[postId];
    if (parent == null || !parent.isVisible) {
      return const DictionaryCommunityRepliesPage(items: [], hasMore: false);
    }
    final ordered =
        (_replies[postId] ?? const []).where((r) => r.isVisible).toList()
          ..sort((a, b) {
            final cmp = a.createdAtMs.compareTo(b.createdAtMs);
            return cmp != 0 ? cmp : a.replyId.compareTo(b.replyId);
          });
    final afterCursor = cursor is ({int createdAtMs, String replyId})
        ? ordered
              .where(
                (r) =>
                    r.createdAtMs > cursor.createdAtMs ||
                    (r.createdAtMs == cursor.createdAtMs &&
                        r.replyId.compareTo(cursor.replyId) > 0),
              )
              .toList()
        : ordered;
    final hasMore = afterCursor.length > pageSize;
    final slice = hasMore ? afterCursor.sublist(0, pageSize) : afterCursor;
    return DictionaryCommunityRepliesPage(
      items: slice,
      hasMore: hasMore,
      nextCursor: hasMore && slice.isNotEmpty
          ? (createdAtMs: slice.last.createdAtMs, replyId: slice.last.replyId)
          : null,
    );
  }

  @override
  Future<List<DictionaryCommunityReply>> loadReplies(String postId) async =>
      (await loadRepliesPage(postId, pageSize: 500)).items;

  @override
  Future<DictionaryMemberActivityPage> loadMyActivityPage(
    String uid, {
    int pageSize = 25,
    Object? cursor,
  }) async {
    final ordered = (_activity[uid] ?? const {}).values.toList()
      ..sort((a, b) {
        final cmp = b.updatedAtMs.compareTo(a.updatedAtMs);
        return cmp != 0 ? cmp : b.itemKey.compareTo(a.itemKey);
      });
    final afterCursor = cursor is ({int updatedAtMs, String itemKey})
        ? ordered
              .where(
                (item) =>
                    item.updatedAtMs < cursor.updatedAtMs ||
                    (item.updatedAtMs == cursor.updatedAtMs &&
                        item.itemKey.compareTo(cursor.itemKey) < 0),
              )
              .toList()
        : ordered;
    final hasMore = afterCursor.length > pageSize;
    final slice = hasMore ? afterCursor.sublist(0, pageSize) : afterCursor;
    return DictionaryMemberActivityPage(
      items: slice,
      hasMore: hasMore,
      nextCursor: hasMore && slice.isNotEmpty
          ? (
              updatedAtMs: slice.last.updatedAtMs,
              itemKey: slice.last.itemKey,
            )
          : null,
    );
  }

  @override
  Future<Map<String, DictionaryMemberActivityItem>> loadMyActivityByKeys(
    String uid,
    List<String> itemKeys,
  ) async {
    final byUid = _activity[uid] ?? const {};
    return {
      for (final key in itemKeys)
        if (byUid[key] case final found?) key: found,
    };
  }

  @override
  Future<List<DictionaryMemberActivityItem>> loadMyActivity(String uid) async =>
      (await loadMyActivityPage(uid, pageSize: 500)).items;

  @override
  Future<String> createPost({
    required String operationId,
    required String kind,
    required String targetScope,
    String? meaningId,
    String? groupId,
    String? proposedTerm,
    String definition = '',
    String explanation = '',
    String usage = '',
    String regionalUsage = '',
    List<String> examples = const [],
    List<String> synonyms = const [],
    List<String> sourceLinks = const [],
    String body = '',
    String? displayName,
    bool creditConsent = false,
    String? supersedesPostId,
  }) async {
    final uid = _uidOrThrow();
    _requireEnabledAndNotSuspended(uid);
    final fp = jsonEncode({
      'action': 'create_post',
      'kind': kind,
      'targetScope': targetScope,
      'meaningId': meaningId,
      'groupId': groupId,
      'proposedTerm': proposedTerm,
      'definition': definition,
      'body': body,
      'supersedesPostId': supersedesPostId,
    });
    final opKey = '${uid}_$operationId';
    if (_operations[opKey] case final prev?) {
      if (prev.fingerprint != fp) {
        throw StateError(
          'This operationId was already used for a different request.',
        );
      }
      return prev.id;
    }

    final cleanName = (displayName ?? activeDisplayName).trim();
    if (cleanName.isEmpty ||
        cleanName.contains('@') ||
        cleanName.toLowerCase() == 'guest' ||
        cleanName == uid) {
      throw StateError('Confirm a valid public display name.');
    }

    if (kind == 'definition' && meaningId != null) {
      final existingActive = _posts.values.where(
        (p) =>
            p.meaningId == meaningId &&
            p.kind == 'definition' &&
            p.visibility == 'visible' &&
            _postAuthors[p.postId] == uid,
      );
      if (existingActive.isNotEmpty) {
        final active = existingActive.first;
        if (supersedesPostId != active.postId) {
          throw StateError(
            'You already have an active alternative definition for this meaning.',
          );
        }
        _posts[active.postId] = active.copyWith(
          definition: '',
          explanation: '',
          body: '',
          authorDisplayName: '',
          visibility: 'removed',
          updatedAtMs: _tick(),
        );
      }
    }

    final now = _tick();
    final postId = 'cp_mem_${++_idSeq}';
    final conversationKey = switch (targetScope) {
      'meaning' => 'meaning:$meaningId',
      'group' => 'group:$groupId',
      _ => 'new_term:$postId',
    };
    final post = DictionaryCommunityPost(
      postId: postId,
      targetScope: targetScope,
      meaningId: meaningId,
      groupId: groupId,
      conversationKey: conversationKey,
      proposedTerm: proposedTerm,
      kind: kind,
      definition: definition.trim(),
      explanation: explanation.trim(),
      usage: usage.trim(),
      regionalUsage: regionalUsage.trim(),
      examples: examples,
      synonyms: synonyms,
      sourceLinks: sourceLinks,
      body: body.trim(),
      authorDisplayName: cleanName,
      creditConsent: creditConsent,
      supersedesPostId: supersedesPostId,
      createdAtMs: now,
      updatedAtMs: now,
    );
    _posts[postId] = post;
    _postAuthors[postId] = uid;
    _recordActivity(
      uid,
      DictionaryMemberActivityItem(
        itemKey: 'post_$postId',
        role: 'author',
        targetType: 'post',
        targetId: postId,
        meaningId: meaningId,
        groupId: groupId,
        kind: kind,
        creditConsent: creditConsent,
        updatedAtMs: now,
      ),
    );
    if (supersedesPostId != null && meaningId != null) {
      _recomputeSummary(meaningId);
    }
    _operations[opKey] = (fingerprint: fp, id: postId);
    _notify();
    return postId;
  }

  @override
  Future<int> editPost({
    required String postId,
    required int expectedContentRevision,
    String? proposedTerm,
    String definition = '',
    String explanation = '',
    String usage = '',
    String regionalUsage = '',
    List<String> examples = const [],
    List<String> synonyms = const [],
    List<String> sourceLinks = const [],
    String body = '',
  }) async {
    final uid = _uidOrThrow();
    _requireEnabledAndNotSuspended(uid);
    final post = _posts[postId];
    if (post == null || _postAuthors[postId] != uid) {
      throw StateError('Permission denied.');
    }
    if (post.contentLocked) {
      throw StateError('This definition is permanently locked after votes.');
    }
    if (post.contentRevision != expectedContentRevision) {
      throw StateError('Content revision changed.');
    }
    final nextRev = expectedContentRevision + 1;
    final now = _tick();
    _posts[postId] = post.copyWith(
      proposedTerm: proposedTerm,
      definition: definition.trim(),
      explanation: explanation.trim(),
      usage: usage.trim(),
      regionalUsage: regionalUsage.trim(),
      examples: examples,
      synonyms: synonyms,
      sourceLinks: sourceLinks,
      body: body.trim(),
      contentRevision: nextRev,
      updatedAtMs: now,
    );
    _notify();
    return nextRev;
  }

  @override
  Future<void> withdrawPost(String postId) async {
    final uid = _uidOrThrow();
    final post = _posts[postId];
    if (post == null || _postAuthors[postId] != uid) {
      throw StateError('Permission denied.');
    }
    final now = _tick();
    _posts[postId] = post.copyWith(
      definition: '',
      explanation: '',
      body: '',
      authorDisplayName: '',
      visibility: 'removed',
      updatedAtMs: now,
    );
    if (post.kind == 'definition' && post.meaningId != null) {
      _recomputeSummary(post.meaningId!);
    }
    _recordActivity(
      uid,
      DictionaryMemberActivityItem(
        itemKey: 'post_$postId',
        role: 'author',
        targetType: 'post',
        targetId: postId,
        meaningId: post.meaningId,
        groupId: post.groupId,
        kind: post.kind,
        visibility: 'removed',
        updatedAtMs: now,
      ),
    );
    _notify();
  }

  @override
  Future<void> updateCreditConsent({
    required String postId,
    required bool creditConsent,
  }) async {
    final uid = _uidOrThrow();
    final post = _posts[postId];
    if (post == null || _postAuthors[postId] != uid) {
      throw StateError('Permission denied.');
    }
    final now = _tick();
    _posts[postId] = post.copyWith(
      creditConsent: creditConsent,
      updatedAtMs: now,
    );
    final existing = _activity[uid]?['post_$postId'];
    if (existing != null) {
      _recordActivity(
        uid,
        DictionaryMemberActivityItem(
          itemKey: existing.itemKey,
          role: existing.role,
          targetType: existing.targetType,
          targetId: existing.targetId,
          meaningId: existing.meaningId,
          groupId: existing.groupId,
          kind: existing.kind,
          visibility: existing.visibility,
          reviewStatus: existing.reviewStatus,
          resolutionNote: existing.resolutionNote,
          contentRevision: existing.contentRevision,
          contentLocked: existing.contentLocked,
          creditConsent: creditConsent,
          updatedAtMs: now,
        ),
      );
    }
    _notify();
  }

  @override
  Future<String> createReply({
    required String operationId,
    required String postId,
    required String body,
    String? displayName,
  }) async {
    final uid = _uidOrThrow();
    _requireEnabledAndNotSuspended(uid);
    final parent = _posts[postId];
    if (parent == null || !parent.isVisible) {
      throw StateError('Parent post not visible.');
    }
    final opKey = '${uid}_$operationId';
    final fp = jsonEncode({'action': 'create_reply', 'postId': postId, 'body': body});
    if (_operations[opKey] case final prev?) {
      if (prev.fingerprint != fp) {
        throw StateError('operationId reused for different reply.');
      }
      return prev.id;
    }
    final now = _tick();
    final replyId = 'cr_mem_${++_idSeq}';
    final reply = DictionaryCommunityReply(
      replyId: replyId,
      postId: postId,
      body: body.trim(),
      authorDisplayName: (displayName ?? activeDisplayName).trim(),
      createdAtMs: now,
      updatedAtMs: now,
    );
    _replies.putIfAbsent(postId, () => []).add(reply);
    _replyAuthors[replyId] = uid;
    _recordActivity(
      uid,
      DictionaryMemberActivityItem(
        itemKey: DictionaryMemberActivityItem.replyActivityKey(
          postId,
          replyId,
        ),
        role: 'author',
        targetType: 'reply',
        targetId: replyId,
        postId: postId,
        meaningId: parent.meaningId,
        groupId: parent.groupId,
        kind: 'reply',
        updatedAtMs: now,
      ),
    );
    _posts[postId] = parent.copyWith(
      replyCount: parent.replyCount + 1,
      updatedAtMs: now,
    );
    _operations[opKey] = (fingerprint: fp, id: replyId);
    _notify();
    return replyId;
  }

  @override
  Future<void> withdrawReply({
    required String postId,
    required String replyId,
  }) async {
    final uid = _uidOrThrow();
    final list = _replies[postId];
    if (list == null) throw StateError('Reply not found.');
    final idx = list.indexWhere((r) => r.replyId == replyId);
    if (idx < 0 || _replyAuthors[replyId] != uid) {
      throw StateError('Permission denied.');
    }
    final now = _tick();
    list[idx] = DictionaryCommunityReply(
      replyId: replyId,
      postId: postId,
      body: '',
      authorDisplayName: '',
      visibility: 'removed',
      createdAtMs: list[idx].createdAtMs,
      updatedAtMs: now,
    );
    final parent = _posts[postId];
    if (parent != null) {
      _posts[postId] = parent.copyWith(
        replyCount: max(0, parent.replyCount - 1),
        updatedAtMs: now,
      );
    }
    _recordActivity(
      uid,
      DictionaryMemberActivityItem(
        itemKey: DictionaryMemberActivityItem.replyActivityKey(
          postId,
          replyId,
        ),
        role: 'author',
        targetType: 'reply',
        targetId: replyId,
        postId: postId,
        meaningId: parent?.meaningId,
        groupId: parent?.groupId,
        kind: 'reply',
        visibility: 'removed',
        updatedAtMs: now,
      ),
    );
    _notify();
  }

  @override
  Future<({int helpfulCount, bool contentLocked})> setHelpful({
    required String postId,
    required bool helpful,
    int? expectedContentRevision,
    String? displayName,
  }) async {
    final uid = _uidOrThrow();
    _requireEnabledAndNotSuspended(uid);
    final post = _posts[postId];
    if (post == null || !post.isVisible) {
      throw StateError('Post not visible.');
    }
    if (_postAuthors[postId] == uid) {
      throw StateError('Cannot mark your own contribution Helpful.');
    }
    if (helpful) {
      if (expectedContentRevision == null ||
          expectedContentRevision != post.contentRevision) {
        throw StateError('Content revision mismatch.');
      }
      if (_invalidatedVotersByPost[postId]?.contains(uid) ?? false) {
        throw StateError('Your vote was invalidated by moderation.');
      }
    }
    final voters = _votersByPost.putIfAbsent(postId, () => {});
    final currentlyActive = voters.contains(uid);
    if (currentlyActive == helpful) {
      return (helpfulCount: post.helpfulCount, contentLocked: post.contentLocked);
    }
    if (helpful) {
      voters.add(uid);
    } else {
      voters.remove(uid);
    }
    final nextCount = max(0, post.helpfulCount + (helpful ? 1 : -1));
    final nextLocked = post.contentLocked || (helpful && post.isDefinition);
    final now = _tick();
    _posts[postId] = post.copyWith(
      helpfulCount: nextCount,
      contentLocked: nextLocked,
      firstEndorsedAtMs: nextLocked ? (post.firstEndorsedAtMs ?? now) : null,
      updatedAtMs: now,
    );
    _recordActivity(
      uid,
      DictionaryMemberActivityItem(
        itemKey: 'vote_post_$postId',
        role: 'vote',
        targetType: 'post',
        targetId: postId,
        postId: postId,
        meaningId: post.meaningId,
        active: helpful,
        updatedAtMs: now,
      ),
    );
    if (post.isDefinition && post.meaningId != null) {
      _recomputeSummary(post.meaningId!);
    }
    _notify();
    return (helpfulCount: nextCount, contentLocked: nextLocked);
  }

  @override
  Future<String> reportContent({
    required String targetType,
    required String targetId,
    String? postId,
    required String reason,
    String details = '',
    String? displayName,
  }) async {
    _uidOrThrow();
    final resolvedPostId = targetType == 'post' ? targetId : (postId ?? '');
    final post = _posts[resolvedPostId];
    if (post == null) throw StateError('Post not found.');
    if (!config.enabled && !post.isVisible) {
      throw StateError('Not enabled.');
    }
    final now = _tick();
    final reportId = 'rep_mem_${++_idSeq}';
    _reports[reportId] = DictionaryCommunityReport(
      reportId: reportId,
      targetType: targetType,
      targetId: targetId,
      postId: resolvedPostId,
      meaningId: post.meaningId,
      reason: reason,
      details: details,
      reportedContentRevision: post.contentRevision,
      contentSnapshot: {
        'targetType': targetType,
        'definition': post.definition,
        'body': post.body,
        'proposedTerm': post.proposedTerm,
        'authorDisplayName': post.authorDisplayName,
      },
      retentionPolicy: 'retain_90d_after_resolution',
      status: 'open',
      createdAtMs: now,
      updatedAtMs: now,
      history: [
        DictionaryCommunityReportHistoryEvent(
          eventId: 'h_${++_idSeq}',
          event: 'created',
          status: 'open',
          reason: reason,
          reportedContentRevision: post.contentRevision,
          atMs: now,
        ),
      ],
    );
    _notify();
    return reportId;
  }

  @override
  Future<DictionaryCommunityReportsPage> loadReportsPage({
    String? status,
    int pageSize = 25,
    Object? cursor,
  }) async {
    final ordered =
        _reports.values
            .where(
              (r) => status == 'resolved'
                  ? r.status != 'open'
                  : (status == null || r.status == status),
            )
            .toList()
          ..sort((a, b) {
            final cmp = b.createdAtMs.compareTo(a.createdAtMs);
            return cmp != 0 ? cmp : b.reportId.compareTo(a.reportId);
          });
    final afterCursor = cursor is ({int createdAtMs, String reportId})
        ? ordered
              .where(
                (r) =>
                    r.createdAtMs < cursor.createdAtMs ||
                    (r.createdAtMs == cursor.createdAtMs &&
                        r.reportId.compareTo(cursor.reportId) < 0),
              )
              .toList()
        : ordered;
    final hasMore = afterCursor.length > pageSize;
    final slice = hasMore ? afterCursor.sublist(0, pageSize) : afterCursor;
    return DictionaryCommunityReportsPage(
      items: slice,
      hasMore: hasMore,
      nextCursor: hasMore && slice.isNotEmpty
          ? (createdAtMs: slice.last.createdAtMs, reportId: slice.last.reportId)
          : null,
    );
  }

  @override
  Future<List<DictionaryCommunityReport>> loadReports({String? status}) async =>
      (await loadReportsPage(status: status, pageSize: 500)).items;

  @override
  Future<List<DictionaryCommunityReportHistoryEvent>> loadReportHistory(
    String reportId,
  ) async => _reports[reportId]?.history ?? const [];

  @override
  Future<void> hidePost({
    required String postId,
    required String reason,
  }) async {
    final post = _posts[postId];
    if (post == null) throw StateError('Post not found.');
    _posts[postId] = post.copyWith(visibility: 'hidden', updatedAtMs: _tick());
    if (post.isDefinition && post.meaningId != null) {
      _recomputeSummary(post.meaningId!);
    }
    _notify();
  }

  @override
  Future<void> restorePost({
    required String postId,
    String reason = '',
  }) async {
    final post = _posts[postId];
    if (post == null || post.visibility == 'removed') {
      throw StateError('Cannot restore post.');
    }
    _posts[postId] = post.copyWith(visibility: 'visible', updatedAtMs: _tick());
    if (post.isDefinition && post.meaningId != null) {
      _recomputeSummary(post.meaningId!);
    }
    _notify();
  }

  @override
  Future<void> hideReply({
    required String postId,
    required String replyId,
    required String reason,
  }) async {
    final list = _replies[postId];
    if (list == null) throw StateError('Reply not found.');
    final idx = list.indexWhere((r) => r.replyId == replyId);
    if (idx < 0) throw StateError('Reply not found.');
    list[idx] = DictionaryCommunityReply(
      replyId: replyId,
      postId: postId,
      body: list[idx].body,
      authorDisplayName: list[idx].authorDisplayName,
      visibility: 'hidden',
      createdAtMs: list[idx].createdAtMs,
      updatedAtMs: _tick(),
    );
    _notify();
  }

  @override
  Future<void> restoreReply({
    required String postId,
    required String replyId,
    String reason = '',
  }) async {
    final list = _replies[postId];
    if (list == null) throw StateError('Reply not found.');
    final idx = list.indexWhere((r) => r.replyId == replyId);
    if (idx < 0 || list[idx].visibility == 'removed') {
      throw StateError('Cannot restore reply.');
    }
    list[idx] = DictionaryCommunityReply(
      replyId: replyId,
      postId: postId,
      body: list[idx].body,
      authorDisplayName: list[idx].authorDisplayName,
      createdAtMs: list[idx].createdAtMs,
      updatedAtMs: _tick(),
    );
    _notify();
  }

  @override
  Future<void> resolveReport({
    required String reportId,
    required String resolution,
    String note = '',
  }) async {
    final r = _reports[reportId];
    if (r == null) throw StateError('Report not found.');
    final now = _tick();
    _reports[reportId] = DictionaryCommunityReport(
      reportId: r.reportId,
      targetType: r.targetType,
      targetId: r.targetId,
      postId: r.postId,
      meaningId: r.meaningId,
      reason: r.reason,
      details: r.details,
      reportedContentRevision: r.reportedContentRevision,
      contentSnapshot: r.contentSnapshot,
      retentionPolicy: r.retentionPolicy,
      retainUntilMs: now + const Duration(days: 90).inMilliseconds,
      status: resolution,
      resolutionNote: note,
      createdAtMs: r.createdAtMs,
      updatedAtMs: now,
      history: [
        ...r.history,
        DictionaryCommunityReportHistoryEvent(
          eventId: 'h_${++_idSeq}',
          event: 'resolved',
          status: resolution,
          note: note,
          atMs: now,
        ),
      ],
    );
    _notify();
  }

  @override
  Future<DictionaryCommunityAuthorRef> getPostAuthorRef({
    required String targetType,
    required String targetId,
    String? postId,
  }) async {
    final resolvedPostId = targetType == 'post' ? targetId : (postId ?? '');
    final authorUid = targetType == 'post'
        ? (_postAuthors[resolvedPostId] ?? 'unknown_author')
        : (_replyAuthors[targetId] ?? 'unknown_author');
    final displayName = _posts[resolvedPostId]?.authorDisplayName ?? '';
    return DictionaryCommunityAuthorRef(
      targetType: targetType,
      targetId: targetId,
      postId: resolvedPostId,
      authorUid: authorUid,
      authorDisplayName: displayName,
      suspended: _suspendedUids.contains(authorUid),
    );
  }

  @override
  Future<void> suspendContributor({
    required String targetType,
    required String targetId,
    String? postId,
    required String reason,
  }) async {
    final ref = await getPostAuthorRef(
      targetType: targetType,
      targetId: targetId,
      postId: postId,
    );
    _suspendedUids.add(ref.authorUid);
    _notify();
  }

  @override
  Future<void> restoreContributor({
    required String uid,
    String reason = '',
  }) async {
    _suspendedUids.remove(uid);
    _notify();
  }

  @override
  Future<({
    String? uid,
    int invalidatedCount,
    List<String> affectedMeaningIds,
    bool incomplete,
  })>
  invalidateContributorVotes({
    String? uid,
    String? targetType,
    String? targetId,
    String? postId,
    required String reason,
    int limit = 25,
  }) async {
    var targetUid = uid ?? '';
    if (targetUid.isEmpty && targetType != null && targetId != null) {
      final ref = await getPostAuthorRef(
        targetType: targetType,
        targetId: targetId,
        postId: postId,
      );
      targetUid = ref.authorUid;
    }
    var count = 0;
    final affected = <String>{};
    for (final entry in _votersByPost.entries) {
      if (entry.value.remove(targetUid)) {
        _invalidatedVotersByPost
            .putIfAbsent(entry.key, () => {})
            .add(targetUid);
        final post = _posts[entry.key];
        if (post != null) {
          _posts[entry.key] = post.copyWith(
            helpfulCount: max(0, post.helpfulCount - 1),
            updatedAtMs: _tick(),
          );
          if (post.isDefinition && post.meaningId != null) {
            affected.add(post.meaningId!);
            _recomputeSummary(post.meaningId!);
          }
        }
        count++;
      }
    }
    final incomplete = invalidatedVotesShouldBeIncompleteOnce.remove(targetUid);
    _notify();
    return (
      uid: targetUid.isEmpty ? null : targetUid,
      invalidatedCount: count,
      affectedMeaningIds: affected.toList(),
      incomplete: incomplete,
    );
  }

  @override
  Future<DictionaryCommunitySummary?> loadSummary(String meaningId) async =>
      _summaries[meaningId];

  @override
  Future<DictionaryCommunityConfigUpdateResult> setCommunityConfig({
    required bool enabled,
    required int minPrimaryVotes,
    String reason = '',
  }) async {
    if (minPrimaryVotes < 5 || minPrimaryVotes > 50) {
      throw StateError('Minimum votes must be between 5 and 50.');
    }
    final thresholdChanged = config.minPrimaryVotes != minPrimaryVotes;
    config = DictionaryCommunityConfig(
      enabled: enabled,
      minPrimaryVotes: minPrimaryVotes,
      rankingConfigVersion: thresholdChanged
          ? config.rankingConfigVersion + 1
          : config.rankingConfigVersion,
    );
    var recomputed = 0;
    for (final mid in _summaries.keys.toList()) {
      _recomputeSummary(mid);
      recomputed += 1;
    }
    final isIncomplete = configRecomputeShouldBeIncompleteOnce;
    if (isIncomplete) {
      configRecomputeShouldBeIncompleteOnce = false;
    }
    _notify();
    return DictionaryCommunityConfigUpdateResult(
      config: config,
      recomputedCount: recomputed,
      incomplete: isIncomplete,
    );
  }

  @override
  Future<DictionaryCommunityConfigUpdateResult>
  recomputeCommunitySummaries() async {
    var recomputed = 0;
    for (final mid in _summaries.keys.toList()) {
      _recomputeSummary(mid);
      recomputed += 1;
    }
    final isIncomplete = configRecomputeShouldBeIncompleteOnce;
    if (isIncomplete) {
      configRecomputeShouldBeIncompleteOnce = false;
    }
    _notify();
    return DictionaryCommunityConfigUpdateResult(
      config: config,
      recomputedCount: recomputed,
      incomplete: isIncomplete,
    );
  }

  @override
  Future<void> setPrimaryOverride({
    required String meaningId,
    required String mode,
    String? postId,
    int? expectedContentRevision,
    String? publicReason,
  }) async {
    if (mode != 'auto' && mode != 'pin_baseline' && mode != 'pin_post') {
      throw StateError('Invalid override mode.');
    }
    if (mode != 'auto' && (publicReason == null || publicReason.trim().isEmpty)) {
      throw StateError('A public reason is required when pinning.');
    }
    if (mode == 'pin_post') {
      final post = postId == null ? null : _posts[postId];
      if (post == null ||
          !post.isVisible ||
          post.meaningId != meaningId ||
          (expectedContentRevision != null &&
              post.contentRevision != expectedContentRevision)) {
        throw StateError('Target definition cannot be pinned.');
      }
    }
    final existing = _summaries[meaningId];
    final nextOverride = DictionaryCommunityPrimaryOverride(
      mode: mode,
      postId: mode == 'pin_post' ? postId : null,
      postContentRevision: mode == 'pin_post' ? expectedContentRevision : null,
      publicReason: mode == 'auto' ? null : publicReason?.trim(),
    );
    _summaries[meaningId] = DictionaryCommunitySummary(
      meaningId: meaningId,
      summaryRevision: (existing?.summaryRevision ?? 0) + 1,
      rankingConfigVersion: config.rankingConfigVersion,
      minPrimaryVotes: config.minPrimaryVotes,
      primaryOverride: nextOverride,
      activePrimaryPostId: existing?.activePrimaryPostId,
      activePrimaryPostRevision: existing?.activePrimaryPostRevision,
      activePrimaryHelpfulCount: existing?.activePrimaryHelpfulCount ?? 0,
      updatedAtMs: _tick(),
    );
    _recomputeSummary(meaningId);
    _notify();
  }

  @override
  Future<void> setPostOutcome({
    required String postId,
    required String reviewStatus,
    String? resolutionNote,
    String? linkedEntryId,
    String? duplicateOfPostId,
  }) async {
    if (reviewStatus == 'incorporated' || reviewStatus == 'added_to_draft') {
      throw StateError(
        'Draft and incorporated outcomes are recorded atomically during editorial publication.',
      );
    }
    final post = _posts[postId];
    if (post == null) throw StateError('Post not found.');
    if (post.reviewStatus == 'incorporated' || post.incorporatedRevision != null) {
      throw StateError('Incorporated contributions are finalized.');
    }
    final now = _tick();
    _posts[postId] = DictionaryCommunityPost(
      postId: post.postId,
      targetScope: post.targetScope,
      meaningId: post.meaningId,
      groupId: post.groupId,
      conversationKey: post.conversationKey,
      proposedTerm: post.proposedTerm,
      kind: post.kind,
      visibility: post.visibility,
      definition: post.definition,
      explanation: post.explanation,
      usage: post.usage,
      regionalUsage: post.regionalUsage,
      examples: post.examples,
      synonyms: post.synonyms,
      sourceLinks: post.sourceLinks,
      body: post.body,
      authorDisplayName: post.authorDisplayName,
      creditConsent: post.creditConsent,
      supersedesPostId: post.supersedesPostId,
      helpfulCount: post.helpfulCount,
      replyCount: post.replyCount,
      contentLocked: post.contentLocked,
      firstEndorsedAtMs: post.firstEndorsedAtMs,
      contentRevision: post.contentRevision,
      reviewStatus: reviewStatus,
      resolutionNote: resolutionNote?.trim(),
      linkedEntryId: linkedEntryId ?? post.meaningId,
      duplicateOfPostId: reviewStatus == 'duplicate' ? duplicateOfPostId : null,
      createdAtMs: post.createdAtMs,
      updatedAtMs: now,
    );
    final authorUid = _postAuthors[postId];
    if (authorUid != null) {
      final existing = _activity[authorUid]?['post_$postId'];
      _recordActivity(
        authorUid,
        DictionaryMemberActivityItem(
          itemKey: 'post_$postId',
          role: 'author',
          targetType: 'post',
          targetId: postId,
          meaningId: post.meaningId,
          groupId: post.groupId,
          kind: post.kind,
          visibility: post.visibility,
          reviewStatus: reviewStatus,
          resolutionNote: resolutionNote?.trim(),
          linkedEntryId: linkedEntryId ?? post.meaningId,
          duplicateOfPostId:
              reviewStatus == 'duplicate' ? duplicateOfPostId : null,
          contentRevision: post.contentRevision,
          contentLocked: post.contentLocked,
          creditConsent: existing?.creditConsent ?? post.creditConsent,
          updatedAtMs: now,
        ),
      );
    }
    _notify();
  }

  @override
  Future<({int manifestVersion, int groupCount})> publishWordGroups({
    required int expectedManifestVersion,
    required int minCatalogueVersion,
    required List<DictionaryWordGroup> groups,
    List<String> retiredGroupIds = const [],
    bool allowEmptyManifest = false,
    String? note,
  }) async {
    final currentVersion = wordGroupsManifest?.manifestVersion ?? 0;
    if (expectedManifestVersion != currentVersion) {
      throw StateError(
        'Word groups manifest changed (expected $expectedManifestVersion, current $currentVersion).',
      );
    }
    if (groups.isEmpty && !allowEmptyManifest) {
      throw StateError('Confirm allowEmptyManifest before publishing zero groups.');
    }
    final nextVersion = currentVersion + 1;
    wordGroupsManifest = DictionaryWordGroupsManifest(
      schemaVersion: kDictionaryWordGroupsSchemaVersion,
      manifestVersion: nextVersion,
      minCatalogueVersion: minCatalogueVersion,
      groups: groups,
      updatedAtMs: _tick(),
    );
    _notify();
    return (manifestVersion: nextVersion, groupCount: groups.length);
  }
}

List<String> _stringList(dynamic raw) =>
    (raw as List<dynamic>? ?? const []).whereType<String>().toList();

int _parseTimestampMs(dynamic value) {
  if (value == null) return 0;
  if (value is num) return value.toInt();
  if (value is DateTime) return value.millisecondsSinceEpoch;
  if (value is String) return DateTime.tryParse(value)?.millisecondsSinceEpoch ?? 0;
  try {
    return ((value as dynamic).toDate() as DateTime).millisecondsSinceEpoch;
  } catch (_) {
    return 0;
  }
}

/// Generates a random retry-safe client `operationId`.
String newCommunityOperationId([String prefix = 'op']) {
  final random = Random.secure();
  final hex = List.generate(
    12,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  return '${prefix}_$hex';
}
