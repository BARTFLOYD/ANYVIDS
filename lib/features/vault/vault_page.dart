import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anyvids/core/rust/bridge.dart';
import 'package:anyvids/core/scan/scanner.dart';

const kVaultSaltKey = 'vault_salt_hex';

String _deriveKeyIsolate(Map<String, String> args) {
  return RustCore.instance.deriveKeySync(args['pin']!, args['salt']!, 120000);
}

/// Private vault. Files are AES-256-GCM encrypted by the Rust core.
/// The decryption key is derived from the PIN via PBKDF2 and is never
/// persisted; biometrics are only an entry gate (via local_auth).
class VaultPage extends StatefulWidget {
  const VaultPage({super.key});

  @override
  State<VaultPage> createState() => _VaultPageState();
}

class _VaultPageState extends State<VaultPage> {
  bool _ready = false;
  bool _hasSetup = false;
  String? _keyHex; // in-memory only while unlocked
  String? _saltHex;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final salt = prefs.getString(kVaultSaltKey);
    if (!mounted) return;
    setState(() {
      _hasSetup = salt != null;
      _saltHex = salt;
      _ready = true;
    });
  }

  Future<String> _newSalt() async {
    final rnd = Random.secure();
    final bytes = Uint8List(16);
    for (var i = 0; i < bytes.length; i++) {
      bytes[i] = rnd.nextInt(256);
    }
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  Future<void> _setup() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Set vault PIN'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          obscureText: true,
          decoration: const InputDecoration(hintText: '4-12 digits'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Set PIN')),
        ],
      ),
    );
    if (ok != true) return;
    final pin = ctrl.text.trim();
    if (pin.length < 4 || int.tryParse(pin) == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('PIN must be 4+ digits')));
      }
      return;
    }
    final salt = await _newSalt();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kVaultSaltKey, salt);
    if (!mounted) return;
    setState(() {
      _saltHex = salt;
      _hasSetup = true;
    });
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vault created. PIN required to unlock.')));
  }

  /// Returns true if unlock may proceed to PIN.
  /// - No biometric hardware / not enrolled → true (PIN-only).
  /// - User success → true.
  /// - User cancel or error → false (do not fail-open).
  Future<bool> _biometricGate() async {
    final auth = LocalAuthentication();
    try {
      final canCheck = await auth.canCheckBiometrics;
      final supported = await auth.isDeviceSupported();
      if (!canCheck && !supported) return true;
      final enrolled = await auth.getAvailableBiometrics();
      if (enrolled.isEmpty && !canCheck) return true;
      final ok = await auth.authenticate(
        localizedReason: 'Unlock your vault',
      );
      return ok;
    } catch (e) {
      // Fail closed: cancel/error must not proceed to PIN (H-02).
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Biometric failed: $e')),
        );
      }
      return false;
    }
  }

  Future<void> _unlock() async {
    if (!await _biometricGate()) return;
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Vault PIN'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          obscureText: true,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Unlock')),
        ],
      ),
    );
    if (ok != true) return;

    // Derive on a background isolate (PBKDF2 with 120k iterations).
    final args = {'pin': ctrl.text.trim(), 'salt': _saltHex!};
    String key;
    try {
      key = await compute(_deriveKeyIsolate, args);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Unlock failed: $e')));
      }
      return;
    }

    // Verify by checking the vault directory marker.
    final dir = await _vaultDir();
    final marker = File('${dir.path}/.vmark');
    if (marker.existsSync()) {
      try {
        await compute(_verifyIsolate, {
          'marker': marker.path,
          'key': key,
        });
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('Wrong PIN')));
        }
        return;
      }
    } else {
      // First unlock after setup: write encrypted marker.
      try {
        await compute(_initMarkerIsolate, {
          'dir': dir.path,
          'key': key,
        });
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Vault init failed: $e')));
        }
        return;
      }
    }

    if (!mounted) return;
    setState(() => _keyHex = key);
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => _VaultFilesPage(keyHex: key),
    ));
    // Lock on return.
    if (mounted) setState(() => _keyHex = null);
  }

  static Map<String, dynamic> _verifyIsolate(Map<String, String> args) {
    final core = RustCore.instance;
    core.decryptFileSync(args['marker']!, '${args['marker']}.tmp', args['key']!);
    final f = File('${args['marker']}.tmp');
    final ok = f.readAsStringSync() == 'ANYVIDS_VAULT';
    f.deleteSync();
    if (!ok) throw const VaultException('corrupt marker');
    return {'ok': true};
  }

  static Map<String, dynamic> _initMarkerIsolate(Map<String, String> args) {
    final core = RustCore.instance;
    final tmp = File('${args['dir']}/.vmark.tmp');
    tmp.writeAsStringSync('ANYVIDS_VAULT');
    core.encryptFileSync(tmp.path, '${args['dir']}/.vmark', args['key']!);
    tmp.deleteSync();
    return {'ok': true};
  }

  Future<Directory> _vaultDir() async {
    final base = await getVaultBaseDir();
    final dir = Directory('$base/vault');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Private vault')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_outline, size: 64,
                  color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 16),
              Text(
                _hasSetup
                    ? 'Your private files, encrypted on device.'
                    : 'Create a PIN to set up your private vault.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _hasSetup ? _unlock : _setup,
                child: Text(_hasSetup ? 'Unlock vault' : 'Set up vault'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class VaultException implements Exception {
  const VaultException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Where the vault lives: the app's private documents directory, for
/// maximum privacy (other apps cannot read it).
Future<String> getVaultBaseDir() async {
  final docs = await getApplicationDocumentsDirectory();
  return docs.path;
}

class _VaultFilesPage extends StatefulWidget {
  const _VaultFilesPage({required this.keyHex});

  final String keyHex;

  @override
  State<_VaultFilesPage> createState() => _VaultFilesPageState();
}

class _VaultFilesPageState extends State<_VaultFilesPage> {
  List<(String, String)> _records = const []; // (encPath, plainName)

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<Directory> _dir() async {
    final base = await getVaultBaseDir();
    return Directory('$base/vault');
  }

  Future<void> _reload() async {
    final d = await _dir();
    final recs = <(String, String)>[];
    if (d.existsSync()) {
      await for (final e in d.list()) {
        if (e is File && e.path.endsWith('.avenc')) {
          final plain = e.uri.pathSegments.last
              .replaceAll(RegExp(r'\.avenc$'), '');
          recs.add((e.path, plain));
        }
      }
    }
    if (!mounted) return;
    setState(() => _records = recs);
  }

  static Map<String, dynamic> _encryptIsolate(Map<String, String> args) {
    RustCore.instance.encryptFileSync(args['input']!, args['output']!, args['key']!);
    return {'ok': true};
  }

  static Map<String, dynamic> _decryptIsolate(Map<String, String> args) {
    RustCore.instance.decryptFileSync(args['input']!, args['output']!, args['key']!);
    return {'ok': true};
  }

  Future<void> _import() async {
    // Pick a file by scanning Videos, like the player's sibling approach.
    final files = await MediaScanner.instance.scanRoot(MediaScanner.defaultRoot);
    final videos = files.where((f) => f.kind == 'video').toList();
    if (!mounted) return;
    final picked = await showModalBottomSheet<MediaFile>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView.builder(
          itemCount: videos.length,
          itemBuilder: (ctx, i) => ListTile(
            title: Text(videos[i].name, maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: () => Navigator.pop(ctx, videos[i]),
          ),
        ),
      ),
    );
    if (picked == null) return;
    final d = await _dir();
    if (!d.existsSync()) d.createSync(recursive: true);
    final encPath = '${d.path}/${picked.name}.avenc';
    // H-01: default is copy (keep original). Optional destructive move.
    final move = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import to vault'),
        content: Text(
          'Add "${picked.name}" to the vault?\n\n'
          'Copy keeps the original file. Move encrypts then deletes the original.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Copy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Move'),
          ),
        ],
      ),
    );
    if (move == null) return;
    try {
      await compute(_encryptIsolate, {
        'input': picked.path,
        'output': encPath,
        'key': widget.keyHex,
      });
      if (move == true) {
        final confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Delete original?'),
            content: Text(
              'Permanently delete the original file?\n${picked.path}',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Keep original'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.error,
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Delete original'),
              ),
            ],
          ),
        );
        if (confirm == true) {
          await File(picked.path).delete();
        }
      }
      await _reload();
      if (mounted) {
        final mode = move == true ? 'moved' : 'copied';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Imported ${picked.name} ($mode)')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Import failed: $e')));
      }
    }
  }

  Future<void> _export((String, String) rec) async {
    // App-private cache only — never system temp (C-02).
    final cache = await getTemporaryDirectory();
    final tmpPath = '${cache.path}/vault_export_${rec.$2}';
    final tmp = File(tmpPath);
    try {
      await compute(_decryptIsolate, {
        'input': rec.$1,
        'output': tmpPath,
        'key': widget.keyHex,
      });
      await SharePlus.instance.share(
        ShareParams(files: [XFile(tmpPath)], text: rec.$2),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Export failed: $e')));
      }
    } finally {
      try {
        if (tmp.existsSync()) tmp.deleteSync();
      } catch (_) {}
    }
  }

  Future<void> _delete((String, String) rec) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete from vault?'),
        content: Text('${rec.$2} will be permanently deleted.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.error),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) {
      await File(rec.$1).delete();
      _reload();
    }
  }

  Future<void> _changePin() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New PIN (re-encrypts all files)'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          obscureText: true,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Change')),
        ],
      ),
    );
    if (ok != true) return;
    final pin = ctrl.text.trim();
    if (pin.length < 4 || int.tryParse(pin) == null) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('PIN must be 4+ digits')));
      }
      return;
    }
    // Derive new key from a fresh salt.
    final rnd = Random.secure();
    final salt = List.generate(16, (_) => rnd.nextInt(256))
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    String newKey;
    try {
      newKey = await compute(_deriveKeyIsolate, {'pin': pin, 'salt': salt});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Key derivation failed: $e')));
      }
      return;
    }
    // Re-encrypt every record.
    final d = await _dir();
    final tmpDir = await Directory.systemTemp.createTemp('vaultrekey');
    try {
      for (final e in d.listSync()) {
        if (e is File && e.path.endsWith('.avenc')) {
          final tmp = '${tmpDir.path}/${e.uri.pathSegments.last}.plain';
          await compute(_decryptIsolate, {
            'input': e.path,
            'output': tmp,
            'key': widget.keyHex,
          });
          await compute(_encryptIsolate, {
            'input': tmp,
            'output': e.path,
            'key': newKey,
          });
          File(tmp).deleteSync();
        }
      }
      // Re-init marker with new key.
      final marker = File('${d.path}/.vmark');
      final tmpMarker = File('${tmpDir.path}/.vmark.tmp');
      tmpMarker.writeAsStringSync('ANYVIDS_VAULT');
      await compute(_encryptIsolate, {
        'input': tmpMarker.path,
        'output': marker.path,
        'key': newKey,
      });
      tmpMarker.deleteSync();

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kVaultSaltKey, salt);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('PIN changed')));
      // Push new key into parent state via Navigator replacement is complex;
      // lock instead.
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Re-key failed: $e')));
      }
    } finally {
      tmpDir.deleteSync(recursive: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Vault files'),
        actions: [
          IconButton(
            icon: const Icon(Icons.key),
            tooltip: 'Change PIN',
            onPressed: _changePin,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _import,
        icon: const Icon(Icons.add),
        label: const Text('Import video'),
      ),
      body: _records.isEmpty
          ? const Center(child: Text('Vault is empty'))
          : ListView.builder(
              itemCount: _records.length,
              itemBuilder: (context, i) {
                final rec = _records[i];
                return ListTile(
                  leading: const Icon(Icons.lock),
                  title: Text(rec.$2),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.ios_share),
                        tooltip: 'Export',
                        onPressed: () => _export(rec),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'Delete',
                        onPressed: () => _delete(rec),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
