import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

class CloudinaryUploader {
  static const String _cloudName = String.fromEnvironment(
    'CLOUDINARY_CLOUD_NAME',
  );
  static const String _uploadPreset = String.fromEnvironment(
    'CLOUDINARY_UPLOAD_PRESET',
  );

  static bool get isConfigured =>
      _cloudName.isNotEmpty && _uploadPreset.isNotEmpty;

  static Future<String> uploadImage({
    File? file,
    Uint8List? bytes,
    String? fileName,
    required String folder,
  }) async {
    if (!isConfigured) {
      throw StateError(
        'Cloudinary is not configured. Run with --dart-define=CLOUDINARY_CLOUD_NAME=... '
        'and --dart-define=CLOUDINARY_UPLOAD_PRESET=...',
      );
    }
    if (file == null && bytes == null) {
      throw ArgumentError('Provide either a file or bytes to upload.');
    }

    final request = http.MultipartRequest(
      'POST',
      Uri.parse('https://api.cloudinary.com/v1_1/$_cloudName/image/upload'),
    )
      ..fields['upload_preset'] = _uploadPreset
      ..fields['folder'] = folder;

    if (bytes != null) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: fileName ?? 'upload.jpg',
        ),
      );
    } else {
      request.files.add(await http.MultipartFile.fromPath('file', file!.path));
    }

    final streamed = await request.send();
    final body = await streamed.stream.bytesToString();
    final json = jsonDecode(body) as Map<String, dynamic>;

    if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
      final error = json['error'];
      final message =
          error is Map<String, dynamic>
              ? error['message']?.toString()
              : 'Cloudinary upload failed.';
      throw HttpException(message ?? 'Cloudinary upload failed.');
    }

    final secureUrl = json['secure_url']?.toString();
    if (secureUrl == null || secureUrl.isEmpty) {
      throw const HttpException('Cloudinary did not return a secure URL.');
    }

    return secureUrl;
  }
}
