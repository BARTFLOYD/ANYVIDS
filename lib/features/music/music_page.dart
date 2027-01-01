import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:anyvids/app/theme.dart';
import 'package:anyvids/core/scan/scanner.dart';
import 'package:anyvids/features/player/player_page.dart';

/// S7 — Music library shell.
///
/// Audio discovery reuses the Rust scanner (`kind == audio`). Playback goes
/// through the same media_kit player path as video so format coverage stays
/// one engine. Equalizer / visual booster land in a later S7.x slice.
class MusicPage extends StatefulWidget {
  const MusicPage({super.key});

  @override
  State<MusicPage> createState() => _MusicPageState();
}

class _MusicPageState extends State<MusicPage> {
  List<MediaFile> _tracks = const [];
  bool _loading = true;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final root = Directory('/storage/emulated/0');
      if (!root.existsSync()) {
        setState(() {
          _loading = false;
          _error = 'Storage not available';
        });
        return;
      }
      final result = await MediaScanner.instance.scanRoot(root.path);
      final audio = result.where((f) => f.kind == 'audio').toList()
        ..sort((a, b) => b.modified.compareTo(a.modified));
      if (!mounted) return;
      setState(() {
        _tracks = audio;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  List<MediaFile> get _filtered {
    if (_query.isEmpty) return _tracks;
    final q = _query.toLowerCase();
    return _tracks.where((t) => t.name.toLowerCase().contains(q)).toList();
  }

  void _open(MediaFile track, int index) {
    final list = _filtered;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlayerPage(
          files: list,
          initialIndex: index,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.lg,
                AppSpace.md,
                AppSpace.lg,
                AppSpace.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Music',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh library',
                    onPressed: _loading ? null : _load,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
              child: TextField(
                onChanged: (v) => setState(() => _query = v.trim()),
                decoration: const InputDecoration(
                  hintText: 'Search tracks',
                  prefixIcon: Icon(Icons.search),
                  isDense: true,
                ),
                textInputAction: TextInputAction.search,
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            Expanded(child: _body(scheme, theme)),
          ],
        ),
      ),
    );
  }

  Widget _body(ColorScheme scheme, ThemeData theme) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 40, color: scheme.error),
              const SizedBox(height: AppSpace.md),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: AppSpace.lg),
              FilledButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    final list = _filtered;
    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.library_music_outlined,
                  size: 48, color: scheme.onSurfaceVariant),
              const SizedBox(height: AppSpace.md),
              Text(
                _tracks.isEmpty
                    ? 'No audio files found on this device'
                    : 'No tracks match your search',
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return Semantics(
      label: 'Audio tracks, ${list.length} items',
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.lg,
          AppSpace.sm,
          AppSpace.lg,
          AppSpace.xxl,
        ),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: AppSpace.xs),
        itemBuilder: (context, i) {
          final t = list[i];
          return _TrackTile(
            file: t,
            onTap: () {
              HapticFeedback.selectionClick();
              _open(t, i);
            },
          );
        },
      ),
    );
  }
}

class _TrackTile extends StatelessWidget {
  const _TrackTile({required this.file, required this.onTap});
  final MediaFile file;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sizeMb = (file.sizeBytes / (1024 * 1024)).toStringAsFixed(1);

    return Material(
      color: scheme.surfaceContainer,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md,
            vertical: AppSpace.sm + 2,
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.audiotrack,
                  color: scheme.onPrimaryContainer.withValues(alpha: 0.85),
                ),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      file.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${file.name.split('.').last.toUpperCase()} · ${sizeMb} MB',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.play_arrow_rounded, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}
