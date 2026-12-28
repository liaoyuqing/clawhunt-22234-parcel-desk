import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'local_store.dart';

class SqliteLocalStore implements LocalStore {
  SqliteLocalStore._(this._db);

  final Database _db;

  static Future<SqliteLocalStore> open({String fileName = 'parcel_desk.db'}) async {
    final String dir = await getDatabasesPath();
    final Database db = await openDatabase(
      p.join(dir, fileName),
      version: 1,
      onCreate: (Database db, int version) async {
        await db.execute('CREATE TABLE kv (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
      },
    );
    return SqliteLocalStore._(db);
  }

  @override
  Future<String?> read(String key) async {
    final List<Map<String, Object?>> rows =
        await _db.query('kv', columns: <String>['value'], where: 'key = ?', whereArgs: <Object>[key]);
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  @override
  Future<void> write(String key, String value) async {
    await _db.insert('kv', <String, Object?>{'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> remove(String key) async {
    await _db.delete('kv', where: 'key = ?', whereArgs: <Object>[key]);
  }

  @override
  Future<List<String>> keys(String prefix) async {
    final List<Map<String, Object?>> rows = await _db.query('kv',
        columns: <String>['key'], where: 'key LIKE ?', whereArgs: <Object>[prefix + '%']);
    return rows.map((Map<String, Object?> r) => r['key'] as String).toList();
  }
}
