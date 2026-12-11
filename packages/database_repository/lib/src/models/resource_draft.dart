// ignore_for_file: public_member_api_docs, sort_constructors_first
import 'package:cloud_firestore/cloud_firestore.dart';

/// Private text-only working copy. Its owner is not public article authorship.
class ResourceDraft {
  const ResourceDraft({
    required this.draftId,
    required this.draftOwnerUid,
    this.title = '',
    this.summary = '',
    this.content = r'[{"insert":"\n"}]',
    this.draftRevision = 1,
    this.skillTreeIds = const [],
    this.linkedResourceId,
    this.baseArticleRevision = 0,
    this.baseSkillTreeIds = const [],
    this.skillTreeIdsDirty = false,
    this.status = 'editing',
    this.publishedResourceId,
    this.lastPublishOperationId,
    this.createdAt,
    this.updatedAt,
  });
  final String draftId;
  final String draftOwnerUid;
  final String title;
  final String summary;
  final String content;
  final int draftRevision;
  final List<String> skillTreeIds;
  final String? linkedResourceId;
  final int baseArticleRevision;
  final List<String> baseSkillTreeIds;
  final bool skillTreeIdsDirty;
  final String status;
  final String? publishedResourceId;
  final String? lastPublishOperationId;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  static const contentFormat = 'quill_delta_v1';
  static const contentSchemaVersion = 1;

  ResourceDraft copyWith({
    String? title,
    String? summary,
    String? content,
    int? draftRevision,
    List<String>? skillTreeIds,
    bool? skillTreeIdsDirty,
  }) => ResourceDraft(
    draftId: draftId,
    draftOwnerUid: draftOwnerUid,
    title: title ?? this.title,
    summary: summary ?? this.summary,
    content: content ?? this.content,
    draftRevision: draftRevision ?? this.draftRevision,
    skillTreeIds: skillTreeIds ?? this.skillTreeIds,
    linkedResourceId: linkedResourceId,
    baseArticleRevision: baseArticleRevision,
    baseSkillTreeIds: baseSkillTreeIds,
    skillTreeIdsDirty: skillTreeIdsDirty ?? this.skillTreeIdsDirty,
    status: status,
    publishedResourceId: publishedResourceId,
    lastPublishOperationId: lastPublishOperationId,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  Map<String, Object?> toMap() => {
    'draftOwnerUid': draftOwnerUid,
    'title': title,
    'summary': summary,
    'content': content,
    'contentFormat': contentFormat,
    'contentSchemaVersion': contentSchemaVersion,
    'draftRevision': draftRevision,
    'skillTreeIds': skillTreeIds,
    'linkedResourceId': linkedResourceId,
    'baseArticleRevision': baseArticleRevision,
    'baseSkillTreeIds': baseSkillTreeIds,
    'skillTreeIdsDirty': skillTreeIdsDirty,
    'status': status,
  };

  factory ResourceDraft.fromMap(String id, Map<String, dynamic> data) {
    DateTime? date(dynamic v) => v is Timestamp ? v.toDate() : v as DateTime?;
    return ResourceDraft(
      draftId: id,
      draftOwnerUid: data['draftOwnerUid'] as String,
      title: data['title'] as String,
      summary: data['summary'] as String,
      content: data['content'] as String,
      draftRevision: data['draftRevision'] as int,
      skillTreeIds: List<String>.from(data['skillTreeIds'] as List),
      linkedResourceId: data['linkedResourceId'] as String?,
      baseArticleRevision: data['baseArticleRevision'] as int? ?? 0,
      baseSkillTreeIds: List<String>.from(
        data['baseSkillTreeIds'] as List? ?? [],
      ),
      skillTreeIdsDirty: data['skillTreeIdsDirty'] == true,
      status: data['status'] as String,
      publishedResourceId: data['publishedResourceId'] as String?,
      lastPublishOperationId: data['lastPublishOperationId'] as String?,
      createdAt: date(data['createdAt']),
      updatedAt: date(data['updatedAt']),
    );
  }
}
