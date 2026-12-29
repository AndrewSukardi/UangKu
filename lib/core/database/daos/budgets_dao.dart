import 'dart:convert';

import 'package:drift/drift.dart';

import '../app_database.dart';
import '../sql_objects.dart';
import '../exchange_rates.dart';
import '../tables.dart';

part 'budgets_dao.g.dart';

typedef BudgetOverrun = ({BudgetProgress budget, int projectedMinor});

@DriftAccessor(
  tables: [Budgets, BudgetWallets, Categories, Wallets, Transactions],
)
class BudgetsDao extends DatabaseAccessor<AppDatabase> with _$BudgetsDaoMixin {
  BudgetsDao(super.attachedDatabase);

  Stream<List<Budget>> watchBudgets({
    bool activeOnly = true,
    Set<int> walletIds = const {},
    Set<int> categoryIds = const {},
  }) {
    final q = select(budgets)..orderBy([(t) => OrderingTerm.asc(t.name)]);
    if (activeOnly) q.where((t) => t.isActive.equals(true));
    if (categoryIds.isNotEmpty) {
      q.where((b) => b.categoryId.isNull() | b.categoryId.isIn(categoryIds));
    }
    if (walletIds.isNotEmpty) {
      final scope = budgetWallets;
      final restricted = selectOnly(scope)..addColumns([scope.budgetId]);
      final matching = selectOnly(scope)
        ..addColumns([scope.budgetId])
        ..where(scope.walletId.isIn(walletIds));
      q.where(
        (b) =>
            b.id.isInQuery(matching) |
            (b.id.isNotInQuery(restricted) &
                (b.walletId.isNull() | b.walletId.isIn(walletIds))),
      );
    }
    return q.watch();
  }

  Future<Budget?> getBudget(int id) =>
      (select(budgets)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<({Budget budget, List<int>? walletIds})?> getBudgetWithWallets(
    int id,
  ) => transaction(() async {
    final budget = await getBudget(id);
    if (budget == null) return null;
    return (budget: budget, walletIds: await _selectedWalletIds(budget));
  });

  // Null represents all wallets in the budget currency.
  Future<List<int>?> _selectedWalletIds(Budget budget) async {
    final rows = await (select(
      budgetWallets,
    )..where((t) => t.budgetId.equals(budget.id))).get();
    if (rows.isEmpty) {
      final walletId = budget.walletId;
      return walletId == null ? null : [walletId];
    }
    return [for (final row in rows) ?row.walletId];
  }

  /// [categoryId] null = overall budget (all expenses); a category includes its
  /// sub-categories. With neither [walletIds] nor [walletId], the budget covers
  /// all wallets in [currency].
  Future<int> addBudget({
    required String name,
    required String currency,
    required int amountMinor,
    required BudgetPeriod period,
    bool isCombined = false,
    int? categoryId,
    int? walletId,
    Iterable<int>? walletIds,
    int startDay = 1, // monthly only: 1..28 (e.g. payday)
    int alertPercent = 80,
  }) => transaction(() async {
    final selected = _walletSelection(
      walletIds,
      hasLegacyWallet: walletId != null,
    );
    if (!isCombined) {
      await _checkWalletCurrencies(selected ?? [?walletId], currency);
    }
    final id = await into(budgets).insert(
      BudgetsCompanion.insert(
        name: name,
        currency: currency,
        amountMinor: amountMinor,
        period: period,
        isCombined: Value(isCombined),
        categoryId: Value(categoryId),
        walletId: Value(walletId),
        startDay: Value(startDay),
        alertPercent: Value(alertPercent),
      ),
    );
    if (selected != null) await _writeWalletSelection(id, selected);
    return id;
  });

  Future<void> updateBudget(
    int id,
    BudgetsCompanion changes, {
    Iterable<int>? walletIds,
  }) => transaction(() async {
    final selected = _walletSelection(
      walletIds,
      hasLegacyWallet: changes.walletId.present,
    );
    if (selected != null ||
        changes.walletId.present ||
        changes.currency.present ||
        changes.isCombined.present) {
      final existing = await getBudget(id);
      if (existing == null) return;
      final Iterable<int> ids =
          selected ??
          (changes.walletId.present
              ? [?changes.walletId.value]
              : await _selectedWalletIds(existing) ?? const []);
      if (!(changes.isCombined.present
          ? changes.isCombined.value
          : existing.isCombined)) {
        await _checkWalletCurrencies(
          ids,
          changes.currency.present ? changes.currency.value : existing.currency,
        );
      }
    }
    await (update(budgets)..where((t) => t.id.equals(id))).write(
      selected == null
          ? changes
          : changes.copyWith(walletId: const Value(null)),
    );
    if (selected != null || changes.walletId.present) {
      await _writeWalletSelection(id, selected ?? const {});
    }
  });

  Set<int>? _walletSelection(
    Iterable<int>? ids, {
    required bool hasLegacyWallet,
  }) {
    if (ids == null) return null;
    final selected = ids.toSet();
    if (selected.isEmpty || hasLegacyWallet) {
      throw ArgumentError(
        'Provide one or more wallet IDs as the budget selection.',
      );
    }
    return selected;
  }

  Future<void> _checkWalletCurrencies(
    Iterable<int> ids,
    String currency,
  ) async {
    if (ids.isEmpty) return;
    final matching = await (select(
      wallets,
    )..where((t) => t.id.isIn(ids) & t.currency.equals(currency))).get();
    if (matching.length != ids.length) {
      throw ArgumentError('Choose wallets in $currency.');
    }
  }

  Future<void> _writeWalletSelection(int budgetId, Set<int> walletIds) async {
    await (delete(
      budgetWallets,
    )..where((t) => t.budgetId.equals(budgetId))).go();
    if (walletIds.isEmpty) return;
    await batch(
      (batch) => batch.insertAll(budgetWallets, [
        for (final id in walletIds)
          BudgetWalletsCompanion.insert(
            budgetId: budgetId,
            walletId: Value(id),
          ),
      ]),
    );
  }

  Future<void> setActive(int id, bool active) =>
      updateBudget(id, BudgetsCompanion(isActive: Value(active)));

  // Period boundaries depend on today's date: re-subscribe (or invalidate the provider)
  // when the app resumes on a new day.
  Stream<List<BudgetProgress>> watchProgress() {
    return customSelect(
      'SELECT * FROM v_budget_wallet_progress ORDER BY used_percent DESC',
      readsFrom: {
        budgets,
        budgetWallets,
        categories,
        transactions,
        wallets,
        attachedDatabase.exchangeRates,
      },
    ).watch().asyncMap(_progress);
  }

  /// Compare spending in a calendar range with the currently active limits.
  /// This does not change the configured cycle used by the Budgets page.
  Stream<List<BudgetProgress>> watchRangeProgress({
    required DateTime from,
    required DateTime toExclusive,
    required BudgetPeriod period,
    Set<int> walletIds = const {},
    Set<int> categoryIds = const {},
  }) => customSelect(
    budgetRangeProgressSql,
    variables: [
      Variable.withString(jsonEncode(walletIds.toList())),
      Variable.withString(jsonEncode(categoryIds.toList())),
      Variable.withString(toDbLocal(from)),
      Variable.withString(toDbLocal(toExclusive)),
      Variable.withString(const BudgetPeriodConverter().toSql(period)),
    ],
    readsFrom: {
      budgets,
      budgetWallets,
      categories,
      transactions,
      wallets,
      attachedDatabase.exchangeRates,
    },
  ).watch().asyncMap(_progress);

  /// Charges may span several cycles when posting overdue card installments.
  Future<List<BudgetOverrun>> expenseOverruns({
    required int walletId,
    required int? categoryId,
    required List<({DateTime date, int amountMinor})> charges,
  }) async {
    RateBook? rates;
    String? source;
    final projections = <(int, String), BudgetOverrun>{};
    for (final charge in charges) {
      final rows = await customSelect(
        budgetExpenseProgressSql,
        variables: [
          Variable.withString(toDbLocal(charge.date)),
          Variable.withInt(walletId),
          Variable<int>(categoryId),
        ],
      ).get();
      for (final row in rows) {
        if (row.read<bool>('is_combined')) {
          rates ??= await attachedDatabase.loadRates();
          source ??= (await attachedDatabase.walletsDao.getWallet(
            walletId,
          ))!.currency;
        }
        final missing = <String>{};
        final budget = _toProgress(row, rates, missing: missing);
        final amount = budget.isCombined
            ? rates!.convert(
                charge.amountMinor,
                source!,
                budget.currency,
                toDbLocal(charge.date),
              )
            : charge.amountMinor;
        if (amount == null) missing.add(source!);
        final key = (budget.budgetId, budget.periodStart);
        missing.addAll(projections[key]?.budget.missingRates ?? const {});
        final used = projections[key]?.projectedMinor ?? budget.spentMinor;
        projections[key] = (
          budget: budget,
          projectedMinor: used + (amount ?? 0),
        );
      }
    }
    return projections.values
        .where(
          (item) =>
              item.budget.missingRates.isNotEmpty ||
              item.projectedMinor > item.budget.budgetMinor,
        )
        .toList();
  }

  Stream<BudgetProgress?> watchProgressFor(int budgetId) {
    return customSelect(
      'SELECT * FROM v_budget_wallet_progress WHERE budget_id = ?',
      variables: [Variable.withInt(budgetId)],
      readsFrom: {
        budgets,
        budgetWallets,
        categories,
        transactions,
        wallets,
        attachedDatabase.exchangeRates,
      },
    ).watch().asyncMap(_progress).map((rows) => rows.firstOrNull);
  }

  Future<List<BudgetProgress>> _progress(List<QueryRow> rows) async {
    final rates = rows.any((r) => r.read<bool>('is_combined'))
        ? await attachedDatabase.loadRates()
        : null;
    return [for (final row in rows) _toProgress(row, rates)]
      ..sort((a, b) => b.usedPercent.compareTo(a.usedPercent));
  }

  // Convert each charge before summing so budget rounding matches Analytics.
  BudgetProgress _toProgress(
    QueryRow r,
    RateBook? rates, {
    Set<String>? missing,
  }) {
    final currency = r.read<String>('currency');
    final limit = r.read<int>('budget_minor');
    var spent = r.read<int>('spent_minor');
    missing ??= {};
    if (r.readNullable<String>('foreign_charges') case final data?) {
      for (final row in jsonDecode(data) as List) {
        final from = row[0] as String;
        final amount = rates!.convert(
          row[2] as int,
          from,
          currency,
          row[1] as String,
        );
        if (amount == null) {
          missing.add(from);
        } else {
          spent += amount;
        }
      }
    }
    final percent = spent * 100.0 / limit;
    return BudgetProgress(
      isCombined: r.read<bool>('is_combined'),
      missingRates: missing,
      budgetId: r.read<int>('budget_id'),
      name: r.read<String>('name'),
      categoryId: r.readNullable<int>('category_id'),
      walletId: r.readNullable<int>('wallet_id'),
      walletIds: switch (r.readNullable<String>('wallet_ids')) {
        null => null,
        '' => const [],
        final ids => ids.split(',').map(int.parse).toList(growable: false),
      },
      currency: r.read<String>('currency'),
      periodStart: r.read<String>('period_start'),
      periodEnd: r.read<String>('period_end'),
      budgetMinor: limit,
      spentMinor: spent,
      remainingMinor: limit - spent,
      usedPercent: (percent * 10).round() / 10,
      status: spent > limit
          ? 'over'
          : percent >= r.read<int>('alert_percent')
          ? 'warning'
          : 'ok',
    );
  }
}
