import 'dart:io';

import 'package:flutter/material.dart';

import 'package:anyvids/core/db/db.dart';
import 'package:anyvids/core/scan/scanner.dart';
import 'package:anyvids/features/player/player_page.dart';

class PlaylistsPage extends StatefulWidget {
  const PlaylistsPage({super.key});

  @override
  State<PlaylistsPage> createState() => _PlaylistsPageState();
}

class _PlaylistsPageState extends State<PlaylistsPage> {
  List<Map<String, Object?>> _lists = const [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final lists = await AppDatabase.instance.playlists();
    if (!mounted) return;
    setState(() => _lists = lists);
  }

  Future<void> _create() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New playlist'),
        content: TextField(controller: ctrl, autofocus: true),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('Create')),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      await AppDatabase.instance.createPlaylist(name);
      _reload();
    }
  }

  Future<void> _rename(Map<String, Object?> pl) async {
    final ctrl = TextEditingController(text: pl['name'] as String);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename playlist'),
        content: TextField(controller: ctrl, autofocus: true),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('Rename')),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      await AppDatabase.instance.renamePlaylist(pl['id'] as int, name);
      _reload();
    }
  }

  Future<void> _delete(Map<String, Object?> pl) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete playlist?'),
        content: Text('"${pl['name']}" will be removed. Videos are not deleted.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) {
      await AppDatabase.instance.deletePlaylist(pl['id'] as int);
      _reload();
    }
  }

  void _open(Map<String, Object?> pl) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PlaylistItemsPage(
        playlistId: pl['id'] as int,
        playlistName: pl['name'] as String,
        onChanged: _reload,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Playlists'),
        actions: [
          IconButton(icon: const Icon(Icons.add), onPressed: _create),
        ],
      ),
      body: _lists.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.playlist_add,
                      size: 64, color: theme.colorScheme.outline),
                  const SizedBox(height: 12),
                  const Text('No playlists yet'),
                  const SizedBox(height: 8),
                  FilledButton.tonal(
                      onPressed: _create, child: const Text('New playlist')),
                ],
              ),
            )
          : ListView(
              children: [
                for (final pl in _lists)
                  ListTile(
                    leading: const Icon(Icons.playlist_play),
                    title: Text(pl['name'] as String),
                    onTap: () => _open(pl),
                    trailing: PopupMenuButton<String>(
                      onSelected: (v) {
                        if (v == 'rename') _rename(pl);
                        if (v == 'delete') _delete(pl);
                      },
                      itemBuilder: (ctx) => const [
                        PopupMenuItem(value: 'rename', child: Text('Rename')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class PlaylistItemsPage extends StatefulWidget {
  const PlaylistItemsPage({
    super.key,
    required this.playlistId,
    required this.playlistName,
    this.onChanged,
  });

  final int playlistId;
  final String playlistName;
  final VoidCallback? onChanged;

  @override
  State<PlaylistItemsPage> createState() => _PlaylistItemsPageState();
}

class _PlaylistItemsPageState extends State<PlaylistItemsPage> {
  List<Map<String, Object?>> _items = const [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final items =
        await AppDatabase.instance.playlistItems(widget.playlistId);
    if (!mounted) return;
    setState(() => _items = items);
    widget.onChanged?.call();
  }

  /// Resolves stored paths against the current filesystem so playback only
  /// includes files that still exist.
  List<MediaFile> _resolve() {
    final out = <MediaFile>[];
    for (final item in _items) {
      final path = item['path'] as String;
      final f = File(path);
      if (f.existsSync()) {
        final stat = f.statSync();
        out.add(MediaFile(
          path: path,
          name: path.split('/').last,
          sizeBytes: stat.size,
          modified: stat.modified,
          kind: 'video',
        ));
      }
    }
    return out;
  }

  Future<void> _playAll(List<MediaFile> files) async {
    if (files.isEmpty) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PlayerPage(files: files, initialIndex: 0),
    ));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final files = _resolve();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.playlistName),
        actions: [
          IconButton(
            icon: const Icon(Icons.play_circle),
            tooltip: 'Play all',
            onPressed: files.isEmpty ? null : () => _playAll(files),
          ),
        ],
      ),
      body: files.isEmpty
          ? const Center(child: Text('Empty playlist. Add videos from the library.'))
          : ListView.builder(
              itemCount: files.length,
              itemBuilder: (context, i) {
                final f = files[i];
                return ListTile(
                  leading: const Icon(Icons.movie_outlined),
                  title: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(f.folder, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () async {
                    await Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) =>
                          PlayerPage(files: files, initialIndex: i),
                    ));
                    if (mounted) setState(() {});
                  },
                  trailing: IconButton(
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: () async {
                      await AppDatabase.instance
                          .removeFromPlaylist(_items[i]['id'] as int);
                      _reload();
                    },
                  ),
                );
              },
            ),
    );
  }
}
