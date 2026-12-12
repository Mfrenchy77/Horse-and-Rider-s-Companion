import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_video_stub.dart'
    if (dart.library.js_interop) 'package:horseandriderscompanion/MainPages/Resources/Article/article_video_web.dart'
    as embed;
import 'package:horseandriderscompanion/Utilities/resource_urls.dart';
import 'package:url_launcher/url_launcher.dart';

class ArticleVideo {
  const ArticleVideo(this.id, [this.startSeconds = 0]);
  final String id;
  final int startSeconds;
  static ArticleVideo? parse(String raw) {
    if (raw.trim().isEmpty) return null;
    final parsed = youtubeWatchUri(normalizeResourceUrlInput(raw));
    if (parsed == null) {
      throw const FormatException('Enter a YouTube video link.');
    }
    final value =
        parsed.queryParameters['t'] ??
        parsed.queryParameters['start'] ??
        (parsed.fragment.startsWith('t=') ? parsed.fragment.substring(2) : '0');
    var start = int.tryParse(value);
    if (start == null &&
        RegExp(r'^(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s)?$').hasMatch(value)) {
      final m = RegExp(
        r'^(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s)?$',
      ).firstMatch(value)!;
      start =
          (int.tryParse(m[1] ?? '') ?? 0) * 3600 +
          (int.tryParse(m[2] ?? '') ?? 0) * 60 +
          (int.tryParse(m[3] ?? '') ?? 0);
    }
    if (start == null || start < 0 || start > 86400) {
      throw const FormatException(
        'Video start must be between 0 and 86400 seconds.',
      );
    }
    return ArticleVideo(parsed.queryParameters['v']!, start);
  }

  Uri get watchUri => Uri.https('www.youtube.com', '/watch', {
    'v': id,
    if (startSeconds > 0) 't': '${startSeconds}s',
  });
}

typedef ArticleVideoLauncher = Future<bool> Function(Uri uri, LaunchMode mode);

class ArticleVideoBlock extends StatefulWidget {
  const ArticleVideoBlock({
    super.key,
    required this.video,
    this.launcher,
    this.webOverride,
  });
  final ArticleVideo video;
  final ArticleVideoLauncher? launcher;
  final bool? webOverride;
  @override
  State<ArticleVideoBlock> createState() => _ArticleVideoBlockState();
}

class _ArticleVideoBlockState extends State<ArticleVideoBlock> {
  bool loaded = false;
  String? message;
  Future<void> _open() async {
    final launch =
        widget.launcher ??
        (Uri uri, LaunchMode mode) =>
            launchUrl(uri, mode: mode, webOnlyWindowName: '_blank');
    for (final mode in [
      LaunchMode.externalApplication,
      LaunchMode.platformDefault,
    ]) {
      try {
        if (await launch(widget.video.watchUri, mode)) return;
      } on Object {
        /* Try HTTPS browser fallback. */
      }
    }
    try {
      await Clipboard.setData(
        ClipboardData(text: widget.video.watchUri.toString()),
      );
      if (mounted) {
        setState(
          () => message =
              'Could not open YouTube. Link copied; paste it in your browser.',
        );
      }
    } on Object {
      if (mounted) {
        setState(
          () => message = 'Could not open YouTube. Copy the link below.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final canEmbed =
          (widget.webOverride ?? kIsWeb) && constraints.maxWidth >= 200;
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('YouTube video'),
              if (canEmbed && !loaded)
                OutlinedButton.icon(
                  onPressed: () => setState(() => loaded = true),
                  icon: const Icon(Icons.play_circle_outline),
                  label: const Text('Load YouTube player'),
                ),
              if (canEmbed && loaded)
                SizedBox(
                  height: (constraints.maxWidth * 9 / 16).clamp(200.0, 480.0),
                  child: embed.articleVideoEmbed(
                    widget.video.id,
                    widget.video.startSeconds,
                  ),
                ),
              Text(
                canEmbed
                    ? 'Loading the player connects to YouTube. If playback is '
                          'unavailable, open it below.'
                    : 'Watch this video in YouTube.',
              ),
              Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: _open,
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Open in YouTube'),
                  ),
                  TextButton(
                    onPressed: () async {
                      try {
                        await Clipboard.setData(
                          ClipboardData(text: widget.video.watchUri.toString()),
                        );
                        if (mounted) {
                          setState(() => message = 'YouTube link copied.');
                        }
                      } on Object {
                        if (mounted) {
                          setState(
                            () => message =
                                'Copy this link: ${widget.video.watchUri}',
                          );
                        }
                      }
                    },
                    child: const Text('Copy link'),
                  ),
                ],
              ),
              if (message != null) SelectableText(message!),
            ],
          ),
        ),
      );
    },
  );
}
