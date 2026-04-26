import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sqlite3/wasm.dart';

/// Singleton database service with optimised initialisation for Flutter Web.
class DatabaseService {
  static final DatabaseService _instance = DatabaseService._internal();
  factory DatabaseService() => _instance;
  DatabaseService._internal();

  CommonDatabase? _db;

  // ─── LRU cache ────────────────────────────────────────────────────────────
  static const int _cacheSize = 20;
  final Map<String, List<Map<String, dynamic>>> _cache = {};
  final List<String> _cacheKeys = [];

  bool get isReady => _db != null;

  // ─── Init ─────────────────────────────────────────────────────────────────

  Future<void> initDatabase() async {
    if (_db != null) return;
    await _initDatabase();
  }

  Future<void> _initDatabase() async {
    const dbPath = '/app_v5.db';
    const vfsName = 'big_data_storage_v5';

    // 1. Fetch WASM + DB asset in parallel.
    debugPrint('[DB] Fetching WASM and asset in parallel…');
    final results = await Future.wait([
      WasmSqlite3.loadFromUrl(Uri.parse('sqlite3.wasm')),
      _loadAssetBytes('assets/search_data.db'),
    ]);

    final sqlite3 = results[0] as WasmSqlite3;
    final assetBytes = results[1] as Uint8List?;

    // 2. Mount IndexedDB VFS.
    final fs = await IndexedDbFileSystem.open(dbName: vfsName);
    sqlite3.registerVirtualFileSystem(fs, makeDefault: true);

    // 3. Open DB (create empty one if needed).
    _db = sqlite3.open(dbPath);

    // 4. Integrity check — does our expected table exist?
    final isValid = _checkIntegrity();

    if (!isValid) {
      debugPrint('[DB] Integrity check failed — re-copying from assets…');
      _db!.dispose();
      _db = null;

      if (assetBytes == null || assetBytes.isEmpty) {
        throw Exception('Database asset is missing or empty.');
      }

      await _writeToVfs(fs, dbPath, assetBytes);
      debugPrint('[DB] Asset written (${assetBytes.lengthInBytes} bytes).');

      // Open the freshly-written DB.
      _db = sqlite3.open(dbPath);

      if (!_checkIntegrity()) {
        throw Exception(
            'Database integrity check failed even after re-copy. '
            'The asset file may be corrupt.');
      }
    } else {
      debugPrint('[DB] Integrity OK — using cached storage.');
    }

    debugPrint('[DB] Ready.');
  }

  bool _checkIntegrity() {
    try {
      _db!.select('SELECT 1 FROM pages LIMIT 1');
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<Uint8List?> _loadAssetBytes(String assetKey) async {
    try {
      final data = await rootBundle.load(assetKey);
      return data.buffer.asUint8List();
    } catch (e) {
      debugPrint('[DB] Failed to load asset $assetKey: $e');
      return null;
    }
  }

  Future<void> _writeToVfs(
      IndexedDbFileSystem fs, String path, Uint8List bytes) async {
    // 2 (READWRITE) | 4 (CREATE)
    final openResult = fs.xOpen(Sqlite3Filename(path), 2 | 4);
    final file = openResult.file;
    
    // Chunk size: 512 KB (about 128 blocks per transaction)
    const chunkSize = 512 * 1024;
    int offset = 0;
    while (offset < bytes.length) {
      final end = (offset + chunkSize).clamp(0, bytes.length);
      file.xWrite(bytes.sublist(offset, end), offset);
      offset = end;
      await fs.flush(); // CRITICAL: wait for IndexedDB to persist the chunk!
    }
    file.xClose();
    await fs.flush();
  }

  // ─── Search ───────────────────────────────────────────────────────────────

  List<Map<String, dynamic>> performSearch(String searchTerm) {
    if (_db == null || searchTerm.trim().isEmpty) return [];

    final normalised = searchTerm.trim().toLowerCase();
    if (_cache.containsKey(normalised)) return _cache[normalised]!;

    List<Map<String, dynamic>> results = [];

    // FTS5 fast path.
    try {
      final cleanTerm = normalised.replaceAll('"', '');
      if (cleanTerm.isNotEmpty) {
        // Enclose the entire search term in quotes for exact phrase matching
        final ftsQuery = '"$cleanTerm"*';
        
        final rows = _db!.select(
          "SELECT url, "
          "highlight(pages, 1, '<b>', '</b>') as title, "
          "snippet(pages, 2, '<b>', '</b>', '...', 64) as content "
          "FROM pages "
          "WHERE pages MATCH ? ORDER BY rank LIMIT 30",
          [ftsQuery],
        );
        if (rows.isNotEmpty) results = _formatResults(rows);
      }
    } catch (e) {
      debugPrint('[DB] FTS error: $e');
    }

    // LIKE fallback.
    if (results.isEmpty) {
      try {
        final rows = _db!.select(
          'SELECT url, title, content FROM pages '
          'WHERE title LIKE ? OR content LIKE ? LIMIT 30',
          ['%$normalised%', '%$normalised%'],
        );
        results = _formatResults(rows);
      } catch (e) {
        debugPrint('[DB] Fallback search error: $e');
      }
    }

    _putCache(normalised, results);
    return results;
  }

  void _putCache(String key, List<Map<String, dynamic>> value) {
    if (_cacheKeys.length >= _cacheSize) {
      _cache.remove(_cacheKeys.removeAt(0));
    }
    _cache[key] = value;
    _cacheKeys.add(key);
  }

  List<Map<String, dynamic>> _formatResults(ResultSet rows) {
    return rows
        .map((row) => {
              'url': row['url']?.toString() ?? '',
              'title': row['title']?.toString() ?? 'No Title',
              'content': row['content']?.toString() ?? '',
            })
        .toList();
  }
}
