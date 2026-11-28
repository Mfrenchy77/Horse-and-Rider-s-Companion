import 'dart:typed_data';

import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_media.dart';
import 'package:horseandriderscompanion/Utilities/resource_urls.dart';

const int maxResourceThumbnailBytes = maxDictionaryImageBytes;
const int maxResourceThumbnailDimension = 1600;

typedef ResourceThumbnailPicker =
    Future<({String name, Uint8List bytes})?> Function();

class PreparedResourceThumbnail {
  const PreparedResourceThumbnail({
    required this.bytes,
    required this.fileName,
    required this.contentType,
  });

  final Uint8List bytes;
  final String fileName;
  final String contentType;
}

class ResourceThumbnailValidationException implements Exception {
  const ResourceThumbnailValidationException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Returns `null` when [raw] is empty or a valid HTTP(S) image URL; otherwise
/// returns a concise user-facing validation message.
String? validateResourceThumbnailUrl(String? raw) {
  final trimmed = raw?.trim() ?? '';
  if (trimmed.isEmpty) return null;
  if (imageSourceUrl(trimmed) == null) {
    return 'Enter a valid HTTP or HTTPS image URL.';
  }
  return null;
}

bool _isGif(Uint8List bytes) {
  if (bytes.length < 6) return false;
  // GIF87a or GIF89a
  return bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x38 &&
      (bytes[4] == 0x37 || bytes[4] == 0x39) &&
      bytes[5] == 0x61;
}

String _sanitizeThumbnailFileName(String rawName, String extension) {
  final base = rawName
      .trim()
      .replaceAll(RegExp(r'\.[^.]+$'), '')
      .replaceAll(RegExp('[^A-Za-z0-9_-]+'), '_')
      .replaceAll(RegExp('_+'), '_')
      .replaceAll(RegExp(r'^_|_$'), '');
  final safeBase = base.isEmpty ? 'thumbnail' : base;
  final clipped = safeBase.length > 48 ? safeBase.substring(0, 48) : safeBase;
  return '$clipped.$extension';
}

/// Validates and optimizes a locally selected image (PNG, JPEG, WebP, or GIF,
/// <= 10 MiB) for upload as a Resource thumbnail.
Future<PreparedResourceThumbnail> prepareResourceThumbnailUpload({
  required String fileName,
  required Uint8List bytes,
}) async {
  if (bytes.isEmpty) {
    throw const ResourceThumbnailValidationException(
      'Selected image file is empty.',
    );
  }
  if (bytes.length > maxResourceThumbnailBytes) {
    throw const ResourceThumbnailValidationException(
      'Image must be 10 MB or smaller.',
    );
  }

  final lowerName = fileName.trim().toLowerCase();
  if (_isGif(bytes)) {
    if (lowerName.contains('.') && !lowerName.endsWith('.gif')) {
      throw const ResourceThumbnailValidationException(
        'File extension does not match GIF image data.',
      );
    }
    return PreparedResourceThumbnail(
      bytes: bytes,
      fileName: _sanitizeThumbnailFileName(fileName, 'gif'),
      contentType: 'image/gif',
    );
  }

  try {
    final processed = await DictionaryImageProcessor.process(
      bytes: bytes,
      fileName: fileName,
      maxDimension: maxResourceThumbnailDimension,
    );
    final ext = switch (processed.contentType) {
      'image/png' => 'png',
      'image/webp' => 'webp',
      _ => 'jpg',
    };
    return PreparedResourceThumbnail(
      bytes: processed.bytes,
      fileName: _sanitizeThumbnailFileName(processed.fileName, ext),
      contentType: processed.contentType,
    );
  } on FormatException catch (e) {
    final msg = e.message.contains('PNG, JPEG, and WebP')
        ? 'Only valid PNG, JPEG, WebP, or GIF images (up to 10 MB) are '
              'supported.'
        : e.message;
    throw ResourceThumbnailValidationException(msg);
  }
}
