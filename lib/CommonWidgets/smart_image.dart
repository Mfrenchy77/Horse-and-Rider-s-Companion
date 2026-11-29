import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/Utilities/link_metadata_service.dart';
import 'package:horseandriderscompanion/Utilities/resource_urls.dart';

/// When to use the image proxy.
enum SmartImageProxyMode { none, webOnly, always }

class SmartImageConfig {
  const SmartImageConfig({
    this.proxyMode = SmartImageProxyMode.webOnly,
    this.forceWebP = false,
    this.preferDirectFirst = true,
    this.allowWebHtmlFallback = true,
  });

  final SmartImageProxyMode proxyMode;
  final bool forceWebP;
  final bool preferDirectFirst;
  final bool allowWebHtmlFallback;
}

/// Loads the original image, then optionally tries one proxy and one
/// replacement discovered from the resource page.
class SmartImage extends StatefulWidget {
  const SmartImage(
    this.url, {
    super.key,
    this.resourceUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.fallback,
    this.loadingPlaceholder,
    this.maxLogicalWidth = 600,
    this.config = const SmartImageConfig(),
    this.linkMetadataService,
    this.onLoadFailed,
  });

  final String? url;
  final String? resourceUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final AlignmentGeometry alignment;
  final Widget? fallback;
  final Widget? loadingPlaceholder;
  final double maxLogicalWidth;
  final SmartImageConfig config;
  final LinkMetadataService? linkMetadataService;
  final VoidCallback? onLoadFailed;

  // Share the current candidate, resolver request and terminal outcome across
  // resource cards and detail pages. Flutter's ImageCache shares image loads.
  static final _previews =
      <(Uri, Uri?, Uri?, bool, bool, LinkMetadataService?), _Preview>{};
  static const _cacheLimit = 512;

  static Uri? _normalizedSource(String? raw) {
    final uri = imageSourceUrl(raw);
    if (uri == null) return null;
    if (uri.host == 'ytimg.com' || uri.host.endsWith('.ytimg.com')) {
      final segments = uri.path.split('/');
      final index = segments.indexWhere((p) => p == 'vi' || p == 'vi_webp');
      if (index != -1 && segments.length > index + 1) {
        return Uri.https(
          'i.ytimg.com',
          '/vi/${segments[index + 1]}/hqdefault.jpg',
        );
      }
    }
    return uri;
  }

  static Future<Uri?> _resolveReplacement(
    LinkMetadataService resolver,
    Uri page,
    Uri source,
  ) async {
    try {
      final resolved = await resolver.resolveImage(
        page.toString(),
        imageHint: source.toString(),
      );
      return imageSourceUrl(resolved);
    } catch (_) {
      return null;
    }
  }

  static bool isCorsFriendlyCanvasKitHost(Uri uri) {
    final host = uri.host.toLowerCase();
    return host == 'wsrv.nl' ||
        host == 'images.weserv.nl' ||
        host == 'firebasestorage.googleapis.com' ||
        host.endsWith('.firebasestorage.app') ||
        host == 'storage.googleapis.com';
  }

  static WebHtmlElementStrategy resolveWebHtmlElementStrategy(
    Uri candidate,
    SmartImageConfig config,
  ) {
    if (!config.allowWebHtmlFallback ||
        isCorsFriendlyCanvasKitHost(candidate)) {
      return WebHtmlElementStrategy.never;
    }
    if (candidate.scheme == 'http') {
      return WebHtmlElementStrategy.fallback;
    }
    return WebHtmlElementStrategy.prefer;
  }

  @override
  State<SmartImage> createState() => _SmartImageState();
}

class _SmartImageState extends State<SmartImage> {
  String? _reportedFailureKey;

  void _notifyLoadFailed(String failureKey) {
    if (widget.onLoadFailed == null || _reportedFailureKey == failureKey) {
      return;
    }
    _reportedFailureKey = failureKey;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onLoadFailed?.call();
    });
  }

  @override
  Widget build(BuildContext context) {
    final source = SmartImage._normalizedSource(widget.url);
    if (source == null) {
      _notifyLoadFailed('invalid:${widget.url}');
      return _placeholder(context, 'Invalid image URL');
    }

    final page = resourceWebUri(widget.resourceUrl);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final targetWidth = max(1, (widget.maxLogicalWidth * dpr).round());
    final proxyEnabled = switch (widget.config.proxyMode) {
      SmartImageProxyMode.none => false,
      SmartImageProxyMode.webOnly => kIsWeb,
      SmartImageProxyMode.always => true,
    };
    final isPhoton = const [
      'i0.wp.com',
      'i1.wp.com',
      'i2.wp.com',
    ].contains(source.host);

    Uri proxyFor(Uri uri) {
      final w = max(1, widget.maxLogicalWidth.round());
      final forceWebp = widget.config.forceWebP ? '&output=webp' : '';
      return Uri.parse(
        'https://wsrv.nl/?url=${Uri.encodeComponent(uri.toString())}'
        '&w=$w&dpr=${dpr.toStringAsFixed(2)}&we=1$forceWebp',
      );
    }

    final proxy = proxyEnabled && !isPhoton ? proxyFor(source) : null;
    final key = (
      source,
      page,
      proxy,
      widget.config.preferDirectFirst,
      widget.config.allowWebHtmlFallback,
      widget.linkMetadataService,
    );
    final resolver =
        widget.linkMetadataService ?? CloudFunctionsLinkMetadataService();
    final preview =
        SmartImage._previews.remove(key) ??
        _Preview(
          [
            if (proxy != null && !widget.config.preferDirectFirst) proxy,
            source,
            if (proxy != null && widget.config.preferDirectFirst) proxy,
          ],
          page == null || page == source
              ? null
              : () async {
                  final replacement = await SmartImage._resolveReplacement(
                    resolver,
                    page,
                    source,
                  );
                  if (replacement == null || replacement == source) return null;
                  return proxyEnabled && replacement.scheme == 'http'
                      ? proxyFor(replacement)
                      : replacement;
                },
        );
    SmartImage._previews[key] = preview;
    if (SmartImage._previews.length > SmartImage._cacheLimit) {
      SmartImage._previews
          .remove(SmartImage._previews.keys.first)
          ?.disposeIfUnused();
    }

    return ValueListenableBuilder<Uri?>(
      valueListenable: preview,
      builder: (context, candidate, child) {
        if (candidate == null) {
          _notifyLoadFailed('exhausted:$source');
          return _placeholder(context, 'Image unavailable');
        }

        return Image.network(
          candidate.toString(),
          key: ValueKey(candidate),
          width: widget.width,
          height: widget.height,
          fit: widget.fit,
          alignment: widget.alignment,
          webHtmlElementStrategy: SmartImage.resolveWebHtmlElementStrategy(
            candidate,
            widget.config,
          ),
          cacheWidth: targetWidth,
          frameBuilder: widget.loadingPlaceholder == null
              ? null
              : (context, child, frame, wasSynchronouslyLoaded) {
                  if (wasSynchronouslyLoaded || frame != null) {
                    return child;
                  }
                  return widget.loadingPlaceholder!;
                },
          errorBuilder: (context, error, stack) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              unawaited(preview.advance(candidate));
            });
            return _placeholder(context, 'Image unavailable');
          },
        );
      },
    );
  }

  Widget _placeholder(BuildContext context, String message) =>
      widget.fallback ??
      Container(
        width: widget.width,
        height: widget.height,
        alignment: Alignment.center,
        color: Theme.of(
          context,
        ).colorScheme.surfaceContainerHigh.withValues(alpha: .40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.broken_image, size: 32),
            const SizedBox(height: 6),
            Text(message, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      );
}

class _Preview extends ValueNotifier<Uri?> {
  _Preview(this._candidates, this._replacement) : super(_candidates.first);

  final List<Uri> _candidates;
  Future<Uri?> Function()? _replacement;
  var _index = 0;

  void disposeIfUnused() {
    if (!hasListeners) {
      dispose();
    }
  }

  Future<void> advance(Uri failed) async {
    if (value != failed) return;
    _index++;
    if (_index < _candidates.length) {
      value = _candidates[_index];
      return;
    }

    value = null;
    final resolve = _replacement;
    _replacement = null;
    if (resolve == null) return;
    final replacement = await resolve();
    if (replacement != null && !_candidates.contains(replacement)) {
      value = replacement;
    }
  }
}
