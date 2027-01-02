import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// SQLite storage for history, playlists and playlist items.
class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();

  Database? _db;

  Future<Database> get database async {
    _db ??= await _open();
    return _db!;
  }

  Future<Database> _open() async {
    final dir = await getDatabasesPath();
    return openDatabase(
      p.join(dir, 'anyvids.db'),
      version: 2,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE history(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            path TEXT UNIQUE NOT NULL,
            position_ms INTEGER NOT NULL DEFAULT 0,
            duration_ms INTEGER NOT NULL DEFAULT 0,
            last_played INTEGER NOT NULL
          )''');
        await db.execute('''
          CREATE TABLE playlists(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT UNIQUE NOT NULL,
            created INTEGER NOT NULL
          )''');
        await db.execute('''
          CREATE TABLE playlist_items(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            playlist_id INTEGER NOT NULL,
            path TEXT NOT NULL,
            position INTEGER NOT NULL,
            FOREIGN KEY (playlist_id) REFERENCES playlists(id) ON DELETE CASCADE
          )''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('PRAGMA foreign_keys = OFF');
          await db.execute('ALTER TABLE playlist_items RENAME TO playlist_items_old');
          await db.execute('''
            CREATE TABLE playlist_items(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              playlist_id INTEGER NOT NULL,
              path TEXT NOT NULL,
              position INTEGER NOT NULL,
              FOREIGN KEY (playlist_id) REFERENCES playlists(id) ON DELETE CASCADE
            )''');
          await db.execute('''
            INSERT INTO playlist_items (id, playlist_id, path, position)
            SELECT id, playlist_id, path, position FROM playlist_items_old
          ''');
          await db.execute('DROP TABLE playlist_items_old');
          await db.execute('PRAGMA foreign_keys = ON');
        }
      },
    );
  }

  // ---- history ----

  Future<void> saveHistory({
    required String path,
    required int positionMs,
    required int durationMs,
  }) async {
    final db = await database;
    await db.insert(
      'history',
      {
        'path': path,
        'position_ms': positionMs,
        'duration_ms': durationMs,
        'last_played': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, int>?> historyFor(String path) async {
    final db = await database;
    final rows = await db
        .query('history', where: 'path = ?', whereArgs: [path], limit: 1);
    if (rows.isEmpty) return null;
    final r = rows.first;
    return {
      'position_ms': r['position_ms'] as int,
      'duration_ms': r['duration_ms'] as int,
    };
  }

  Future<List<Map<String, Object?>>> history({int limit = 200}) async {
    final db = await database;
    return db.query(
      'history',
      orderBy: 'last_played DESC',
      limit: limit,
    );
  }

  Future<void> clearHistory() async {
    final db = await database;
    await db.delete('history');
  }

  // ---- playlists ----

  Future<List<Map<String, Object?>>> playlists() async {
    final db = await database;
    return db.query('playlists', orderBy: 'created DESC');
  }

  Future<int> createPlaylist(String name) async {
    final db = await database;
    return db.insert('playlists', {
      'name': name,
      'created': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> renamePlaylist(int id, String name) async {
    final db = await database;
    await db.update('playlists', {'name': name},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deletePlaylist(int id) async {
    final db = await database;
    await db.delete('playlist_items', where: 'playlist_id = ?', whereArgs: [id]);
    await db.delete('playlists', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> addToPlaylist(int playlistId, String path) async {
    final db = await database;
    final dup = await db.query(
      'playlist_items',
      where: 'playlist_id = ? AND path = ?',
      whereArgs: [playlistId, path],
      limit: 1,
    );
    if (dup.isNotEmpty) return;
    final count = Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) c FROM playlist_items WHERE playlist_id = ?',
            [playlistId],
          ),
        ) ??
        0;
    await db.insert('playlist_items', {
      'playlist_id': playlistId,
      'path': path,
      'position': count,
    });
  }

  Future<void> removeFromPlaylist(int itemId) async {
    final db = await database;
    await db.delete('playlist_items', where: 'id = ?', whereArgs: [itemId]);
  }

  Future<List<Map<String, Object?>>> playlistItems(int playlistId) async {
    final db = await database;
    return db.query(
      'playlist_items',
      where: 'playlist_id = ?',
      whereArgs: [playlistId],
      orderBy: 'position',
    );
  }
}
