import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

class PermissionsPage extends StatefulWidget {
  const PermissionsPage({super.key, this.onGranted});

  /// Called after media/storage permission is granted, to navigate onward.
  final VoidCallback? onGranted;

  @override
  State<PermissionsPage> createState() => _PermissionsPageState();
}

class _PermissionsPageState extends State<PermissionsPage> {
  bool _busy = false;

  Future<bool> _check() async {
    if (await Permission.videos.isGranted || await Permission.audio.isGranted) {
      return true;
    }
    if (await Permission.storage.isGranted) return true;
    if (await Permission.manageExternalStorage.isGranted) return true;
    return false;
  }

  Future<void> _request() async {
    setState(() => _busy = true);
    try {
      // Prefer scoped media permissions (Play-friendly).
      final statuses = await [
        Permission.videos,
        Permission.audio,
      ].request();
      var granted = statuses.values.any((s) => s.isGranted);
      if (!granted) {
        final storage = await Permission.storage.request();
        granted = storage.isGranted;
      }
      // Do NOT request MANAGE_EXTERNAL_STORAGE here — optional deep scan
      // is enabled later from Settings and requests it only then.
      final ok = granted || await _check();
      if (!mounted) return;
      if (ok) {
        widget.onGranted?.call();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Media access is required for your library. You can enable it in system settings.',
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
                'Allow access to your media',
                style: theme.textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'ANYVIDS builds your library from videos and music already on this device. Nothing is uploaded.',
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
