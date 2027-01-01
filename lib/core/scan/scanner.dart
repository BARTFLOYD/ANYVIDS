import 'dart:io';

import 'package:anyvids/core/rust/bridge.dart';
import 'package:flutter/foundation.dart';

class MediaFile {
  MediaFile({
    required this.path,
    required this.name,
    required this.sizeBytes,
    required this.modified,
    required this.kind,
  });

  final String path;
  final String name;
  final int sizeBytes;
  final DateTime modified;
  final String kind; // video | audio

  String get folder => File(path).parent.path;
}

/// Scans storage roots with the Rust core. The FFI call blocks, so the work
/// runs inside a background isolate (each isolate opens its own library
/// handle).
class MediaScanner {
  MediaScanner._();

  static final MediaScanner instance = MediaScanner._();

  /// Primary shared storage root on Android.
  static const String defaultRoot = '/storage/emulated/0';

  static MediaFile _fileFromMap(Map<String, dynamic> m) {
    final path = m['path'] as String;
    return MediaFile(
      path: path,
      name: path.split('/').last,
      sizeBytes: (m['size'] as num).toInt(),
      modified: DateTime.fromMillisecondsSinceEpoch(
        ((m['mtime'] as num).toInt()) * 1000,
      ),
      kind: m['kind'] as String,
    );
  }

  static List<MediaFile> _scanIsolate(String root) {
    final core = RustCore.instance;
    final map = core.scanDirSync(root);
    final files = (map['files'] as List)
        .map((e) => _fileFromMap(e as Map<String, dynamic>))
        .toList();
    files.sort((a, b) => b.modified.compareTo(a.modified));
    return files;
  }

  /// Scans [root] recursively and returns all discovered media files,
  /// newest first. Never throws for scan problems - returns what it found.
  Future<List<MediaFile>> scanRoot(String root) async {
    try {
      return await compute(_scanIsolate, root);
    } on RustCoreException {
      return const [];
    } catch (_) {
      return const [];
    }
  }

  static Map<String, List<MediaFile>> groupByFolder(List<MediaFile> files) {
    final map = <String, List<MediaFile>>{};
    for (final f in files) {
      map.putIfAbsent(f.folder, () => []).add(f);
    }
    return map;
  }
}
