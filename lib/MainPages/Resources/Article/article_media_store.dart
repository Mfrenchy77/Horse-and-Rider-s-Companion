import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:database_repository/database_repository.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:horseandriderscompanion/Initialization/firebase_emulators.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_thumbnail_helper.dart';
import 'package:http/http.dart' as http;

abstract interface class ArticleMediaStore {
  Future<ArticleImage> upload(
    String uid,
    String draftId,
    String name,
    Uint8List bytes,
  );
  Future<Uint8List> read(ArticleImage image);
}

/// Authenticated bytes only. Firebase REST/SDK reads and uploads can mint
/// download tokens, so private files use a callable and never token URLs.
class FirebaseArticleMediaStore implements ArticleMediaStore {
  FirebaseArticleMediaStore({this.requestOverride, this.uidOverride});
  final Future<Map<String, dynamic>> Function(Map<String, dynamic>)?
  requestOverride;
  final String? Function()? uidOverride;
  String? get _uid => uidOverride != null
      ? uidOverride!()
      : FirebaseAuth.instance.currentUser?.uid;
  Future<Map<String, dynamic>> _request(Map<String, dynamic> data) =>
      requestOverride?.call(data) ?? _call(data);
  Future<Map<String, dynamic>> _call(Map<String, dynamic> data) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || !user.emailVerified) {
      throw StateError('Sign in and verify your email.');
    }
    final token = await user.getIdToken();
    if (FirebaseAuth.instance.currentUser?.uid != user.uid) {
      throw StateError('Account changed.');
    }
    final project = FirebaseAuth.instance.app.options.projectId;
    final uri = FirebaseEmulators.enabled
        ? Uri.http(
            '127.0.0.1:5001',
            '/${FirebaseEmulators.projectId}/us-central1/privateResourceArticlePhoto',
          )
        : Uri.https(
            'us-central1-$project.cloudfunctions.net',
            '/privateResourceArticlePhoto',
          );
    final response = await http
        .post(
          uri,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'data': data}),
        )
        .timeout(const Duration(seconds: 90));
    if (FirebaseAuth.instance.currentUser?.uid != user.uid) {
      throw StateError('Account changed.');
    }
    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      decoded = null;
    }
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        decoded is! Map ||
        decoded['result'] is! Map) {
      final serverMessage = decoded is Map && decoded['error'] is Map
          ? (decoded['error'] as Map)['message'] as String?
          : null;
      throw StateError(
        serverMessage ?? 'Private photo request failed. Try again.',
      );
    }
    return Map<String, dynamic>.from(decoded['result'] as Map);
  }

  @override
  Future<ArticleImage> upload(
    String uid,
    String draftId,
    String name,
    Uint8List bytes,
  ) async {
    if (_uid != uid) throw StateError('Account changed.');
    var prepared = await prepareResourceThumbnailUpload(
      fileName: name,
      bytes: bytes,
    );
    if (prepared.contentType == 'image/gif') {
      final codec = await ui.instantiateImageCodec(prepared.bytes);
      final image = (await codec.getNextFrame()).image;
      final scale =
          1600 / (image.width > image.height ? image.width : image.height);
      if (scale < 1) {
        final resized = await ui.instantiateImageCodec(
          prepared.bytes,
          targetWidth: (image.width * scale).round(),
          targetHeight: (image.height * scale).round(),
        );
        final frame = (await resized.getNextFrame()).image;
        final png = await frame.toByteData(format: ui.ImageByteFormat.png);
        prepared = PreparedResourceThumbnail(
          bytes: png!.buffer.asUint8List(),
          fileName: 'photo.png',
          contentType: 'image/png',
        );
        frame.dispose();
        resized.dispose();
      } else {
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        prepared = PreparedResourceThumbnail(
          bytes: png!.buffer.asUint8List(),
          fileName: 'photo.png',
          contentType: 'image/png',
        );
      }
      image.dispose();
      codec.dispose();
    }
    final result = await _request({
      'action': 'upload',
      'draftId': draftId,
      'contentType': prepared.contentType,
      'bytes': base64Encode(prepared.bytes),
    });
    return ArticleImage.fromMap(result);
  }

  @override
  Future<Uint8List> read(ArticleImage image) async {
    final uid = _uid;
    final parts = image.storagePath.split('/');
    if (uid == null ||
        parts.length != 4 ||
        parts[0] != 'resource_drafts' ||
        parts[1] != uid) {
      throw StateError('Private photo unavailable.');
    }
    final result = await _request({
      'action': 'read',
      'draftId': parts[2],
      'storagePath': image.storagePath,
      'generation': image.generation,
    });
    return base64Decode(result['bytes'] as String);
  }
}
