import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'package:anyvids/core/db/db.dart';
import 'package:anyvids/core/scan/scanner.dart';
import 'package:anyvids/features/player/player_page.dart';

enum _Sort { newest, oldest, largest, nameAsc }

class VideosPage extends StatefulWidget {
  const VideosPage({
    super.key,
    required this.title,
    required this.videos,
    this.onRescan,
  });

  final String title;
  final List<MediaFile> videos;
  final Future<void> Function()? onRescan;

  @override
  State<VideosPage> createState() => _VideosPageState();
}

class _VideosPageState extends State<VideosPage> {
  String _query = '';
  _Sort _sort = _Sort.newest;

  List<MediaFile> get _filtered {
    var list = widget.videos;
    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      list =
          list.where((f) => f.name.toLowerCase().contains(q)).toList();
    }
    switch (_sort) {
      case _Sort.newest:
        list.sort((a, b) => b.modified.compareTo(a.modified));
      case _Sort.oldest:
        list.sort((a, b) => a.modified.compareTo(b.modified));
      case _Sort.largest:
        list.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
      case _Sort.nameAsc:
        list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    }
    return list;
  }

  String _fmtSize(int bytes) {
    if (bytes >= 1 << 30) return '${(bytes / (1 << 30)).toStringAsFixed(1)} GB';
    if (bytes >= 1 << 20) return '${(bytes / (1 << 20)).toStringAsFixed(1)} MB';
    return '${(bytes / (1 << 10)).toStringAsFixed(0)} KB';
  }

  Future<void> _play(List<MediaFile> files, int index) async {
    if (index < 0 || index >= files.length) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PlayerPage(files: files, initialIndex: index),
    ));
    widget.onRescan?.call();
    if (mounted) setState(() {}); // refresh durations/history badges
  }

  Future<void> _rename(MediaFile f) async {
    final ctrl = TextEditingController(text: f.name);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename'),
        content: TextField(controller: ctrl, autofocus: true),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Rename')),
        ],
      ),
    );
    if (ok != true) return;
    final newName = ctrl.text.trim();
    if (newName.isEmpty || newName == f.name) return;
    try {
      final newPath = '${File(f.path).parent.path}/$newName';
      await File(f.path).rename(newPath);
      widget.onRescan?.call();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Rename failed: $e')));
      }
    }
  }

  Future<void> _delete(MediaFile f) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete video?'),
        content: Text('${f.name} will be removed from storage.'),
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
    if (ok != true) return;
    try {
      await File(f.path).delete();
      widget.onRescan?.call();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Delete failed: $e')));
      }
    }
  }

  Future<void> _share(MediaFile f) async {
    await SharePlus.instance.share(
      ShareParams(files: [XFile(f.path)], text: f.name),
    );
  }

  Future<void> _addToPlaylist(MediaFile f) async {
    final db = AppDatabase.instance;
    final lists = await db.playlists();
    if (!mounted) return;
    final picked = await showModalBottomSheet<Map<String, Object?>?>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.add),
              title: const Text('New playlist'),
              onTap: () => Navigator.pop(ctx, {'create': true}),
            ),
            for (final pl in lists)
              ListTile(
                leading: const Icon(Icons.playlist_play),
                title: Text(pl['name'] as String),
                onTap: () => Navigator.pop(ctx, pl),
              ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    int id;
    if (picked.containsKey('create')) {
      final ctrl = TextEditingController();
      final name = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('New playlist'),
          content: TextField(controller: ctrl, autofocus: true),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
                child: const Text('Create')),
          ],
        ),
      );
      if (name == null || name.isEmpty) return;
      id = await db.createPlaylist(name);
    } else {
      id = picked['id'] as int;
    }
    await db.addToPlaylist(id, f.path);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Added to playlist')));
    }
  }

  Future<void> _showSortMenu() async {
    final picked = await showMenu<_Sort>(
      context: context,
      position: const RelativeRect.fromLTRB(1000, 80, 16, 0),
      items: const [
        PopupMenuItem(value: _Sort.newest, child: Text('Newest first')),
        PopupMenuItem(value: _Sort.oldest, child: Text('Oldest first')),
        PopupMenuItem(value: _Sort.largest, child: Text('Largest first')),
        PopupMenuItem(value: _Sort.nameAsc, child: Text('Name (A-Z)')),
      ],
    );
    if (picked != null) setState(() => _sort = picked);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final files = _filtered;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            icon: const Icon(Icons.sort),
            onPressed: _showSortMenu,
            tooltip: 'Sort',
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Search videos',
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: files.isEmpty
                ? Center(
                    child: Text(
                      _query.isEmpty ? 'No videos' : 'No matches',
                      style: theme.textTheme.bodyLarge,
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.only(bottom: 16),
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 200,
                      childAspectRatio: 0.72,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                    ),
                    itemCount: files.length,
                    itemBuilder: (context, i) {
                      final f = files[i];
                      return _VideoCard(
                        file: f,
                        sizeText: _fmtSize(f.sizeBytes),
                        onTap: () => _play(files, i),
                        onRename: () => _rename(f),
                        onDelete: () => _delete(f),
                        onShare: () => _share(f),
                        onAddToPlaylist: () => _addToPlaylist(f),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _VideoCard extends StatelessWidget {
  const _VideoCard({
    required this.file,
    required this.sizeText,
    required this.onTap,
    required this.onRename,
    required this.onDelete,
    required this.onShare,
    required this.onAddToPlaylist,
  });

  final MediaFile file;
  final String sizeText;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onDelete;
  final VoidCallback onShare;
  final VoidCallback onAddToPlaylist;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _MediaThumb(path: file.path, kind: 'video'),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: PopupMenuButton<String>(
                      iconColor: Colors.white,
                      onSelected: (v) {
                        switch (v) {
                          case 'rename':
                            onRename();
                          case 'delete':
                            onDelete();
                          case 'share':
                            onShare();
                          case 'playlist':
                            onAddToPlaylist();
                        }
                      },
                      itemBuilder: (ctx) => const [
                        PopupMenuItem(
                            value: 'playlist', child: Text('Add to playlist')),
                        PopupMenuItem(value: 'share', child: Text('Share')),
                        PopupMenuItem(value: 'rename', child: Text('Rename')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    file.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sizeText,
                    style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.outline),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}


/// Lightweight media tile art. No native thumbnail plugin (jcenter removed
/// under Gradle 9). Extension-aware color + icon is deterministic and fast.
class _MediaThumb extends StatelessWidget {
  const _MediaThumb({required this.path, required this.kind});
  final String path;
  final String kind;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ext = path.split('.').last.toLowerCase();
    final (Color bg, IconData icon) = switch (ext) {
      'mp4' || 'm4v' => (scheme.primaryContainer, Icons.movie_outlined),
      'mkv' => (scheme.secondaryContainer, Icons.movie_filter_outlined),
      'webm' => (scheme.tertiaryContainer, Icons.videocam_outlined),
      'mp3' || 'm4a' || 'flac' || 'wav' || 'aac' || 'opus' =>
        (scheme.primaryContainer, Icons.audiotrack),
      _ => (scheme.surfaceContainerHighest, Icons.insert_drive_file_outlined),
    };
    return ColoredBox(
      color: bg,
      child: Center(
        child: Icon(icon, size: 36, color: scheme.onPrimaryContainer.withValues(alpha: 0.7)),
      ),
    );
  }
}
