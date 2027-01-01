import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// Dart bindings for the ANYVIDS Rust core (libanyvids_core.so).
///
/// Hand-written C ABI over dart:ffi - no codegen step. Every Rust export
/// returns a JSON string that the caller must release; this class handles
/// allocation, release and JSON/error mapping in one place.
class RustCore {
  RustCore._();

  static final RustCore instance = RustCore._();

  static const _libName = 'libanyvids_core.so';

  late final DynamicLibrary _lib = DynamicLibrary.open(_libName);

  late final Pointer<Utf8> Function() _version = _lib
      .lookup<NativeFunction<Pointer<Utf8> Function()>>('anyvids_version')
      .asFunction();

  late final Pointer<Utf8> Function(Pointer<Utf8>) _scanDir = _lib
      .lookup<NativeFunction<Pointer<Utf8> Function(Pointer<Utf8>)>>(
          'anyvids_scan_dir')
      .asFunction();

  late final Pointer<Utf8> Function(Pointer<Utf8>) _sha256File = _lib
      .lookup<NativeFunction<Pointer<Utf8> Function(Pointer<Utf8>)>>(
          'anyvids_sha256_file')
      .asFunction();

  late final Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>, int)
      _deriveKey = _lib
          .lookup<
              NativeFunction<
                  Pointer<Utf8> Function(
                      Pointer<Utf8>, Pointer<Utf8>, Uint32)>>('anyvids_derive_key')
          .asFunction();

  late final Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>)
      _encryptFile = _lib
          .lookup<
              NativeFunction<
                  Pointer<Utf8> Function(
                      Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>)>>(
              'anyvids_encrypt_file')
          .asFunction();

  late final Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>)
      _decryptFile = _lib
          .lookup<
              NativeFunction<
                  Pointer<Utf8> Function(
                      Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>)>>(
              'anyvids_decrypt_file')
          .asFunction();

  late final void Function(Pointer<Utf8>) _freeString = _lib
      .lookup<NativeFunction<Void Function(Pointer<Utf8>)>>(
          'anyvids_free_string')
      .asFunction();

  String _take(Pointer<Utf8> ptr) {
    final s = ptr.toDartString();
    _freeString(ptr);
    return s;
  }

  Map<String, dynamic> _parse(String json, String op) {
    final decoded = jsonDecode(json);
    if (decoded is Map<String, dynamic>) {
      if (decoded.containsKey('error')) {
        throw RustCoreException('$op failed: ${decoded['error']}');
      }
      return decoded;
    }
    throw RustCoreException('$op returned unexpected payload');
  }

  Map<String, dynamic> version() {
    final ptr = _version();
    return _parse(_take(ptr), 'version');
  }

  /// Must be called from a background isolate (blocking FFI call).
  Map<String, dynamic> scanDirSync(String root) {
    final rootPtr = root.toNativeUtf8();
    try {
      final out = _scanDir(rootPtr);
      return _parse(_take(out), 'scanDir');
    } finally {
      malloc.free(rootPtr);
    }
  }

  /// Must be called from a background isolate (blocking FFI call).
  String sha256FileSync(String path) {
    final p = path.toNativeUtf8();
    try {
      final out = _sha256File(p);
      final map = _parse(_take(out), 'sha256File');
      return map['sha256'] as String;
    } finally {
      malloc.free(p);
    }
  }

  /// Must be called from a background isolate (blocking FFI call).
  String deriveKeySync(String pin, String saltHex, int iters) {
    final a = pin.toNativeUtf8();
    final b = saltHex.toNativeUtf8();
    try {
      final out = _deriveKey(a, b, iters);
      final map = _parse(_take(out), 'deriveKey');
      return map['key'] as String;
    } finally {
      malloc.free(a);
      malloc.free(b);
    }
  }

  /// Must be called from a background isolate (blocking FFI call).
  void encryptFileSync(String input, String output, String keyHex) {
    final a = input.toNativeUtf8();
    final b = output.toNativeUtf8();
    final c = keyHex.toNativeUtf8();
    try {
      final out = _encryptFile(a, b, c);
      _parse(_take(out), 'encryptFile');
    } finally {
      malloc.free(a);
      malloc.free(b);
      malloc.free(c);
    }
  }

  /// Must be called from a background isolate (blocking FFI call).
  void decryptFileSync(String input, String output, String keyHex) {
    final a = input.toNativeUtf8();
    final b = output.toNativeUtf8();
    final c = keyHex.toNativeUtf8();
    try {
      final out = _decryptFile(a, b, c);
      _parse(_take(out), 'decryptFile');
    } finally {
      malloc.free(a);
      malloc.free(b);
      malloc.free(c);
    }
  }
}

class RustCoreException implements Exception {
  RustCoreException(this.message);
  final String message;

  @override
  String toString() => message;
}
