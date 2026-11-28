import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart' show compute;

String _computeSha256Hex(Uint8List bytes) =>
    crypto.sha256.convert(bytes).toString();

/// Computes lowercase hex SHA-256 without blocking the UI isolate for larger
/// image payloads on native targets.
Future<String> computeSha256HexAsync(Uint8List bytes) {
  if (bytes.length < 64 * 1024) {
    return Future<String>.value(_computeSha256Hex(bytes));
  }
  return compute(_computeSha256Hex, bytes);
}
