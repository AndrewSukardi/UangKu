// Default data inserted once on first launch (onCreate).
import 'package:drift/drift.dart';

import '../assets/category_icons.dart';
import 'app_database.dart';
import 'category_defaults_v2.dart';

Future<void> seedDefaults(AppDatabase db) async {
  await db.batch((b) {
    b.insertAll(db.currencies, [
      CurrenciesCompanion.insert(
        code: 'IDR',
        name: 'Indonesian Rupiah',
        symbol: 'Rp',
        minorUnit: const Value(0),
        zeroShortcut: const Value('000'),
      ),
      CurrenciesCompanion.insert(code: 'USD', name: 'US Dollar', symbol: r'$'),
      CurrenciesCompanion.insert(code: 'EUR', name: 'Euro', symbol: '€'),
      CurrenciesCompanion.insert(
        code: 'SGD',
        name: 'Singapore Dollar',
        symbol: r'S$',
      ),
      CurrenciesCompanion.insert(
        code: 'MYR',
        name: 'Malaysian Ringgit',
        symbol: 'RM',
      ),
      CurrenciesCompanion.insert(
        code: 'JPY',
        name: 'Japanese Yen',
        symbol: '¥',
        minorUnit: const Value(0),
      ),
      CurrenciesCompanion.insert(
        code: 'GBP',
        name: 'British Pound',
        symbol: '£',
      ),
      CurrenciesCompanion.insert(
        code: 'AUD',
        name: 'Australian Dollar',
        symbol: r'A$',
      ),
      CurrenciesCompanion.insert(
        code: 'CYN',
        name: 'Chinese Yuan',
        symbol: r'¥',
      ),
    ]);
  });

  Future<int> cat(
    String name,
    CategoryType type,
    CategoryGlyph glyph, {
    String? color,
    int? parent,
    int order = 0,
  }) async {
    final icon = await db.categoriesDao.getOrCreateGlyphIcon(glyph);
    return db
        .into(db.categories)
        .insert(
          CategoriesCompanion.insert(
            name: name,
            type: type,
            parentId: Value(parent),
            iconId: Value(icon.id),
            color: Value(color),
            sortOrder: Value(order),
          ),
        );
  }

  const e = CategoryType.expense;
  final food = await cat(
    'Food & Drink',
    e,
    CategoryGlyph.food,
    color: '#F97316',
    order: 1,
  );
  await cat(
    'Groceries',
    e,
    CategoryGlyph.groceries,
    color: '#22C55E',
    order: 2,
  );
  final transport = await cat(
    'Transport',
    e,
    CategoryGlyph.transport,
    color: '#3B82F6',
    order: 3,
  );
  await cat('Housing', e, CategoryGlyph.housing, color: '#8B5CF6', order: 4);
  await cat(
    'Bills & Utilities',
    e,
    CategoryGlyph.bills,
    color: '#EAB308',
    order: 5,
  );
  await cat('Health', e, CategoryGlyph.health, color: '#EF4444', order: 6);
  await cat(
    'Entertainment',
    e,
    CategoryGlyph.entertainment,
    color: '#EC4899',
    order: 7,
  );
  await cat(
    'Education',
    e,
    CategoryGlyph.education,
    color: '#14B8A6',
    order: 8,
  );
  await cat('Shopping', e, CategoryGlyph.shopping, color: '#F43F5E', order: 9);
  await cat('Travel', e, CategoryGlyph.travel, color: '#06B6D4', order: 10);
  await cat('Receivable', e, CategoryGlyph.debt, color: '#059669', order: 20);
  await cat(
    'Debt repayment',
    e,
    CategoryGlyph.repayment,
    color: '#DC2626',
    order: 21,
  );
  await cat('Other', e, CategoryGlyph.tag, color: '#64748B', order: 99);
  await cat('Coffee', e, CategoryGlyph.coffee, parent: food);
  await cat('Fuel', e, CategoryGlyph.fuel, parent: transport);

  const i = CategoryType.income;
  await cat('Salary', i, CategoryGlyph.work, color: '#16A34A', order: 1);
  await cat('Bonus', i, CategoryGlyph.bonus, color: '#0EA5E9', order: 2);
  await cat(
    'Investment',
    i,
    CategoryGlyph.investment,
    color: '#A855F7',
    order: 3,
  );
  await cat('Debt', i, CategoryGlyph.debt, color: '#DC2626', order: 20);
  await cat(
    'Receivable repayment',
    i,
    CategoryGlyph.repayment,
    color: '#059669',
    order: 21,
  );
  await cat('Other', i, CategoryGlyph.tag, color: '#64748B', order: 99);

  const t = CategoryType.other;
  await cat('Transfer', t, CategoryGlyph.transfer, color: '#16A34A');
  await cat('Fee', t, CategoryGlyph.fee, color: '#16A34A');

  await _seedAssetCategories(db);
  for (final statement in categoryDefaultsV2) {
    await db.customStatement(statement);
  }
}

Future<void> _seedAssetCategories(AppDatabase db) async {
  const defaults = {
    'Gold': CategoryGlyph.savings,
    'Silver': CategoryGlyph.medal,
    'Jewelry': CategoryGlyph.accessories,
    'Property': CategoryGlyph.housing,
    'Stocks': CategoryGlyph.investment,
    'Other': CategoryGlyph.tag,
  };
  var order = 0;
  for (final entry in defaults.entries) {
    final icon = await db.categoriesDao.getOrCreateGlyphIcon(entry.value);
    await db.categoriesDao.addCategory(
      name: entry.key,
      type: CategoryType.asset,
      iconId: icon.id,
      sortOrder: ++order,
    );
  }
}
