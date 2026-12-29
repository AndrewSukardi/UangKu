import 'dart:convert';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:sqlite3/sqlite3.dart';

import 'package:UangKu/core/database/initial_schema.dart';
import 'package:UangKu/core/database/schema_migrations.dart';

/// Rebuild the source layout from trusted app SQL. The file supplies only
/// bound values. No backup SQL or identifier is ever executed.
void upgradeBackupTables(
  SchemaMigrations migrations,
  int source,
  Map<String, dynamic> tables,
) {
  final remaining = migrations.between(source, migrations.version);
  final db = sqlite3.openInMemory();
  try {
    db.execute('PRAGMA foreign_keys = OFF');
    db.execute('BEGIN');
    for (final sql in initialTableSql.followedBy(
      migrations.between(1, source),
    )) {
      db.execute(sql);
    }

    final names = _tableNames(db);
    if (tables.length != names.length || !names.every(tables.containsKey)) {
      throw const FormatException('Incomplete backup schema');
    }
    // Earlier steps may have inserted defaults. This file already contains
    // those rows and any edits the user made to them.
    if (source > 1) {
      for (final name in names) {
        db.execute('DELETE FROM ${_quote(name)}');
      }
      db.execute('DELETE FROM sqlite_sequence');
    }
    for (final name in names) {
      final fields = db.select('SELECT * FROM pragma_table_info(?)', [name]);
      final columns = [for (final field in fields) field['name'] as String];
      final rows = alignBackupRows(tables.remove(name), columns);
      if (rows.isEmpty) continue;
      final slots = List.filled(columns.length, '?').join(',');
      final insert = db.prepare(
        'INSERT INTO ${_quote(name)} (${columns.map(_quote).join(',')}) VALUES ($slots)',
      );
      try {
        final types = [for (final field in fields) field['type'] as String];
        final required = [
          for (final field in fields) field['notnull'] == 1 || field['pk'] != 0,
        ];
        for (final row in rows) {
          for (var i = 0; i < types.length; i++) {
            final value = row[i];
            // A NULL integer primary key would silently allocate a new ID.
            if (value == null && !required[i]) continue;
            if (types[i] == 'BLOB' && value is String) {
              row[i] = base64Decode(value);
            } else if (!switch (types[i]) {
              'TEXT' => value is String,
              'INTEGER' => value is int,
              'REAL' => value is num,
              _ => false,
            }) {
              // SQLite affinity would otherwise silently coerce bad input.
              throw const FormatException('Invalid backup value');
            }
          }
          insert.execute(row);
        }
      } finally {
        insert.close();
      }
    }
    _checkReferences(db);
    for (final sql in remaining) {
      db.execute(sql);
    }
    _checkReferences(db);
    db.execute('COMMIT');
    for (final name in _tableNames(db)) {
      final result = db.select('SELECT * FROM ${_quote(name)}');
      tables[name] = {'columns': result.columnNames, 'rows': result.rows};
    }
  } on SqliteException {
    throw const FormatException('Could not migrate backup');
  } finally {
    db.close();
  }
}

void _checkReferences(Database db) {
  if (db.select('PRAGMA foreign_key_check').isNotEmpty) {
    throw const FormatException('Invalid backup references');
  }
}

String _quote(String name) => '"${name.replaceAll('"', '""')}"';

List<String> _tableNames(Database db) => [
  for (final row in db.select(
    "SELECT name FROM sqlite_master WHERE type='table' AND name NOT GLOB 'sqlite_*'",
  ))
    row['name'] as String,
];

/// Validate the complete layout and match values by column name. SQLite
/// ALTER TABLE and a fresh Drift install may have different column orders.
List<List> alignBackupRows(Object? table, List<String> columns) {
  if (table is! Map || table['columns'] is! List || table['rows'] is! List) {
    throw const FormatException('Missing backup table');
  }
  final names = table['columns'] as List;
  final rows = table['rows'] as List;
  final aligned = listEquals(names, columns);
  if (!aligned &&
      (names.length != columns.length || !names.toSet().containsAll(columns))) {
    throw const FormatException('Incompatible backup columns');
  }
  final indices = aligned ? null : columns.map(names.indexOf).toList();
  for (var i = 0; i < rows.length; i++) {
    final row = rows[i];
    if (row is! List || row.length != columns.length) {
      throw const FormatException('Invalid backup row');
    }
    if (indices != null) {
      rows[i] = [for (final index in indices) row[index]];
    }
  }
  table['columns'] = columns;
  return rows.cast<List>();
}
