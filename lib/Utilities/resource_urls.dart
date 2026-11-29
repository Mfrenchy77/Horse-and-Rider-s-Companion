import 'package:flutter/foundation.dart' show kIsWeb;

/// Shared preview metadata endpoint for resource sharing.
const resourcePreviewMetaEndpoint =
    'https://us-central1-horse-and-riders-compani-d2bd4.cloudfunctions.net/previewMeta';

/// Shared metadata resolver for the editor and failed preview recovery.
const resourceImageResolverEndpoint =
    'https://us-central1-horse-and-riders-compani-d2bd4.cloudfunctions.net/resolveImage';

/// Normalizes user-entered URLs for validation and metadata lookup.
///
/// Accepts `http` and `https` URLs, lowercase-normalizing the scheme and host,
/// and prepends `https://` for bare `domain.tld[/...]` inputs. Rejects unsafe
/// schemes, whitespace, credentials, and plain words without a domain dot.
String? normalizeResourceUrlInput(String? raw) {
  final trimmed = raw?.trim() ?? '';
  if (trimmed.isEmpty || RegExp(r'\s').hasMatch(trimmed)) return null;

  var candidate = trimmed;
  final schemeMatch = RegExp(
    '^([a-zA-Z][a-zA-Z0-9+.-]*):',
  ).firstMatch(candidate);
  if (schemeMatch != null) {
    final scheme = schemeMatch.group(1)!.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return null;
  } else if (candidate.startsWith('//')) {
    candidate = 'https:$candidate';
  } else {
    candidate = 'https://$candidate';
  }

  final uri = Uri.tryParse(candidate);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }

  final host = uri.host.toLowerCase();
  final isLocal = host == 'localhost';
  final hasDot =
      host.contains('.') && !host.startsWith('.') && !host.endsWith('.');
  if (!isLocal && !hasDot) return null;

  return uri.replace(scheme: uri.scheme.toLowerCase(), host: host).toString();
}

/// Returns the hostname without a leading `www.`, or an empty string.
String cleanResourceHost(String? raw) {
  final uri = resourceWebUri(raw);
  if (uri == null) return '';
  final host = uri.host.toLowerCase();
  return host.startsWith('www.') ? host.substring(4) : host;
}

/// Parses an absolute HTTP(S) URL. Protocol-relative image URLs are handled
/// separately by [imageSourceUrl].
Uri? resourceWebUri(String? raw) {
  final uri = Uri.tryParse(raw?.trim() ?? '');
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  return uri;
}

/// Opens cross-origin links in a browser tab to avoid frame failures.
bool shouldOpenResourceExternally(
  String? raw, {
  bool isWeb = kIsWeb,
  bool blocksEmbedding = false,
  Uri? appUri,
}) {
  final uri = resourceWebUri(raw);
  if (uri == null) return false;
  final host = uri.host.toLowerCase();
  if (host == 'facebook.com' ||
      host.endsWith('.facebook.com') ||
      host == 'fb.com' ||
      host.endsWith('.fb.com')) {
    return true;
  }
  if (!isWeb) return false;

  final app = resourceWebUri((appUri ?? Uri.base).toString());
  return blocksEmbedding || uri.origin != app?.origin;
}

/// Recovers the source image from stored wsrv/weserv URLs, including old
/// previews with several layers of proxying.
Uri? imageSourceUrl(String? raw) {
  var source = raw?.trim() ?? '';
  for (var depth = 0; depth < 8; depth++) {
    final uri = resourceWebUri(
      source.startsWith('//') ? 'https:$source' : source,
    );
    if (uri == null) return null;
    if (uri.host != 'wsrv.nl' && uri.host != 'images.weserv.nl') return uri;

    try {
      final proxy = Uri.parse(source.replaceAll('&amp;', '&'));
      source = proxy.queryParameters['url']?.trim() ?? '';
    } on FormatException {
      return null;
    }
    // WSRV also accepts schemeless source hosts.
    if (source.isNotEmpty &&
        !source.startsWith('//') &&
        !(Uri.tryParse(source)?.hasScheme ?? false)) {
      source = 'https://$source';
    }
  }
  return null;
}

final _youtubeId = RegExp(r'^[A-Za-z0-9_-]{11}$');

/// Returns a watch URL for a YouTube video link. Other pages, such as channel
/// links, keep the normal resource navigation.
Uri? youtubeWatchUri(String? raw) {
  final uri = resourceWebUri(raw);
  if (uri == null) return null;
  try {
    final segments = uri.pathSegments;
    final params = uri.queryParameters;
    final id = switch (uri.host) {
      'youtu.be' when segments.length == 1 => segments.first,
      'youtube.com' ||
      'www.youtube.com' ||
      'm.youtube.com' when uri.path == '/watch' => params['v'],
      'youtube.com' ||
      'www.youtube.com' ||
      'm.youtube.com' ||
      'www.youtube-nocookie.com' ||
      'youtube-nocookie.com'
          when segments.length == 2 &&
              const ['embed', 'shorts', 'live', 'v'].contains(segments.first) =>
        segments[1],
      _ => null,
    };
    if (id == null || !_youtubeId.hasMatch(id)) return null;

    final start = params['start'];
    final watch = Uri.https('www.youtube.com', '/watch', {
      ...params,
      'v': id,
      if (!params.containsKey('t') && start != null) 't': start,
    });
    return uri.hasFragment ? watch.replace(fragment: uri.fragment) : watch;
  } on FormatException {
    return null;
  }
}

/// Derives a readable fallback title suggestion from the last meaningful path
/// segment of [raw], or an empty string when none can be inferred cleanly.
String suggestedTitleFromUrl(String? raw) {
  final uri = resourceWebUri(raw);
  if (uri == null) return '';

  // Do not synthesize titles from video player watch URLs or bare domains.
  if (youtubeWatchUri(raw) != null) return '';

  final segments = uri.pathSegments
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  if (segments.isEmpty) return '';

  var candidate = segments.last;
  try {
    candidate = Uri.decodeComponent(candidate);
  } catch (_) {}

  // Strip common document extensions and trailing numeric ID suffixes (-40409).
  candidate = candidate
      .replaceFirst(RegExp(r'\.[a-zA-Z0-9]{1,5}$'), '')
      .replaceFirst(RegExp(r'[-_]\d{4,}$'), '')
      .replaceAll(RegExp('[-_]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  if (candidate.length < 3 || !RegExp('[a-zA-Z]{2,}').hasMatch(candidate)) {
    return '';
  }

  // Reject opaque IDs like single unspaced tokens with mixed digits/hex.
  if (!candidate.contains(' ') &&
      RegExp(r'^[a-zA-Z0-9]{10,}$').hasMatch(candidate) &&
      RegExp(r'\d').hasMatch(candidate)) {
    return '';
  }

  return candidate
      .split(' ')
      .where((w) => w.isNotEmpty)
      .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
}

/// Values captured from a Web Share Target (`/Resources/share`) or external
/// browser-assisted share invocation.
class SharedResourcePrefill {
  const SharedResourcePrefill({
    this.url = '',
    this.title = '',
    this.description = '',
    this.imageUrl = '',
  });

  final String url;
  final String title;
  final String description;
  final String imageUrl;

  bool get hasAnyValue =>
      url.isNotEmpty ||
      title.isNotEmpty ||
      description.isNotEmpty ||
      imageUrl.isNotEmpty;
}

final _embeddedHttpUrlRegex = RegExp(r'https?://[^\s<>"\x27\])]+');

/// Extracts URL, title, description, and optional preview image from
/// URL query parameters (such as PWA `share_target` params).
SharedResourcePrefill extractSharedResourcePrefill(
  Map<String, String> queryParams,
) {
  final rawUrl = queryParams['url']?.trim() ?? '';
  final rawText = queryParams['text']?.trim() ?? '';
  var url = normalizeResourceUrlInput(rawUrl) ?? '';

  var remainingText = rawText;
  if (url.isEmpty && rawText.isNotEmpty) {
    final match = _embeddedHttpUrlRegex.firstMatch(rawText);
    if (match != null) {
      final candidate = normalizeResourceUrlInput(match.group(0));
      if (candidate != null) {
        url = candidate;
        remainingText = rawText.replaceFirst(match.group(0)!, '').trim();
      }
    }
  }

  final rawDesc = queryParams['description']?.trim() ?? '';
  final description = rawDesc.isNotEmpty
      ? rawDesc
      : (rawUrl.isNotEmpty || remainingText != rawText ? remainingText : '');
  final title = (queryParams['title'] ?? '').trim();
  final imageUrl = imageSourceUrl(queryParams['image'])?.toString() ?? '';

  return SharedResourcePrefill(
    url: url,
    title: title,
    description: description,
    imageUrl: imageUrl,
  );
}
