import 'package:database_repository/src/models/article_image.dart';
// ignore: lines_longer_than_80_chars
// ignore_for_file: public_member_api_docs, sort_constructors_first, no_leading_underscores_for_local_identifiers

import 'package:database_repository/src/models/base_list_item.dart';
import 'package:database_repository/src/models/comment.dart';

/// What kind of resource this is. Optional for legacy docs without `type`.
enum ResourceType { link, video, pdf, article, other, externalArticle }

/// Publication state (useful if you add moderation).
enum ResourceStatus { pending, published, rejected }

/// Model of a Resource
class Resource {
  Resource({
    this.id,
    this.url,
    this.name,
    this.type,
    List<String>? tags,
    this.rating,
    this.status,
    this.content,
    this.coverImage,
    this.articleImages = const [],
    this.videoId,
    this.videoStartSeconds,
    this.lastEditByUid,
    this.publishedAt,
    this.lastPublishOperationId,
    this.articleRevision,
    this.contentSchemaVersion,
    this.contentFormat,
    List<Comment>? comments,
    this.authorId,
    this.authorUid,
    this.createdAt,
    this.thumbnail,
    this.lastEditBy,
    this.authorName,
    this.authorPhoto,
    this.description,
    this.lastEditDate,
    this.coverImageUrl,
    this.sourceName,
    this.blocksEmbedding = false,
    List<BaseListItem>? usersWhoRated,
    this.numberOfRates,
    List<String>? skillTreeIds,
  }) : tags = tags?.toList(),
       comments = comments?.toList(),
       usersWhoRated = usersWhoRated?.toList(),
       skillTreeIds = (skillTreeIds ?? const <String>[]).toList();

  /// Id of the resource (doc id). Keep required so repo can `.doc(id)`.
  final String? id;

  /// Url of the resource (for link/video/pdf)
  final String? url;

  /// Optional publisher / website name for external links.
  final String? sourceName;

  /// Whether the publisher requires links to open outside a web frame.
  final bool blocksEmbedding;

  /// Name/title of the resource
  final String? name;

  /// Rating (legacy aggregate)
  int? rating;

  /// Number of users who rated this resource (legacy aggregate)
  int? numberOfRates;

  /// Thumbnail url of the resource
  final String? thumbnail;

  /// User who last edited the resource (uid or display name)
  final String? lastEditBy;

  /// Description/summary
  final String? description;

  /// List of skillTreeIds that this resource is part of
  List<String> skillTreeIds;

  /// Date of the last edit
  final DateTime? lastEditDate;

  /// List of Comments for this resource
  List<Comment>? comments;

  /// List of users who rated this resource
  List<BaseListItem>? usersWhoRated;

  // -------- New/optional fields (articles & moderation) --------

  /// Resource type (link/pdf/video/article/other)
  final ResourceType? type;

  /// Publication status (pending/published/rejected)
  final ResourceStatus? status;

  /// Article body (markdown/plain). Only for `type == article`.
  final String? content;
  final ArticleImage? coverImage;
  final List<ArticleImage> articleImages;
  final String? videoId;
  final int? videoStartSeconds;
  final String? lastEditByUid;
  final DateTime? publishedAt;
  final String? lastPublishOperationId;
  final int? articleRevision;
  final int? contentSchemaVersion;
  final String? contentFormat;

  /// Optional cover image for articles/resources
  final String? coverImageUrl;

  /// Author info
  final String? authorId;
  final String? authorUid;
  final String? authorName;
  final String? authorPhoto;

  static const String defaultPublicContributorLabel = 'Community contributor';

  static final RegExp _emailPattern = RegExp(r'\S+@\S+\.\S+');

  /// Returns `true` when [raw] looks like an email address so private
  /// emails are never rendered or copied into public contributor labels.
  static bool looksLikeEmail(String? raw) {
    final trimmed = raw?.trim() ?? '';
    return trimmed.isNotEmpty && _emailPattern.hasMatch(trimmed);
  }

  /// Returns a trimmed public contributor name or `null` when [raw] is blank,
  /// resembles an email address, or holds an internal deletion marker.
  static String? sanitizePublicContributorName(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty ||
        looksLikeEmail(trimmed) ||
        trimmed.startsWith('deleted_')) {
      return null;
    }
    return trimmed;
  }

  /// Safe public contributor attribution label for resource cards and details.
  ///
  /// Prefers [authorName], falls back to a non-email [lastEditBy] (unless it
  /// matches internal [authorUid]), and otherwise returns
  /// [defaultPublicContributorLabel].
  String get publicContributorLabel {
    final safeAuthor = sanitizePublicContributorName(authorName);
    if (safeAuthor != null) return safeAuthor;
    final safeEditor = sanitizePublicContributorName(lastEditBy);
    final trimmedUid = authorUid?.trim() ?? '';
    if (safeEditor != null &&
        (trimmedUid.isEmpty || safeEditor != trimmedUid)) {
      return safeEditor;
    }
    return defaultPublicContributorLabel;
  }

  /// Created/updated timestamps (prefer these over `lastEditDate`)
  final DateTime? createdAt;

  /// Simple tags for filtering
  final List<String>? tags;

  // ------------------ Map/JSON helpers (no sealed types) ------------------

  /// Converts this [Resource] to a backend-neutral map.
  Map<String, Object?> toMap() {
    return {
      // Keep 'id' for backward-compat with docs that stored it.
      'id': id,
      if (url != null) 'url': url,
      if (name != null) 'name': name,
      if (rating != null) 'rating': rating,
      if (type != null) 'type': type!.name,
      if (content != null) 'content': content,
      if (lastEditByUid != null) 'lastEditByUid': lastEditByUid,
      if (publishedAt != null) 'publishedAt': publishedAt!.toIso8601String(),
      if (lastPublishOperationId != null)
        'lastPublishOperationId': lastPublishOperationId,
      if (articleRevision != null) 'articleRevision': articleRevision,
      if (contentSchemaVersion != null)
        'contentSchemaVersion': contentSchemaVersion,
      if (contentFormat != null) 'contentFormat': contentFormat,
      if (status != null) 'status': status!.name,
      if (authorId != null) 'authorId': authorId,
      if (authorUid != null && authorUid!.isNotEmpty) 'authorUid': authorUid,
      if (thumbnail != null) 'thumbnail': thumbnail,
      if (lastEditBy != null) 'lastEditBy': lastEditBy,
      if (authorName != null) 'authorName': authorName,
      if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
      if (tags != null) 'tags': List<String>.from(tags!),
      if (authorPhoto != null) 'authorPhoto': authorPhoto,
      if (description != null) 'description': description,
      if (numberOfRates != null) 'numberOfRates': numberOfRates,
      if (coverImageUrl != null) 'coverImageUrl': coverImageUrl,
      if (coverImage != null) 'coverImage': coverImage!.toMap(),
      if (articleImages.isNotEmpty)
        'articleImages': articleImages.map((i) => i.toMap()).toList(),
      if (videoId != null) 'videoId': videoId,
      if (videoStartSeconds != null) 'videoStartSeconds': videoStartSeconds,
      if (sourceName != null && sourceName!.isNotEmpty)
        'sourceName': sourceName,
      'skillTreeIds': List<String>.from(skillTreeIds),
      'blocksEmbedding': blocksEmbedding,
      if (lastEditDate != null) 'lastEditDate': lastEditDate!.toIso8601String(),
      if (usersWhoRated != null)
        'usersWhoRated': List<dynamic>.from(
          usersWhoRated!.map((e) => e.toMap()),
        ),
      if (comments != null)
        'comments': List<dynamic>.from(comments!.map((c) => c.toMap())),
    };
  }

  /// Parse from a plain map (works for JSON, local cache, tests).
  factory Resource.fromMap(Map<String, dynamic> data, {String? idFromDoc}) {
    DateTime? _asDate(dynamic v) {
      if (v == null) return null;
      if (v is DateTime) return v;
      if (v is String) return DateTime.tryParse(v);
      if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
      return null;
    }

    int? _asInt(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      return int.tryParse('$v');
    }

    List<String> _asStringList(dynamic v) {
      if (v is List) {
        return v
            .map((e) => e is String ? e : (e?.toString() ?? ''))
            .where((e) => e.isNotEmpty)
            .toList();
      }
      return const <String>[];
    }

    ResourceType? _typeFrom(dynamic v) {
      switch ((v as String?)?.toLowerCase()) {
        case 'link':
          return ResourceType.link;
        case 'video':
          return ResourceType.video;
        case 'pdf':
          return ResourceType.pdf;
        case 'article':
          return ResourceType.article;
        case 'externalarticle':
          return ResourceType.externalArticle;
        case 'other':
          return ResourceType.other;
        default:
          return null;
      }
    }

    ResourceStatus? _statusFrom(dynamic v) {
      switch ((v as String?)?.toLowerCase()) {
        case 'pending':
          return ResourceStatus.pending;
        case 'published':
          return ResourceStatus.published;
        case 'rejected':
          return ResourceStatus.rejected;
        default:
          return null;
      }
    }

    final id = (data['id'] as String?) ?? idFromDoc ?? '';
    return Resource(
      id: id,
      url: data['url'] as String?,
      name: data['name'] as String?,
      rating: _asInt(data['rating']),
      type: _typeFrom(data['type']),
      tags: _asStringList(data['tags']),
      status: _statusFrom(data['status']),
      content: data['content'] as String?,
      coverImage: data['coverImage'] is Map
          ? ArticleImage.fromMap(
              Map<String, dynamic>.from(data['coverImage'] as Map),
            )
          : null,
      articleImages: ArticleImage.parseList(data['articleImages']),
      videoId: data['videoId'] as String?,
      videoStartSeconds: (data['videoStartSeconds'] as num?)?.toInt(),
      lastEditByUid: data['lastEditByUid'] as String?,
      publishedAt: _asDate(data['publishedAt']),
      lastPublishOperationId: data['lastPublishOperationId'] as String?,
      articleRevision: _asInt(data['articleRevision']),
      contentSchemaVersion: _asInt(data['contentSchemaVersion']),
      contentFormat: data['contentFormat'] as String?,
      authorId: data['authorId'] as String?,
      authorUid: (data['authorUid'] as String?)?.trim().isNotEmpty ?? false
          ? (data['authorUid'] as String).trim()
          : null,
      createdAt: _asDate(data['createdAt']),
      thumbnail: data['thumbnail'] as String?,
      lastEditBy: data['lastEditBy'] as String?,
      authorName: data['authorName'] as String?,
      description: data['description'] as String?,
      lastEditDate: _asDate(data['lastEditDate']),
      authorPhoto: data['authorPhoto'] as String?,
      numberOfRates: _asInt(data['numberOfRates']),
      coverImageUrl: data['coverImageUrl'] as String?,
      sourceName: (data['sourceName'] as String?)?.trim().isNotEmpty ?? false
          ? (data['sourceName'] as String).trim()
          : null,
      skillTreeIds: _asStringList(data['skillTreeIds']),
      blocksEmbedding: data['blocksEmbedding'] == true,
      comments: data['comments'] == null
          ? null
          : _convertComments(data['comments'] as List),
      usersWhoRated: data['usersWhoRated'] == null
          ? null
          : _convertUsersWhoRated(data['usersWhoRated'] as List),
    );
  }

  Map<String, Object?> toJson() => toMap();

  factory Resource.fromJson(Map<String, dynamic> json) =>
      Resource.fromMap(json, idFromDoc: json['id'] as String?);

  // ------------------ Copy & conveniences ------------------

  Resource copyWith({
    String? id,
    String? url,
    int? rating,
    String? name,
    String? content,
    Object? coverImage = _unsetArticleMedia,
    List<ArticleImage>? articleImages,
    Object? videoId = _unsetArticleMedia,
    Object? videoStartSeconds = _unsetArticleMedia,
    String? lastEditByUid,
    DateTime? publishedAt,
    String? lastPublishOperationId,
    int? articleRevision,
    int? contentSchemaVersion,
    String? contentFormat,
    String? authorId,
    String? authorUid,
    String? thumbnail,
    bool clearThumbnail = false,
    int? numberOfRates,
    String? lastEditBy,
    ResourceType? type,
    String? authorName,
    List<String>? tags,
    String? authorPhoto,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? description,
    String? coverImageUrl,
    String? sourceName,
    ResourceStatus? status,
    DateTime? lastEditDate,
    List<Comment>? comments,
    List<String>? skillTreeIds,
    bool? blocksEmbedding,
    List<BaseListItem>? usersWhoRated,
  }) {
    return Resource(
      id: id ?? this.id,
      url: url ?? this.url,
      name: name ?? this.name,
      type: type ?? this.type,
      tags: tags ?? this.tags,
      rating: rating ?? this.rating,
      status: status ?? this.status,
      content: content ?? this.content,
      coverImage: identical(coverImage, _unsetArticleMedia)
          ? this.coverImage
          : coverImage as ArticleImage?,
      articleImages: articleImages ?? this.articleImages,
      videoId: identical(videoId, _unsetArticleMedia)
          ? this.videoId
          : videoId as String?,
      videoStartSeconds: identical(videoStartSeconds, _unsetArticleMedia)
          ? this.videoStartSeconds
          : videoStartSeconds as int?,
      lastEditByUid: lastEditByUid ?? this.lastEditByUid,
      publishedAt: publishedAt ?? this.publishedAt,
      lastPublishOperationId:
          lastPublishOperationId ?? this.lastPublishOperationId,
      articleRevision: articleRevision ?? this.articleRevision,
      contentSchemaVersion: contentSchemaVersion ?? this.contentSchemaVersion,
      contentFormat: contentFormat ?? this.contentFormat,
      comments: comments ?? this.comments,
      authorId: authorId ?? this.authorId,
      authorUid: authorUid ?? this.authorUid,
      thumbnail: clearThumbnail ? null : (thumbnail ?? this.thumbnail),
      createdAt: createdAt ?? this.createdAt,
      lastEditBy: lastEditBy ?? this.lastEditBy,
      authorName: authorName ?? this.authorName,
      description: description ?? this.description,
      authorPhoto: authorPhoto ?? this.authorPhoto,
      skillTreeIds: skillTreeIds ?? this.skillTreeIds,
      blocksEmbedding: blocksEmbedding ?? this.blocksEmbedding,
      lastEditDate: lastEditDate ?? this.lastEditDate,
      usersWhoRated: usersWhoRated ?? this.usersWhoRated,
      coverImageUrl: coverImageUrl ?? this.coverImageUrl,
      sourceName: sourceName ?? this.sourceName,
      numberOfRates: numberOfRates ?? this.numberOfRates,
    );
  }

  bool get isArticle => type == ResourceType.article;
  bool get isPublished => status == ResourceStatus.published;
}

// ------------------ Helpers ------------------

List<BaseListItem> _convertUsersWhoRated(List<dynamic>? itemMap) {
  final out = <BaseListItem>[];
  if (itemMap != null) {
    for (final item in itemMap) {
      if (item is Map<String, dynamic>) {
        out.add(BaseListItem.fromMap(item));
      } else if (item is Map) {
        out.add(BaseListItem.fromMap(Map<String, dynamic>.from(item)));
      }
    }
  }
  return out;
}

List<Comment> _convertComments(List<dynamic>? itemMap) {
  final out = <Comment>[];
  if (itemMap != null) {
    for (final item in itemMap) {
      if (item is Map<String, dynamic>) {
        out.add(Comment.fromMap(item));
      } else if (item is Map) {
        out.add(Comment.fromMap(Map<String, dynamic>.from(item)));
      }
    }
  }
  return out;
}

const _unsetArticleMedia = Object();
