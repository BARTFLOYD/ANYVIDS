import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anyvids/app/theme.dart';
import 'package:anyvids/core/db/db.dart';
import 'package:anyvids/core/rust/bridge.dart';
import 'package:anyvids/core/settings/settings.dart';
import 'package:anyvids/features/vault/vault_page.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  String _rustVersion = '';

  @override
  void initState() {
    super.initState();
    _loadRustVersion();
  }

  Future<void> _loadRustVersion() async {
    try {
      final v = RustCore.instance.version();
      final ver = v['version']?.toString() ?? '';
      if (mounted) setState(() => _rustVersion = ver);
    } catch (_) {
      // Native lib not present (e.g. analysis host) - tile stays empty.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = SettingsService.instance;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          const _SectionHeader('Appearance'),
          AnimatedBuilder(
            animation: s,
            builder: (context, _) {
              return Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.brightness_6_outlined),
                    title: const Text('Theme'),
                    trailing: SegmentedButton<ThemeMode>(
                      segments: const [
                        ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.settings_suggest_outlined)),
                        ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_outlined)),
                        ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_outlined)),
                      ],
                      selected: {s.themeMode},
                      onSelectionChanged: (sel) =>
                          s.setThemeMode(sel.first),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.color_lens_outlined),
                    title: const Text('Accent color'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final c in kAccentChoices)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => s.setAccentArgb(c.color.toARGB32()),
                              child: Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: c.color,
                                  shape: BoxShape.circle,
                                  border: s.accentArgb == c.color.toARGB32()
                                      ? Border.all(
                                          width: 3,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurface)
                                      : null,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          const _SectionHeader('Playback'),
          AnimatedBuilder(
            animation: s,
            builder: (context, _) {
              return Column(
                children: [
                  SwitchListTile(
                    secondary: const Icon(Icons.history),
                    title: const Text('Resume playback'),
                    subtitle: const Text('Continue where you left off'),
                    value: s.resumeEnabled,
                    onChanged: s.setResumeEnabled,
                  ),
                  SwitchListTile(
                    secondary: const Icon(Icons.playlist_play),
                    title: const Text('Autoplay next'),
                    value: s.autoplayNext,
                    onChanged: s.setAutoplayNext,
                  ),
                  SwitchListTile(
                    secondary: const Icon(Icons.speed),
                    title: const Text('Hardware decoding by default'),
                    subtitle: const Text('Turn off if playback glitches'),
                    value: s.hwDecodeDefault,
                    onChanged: s.setHwDecodeDefault,
                  ),
                ],
              );
            },
          ),
          const _SectionHeader('Privacy'),
          ListTile(
            leading: const Icon(Icons.lock_outline),
            title: const Text('Private vault'),
            subtitle: const Text('Encrypted, PIN-protected files'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const VaultPage()),
            ),
          ),
          AnimatedBuilder(
            animation: s,
            builder: (context, _) {
              return SwitchListTile(
                secondary: const Icon(Icons.fingerprint),
                title: const Text('Biometric vault gate'),
                subtitle: const Text('Require fingerprint to open vault'),
                value: s.biometricGate,
                onChanged: s.setBiometricGate,
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_sweep_outlined),
            title: const Text('Clear playback history'),
            onTap: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Clear history?'),
                  content: const Text('Resume positions will be lost.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Clear')),
                  ],
                ),
              );
              if (ok == true) {
                await AppDatabase.instance.clearHistory();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('History cleared')));
                }
              }
            },
          ),
          
          const _SectionHeader('Library'),
          AnimatedBuilder(
            animation: s,
            builder: (context, _) {
              return SwitchListTile(
                secondary: const Icon(Icons.folder_special_outlined),
                title: const Text('Deep scan (all files)'),
                subtitle: const Text(
                  'Off: MediaStore index (recommended). On: recursive scan — may need All files access.',
                ),
                value: s.deepScanEnabled,
                onChanged: (v) async {
                  if (v) {
                    final status = await Permission.manageExternalStorage.request();
                    if (!status.isGranted) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'All files access is required for deep scan. Enable it in system settings.',
                            ),
                          ),
                        );
                        await openAppSettings();
                      }
                      return;
                    }
                  }
                  await s.setDeepScanEnabled(v);
                },
              );
            },
          ),
const _SectionHeader('About'),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('ANYVIDS'),
            subtitle: Text(
              'Flutter player with Rust core'
              '${_rustVersion.isNotEmpty ? ' - core v$_rustVersion' : ''}',
            ),
          ),
          SizedBox(height: theme.textTheme.bodySmall?.fontSize ?? 14),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}
