import 'package:drift/drift.dart';

import '../app_database.dart';
import '../card_billing.dart';
import '../tables.dart';

part 'wallets_dao.g.dart';

/// Wallets of every type. Credit-card details live in CreditCardsDao.
/// Balances are DERIVED (v_wallet_balance), never stored.
@DriftAccessor(
  tables: [Wallets, WalletReconciliations, AppIcons, Banks, Transactions],
)
class WalletsDao extends DatabaseAccessor<AppDatabase> with _$WalletsDaoMixin {
  WalletsDao(super.attachedDatabase);

  // ------------------------------------------------------------------ reads
  Stream<List<Wallet>> watchWallets({bool includeArchived = false}) =>
      _orderedWallets(includeArchived: includeArchived).watch();

  SimpleSelectStatement<$WalletsTable, Wallet> _orderedWallets({
    required bool includeArchived,
  }) {
    final q = select(wallets)
      ..orderBy([
        (t) => OrderingTerm.asc(t.sortOrder),
        (t) => OrderingTerm.asc(t.name),
      ]);
    if (!includeArchived) q.where((t) => t.isArchived.equals(false));
    return q;
  }

  Stream<List<WalletWithIcon>> watchWalletsWithIcon({
    bool includeArchived = false,
    List<String>? excludeTypes, // e.g. ['ewallet', 'bank']
  }) {
    final bankIcon = attachedDatabase.alias(appIcons, 'bank_icon');
    final q = select(wallets).join([
      leftOuterJoin(appIcons, appIcons.id.equalsExp(wallets.iconId)),
      leftOuterJoin(banks, banks.id.equalsExp(wallets.bankId)),
      leftOuterJoin(bankIcon, bankIcon.id.equalsExp(banks.iconId)),
    ]);

    if (!includeArchived) q.where(wallets.isArchived.equals(false));

    if (excludeTypes != null && excludeTypes.isNotEmpty) {
      q.where(wallets.type.isNotIn(excludeTypes));
    }

    q.orderBy([
      OrderingTerm.asc(wallets.sortOrder),
      OrderingTerm.asc(wallets.name),
    ]);

    return q.watch().map(
      (rows) => rows
          .map(
            (r) => WalletWithIcon(
              r.readTable(wallets),
              r.readTableOrNull(appIcons),
              r.readTableOrNull(banks),
              r.readTableOrNull(bankIcon),
            ),
          )
          .toList(),
    );
  }

  Future<Wallet?> getWallet(int id) =>
      (select(wallets)..where((t) => t.id.equals(id))).getSingleOrNull();

  Stream<Wallet?> watchWallet(int id) =>
      (select(wallets)..where((t) => t.id.equals(id))).watchSingleOrNull();

  Stream<List<WalletReconciliation>> watchReconciliations(int? walletId) {
    final query = select(walletReconciliations);
    if (walletId != null) query.where((t) => t.walletId.equals(walletId));
    query.orderBy([
      (t) => OrderingTerm.desc(t.createdAt),
      (t) => OrderingTerm.desc(t.id),
    ]);
    return query.watch();
  }

  // ---------------------------------------------------------------- balances

  Stream<List<WalletBalance>> watchWalletBalances({
    bool includeArchived = false,
  }) => _balances(includeArchived: includeArchived).watch();

  Stream<WalletBalance?> watchWalletBalance(int walletId) =>
      _balances(walletId: walletId).watchSingleOrNull();

  Future<WalletBalance?> getWalletBalance(int walletId, {DateTime? asOf}) =>
      _balances(walletId: walletId, asOf: asOf).getSingleOrNull();

  Selectable<WalletBalance> _balances({
    int? walletId,
    DateTime? asOf,
    bool includeArchived = true,
  }) => customSelect(
    '$walletBillingSql '
    '${walletId != null
        ? 'WHERE b.wallet_id = ? '
        : includeArchived
        ? ''
        : 'WHERE b.is_archived = 0 '}'
    'ORDER BY w.sort_order, b.name',
    variables: [
      Variable.withString(toDbLocal(asOf ?? DateTime.now()).substring(0, 10)),
      if (walletId != null) Variable.withInt(walletId),
    ],
    readsFrom: {
      wallets,
      transactions,
      attachedDatabase.paymentPlans,
      attachedDatabase.planPayments,
    },
  ).map(_toBalance);

  /// Wallets only, per currency: {'IDR': 12500000}
  Stream<Map<String, int>> watchNetWorth() {
    return customSelect(
      'SELECT currency, total_minor FROM v_net_worth',
      readsFrom: {wallets, transactions},
    ).watch().map(_toCurrencyMap);
  }

  /// Wallets + money others owe you - money you owe (active loans only).
  /// Also depends on loans, so it listens to those tables through the database.
  Stream<Map<String, int>> watchNetWorthWithPlans() {
    return customSelect(
      'SELECT currency, total_minor FROM v_net_worth_with_loans',
      readsFrom: {
        wallets,
        transactions,
        attachedDatabase.paymentPlans,
        attachedDatabase.planPayments,
      },
    ).watch().map(_toCurrencyMap);
  }

  // ------------------------------------------------------------------ writes
  Future<int> addWallet({
    required String name,
    required WalletType type,
    required String currency,
    int? iconId,
    int? bankId,
    String? color,
    int initialBalanceMinor = 0,
    bool isEmergency = false,
    bool includeInTotal = true,
    String? note,
    int? creditLimitMinor,
    int? statementDay,
    int? releaseDay,
    int? dueDay,
  }) async {
    final maxOrder =
        await (selectOnly(wallets)..addColumns([wallets.sortOrder.max()]))
            .map((r) => r.read(wallets.sortOrder.max()))
            .getSingle();
    return into(wallets).insert(
      WalletsCompanion.insert(
        name: name,
        type: type,
        currency: currency,
        iconId: Value(iconId),
        bankId: Value(bankId),
        color: Value(color),
        initialBalanceMinor: Value(initialBalanceMinor),
        isEmergency: Value(isEmergency && type != WalletType.creditCard),
        includeInTotal: Value(includeInTotal),
        sortOrder: Value((maxOrder ?? -1) + 1),
        note: Value(note),
        creditLimitMinor: Value(creditLimitMinor),
        statementDay: Value(statementDay),
        releaseDay: Value(releaseDay),
        dueDay: Value(dueDay),
      ),
    );
  }

  Future<void> updateWallet(int id, WalletsCompanion changes) async {
    if (changes.isEmergency.present || changes.type.present) {
      final current = await getWallet(id);
      final type = changes.type.present ? changes.type.value : current?.type;
      if (type == WalletType.creditCard) {
        changes = changes.copyWith(isEmergency: const Value(false));
      }
    }
    await (update(wallets)..where((t) => t.id.equals(id))).write(changes);
  }

  Future<void> setArchived(int id, bool archived) =>
      updateWallet(id, WalletsCompanion(isArchived: Value(archived)));

  /// Match an observed balance without counting the adjustment as income or expense.
  Future<void> reconcileBalance(int id, int targetMinor) =>
      transaction(() async {
        final wallet = await getWallet(id);
        if (wallet == null || wallet.isArchived) {
          throw StateError('This wallet is unavailable.');
        }
        final current = await _balances(walletId: id).getSingle();
        if (current.balanceMinor == targetMinor) return;
        final opening =
            BigInt.from(wallet.initialBalanceMinor) +
            BigInt.from(targetMinor) -
            BigInt.from(current.balanceMinor);
        if (!opening.isValidInt) {
          throw RangeError('Balance adjustment is too large.');
        }
        await updateWallet(
          id,
          WalletsCompanion(initialBalanceMinor: Value(opening.toInt())),
        );
        await into(walletReconciliations).insert(
          WalletReconciliationsCompanion.insert(
            walletId: id,
            balanceBeforeMinor: current.balanceMinor,
            balanceAfterMinor: targetMinor,
          ),
        );
      });

  /// Custom colour for this wallet ('#RRGGBB'). Pass null to follow the bank's colour again.
  Future<void> setColor(int id, String? hex) =>
      updateWallet(id, WalletsCompanion(color: Value(hex?.toUpperCase())));

  /// Drag-and-drop ordering: pass wallet ids in the new order.
  Future<void> reorder(List<int> orderedIds) => batch((b) {
    for (var i = 0; i < orderedIds.length; i++) {
      b.update(
        wallets,
        WalletsCompanion(sortOrder: Value(i)),
        where: (t) => t.id.equals(orderedIds[i]),
      );
    }
  });

  /// Place an active wallet in a gap, keeping archived wallets in their slots.
  Future<void> placeWallet(int id, {int? previousId, int? nextId}) =>
      transaction(() async {
        final ordered = await _orderedWallets(includeArchived: true).get();
        final activeIds = [
          for (final wallet in ordered)
            if (!wallet.isArchived) wallet.id,
        ];
        final current = activeIds.indexOf(id);
        if (current == -1) throw StateError('This wallet is unavailable.');
        activeIds.removeAt(current);
        if (activeIds.isEmpty) return;

        final next = nextId == null ? -1 : activeIds.indexOf(nextId);
        final previous = previousId == null
            ? -1
            : activeIds.indexOf(previousId);
        if (next == -1 && previous == -1) {
          throw StateError('This wallet position is unavailable.');
        }
        final position = next == -1 ? previous + 1 : next;
        if (position == current) return;
        activeIds.insert(position, id);
        var index = 0;
        await reorder([
          for (final wallet in ordered)
            if (wallet.isArchived) wallet.id else activeIds[index++],
        ]);
      });

  /// Only wallets without any transactions can be deleted; archive the rest.
  Future<void> deleteWallet(int id) => transaction(() async {
    final used =
        await (selectOnly(transactions)
              ..addColumns([transactions.id.count()])
              ..where(
                transactions.walletId.equals(id) |
                    transactions.toWalletId.equals(id),
              ))
            .map((r) => r.read(transactions.id.count()))
            .getSingle();
    if ((used ?? 0) > 0) {
      throw StateError('Wallet has transactions - archive it instead');
    }
    await (delete(wallets)..where((t) => t.id.equals(id))).go();
  });

  // ----------------------------------------------------------------- helpers
  WalletBalance _toBalance(QueryRow r) {
    final closed = r.readNullable<String>('closed');
    final statement = closed == null ? null : DateTime.parse(closed);
    final dueDay = r.readNullable<int>('due_day');
    final statementBalance = r.readNullable<int>('statement_balance');
    return WalletBalance(
      walletId: r.read<int>('wallet_id'),
      name: r.read<String>('name'),
      type: const WalletTypeConverter().fromSql(r.read<String>('type')),
      currency: r.read<String>('currency'),
      iconId: r.readNullable<int>('icon_id'),
      color: r.readNullable<String>('color'),
      balanceMinor: statementBalance == null
          ? r.read<int>('balance_minor')
          : statementBalance - r.read<int>('unbilled'),
      isEmergency: r.read<bool>('is_emergency'),
      statementDay: r.readNullable<int>('statement_day'),
      statementDate: statement,
      dueDay: dueDay,
      dueDate: statement != null && dueDay != null
          ? dueForStatement(statement, dueDay)
          : null,
      statementBalanceMinor: statementBalance,
      reservedMinor: r.read<int>('reserved'),
    );
  }

  Map<String, int> _toCurrencyMap(List<QueryRow> rows) => {
    for (final r in rows)
      r.read<String>('currency'): r.read<int>('total_minor'),
  };

  Stream<List<String>> watchActiveNames() {
    final q = select(wallets)..where((t) => t.isArchived.equals(false));
    return q.watch().map((rows) => rows.map((w) => w.name).toList());
  }

  Future<bool> isNameTaken(String name, {int? exceptId}) async {
    final rows =
        await (select(wallets)..where(
              (t) =>
                  t.name.lower().equals(name.trim().toLowerCase()) &
                  t.isArchived.equals(false) &
                  (exceptId == null
                      ? const Constant(true)
                      : t.id.equals(exceptId).not()),
            ))
            .get();
    return rows.isNotEmpty;
  }
}
