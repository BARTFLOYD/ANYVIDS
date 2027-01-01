import 'package:flutter/material.dart';

import 'package:anyvids/app/theme.dart';
import 'package:anyvids/core/settings/settings.dart';
import 'package:anyvids/features/home/home_shell.dart';
import 'package:anyvids/features/permissions/permissions_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SettingsService.instance.ensureLoaded();
  runApp(const AnyvidsApp());
}

class AnyvidsApp extends StatelessWidget {
  const AnyvidsApp({super.key});

  @override
  Widget build(BuildContext context) {
    final s = SettingsService.instance;
    return AnimatedBuilder(
      animation: s,
      builder: (context, _) {
        final accent = accentFromArgb(s.accentArgb);
        return MaterialApp(
          title: 'ANYVIDS',
          debugShowCheckedModeBanner: false,
          themeMode: s.themeMode,
          theme: buildTheme(Brightness.light, accent),
          darkTheme: buildTheme(Brightness.dark, accent),
          home: s.onboardingDone ? const HomeShell() : const _OnboardingGate(),
        );
      },
    );
  }
}

/// First-run flow: permission request, then straight into the app.
class _OnboardingGate extends StatelessWidget {
  const _OnboardingGate();

  @override
  Widget build(BuildContext context) {
    return PermissionsPage(
      onGranted: () async {
        await SettingsService.instance.setOnboardingDone(true);
        if (context.mounted) {
          Navigator.of(context).pushReplacement(MaterialPageRoute(
            builder: (_) => const HomeShell(),
          ));
        }
      },
    );
  }
}
