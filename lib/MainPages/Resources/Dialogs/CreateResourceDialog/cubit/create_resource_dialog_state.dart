// ignore_for_file: constant_identifier_names

part of 'create_resource_dialog_cubit.dart';

enum UrlFetchedStatus { initial, fetching, manual, fetched, error }

enum ResourceSubmitStatus { initial, submitting, success, error }

enum SkillsCatalogStatus { initial, loading, loaded, error }

enum DifficultyFilter { All, Introductory, Intermediate, Advanced }

enum CategoryFilter { All, In_Hand, Husbandry, Mounted, Other }

enum ResourceInputType { link, pdf }

class CreateResourceDialogState extends Equatable {
  const CreateResourceDialogState({
    this.resource,
    this.title = '',
    this.error = '',
    this.usersProfile,
    this.imageUrl = '',
    this.sourceName = '',
    this.canonicalUrl = '',
    this.metadataStatusMessage = '',
    this.canRetryMetadata = false,
    this.resourceSkills,
    this.isEdit = false,
    this.filteredSkills,
    this.isError = false,
    this.description = '',
    this.recommendation = '',
    this.linkType = ResourceType.link,
    this.skills = const [],
    this.suggestedSkills = const [],
    this.v2SkillsById = const {},
    this.skillsStatus = SkillsCatalogStatus.initial,
    this.skillsError = '',
    this.skillSearchQuery = '',
    this.skillSubjectFilter,
    this.url = const Url.pure(),
    this.status = FormStatus.initial,
    this.categoryFilter = CategoryFilter.All,
    this.difficultyFilter = DifficultyFilter.All,
    this.urlFetchedStatus = UrlFetchedStatus.initial,
    this.submitStatus = ResourceSubmitStatus.initial,
    this.inputType = ResourceInputType.link,
    // PDF fields
    this.pdfName,
    this.pdfBytes,
    this.pdfPicking = false,
    this.pdfUploading = false,
    this.pdfUploadProgress = 0.0,
  });

  final Url url;
  final bool isEdit;
  final String error;
  final bool isError;
  final String title;
  final String imageUrl;
  final String sourceName;
  final String canonicalUrl;
  final String metadataStatusMessage;
  final bool canRetryMetadata;
  final Resource? resource;
  final FormStatus status;
  final String description;
  final String recommendation;
  final ResourceType linkType;

  final List<Skill?> skills;
  final List<Skill> suggestedSkills;
  final Map<String, CurriculumSkill> v2SkillsById;
  final SkillsCatalogStatus skillsStatus;
  final String skillsError;
  final String skillSearchQuery;
  final SkillSubject? skillSubjectFilter;
  final RiderProfile? usersProfile;

  final List<Skill?>? filteredSkills;
  final CategoryFilter categoryFilter;
  final List<Skill?>? resourceSkills;
  final ResourceSubmitStatus submitStatus;
  final UrlFetchedStatus urlFetchedStatus;
  final DifficultyFilter difficultyFilter;

  // Input type
  final ResourceInputType inputType;

  // PDF
  final String? pdfName;
  final Uint8List? pdfBytes;
  final bool pdfPicking;
  final bool pdfUploading;
  final double pdfUploadProgress;

  CreateResourceDialogState copyWith({
    Url? url,
    bool? isEdit,
    String? title,
    String? error,
    bool? isError,
    String? imageUrl,
    String? sourceName,
    String? canonicalUrl,
    String? metadataStatusMessage,
    bool? canRetryMetadata,
    Resource? resource,
    FormStatus? status,
    String? description,
    String? recommendation,
    ResourceType? linkType,
    List<Skill?>? skills,
    List<Skill>? suggestedSkills,
    Map<String, CurriculumSkill>? v2SkillsById,
    SkillsCatalogStatus? skillsStatus,
    String? skillsError,
    String? skillSearchQuery,
    SkillSubject? skillSubjectFilter,
    bool clearSkillSubjectFilter = false,
    RiderProfile? usersProfile,
    List<Skill?>? filteredSkills,
    List<Skill?>? resourceSkills,
    CategoryFilter? categoryFilter,
    DifficultyFilter? difficultyFilter,
    UrlFetchedStatus? urlFetchedStatus,
    ResourceSubmitStatus? submitStatus,
    ResourceInputType? inputType,
    // PDF
    String? pdfName,
    Uint8List? pdfBytes,
    bool clearPdf = false,
    bool? pdfPicking,
    bool? pdfUploading,
    double? pdfUploadProgress,
  }) {
    return CreateResourceDialogState(
      url: url ?? this.url,
      error: error ?? this.error,
      title: title ?? this.title,
      isEdit: isEdit ?? this.isEdit,
      skills: skills ?? this.skills,
      suggestedSkills: suggestedSkills ?? this.suggestedSkills,
      v2SkillsById: v2SkillsById ?? this.v2SkillsById,
      skillsStatus: skillsStatus ?? this.skillsStatus,
      skillsError: skillsError ?? this.skillsError,
      skillSearchQuery: skillSearchQuery ?? this.skillSearchQuery,
      skillSubjectFilter: clearSkillSubjectFilter
          ? null
          : skillSubjectFilter ?? this.skillSubjectFilter,
      status: status ?? this.status,
      isError: isError ?? this.isError,
      resource: resource ?? this.resource,
      imageUrl: imageUrl ?? this.imageUrl,
      sourceName: sourceName ?? this.sourceName,
      canonicalUrl: canonicalUrl ?? this.canonicalUrl,
      metadataStatusMessage:
          metadataStatusMessage ?? this.metadataStatusMessage,
      canRetryMetadata: canRetryMetadata ?? this.canRetryMetadata,
      description: description ?? this.description,
      recommendation: recommendation ?? this.recommendation,
      linkType: linkType ?? this.linkType,
      usersProfile: usersProfile ?? this.usersProfile,
      submitStatus: submitStatus ?? this.submitStatus,
      filteredSkills: filteredSkills ?? this.filteredSkills,
      resourceSkills: resourceSkills ?? this.resourceSkills,
      categoryFilter: categoryFilter ?? this.categoryFilter,
      difficultyFilter: difficultyFilter ?? this.difficultyFilter,
      urlFetchedStatus: urlFetchedStatus ?? this.urlFetchedStatus,
      inputType: inputType ?? this.inputType,
      // PDF
      pdfName: clearPdf ? null : pdfName ?? this.pdfName,
      pdfBytes: clearPdf ? null : pdfBytes ?? this.pdfBytes,
      pdfPicking: pdfPicking ?? this.pdfPicking,
      pdfUploading: pdfUploading ?? this.pdfUploading,
      pdfUploadProgress: pdfUploadProgress ?? this.pdfUploadProgress,
    );
  }

  @override
  List<Object?> get props => [
    url,
    title,
    error,
    isEdit,
    skills,
    suggestedSkills,
    v2SkillsById,
    skillsStatus,
    skillsError,
    skillSearchQuery,
    skillSubjectFilter,
    status,
    isError,
    resource,
    imageUrl,
    sourceName,
    canonicalUrl,
    metadataStatusMessage,
    canRetryMetadata,
    description,
    recommendation,
    linkType,
    usersProfile,
    submitStatus,
    categoryFilter,
    filteredSkills,
    resourceSkills,
    difficultyFilter,
    urlFetchedStatus,
    inputType,
    pdfName,
    pdfBytes,
    pdfPicking,
    pdfUploading,
    pdfUploadProgress,
  ];
}
