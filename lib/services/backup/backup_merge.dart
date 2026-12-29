part of 'backup_data.dart';

typedef _Row = Map<String, dynamic>;

/// Runs in the same transaction as the integrity checks. Import in Drift's
/// dependency order. A backup ID must never resolve to a coincidental local ID.
class _BackupMerge {
  _BackupMerge(this.db, this.tables);
  final AppDatabase db;
  final Map<String, dynamic> tables;
  final _ids = <String, Map<int, int>>{};
  final _inserted = <String, Set<int>>{};
  final _currencies = <String>{};

  static const _references = {
    'icon_id': 'icons',
    'bank_id': 'banks',
    'parent_id': 'categories',
    'category_id': 'categories',
    'wallet_id': 'wallets',
    'to_wallet_id': 'wallets',
    'plan_id': 'payment_plans',
    'plan_payment_id': 'plan_payments',
    'recurring_rule_id': 'recurring_rules',
    'rule_id': 'recurring_rules',
    'transaction_id': 'transactions',
    'budget_id': 'budgets',
  };

  Future<BackupCounts> run(void Function(int) advance) async {
    final sequences = {
      for (final row
          in await db
              .customSelect('SELECT name, seq FROM sqlite_sequence')
              .get())
        row.read<String>('name'): row.read<int>('seq'),
    };
    for (final table in db.allTables) {
      final name = table.actualTableName;
      final columns = table.$columns.map((c) => c.name).toList();
      final source = (tables[name]['rows'] as List).cast<List>();
      if (name == 'transaction_photos') {
        // Restore all positions for new transactions. Keep local edits and
        // removals when a transaction already exists on this phone.
        final additions = <List>[];
        for (final values in source) {
          final row = _Row.fromIterables(columns, values);
          _remap(row);
          if (_inserted['transactions']!.contains(row['transaction_id'])) {
            additions.add([for (final column in columns) row[column]]);
          }
        }
        advance(source.length - additions.length);
        await BackupData._insertRows(db, table, additions, advance);
        continue;
      }
      if (name == 'currencies') {
        final units = {
          for (final c in await db.select(db.currencies).get())
            c.code: c.minorUnit,
        };
        final additions = <List>[];
        for (final row in source) {
          final code = row[columns.indexOf('code')] as String;
          if (!_currencies.add(code)) throw const FormatException();
          if (!units.containsKey(code)) {
            additions.add(row);
          } else if (units[code] != row[columns.indexOf('minor_unit')]) {
            // Never reinterpret imported amounts at another decimal scale.
            throw const FormatException();
          }
        }
        advance(source.length - additions.length);
        await BackupData._insertRows(db, table, additions, advance);
        continue;
      }
      final mapping = _ids[name] = {};
      final inserted = _inserted[name] = {};
      if (source.isEmpty) continue;

      final matches = <Object, int>{};
      final walletNames = <String>{};
      final walletCurrencies = <int, String>{};
      var lastId = sequences[name] ?? 0;
      // For large history tables only load the local identity columns.
      final fields =
          columns.contains('uuid') &&
              !const {'wallets', 'banks', 'categories'}.contains(name)
          ? 'id, uuid'
          : '*';
      for (final result
          in await db.customSelect('SELECT $fields FROM "$name"').get()) {
        final row = result.data;
        final id = row['id'] as int;
        if (id > lastId) lastId = id;
        for (final key in _keys(name, row)) {
          matches[key] = id;
        }
        if (name == 'wallets') {
          walletCurrencies[id] = row['currency'] as String;
          if (row['is_archived'] == 0) {
            walletNames.add((row['name'] as String).toLowerCase());
          }
        }
      }

      final additions = <List>[];
      final incoming = source.map(
        (values) => _Row.fromIterables(columns, values),
      );
      final rows = name == 'categories' ? _parentsFirst(incoming) : incoming;
      var scanned = 0;
      for (final row in rows) {
        // Yield between chunks so the progress animation can keep painting.
        if (++scanned % 500 == 0) await Future<void>.delayed(Duration.zero);
        final old = row['id'] as int;
        if (mapping.containsKey(old)) throw const FormatException();
        _remap(row);
        // Adjustments are already folded into the wallet's stored opening.
        // A matched parent's settings and their child rows stay together.
        if (name == 'wallet_reconciliations' &&
                !_inserted['wallets']!.contains(row['wallet_id']) ||
            name == 'budget_wallets' &&
                !_inserted['budgets']!.contains(row['budget_id']) ||
            name == 'recurring_rule_dates' &&
                !_inserted['recurring_rules']!.contains(row['rule_id'])) {
          continue;
        }
        final keys = _keys(name, row).toList();
        final existing = keys
            .map((key) => matches[key])
            .whereType<int>()
            .firstOrNull;
        if (existing != null) {
          if (name == 'wallets' &&
              walletCurrencies[existing] != row['currency']) {
            throw const FormatException('Conflicting wallet currencies');
          }
          mapping[old] = existing;
          continue;
        }

        if (name == 'wallets' && row['is_archived'] == 0) {
          // Matching names do not prove that two accounts are the same.
          final original = row['name'] as String;
          var candidate = original;
          var suffix = 2;
          while (!walletNames.add(candidate.toLowerCase())) {
            final tail = ' ($suffix)';
            candidate =
                String.fromCharCodes(original.runes.take(80 - tail.length)) +
                tail;
            suffix++;
          }
          row['name'] = candidate;
        }
        final id = ++lastId;
        row['id'] = id;
        inserted.add(id);
        mapping[old] = id;
        for (final key in keys) {
          matches[key] = id;
        }
        additions.add([for (final column in columns) row[column]]);
      }
      advance(source.length - additions.length);
      await BackupData._insertRows(db, table, additions, advance);
    }
    return (
      wallets: _inserted['wallets']!.length,
      transactions: _inserted['transactions']!.length,
    );
  }

  Map<String, String> remapSettings(Map<String, String> source) {
    final settings = {...source};
    for (final key in [lastWalletKey, pinnedWalletKey]) {
      final original = settings.remove(key);
      if (original == null) continue;
      final id = _ids['wallets']?[int.tryParse(original)];
      if (id != null) settings[key] = '$id';
    }
    return settings;
  }

  void _remap(_Row row) {
    for (final column in const ['currency', 'source', 'destination']) {
      if (row[column] != null && !_currencies.contains(row[column])) {
        throw const FormatException();
      }
    }
    for (final ref in _references.entries) {
      final id = row[ref.key];
      if (id == null) continue;
      row[ref.key] = _ids[ref.value]?[id] ?? (throw const FormatException());
    }
  }

  // UUIDs survive edits and transfers. Seed data is independently generated on
  // each phone, so it also needs its natural key (e.g. bank code).
  Iterable<Object> _keys(String table, _Row row) sync* {
    if (row['uuid'] case final String uuid) yield uuid;
    switch (table) {
      case 'icons':
        yield (
          row['kind'],
          row['value'] ?? base64Encode(row['image'] as Uint8List),
        );
      case 'banks':
        if (row['code'] != null) yield ('code', row['code']);
      case 'categories':
        yield (
          row['parent_id'],
          row['type'],
          (row['name'] as String).toLowerCase(),
        );
      case 'exchange_rates':
        yield (
          row['source'],
          row['destination'],
          row['effective_at'],
          row['rate'],
        );
      case 'plan_payments':
        yield (row['plan_id'], row['seq']);
      case 'card_statements':
        yield (row['wallet_id'], row['due_date']);
      case 'card_reminders':
        yield (row['wallet_id'], row['event'], row['days_before']);
    }
  }

  // A category may have been moved under one created later.
  Iterable<_Row> _parentsFirst(Iterable<_Row> rows) sync* {
    final children = <int?, List<_Row>>{};
    var count = 0;
    for (final row in rows) {
      (children[row['parent_id'] as int?] ??= []).add(row);
      count++;
    }
    final queue = children.remove(null) ?? <_Row>[];
    for (var i = 0; i < queue.length; i++) {
      final row = queue[i];
      yield row;
      queue.addAll(children.remove(row['id']) ?? const []);
    }
    if (queue.length != count) throw const FormatException();
  }
}
