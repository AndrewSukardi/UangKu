import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

import 'package:UangKu/core/assets/category_icons.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/initial_schema.dart';
import 'package:UangKu/l10n/display_names.dart';
import 'package:UangKu/l10n/messages.dart';

void main() {
  test(
    'default categories have icons, translations and matching parents',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final locale = Intl.defaultLocale;
      addTearDown(() => Intl.defaultLocale = locale);

      for (final type in [CategoryType.expense, CategoryType.income]) {
        final items = await db.categoriesDao
            .watchCategoriesWithIcon(type: type)
            .first;
        final byName = {
          for (final item in items) item.category.name: item.category,
        };
        expect(byName, hasLength(items.length));
        final groups = type == CategoryType.expense
            ? {
                'Food delivery': 'Food & Drink',
                'Rent': 'Housing',
                'Childcare': 'Family',
              }
            : {
                'Dividends': 'Investment',
                'Freelance': 'Side income',
                'Overtime': 'Salary',
              };
        for (final entry in groups.entries) {
          expect(byName[entry.key]!.parentId, byName[entry.value]!.id);
        }
        for (final item in items) {
          final key = item.icon!.value;
          expect(CategoryGlyph.resolve(key).assetKey, key);
          final category = item.category;
          final names = translations[category.name]!;
          Intl.defaultLocale = 'id';
          expect(category.displayName, names.$1, reason: category.name);
          Intl.defaultLocale = 'zh';
          expect(category.displayName, names.$2, reason: category.name);
        }
      }
    },
  );

  test(
    'v1 upgrade respects existing names, archived groups and missing parents',
    () async {
      final db = AppDatabase(
        NativeDatabase.memory(
          setup: (sqlite) {
            for (final sql in initialTableSql) {
              sqlite.execute(sql);
            }
            sqlite.userVersion = 1;
            sqlite.execute('''
        INSERT INTO categories (uuid, created_at, updated_at, id, name, type, is_archived, sort_order)
        VALUES
          ('a', '2026-01-01', '2026-01-01', 1, 'Food & Drink', 'expense', 0, 1),
          ('b', '2026-01-01', '2026-01-01', 2, 'Health', 'expense', 1, 6),
          ('c', '2026-01-01', '2026-01-01', 3, 'Makan di luar', 'expense', 0, 90),
          ('d', '2026-01-01', '2026-01-01', 4, 'Family', 'expense', 0, 90),
          ('e', '2026-01-01', '2026-01-01', 5, 'FREELANCE', 'income', 1, 90)
      ''');
          },
        ),
      );
      addTearDown(db.close);
      final rows = await db.select(db.categories).get();
      final names = {for (final row in rows) row.name: row};
      expect(names['Food delivery']!.parentId, 1);
      expect(names['Makan di luar']!.id, 3);
      expect(names['Family']!.id, 4);
      final locale = Intl.defaultLocale;
      addTearDown(() => Intl.defaultLocale = locale);
      Intl.defaultLocale = 'id';
      expect(names['Family']!.displayName, 'Family');
      expect(names['FREELANCE']!.isArchived, isTrue);
      expect(names['Sales']!.parentId, names['Side income']!.id);
      for (final skipped in [
        'Dining out',
        'Medicine',
        'Rent',
        'Childcare',
        'Freelance',
      ]) {
        expect(names, isNot(contains(skipped)));
      }
      expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
    },
  );
}
