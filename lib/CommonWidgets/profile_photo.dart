import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/Utilities/SharedPreferences/shared_prefs.dart';
import 'package:photo_view/photo_view.dart';

class ProfilePhoto extends StatelessWidget {
  const ProfilePhoto({
    super.key,
    required this.size,
    this.profilePicUrl,
    this.heroTag,
  });

  final double size;
  final String? profilePicUrl;
  // Optional hero tag; if null, no hero animation will be used
  // (defaults to using profilePicUrl when available).
  // Keeping this so callers can override if needed in special cases.
  final String? heroTag;
  @override
  Widget build(BuildContext context) {
    final isDark = SharedPrefs().isDarkMode;
    // Compute a stable hero tag: prefer provided heroTag, otherwise derive
    // from the profilePicUrl. Use a short, stable string to avoid issues
    // with very long URLs and to ensure uniqueness per profile.
    final computedHeroTag = () {
      if (heroTag != null && heroTag!.isNotEmpty) return heroTag;
      if (profilePicUrl != null && profilePicUrl!.isNotEmpty) {
        return 'profilePic-${profilePicUrl.hashCode}';
      }
      return null;
    }();
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final radius = size / 3;
    final cachePx = (radius * 2 * dpr).round().clamp(64, 512);
    return profilePicUrl != null && profilePicUrl!.isNotEmpty
        ? Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: () => showProfilePhoto(
                context,
                profilePicUrl!,
                heroTag: computedHeroTag,
              ),
              child: CircleAvatar(
                radius: radius,
                backgroundColor: Colors.grey,
                backgroundImage: ResizeImage.resizeIfNeeded(
                  cachePx,
                  null,
                  NetworkImage(profilePicUrl!),
                ),
              ),
            ),
          )
        : CircleAvatar(
            radius: radius,
            backgroundColor: Colors.transparent,
            backgroundImage: ResizeImage.resizeIfNeeded(
              cachePx,
              null,
              AssetImage(
                isDark
                    ? 'assets/horse_icon_circle_dark.png'
                    : 'assets/horse_icon_circle.png',
              ),
            ),
          );
  }
}

/// Opens the full photo with pinch-to-zoom and optional educational metadata.
Future<void> showProfilePhoto(
  BuildContext context,
  String url, {
  String? heroTag,
  String? caption,
  String? explanation,
  String? imageTypeLabel,
  String? attribution,
}) {
  return showAppGlassDialog<void>(
    context: context,
    builder: (context) => _ImmersivePhotoViewer(
      url: url,
      heroTag: heroTag,
      caption: caption,
      explanation: explanation,
      imageTypeLabel: imageTypeLabel,
      attribution: attribution,
    ),
  );
}

class _ImmersivePhotoViewer extends StatefulWidget {
  const _ImmersivePhotoViewer({
    required this.url,
    this.heroTag,
    this.caption,
    this.explanation,
    this.imageTypeLabel,
    this.attribution,
  });

  final String url;
  final String? heroTag;
  final String? caption;
  final String? explanation;
  final String? imageTypeLabel;
  final String? attribution;

  @override
  State<_ImmersivePhotoViewer> createState() => _ImmersivePhotoViewerState();
}

class _ImmersivePhotoViewerState extends State<_ImmersivePhotoViewer> {
  final PhotoViewController _controller = PhotoViewController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _adjustScale(double factor) {
    final current = _controller.scale ?? 1.0;
    _controller.scale = (current * factor).clamp(0.5, 6.0);
  }

  void _resetZoom() {
    _controller.reset();
  }

  @override
  Widget build(BuildContext context) {
    final imageTypeLabel = widget.imageTypeLabel?.trim() ?? '';
    final caption = widget.caption?.trim() ?? '';
    final explanation = widget.explanation?.trim() ?? '';
    final attribution = widget.attribution?.trim() ?? '';
    final hasMetadata = [
      caption,
      explanation,
      imageTypeLabel,
      attribution,
    ].any((value) => value.isNotEmpty);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.maybePop(context),
      },
      child: FocusScope(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.black.withValues(alpha: 0.55),
            foregroundColor: Colors.white,
            leading: IconButton(
              key: const Key('immersivePhotoCloseButton'),
              autofocus: true,
              tooltip: 'Close image viewer',
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.maybePop(context),
            ),
            title: caption.isNotEmpty
                ? Text(
                    caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(
                      context,
                    ).textTheme.titleMedium?.copyWith(color: Colors.white),
                  )
                : null,
            actions: [
              IconButton(
                key: const Key('immersivePhotoZoomOutButton'),
                tooltip: 'Zoom out',
                icon: const Icon(Icons.zoom_out),
                onPressed: () => _adjustScale(1 / 1.35),
              ),
              IconButton(
                key: const Key('immersivePhotoResetZoomButton'),
                tooltip: 'Reset zoom',
                icon: const Icon(Icons.center_focus_strong_outlined),
                onPressed: _resetZoom,
              ),
              IconButton(
                key: const Key('immersivePhotoZoomInButton'),
                tooltip: 'Zoom in',
                icon: const Icon(Icons.zoom_in),
                onPressed: () => _adjustScale(1.35),
              ),
            ],
            elevation: 0,
          ),
          body: Column(
            children: [
              Expanded(
                child: PhotoView(
                  controller: _controller,
                  initialScale: PhotoViewComputedScale.contained,
                  minScale: PhotoViewComputedScale.contained * 0.8,
                  maxScale: PhotoViewComputedScale.covered * 4.0,
                  heroAttributes: widget.heroTag == null
                      ? null
                      : PhotoViewHeroAttributes(
                          tag: widget.heroTag!,
                          transitionOnUserGestures: true,
                        ),
                  backgroundDecoration: const BoxDecoration(
                    color: Colors.transparent,
                  ),
                  imageProvider: NetworkImage(widget.url),
                  loadingBuilder: (context, event) => const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.image_outlined,
                          size: 40,
                          color: Colors.white54,
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Loading image...',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                  errorBuilder: (context, error, stackTrace) => const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.broken_image_outlined,
                          size: 48,
                          color: Colors.white70,
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Unable to load image',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (hasMetadata)
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: 760,
                          maxHeight: MediaQuery.sizeOf(context).height * 0.28,
                        ),
                        child: Container(
                          key: const Key('immersivePhotoMetadataOverlay'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.16),
                            ),
                          ),
                          child: SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 4,
                              children: [
                                if (imageTypeLabel.isNotEmpty)
                                  Text(
                                    imageTypeLabel,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                if (caption.isNotEmpty)
                                  Text(
                                    caption,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                if (explanation.isNotEmpty)
                                  Text(
                                    explanation,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 13,
                                    ),
                                  ),
                                if (attribution.isNotEmpty)
                                  Text(
                                    'Contributed by $attribution',
                                    style: const TextStyle(
                                      color: Colors.white60,
                                      fontSize: 12,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
