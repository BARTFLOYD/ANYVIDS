import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:anyvids/core/rust/bridge.dart';
import 'package:anyvids/core/settings/settings.dart';

class MediaFile {
  MediaFile({
    required this.path,
    required this.name,
    required this.sizeBytes,
    required this.modified,
    required this.kind,
    this.uri,
  });

  /// Filesystem path when available; otherwise content URI string.
  final String path;
  final String name;
  final int sizeBytes;
  final DateTime modified;
  final String kind; // video | audio
  /// content:// URI when discovered via MediaStore.
  final String? uri;

  String get folder {
    if (path.startsWith('content://')) return 'MediaStore';
    return File(path).parent.path;
  }

  /// Preferred open target for media_kit (uri if present, else path).
  String get playable => (uri != null && uri!.isNotEmpty) ? uri! : path;
}

/// Discovers media via Rust deep scan (default, full access) or MediaStore.
class MediaScanner {
  MediaScanner._();

  static final MediaScanner instance = MediaScanner._();

  static const String defaultRoot = '/storage/emulated/0';
  static const _channel = MethodChannel('anyvids/platform');

  static MediaFile _fileFromMap(Map<String, dynamic> m) {
    final path = m['path'] as String? ?? '';
    final uri = m['uri'] as String?;
    final name = path.contains('/')
        ? path.split('/').last
        : (uri != null ? uri.split('/').last : 'media');
    return MediaFile(
      path: path,
      name: name,
      sizeBytes: (m['size'] as num?)?.toInt() ?? 0,
      modified: DateTime.fromMillisecondsSinceEpoch(
        ((m['mtime'] as num?)?.toInt() ?? 0) * 1000,
      ),
      kind: m['kind'] as String? ?? 'video',
      uri: uri,
    );
  }

  static List<MediaFile> _scanIsolate(String root) {
    final core = RustCore.instance;
    final map = core.scanDirSync(root);
    final files = (map['files'] as List)
        .map((e) => _fileFromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
    files.sort((a, b) => b.modified.compareTo(a.modified));
    return files;
  }

  Future<List<MediaFile>> _scanMediaStore({String kind = 'all'}) async {
    try {
      final raw = await _channel.invokeMethod<String>('queryMediaStore', {
        'kind': kind,
      });
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final list = (decoded['files'] as List? ?? [])
          .map((e) => _fileFromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
      list.sort((a, b) => b.modified.compareTo(a.modified));
      return list;
    } catch (_) {
      return const [];
    }
  }

  /// Primary entry: respects [SettingsService.deepScanEnabled] (default deep).
  Future<List<MediaFile>> scanLibrary({String kind = 'all'}) async {
    final deep = SettingsService.instance.deepScanEnabled;
    if (deep) {
      return scanRoot(defaultRoot);
    }
    return _scanMediaStore(kind: kind);
  }

  /// Rust recursive scan (deep). Prefer [scanLibrary] for UI.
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
