import 'package:drift/drift.dart';

import '../../assets/category_icons.dart';
import '../app_database.dart';
import '../tables.dart';

part 'categories_dao.g.dart';

@DriftAccessor(tables: [Categories, AppIcons])
class CategoriesDao extends DatabaseAccessor<AppDatabase>
    with _$CategoriesDaoMixin {
  CategoriesDao(super.attachedDatabase);

  /// Flat list (group by parentId in the UI for a tree).
  Stream<List<Category>> watchCategories({
    CategoryType? type,
    bool includeArchived = false,
  }) {
    final q = select(categories)
      ..orderBy([
        (t) => OrderingTerm.asc(t.sortOrder),
        (t) => OrderingTerm.asc(t.name),
      ]);
    q.where((t) {
      Expression<bool> e = const Constant(true);
      if (type != null) e = e & t.type.equalsValue(type);
      if (!includeArchived) e = e & t.isArchived.equals(false);
      return e;
    });
    return q.watch();
  }

  Stream<List<CategoryWithIcon>> watchCategoriesWithIcon({
    CategoryType? type,
    bool includeArchived = false,
  }) {
    final q = select(
      categories,
    ).join([leftOuterJoin(appIcons, appIcons.id.equalsExp(categories.iconId))]);
    final conds = <Expression<bool>>[];
    if (type != null) conds.add(categories.type.equalsValue(type));
    if (!includeArchived) conds.add(categories.isArchived.equals(false));
    if (conds.isNotEmpty) q.where(conds.reduce((a, b) => a & b));
    q.orderBy([
      OrderingTerm.asc(categories.sortOrder),
      OrderingTerm.asc(categories.name),
    ]);
    return q.watch().map(
      (rows) => rows
          .map(
            (r) => CategoryWithIcon(
              r.readTable(categories),
              r.readTableOrNull(appIcons),
            ),
          )
          .toList(),
    );
  }

  Future<Category?> getCategory(int id) =>
      (select(categories)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<Category?> findLoanCategory(LoanEntryKind entry) =>
      (select(categories)..where(
            (t) =>
                t.parentId.isNull() &
                t.type.equalsValue(entry.categoryType) &
                t.name.lower().equals(entry.categoryName.toLowerCase()),
          ))
          .getSingleOrNull();

  Future<int> loanCategoryId(LoanEntryKind entry) async {
    final existing = await findLoanCategory(entry);
    if (existing != null) return existing.id;

    final icon = await getOrCreateGlyphIcon(
      entry.isRepayment ? CategoryGlyph.repayment : CategoryGlyph.debt,
    );
    await into(categories).insert(
      CategoriesCompanion.insert(
        name: entry.categoryName,
        type: entry.categoryType,
        iconId: Value(icon.id),
        sortOrder: Value(entry.isRepayment ? 21 : 20),
      ),
      mode: InsertMode.insertOrIgnore,
    );
    return (await findLoanCategory(entry))!.id;
  }

  Future<int> addCategory({
    required String name,
    required CategoryType type,
    int? parentId,
    int? iconId,
    String? color,
    int sortOrder = 0,
  }) => into(categories).insert(
    CategoriesCompanion.insert(
      name: name,
      type: type,
      parentId: Value(parentId),
      iconId: Value(iconId),
      color: Value(color),
      sortOrder: Value(sortOrder),
    ),
  );

  Future<CategoryWithIcon> createUserCategory({
    required String name,
    required CategoryType type,
    required CategoryGlyph glyph,
  }) => transaction(() async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.runes.length > 80) {
      throw ArgumentError('Enter a category name of 1 to 80 characters.');
    }
    if (type == CategoryType.other) {
      throw ArgumentError('Choose an income or expense category.');
    }

    final sameType = await (select(
      categories,
    )..where((table) => table.type.equalsValue(type))).get();
    if (sameType.any(
      (row) => row.name.toLowerCase() == trimmed.toLowerCase(),
    )) {
      throw StateError('A category with this name already exists.');
    }

    final icon = await getOrCreateGlyphIcon(glyph);
    final category = await into(categories).insertReturning(
      CategoriesCompanion.insert(
        name: trimmed,
        type: type,
        iconId: Value(icon.id),
        sortOrder: const Value(90),
      ),
    );
    return CategoryWithIcon(category, icon);
  });

  /// Stores the stable glyph key used by both preset and custom categories.
  Future<AppIcon> getOrCreateGlyphIcon(CategoryGlyph glyph) async {
    await into(appIcons).insert(
      AppIconsCompanion.insert(
        kind: IconKind.asset,
        name: glyph.label,
        value: Value(glyph.assetKey),
        isBuiltin: const Value(true),
      ),
      mode: InsertMode.insertOrIgnore,
    );
    return (select(appIcons)..where(
          (table) =>
              table.kind.equalsValue(IconKind.asset) &
              table.value.equals(glyph.assetKey),
        ))
        .getSingle();
  }

  Future<void> updateCategory(int id, CategoriesCompanion changes) =>
      (update(categories)..where((t) => t.id.equals(id))).write(changes);

  Future<void> setArchived(int id, bool archived) =>
      updateCategory(id, CategoriesCompanion(isArchived: Value(archived)));

  /// Throws if the category still has sub-categories. Transactions that used it
  /// become "uncategorised" automatically.
  Future<void> deleteCategory(int id) async {
    final children =
        await (selectOnly(categories)
              ..addColumns([categories.id.count()])
              ..where(categories.parentId.equals(id)))
            .map((r) => r.read(categories.id.count()))
            .getSingle();
    if ((children ?? 0) > 0) {
      throw StateError(
        'Category has sub-categories - move or delete them first',
      );
    }
    await (delete(categories)..where((t) => t.id.equals(id))).go();
  }
}
