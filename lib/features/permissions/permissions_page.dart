import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

class PermissionsPage extends StatefulWidget {
  const PermissionsPage({super.key, this.onGranted});

  /// Called after storage permission is granted, to navigate onward.
  final VoidCallback? onGranted;

  @override
  State<PermissionsPage> createState() => _PermissionsPageState();
}

class _PermissionsPageState extends State<PermissionsPage> {
  bool _busy = false;

  Future<bool> _check() async {
    if (await Permission.storage.isGranted) return true;
    // Android 11+ (API 30+): MANAGE_EXTERNAL_STORAGE.
    if (await Permission.manageExternalStorage.isGranted) return true;
    return false;
  }

  Future<void> _request() async {
    setState(() => _busy = true);
    try {
      // Ask for the best available option first.
      var status = await Permission.manageExternalStorage.request();
      if (!status.isGranted) {
        status = await Permission.storage.request();
      }
      final granted = status.isGranted || await _check();
      if (!mounted) return;
      if (granted) {
        widget.onGranted?.call();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Storage access is required to find your videos. Enable "All files access" in system settings.'),
          ),
        );
        openAppSettings();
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
              Icon(Icons.folder_open,
                  size: 72, color: theme.colorScheme.primary),
              const SizedBox(height: 24),
              Text(
                'Allow access to your files',
                style: theme.textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'ANYVIDS scans your device storage locally to build your video library. Nothing is uploaded anywhere.',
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
