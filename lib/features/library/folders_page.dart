import 'package:flutter/material.dart';

import 'package:anyvids/core/scan/scanner.dart';
import 'package:anyvids/features/library/videos_page.dart';

/// Folder list built from a Rust-powered scan of shared storage.
class FoldersPage extends StatefulWidget {
  const FoldersPage({super.key});

  @override
  State<FoldersPage> createState() => _FoldersPageState();
}

class _FoldersPageState extends State<FoldersPage> {
  bool _scanning = true;
  List<MediaFile> _videos = const [];

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    setState(() => _scanning = true);
    final files = await MediaScanner.instance.scanRoot(MediaScanner.defaultRoot);
    final videos = files.where((f) => f.kind == 'video').toList();
    if (!mounted) return;
    setState(() {
      _videos = videos;
      _scanning = false;
    });
  }

  Future<void> _openAll() async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => VideosPage(
        title: 'All videos',
        videos: _videos,
        onRescan: _scan,
      ),
    ));
  }

  Future<void> _openFolder(String folder, List<MediaFile> files) async {
    final name = folder.split('/').last;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => VideosPage(
        title: name,
        videos: files,
        onRescan: _scan,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final grouped = MediaScanner.groupByFolder(_videos);
    final folders = grouped.keys.toList()..sort();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Folders'),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () => _openAll(),
            tooltip: 'All videos & search',
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _scanning ? null : _scan,
            tooltip: 'Rescan',
          ),
        ],
      ),
      body: _scanning
          ? const Center(child: CircularProgressIndicator())
          : _videos.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.video_library_outlined,
                          size: 64, color: theme.colorScheme.outline),
                      const SizedBox(height: 12),
                      const Text('No videos found'),
                      const SizedBox(height: 8),
                      FilledButton.tonal(
                        onPressed: _scan,
                        child: const Text('Rescan'),
                      ),
                    ],
                  ),
                )
              : ListView(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.video_collection_outlined),
                      title: const Text('All videos'),
                      subtitle: Text('${_videos.length} items'),
                      onTap: _openAll,
                    ),
                    const Divider(height: 1),
                    for (final folder in folders)
                      ListTile(
                        leading: const Icon(Icons.folder_outlined),
                        title: Text(folder.split('/').last),
                        subtitle: Text(
                            '${grouped[folder]!.length} items - $folder',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                        onTap: () => _openFolder(folder, grouped[folder]!),
                      ),
                  ],
                ),
    );
  }
}
