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
    this.candidateImages = const [],
    this.imageValidated = true,
    this.siteName,
    this.resourceType,
    this.blocksEmbedding = false,
    this.metadataSource,
  });

  final String? url;
  final String? canonicalUrl;
  final String? title;
  final String? description;
  final String? imageUrl;
  final List<String> candidateImages;
  final bool imageValidated;
  final String? siteName;
  final ResourceType? resourceType;
  final bool blocksEmbedding;
  final String? metadataSource;

  bool get hasUsefulMetadata =>
      (title?.trim().isNotEmpty ?? false) ||
      (description?.trim().isNotEmpty ?? false) ||
      (imageUrl?.trim().isNotEmpty ?? false) ||
      candidateImages.isNotEmpty;
}

/// Backend-neutral interface for fetching link metadata and resolving preview
/// images without coupling Cubits to specific Cloud Functions endpoints.
abstract interface class LinkMetadataService {
  /// Fetches metadata for [url], returning `null` if unavailable.
  Future<LinkMetadataResult?> fetchMetadata(
    String url, {
    bool forceRefresh = false,
  });

  /// Resolves a direct image URL for [pageUrl] using an optional [imageHint].
  Future<String?> resolveImage(String pageUrl, {String? imageHint});
}

class _CachedMetadataEntry {
  const _CachedMetadataEntry({
    required this.result,
    required this.expiresAt,
  });

  final LinkMetadataResult? result;
  final DateTime expiresAt;
}

/// Default [LinkMetadataService] backed by Firebase Cloud Functions
/// (`previewMeta` and `resolveImage`) with bounded client caching and
/// in-flight request deduplication.
class CloudFunctionsLinkMetadataService implements LinkMetadataService {
  CloudFunctionsLinkMetadataService({
    this.previewMetaEndpoint = resourcePreviewMetaEndpoint,
    this.resolveImageEndpoint = resourceImageResolverEndpoint,
    this.idTokenProvider,
    this.timeout = const Duration(seconds: 12),
    this.cacheTtl = const Duration(minutes: 10),
    this.maxCacheEntries = 100,
  });

  final String previewMetaEndpoint;
  final String resolveImageEndpoint;
  final Future<String?> Function()? idTokenProvider;
  final Duration timeout;
  final Duration cacheTtl;
  final int maxCacheEntries;

  final _cache = <String, _CachedMetadataEntry>{};
  final _inFlight = <String, Future<LinkMetadataResult?>>{};

  /// Clears the in-memory metadata cache for this service instance.
  void clearCache() {
    _cache.clear();
    _inFlight.clear();
  }

  String _cacheKey(String normalizedUrl) =>
      '$previewMetaEndpoint::$normalizedUrl';

  @override
  Future<LinkMetadataResult?> fetchMetadata(
    String url, {
    bool forceRefresh = false,
  }) async {
    final normalized = normalizeResourceUrlInput(url);
    if (normalized == null) {
      throw const LinkMetadataFetchException(
        LinkMetadataFailureReason.invalidUrl,
        'Enter a valid HTTP or HTTPS web link.',
      );
    }

    final key = _cacheKey(normalized);
    if (!forceRefresh) {
      final cached = _cache[key];
      if (cached != null) {
        if (DateTime.now().isBefore(cached.expiresAt)) {
          return cached.result;
        }
        _cache.remove(key);
      }
      final existing = _inFlight[key];
      if (existing != null) {
        return existing;
      }
    }

    final future = _performFetchMetadata(
      normalized,
      forceRefresh: forceRefresh,
    );
    if (!forceRefresh) {
      _inFlight[key] = future;
    }

    try {
      final result = await future;
      if (cacheTtl > Duration.zero && maxCacheEntries > 0) {
        if (_cache.length >= maxCacheEntries && !_cache.containsKey(key)) {
          _cache.remove(_cache.keys.first);
        }
        _cache[key] = _CachedMetadataEntry(
          result: result,
          expiresAt: DateTime.now().add(cacheTtl),
        );
      }
      return result;
    } finally {
      if (_inFlight[key] == future) {
        unawaited(_inFlight.remove(key));
      }
    }
  }

  Future<LinkMetadataResult?> _performFetchMetadata(
    String normalized, {
    required bool forceRefresh,
  }) async {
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
            body: jsonEncode({
              'url': normalized,
              if (forceRefresh) 'refresh': true,
            }),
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
    final rawImages = decoded['images'];
    final candidates = <String>[];
    if (rawImages is List) {
      for (final entry in rawImages) {
        if (entry is String) {
          final clean = imageSourceUrl(entry)?.toString();
          if (clean != null && !candidates.contains(clean)) {
            candidates.add(clean);
          }
        }
      }
    }
    final normalizedPrimary = imageSourceUrl(rawImage)?.toString();
    if (normalizedPrimary != null && !candidates.contains(normalizedPrimary)) {
      candidates.insert(0, normalizedPrimary);
    }
    final siteName = (decoded['siteName'] as String?)?.trim();
    final rawType = (decoded['resourceType'] as String?)?.trim();
    final metadataSource = (decoded['metadataSource'] as String?)?.trim();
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
      imageUrl: (rawImage?.isNotEmpty ?? false)
          ? rawImage
          : (candidates.isNotEmpty ? candidates.first : null),
      candidateImages: candidates,
      imageValidated: decoded['imageValidated'] != false,
      siteName: (siteName?.isNotEmpty ?? false) ? siteName : null,
      resourceType: resolvedType,
      blocksEmbedding: decoded['blocksEmbedding'] == true,
      metadataSource: (metadataSource?.isNotEmpty ?? false)
          ? metadataSource
          : null,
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
      return imageSourceUrl(result['resolvedUrl'] as String?)?.toString() ??
          imageSourceUrl(result['proxiedUrl'] as String?)?.toString();
    } catch (_) {
      return null;
    }
  }
}
