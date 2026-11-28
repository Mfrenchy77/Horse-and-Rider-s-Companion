import 'dart:js_interop';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:web/web.dart' as web;

String _bytesToHex(Uint8List digest) {
  final buffer = StringBuffer();
  for (final byte in digest) {
    if (byte < 16) buffer.write('0');
    buffer.write(byte.toRadixString(16));
  }
  return buffer.toString();
}

/// Computes lowercase hex SHA-256 asynchronously via the browser's native
/// WebCrypto `SubtleCrypto.digest`, falling back to pure Dart if unavailable
/// (e.g., non-secure non-localhost origins).
Future<String> computeSha256HexAsync(Uint8List bytes) async {
  try {
    final result = await web.window.crypto.subtle
        .digest('SHA-256'.toJS, bytes.toJS)
        .toDart;
    final digestBytes = (result! as JSArrayBuffer).toDart.asUint8List();
    return _bytesToHex(digestBytes);
  } catch (_) {
    return crypto.sha256.convert(bytes).toString();
  }
}
