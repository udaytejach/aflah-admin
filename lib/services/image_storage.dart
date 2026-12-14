import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

/// An image chosen from the admin's computer or phone, ready to upload.
class PickedImage {
  const PickedImage(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

/// Why an image could not be used, in words for the admin.
class ImageUploadFailure implements Exception {
  const ImageUploadFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Picks images and stores them, returning public URLs the store can show.
abstract class ImageStorage {
  /// Largest file accepted.
  static const maxBytes = 10 * 1024 * 1024;

  static const _types = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
    'gif': 'image/gif',
    'avif': 'image/avif',
  };

  /// The image type for [fileName], or null if it is not a photo the store
  /// can show.
  static String? contentType(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot < 0) return null;
    return _types[fileName.substring(dot + 1).toLowerCase()];
  }

  /// Checks [img] before uploading; throws [ImageUploadFailure].
  static String check(PickedImage img) {
    final type = contentType(img.name);
    if (type == null) {
      throw ImageUploadFailure(
        '${img.name} is not a JPG, PNG, WebP, GIF or AVIF image',
      );
    }
    if (img.bytes.length > maxBytes) {
      throw ImageUploadFailure('${img.name} is over 10 MB');
    }
    return type;
  }

  /// A file name safe for a storage path, kept readable.
  static String safeName(String name) {
    final s = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9._-]+'), '-')
        .replaceAll(RegExp(r'-+'), '-');
    return s.length > 60 ? s.substring(s.length - 60) : s;
  }

  /// Opens the photo library or file browser; empty if cancelled.
  Future<List<PickedImage>> pick({bool multiple = false});

  /// Uploads [img] under images/[folder]/ and returns its download URL.
  /// [onProgress] gets 0–1 while it uploads.
  Future<String> upload(
    PickedImage img, {
    required String folder,
    void Function(double)? onProgress,
  });
}

class FirebaseImageStorage extends ImageStorage {
  FirebaseImageStorage([FirebaseStorage? storage])
    : _storage = storage ?? FirebaseStorage.instance;
  final FirebaseStorage _storage;

  @override
  Future<List<PickedImage>> pick({bool multiple = false}) async {
    final files = multiple
        ? await FilePicker.pickFiles(type: FileType.image)
        : [?await FilePicker.pickFile(type: FileType.image)];
    return [for (final f in files) PickedImage(f.name, await f.readAsBytes())];
  }

  @override
  Future<String> upload(
    PickedImage img, {
    required String folder,
    void Function(double)? onProgress,
  }) async {
    final type = ImageStorage.check(img);
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final ref = _storage.ref(
      'images/$folder/${stamp}_${ImageStorage.safeName(img.name)}',
    );
    final task = ref.putData(
      img.bytes,
      SettableMetadata(
        contentType: type,
        // Each upload gets its own name, so it never changes.
        cacheControl: 'public, max-age=31536000',
      ),
    );
    final sub = task.snapshotEvents.listen((s) {
      if (s.totalBytes > 0) onProgress?.call(s.bytesTransferred / s.totalBytes);
    }, onError: (_) {});
    try {
      await task;
    } on FirebaseException catch (e) {
      debugPrint('ImageStorage: ${e.code} ${e.message}');
      throw ImageUploadFailure(switch (e.code) {
        'unauthorized' => 'Only admins can upload images',
        'canceled' => 'Upload cancelled',
        _ => 'Could not upload ${img.name}: ${e.message ?? e.code}',
      });
    } finally {
      await sub.cancel();
    }
    return ref.getDownloadURL();
  }
}

/// For tests: hands out queued picks and pretends to upload.
class MemoryImageStorage extends ImageStorage {
  MemoryImageStorage([List<PickedImage>? next]) : next = next ?? [];

  /// Returned by the next [pick].
  List<PickedImage> next;
  final uploaded = <String>[];

  @override
  Future<List<PickedImage>> pick({bool multiple = false}) async {
    final out = multiple ? next : next.take(1).toList();
    next = [];
    return out;
  }

  @override
  Future<String> upload(
    PickedImage img, {
    required String folder,
    void Function(double)? onProgress,
  }) async {
    ImageStorage.check(img);
    onProgress?.call(1);
    final url =
        'https://storage.test/images/$folder/${ImageStorage.safeName(img.name)}';
    uploaded.add(url);
    return url;
  }
}
