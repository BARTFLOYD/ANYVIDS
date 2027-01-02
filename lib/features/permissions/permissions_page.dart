import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

/// First-run access gate. Single-user app: request the strongest useful
/// storage access without policy trimming.
class PermissionsPage extends StatefulWidget {
  const PermissionsPage({super.key, this.onGranted});

  final VoidCallback? onGranted;

  @override
  State<PermissionsPage> createState() => _PermissionsPageState();
}

class _PermissionsPageState extends State<PermissionsPage> {
  bool _busy = false;

  Future<bool> _check() async {
    if (await Permission.manageExternalStorage.isGranted) return true;
    if (await Permission.videos.isGranted || await Permission.audio.isGranted) {
      return true;
    }
    if (await Permission.storage.isGranted) return true;
    return false;
  }

  Future<void> _request() async {
    setState(() => _busy = true);
    try {
      // Full access first (single-user, sideload — no Play policy gate).
      final mes = await Permission.manageExternalStorage.request();
      if (mes.isGranted) {
        widget.onGranted?.call();
        return;
      }
      // Fall back to media + legacy storage if MES denied by OS.
      final statuses = await [
        Permission.videos,
        Permission.audio,
        Permission.storage,
      ].request();
      final ok = statuses.values.any((s) => s.isGranted) || await _check();
      if (!mounted) return;
      if (ok) {
        widget.onGranted?.call();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Storage access is required. Enable All files access in system settings.',
            ),
          ),
        );
        await openAppSettings();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(Icons.folder_open, size: 72, color: theme.colorScheme.primary),
              const SizedBox(height: 24),
              Text(
                'Allow full media access',
                style: theme.textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'ANYVIDS is a personal offline player. It scans and plays files on this device only — nothing is uploaded.',
                style: theme.textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              FilledButton(
                onPressed: _busy ? null : _request,
                child: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Grant access'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
