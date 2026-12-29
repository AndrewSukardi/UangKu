import 'dart:convert';
import 'dart:isolate';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/schema_migrations.dart';
import 'package:UangKu/core/database/sql_objects.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:drift/drift.dart';

import 'backup_appearance.dart';
import 'backup_schema.dart';

part 'backup_merge.dart';

const maxBackupBytes = 32 * 1024 * 1024;

enum RestoreMode { merge, replace }

typedef BackupCounts = ({int wallets, int transactions});

class BackupData {
  BackupData._(this.created, this._preferences, this._appearance, this._tables);

  final DateTime created;
  final Map<String, String> _preferences;
  final BackupAppearance _appearance;
  final Map<String, dynamic> _tables;

  static String filename(DateTime created) {
    final stamp = created
        .toLocal()
        .toIso8601String()
        .substring(0, 23)
        .replaceAll('T', '_')
        .replaceAll(':', '-')
        .replaceAll('.', '_');
    return 'UangKu_$stamp.uangku';
  }

  int get wallets => (_tables['wallets']['rows'] as List).length;
  int get transactions => (_tables['transactions']['rows'] as List).length;
  BackupCounts get counts => (wallets: wallets, transactions: transactions);

  // Capture raw SQLite values in one read transaction. Keep the schema, SQL
  // and triggers on the receiving device, never execute SQL from a file.
  static Future<Uint8List> capture(
    AppDatabase db,
    AppPreferences preferences, {
    DateTime? created,
  }) async =>
      (await captureWithCounts(db, preferences, created: created)).bytes;

  static Future<({Uint8List bytes, BackupCounts counts})> captureWithCounts(
    AppDatabase db,
    AppPreferences preferences, {
    DateTime? created,
  }) async {
    final settings = await preferences.snapshot();
    settings[setupKey] = 'complete';
    final appearance = await BackupAppearance.capture();
    final date = created ?? DateTime.now();
    final snapshot = await db.transaction(() async {
      // Reject oversized photo collections before materializing every JPEG
      // and its base64 copy in memory. The final check covers the other data.
      final photos = await db
          .customSelect(
            'SELECT COALESCE(SUM(4 * ((length(jpeg) + 2) / 3)), 0) AS encoded '
            'FROM transaction_photos',
          )
          .getSingle();
      if (photos.read<int>('encoded') > maxBackupBytes - 128) {
        throw StateError('Backup exceeds the 32 MB limit.');
      }
      final tables = <String, dynamic>{};
      for (final table in db.allTables) {
        final name = table.actualTableName;
        final columns = table.$columns.map((c) => c.name).toList();
        final rows = await db.customSelect('SELECT * FROM "$name"').get();
        tables[name] = {
          'columns': columns,
          'rows': [
            for (final row in rows)
              [for (final column in columns) _encodeValue(row.data[column])],
          ],
        };
      }
      return BackupData._(date, settings, appearance, tables);
    });
    // Release the read transaction before serializing a large history.
    final body = await snapshot._encode(db.schemaVersion);
    if (body.length > maxBackupBytes - 128) {
      throw StateError('Backup exceeds the 32 MB limit.');
    }
    return (bytes: body, counts: snapshot.counts);
  }

  Future<Uint8List> _encode(int schema) async {
    Uint8List encode() => utf8.encode(
      jsonEncode({
        'format': 'UangKu/1',
        'schema': schema,
        'created': created.toUtc().toIso8601String(),
        'preferences': _preferences,
        'appearance': _appearance.toJson(),
        'tables': _tables,
      }),
    );
    if (_rowCount > 500) return Isolate.run(encode);
    return encode();
  }

  int get _rowCount => _tables.values.fold<int>(
    0,
    (sum, table) => sum + (table['rows'] as List).length,
  );

  static Object? _encodeValue(Object? value) =>
      value is Uint8List ? base64Encode(value) : value;

  static Map<String, dynamic> _decode(
    Uint8List bytes,
    SchemaMigrations migrations,
  ) {
    final data = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    final schema = data['schema'];
    if (data['format'] != 'UangKu/1' ||
        schema is! int ||
        schema < 1 ||
        schema > migrations.version) {
      throw const FormatException('Unsupported backup version');
    }
    final tables = data['tables'];
    if (tables is! Map<String, dynamic>) throw const FormatException();
    if (schema < migrations.version) {
      upgradeBackupTables(migrations, schema, tables);
    }
    return data;
  }

  static Future<BackupData> read(AppDatabase db, Uint8List bytes) async {
    if (bytes.length < 256 * 1024) return BackupData.parse(db, bytes);
    final migrations = db.migrations;
    final data = await Isolate.run(() => _decode(bytes, migrations));
    return BackupData._validate(db, data);
  }

  factory BackupData.parse(AppDatabase db, Uint8List bytes) =>
      BackupData._validate(db, _decode(bytes, db.migrations));

  factory BackupData._validate(AppDatabase db, Map<String, dynamic> data) {
    final tables = data['tables'] as Map<String, dynamic>;
    if (tables.length != db.allTables.length) throw const FormatException();
    for (final table in db.allTables) {
      final fields = table.$columns;
      final columns = fields.map((c) => c.name).toList();
      for (final row in alignBackupRows(
        tables[table.actualTableName],
        columns,
      )) {
        for (var i = 0; i < columns.length; i++) {
          final column = fields[i];
          final value = row[i];
          if (value == null && column.$nullable) continue;
          if (column.type == DriftSqlType.blob && value is String) {
            row[i] = base64Decode(value);
          } else if (!switch (column.type) {
            DriftSqlType.string => value is String,
            DriftSqlType.blob => value is Uint8List,
            DriftSqlType.double => value is double,
            DriftSqlType.int => value is int,
            DriftSqlType.bool => value is int && (value == 0 || value == 1),
            _ => false,
          }) {
            throw const FormatException();
          }
        }
        // Exercise the installed Drift converters before changing any rows.
        table.map(Map<String, dynamic>.fromIterables(columns, row));
      }
    }
    final settings = Map<String, String>.from(data['preferences'] as Map);
    if (!portablePreferenceKeys.containsAll(settings.keys) ||
        settings[setupKey] != 'complete') {
      throw const FormatException();
    }
    return BackupData._(
      DateTime.parse(data['created'] as String),
      settings,
      BackupAppearance.parse(data['appearance']),
      tables,
    );
  }

  // SQLite rolls back the entire replacement on any constraint failure.
  // Keep a durable preference handoff in the same commit so a killed app
  // can finish applying settings on the next launch.
  Future<BackupCounts> restore(
    AppDatabase db,
    AppPreferences preferences, {
    RestoreMode mode = RestoreMode.replace,
    bool restoreSettingsOnMerge = false,
    void Function()? onAppearanceError,
    void Function(double fraction)? onProgress,
  }) async {
    final total = _rowCount;
    var processed = 0;
    void advance(int count) {
      processed += count;
      if (total > 0) onProgress?.call(processed / total);
    }

    final result = await db.transaction(() async {
      if (mode == RestoreMode.merge) {
        final merge = _BackupMerge(db, _tables);
        final added = await merge.run(advance);
        await _checkIntegrity(db);
        if (restoreSettingsOnMerge) {
          await _stageSettings(db, merge.remapSettings(_preferences));
        }
        return added;
      }
      await db.customStatement('PRAGMA defer_foreign_keys = ON');
      for (final table in ['icons', 'banks']) {
        await db.customStatement('DROP TRIGGER trg_${table}_protect_builtin');
      }
      for (final table in db.allTables.toList().reversed) {
        await db.customStatement('DELETE FROM "${table.actualTableName}"');
      }
      for (final sql in schemaSql.where(
        (s) => s.contains('_protect_builtin'),
      )) {
        await db.customStatement(sql);
      }
      for (final table in db.allTables) {
        final name = table.actualTableName;
        await _insertRows(
          db,
          table,
          (_tables[name]['rows'] as List).cast<List>(),
          advance,
        );
      }
      await _checkIntegrity(db);
      await _stageSettings(db, _preferences);
      return counts;
    });
    db.notifyUpdates({
      for (final table in db.allTables) TableUpdate.onTable(table),
    });
    if (mode == RestoreMode.merge && !restoreSettingsOnMerge) return result;
    try {
      await finishPendingRestore(
        db,
        preferences,
        onAppearanceError: onAppearanceError,
      );
    } catch (_) {
      throw const PendingRestoreException();
    }
    return result;
  }

  Future<void> _stageSettings(
    AppDatabase db,
    Map<String, String> settings,
  ) async {
    await db.customStatement(
      'CREATE TABLE IF NOT EXISTS pending_restore (data TEXT NOT NULL)',
    );
    await db.customStatement('DELETE FROM pending_restore');
    await db.customStatement('INSERT INTO pending_restore VALUES (?)', [
      jsonEncode({...settings, 'appearance': _appearance.toJson()}),
    ]);
  }

  static Future<void> _checkIntegrity(AppDatabase db) async {
    if ((await db.customSelect('PRAGMA foreign_key_check').get()).isNotEmpty ||
        (await db.customSelect('PRAGMA integrity_check').getSingle())
                .data
                .values
                .single !=
            'ok') {
      throw const FormatException();
    }
  }

  static Future<void> _insertRows(
    AppDatabase db,
    TableInfo table,
    List<List> rows,
    void Function(int) advance,
  ) async {
    final columns = table.$columns.map((c) => '"${c.name}"').join(',');
    final slots = List.filled(table.$columns.length, '?').join(',');
    final sql =
        'INSERT INTO "${table.actualTableName}" ($columns) VALUES ($slots)';
    for (var start = 0; start < rows.length; start += 250) {
      await db.batch((batch) {
        for (final row in rows.skip(start).take(250)) {
          batch.customStatement(sql, row);
        }
      });
      advance((rows.length - start).clamp(0, 250));
    }
  }

  static Future<void> finishPendingRestore(
    AppDatabase db,
    AppPreferences preferences, {
    void Function()? onAppearanceError,
  }) async {
    final pending = await db
        .customSelect(
          "SELECT 1 FROM sqlite_master WHERE type='table' AND name='pending_restore'",
        )
        .getSingleOrNull();
    if (pending == null) return;
    final row = await db
        .customSelect('SELECT data FROM pending_restore')
        .getSingle();
    final settings = jsonDecode(row.read<String>('data')) as Map;
    final appearance = BackupAppearance.parse(settings.remove('appearance'));
    await preferences.replacePortable(Map<String, String>.from(settings));
    final applied = await appearance.apply();
    await db.customStatement('DROP TABLE pending_restore');
    if (!applied) onAppearanceError?.call();
  }
}

class PendingRestoreException implements Exception {
  const PendingRestoreException();
}
