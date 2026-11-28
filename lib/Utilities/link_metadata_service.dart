import 'dart:async';
import 'dart:convert';

import 'package:database_repository/database_repository.dart';
import 'package:horseandriderscompanion/Utilities/resource_urls.dart';
import 'package:http/http.dart' as http;

/// Categorized outcome when metadata lookup cannot enrich a URL.
enum LinkMetadataFailureReason {
  invalidUrl,
  unauthorized,
  restricted,
  unsupportedContent,
  rateLimited,
  timeout,
  unavailable,
  empty,
}

/// Exception thrown by [LinkMetadataService.fetchMetadata] on lookup failures.
class LinkMetadataFetchException implements Exception {
  const LinkMetadataFetchException(this.reason, this.message);

  final LinkMetadataFailureReason reason;
  final String message;

  @override
  String toString() => 'LinkMetadataFetchException($reason): $message';
}

/// Result returned by a [LinkMetadataService] lookup.
class LinkMetadataResult {
  const LinkMetadataResult({
    this.url,
    this.canonicalUrl,
    this.title,
    this.description,
    this.imageUrl,
    this.siteName,
    this.resourceType,
    this.blocksEmbedding = false,
  });

  final String? url;
  final String? canonicalUrl;
  final String? title;
  final String? description;
  final String? imageUrl;
  final String? siteName;
  final ResourceType? resourceType;
  final bool blocksEmbedding;

  bool get hasUsefulMetadata =>
      (title?.trim().isNotEmpty ?? false) ||
      (description?.trim().isNotEmpty ?? false) ||
      (imageUrl?.trim().isNotEmpty ?? false);
}

/// Backend-neutral interface for fetching link metadata and resolving preview
/// images without coupling Cubits to specific Cloud Functions endpoints.
abstract interface class LinkMetadataService {
  /// Fetches metadata for [url], returning `null` if unavailable.
  Future<LinkMetadataResult?> fetchMetadata(String url);

  /// Resolves a direct image URL for [pageUrl] using an optional [imageHint].
  Future<String?> resolveImage(String pageUrl, {String? imageHint});
}

/// Default [LinkMetadataService] backed by Firebase Cloud Functions
/// (`previewMeta` and `resolveImage`).
class CloudFunctionsLinkMetadataService implements LinkMetadataService {
  const CloudFunctionsLinkMetadataService({
    this.previewMetaEndpoint = resourcePreviewMetaEndpoint,
    this.resolveImageEndpoint = resourceImageResolverEndpoint,
    this.idTokenProvider,
    this.timeout = const Duration(seconds: 12),
  });

  final String previewMetaEndpoint;
  final String resolveImageEndpoint;
  final Future<String?> Function()? idTokenProvider;
  final Duration timeout;

  @override
  Future<LinkMetadataResult?> fetchMetadata(String url) async {
    final normalized = normalizeResourceUrlInput(url);
    if (normalized == null) {
      throw const LinkMetadataFetchException(
        LinkMetadataFailureReason.invalidUrl,
        'Enter a valid HTTP or HTTPS web link.',
      );
    }

    var headers = const {'Content-Type': 'application/json'};
    if (idTokenProvider != null) {
      final token = (await idTokenProvider!())?.trim();
      if (token != null && token.isNotEmpty) {
        headers = {...headers, 'Authorization': 'Bearer $token'};
      }
    }

    final http.Response response;
    try {
      response = await http
          .post(
            Uri.parse(previewMetaEndpoint),
            headers: headers,
            body: jsonEncode({'url': normalized}),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const LinkMetadataFetchException(
        LinkMetadataFailureReason.timeout,
        'The website took too long to respond.',
      );
    } catch (_) {
      throw const LinkMetadataFetchException(
        LinkMetadataFailureReason.unavailable,
        'Unable to reach the metadata service right now.',
      );
    }

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const LinkMetadataFetchException(
        LinkMetadataFailureReason.unauthorized,
        'Sign in with a verified email to fetch page details automatically.',
      );
    }
    if (response.statusCode == 429) {
      throw const LinkMetadataFetchException(
        LinkMetadataFailureReason.rateLimited,
        'Too many preview lookups right now. Wait a moment and retry.',
      );
    }
    if (response.statusCode == 415) {
      throw const LinkMetadataFetchException(
        LinkMetadataFailureReason.unsupportedContent,
        'That link does not point to an HTML web page.',
      );
    }
    if (response.statusCode == 422) {
      throw const LinkMetadataFetchException(
        LinkMetadataFailureReason.restricted,
        'That website restricted automated previews. You can enter details '
        'manually.',
      );
    }
    if (response.statusCode == 504) {
      throw const LinkMetadataFetchException(
        LinkMetadataFailureReason.timeout,
        'The website took too long to respond.',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw LinkMetadataFetchException(
        LinkMetadataFailureReason.unavailable,
        'Preview details are unavailable (HTTP ${response.statusCode}).',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const LinkMetadataFetchException(
        LinkMetadataFailureReason.unavailable,
        'Unexpected response from preview service.',
      );
    }

    final finalUrl = (decoded['url'] as String?)?.trim();
    final canonicalUrl = (decoded['canonicalUrl'] as String?)?.trim();
    final title = (decoded['title'] as String?)?.trim();
    final description = (decoded['description'] as String?)?.trim();
    final rawImage = (decoded['image'] as String?)?.trim();
    final siteName = (decoded['siteName'] as String?)?.trim();
    final rawType = (decoded['resourceType'] as String?)?.trim();
    final resolvedType = switch (rawType) {
      'video' => ResourceType.video,
      'externalArticle' => ResourceType.externalArticle,
      'link' => ResourceType.link,
      _ => null,
    };
    final result = LinkMetadataResult(
      url: (finalUrl?.isNotEmpty ?? false) ? finalUrl : normalized,
      canonicalUrl: (canonicalUrl?.isNotEmpty ?? false) ? canonicalUrl : null,
      title: (title?.isNotEmpty ?? false) ? title : null,
      description: (description?.isNotEmpty ?? false) ? description : null,
      imageUrl: (rawImage?.isNotEmpty ?? false) ? rawImage : null,
      siteName: (siteName?.isNotEmpty ?? false) ? siteName : null,
      resourceType: resolvedType,
      blocksEmbedding: decoded['blocksEmbedding'] == true,
    );
    if (!result.hasUsefulMetadata) {
      throw const LinkMetadataFetchException(
        LinkMetadataFailureReason.empty,
        'No title, summary, or preview image was advertised by this page.',
      );
    }
    return result;
  }

  @override
  Future<String?> resolveImage(String pageUrl, {String? imageHint}) async {
    try {
      final response = await http
          .post(
            Uri.parse(resolveImageEndpoint),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'url': pageUrl, 'hint': imageHint ?? ''}),
          )
          .timeout(timeout);
      if (response.statusCode != 200) return null;
      final result = jsonDecode(response.body) as Map<String, dynamic>;
      return imageSourceUrl(result['resolvedUrl'] as String?)?.toString();
    } catch (_) {
      return null;
    }
  }
}
