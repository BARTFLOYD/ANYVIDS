import 'package:flutter_test/flutter_test.dart';
import 'package:anyvids/core/scan/scanner.dart';

void main() {
  group('MediaFile', () {
    test('folder from path', () {
      final f = MediaFile(
        path: '/storage/emulated/0/Movies/clip.mp4',
        name: 'clip.mp4',
        sizeBytes: 100,
        modified: DateTime.utc(2024, 1, 1),
        kind: 'video',
      );
      expect(f.folder, '/storage/emulated/0/Movies');
      expect(f.playable, f.path);
    });

    test('playable prefers uri', () {
      final f = MediaFile(
        path: '/storage/emulated/0/Music/a.mp3',
        name: 'a.mp3',
        sizeBytes: 10,
        modified: DateTime.utc(2024, 1, 1),
        kind: 'audio',
        uri: 'content://media/external/audio/media/42',
      );
      expect(f.playable, 'content://media/external/audio/media/42');
    });

    test('groupByFolder', () {
      final a = MediaFile(
        path: '/a/1.mp4',
        name: '1.mp4',
        sizeBytes: 1,
        modified: DateTime.utc(2024, 1, 1),
        kind: 'video',
      );
      final b = MediaFile(
        path: '/a/2.mp4',
        name: '2.mp4',
        sizeBytes: 1,
        modified: DateTime.utc(2024, 1, 2),
        kind: 'video',
      );
      final c = MediaFile(
        path: '/b/3.mp4',
        name: '3.mp4',
        sizeBytes: 1,
        modified: DateTime.utc(2024, 1, 3),
        kind: 'video',
      );
      final g = MediaScanner.groupByFolder([a, b, c]);
      expect(g.keys, containsAll(['/a', '/b']));
      expect(g['/a']!.length, 2);
    });
  });
}
