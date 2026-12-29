import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'asset_purchases_dao.g.dart';

@DriftAccessor(tables: [AssetPurchases])
class AssetPurchasesDao extends DatabaseAccessor<AppDatabase>
    with _$AssetPurchasesDaoMixin {
  AssetPurchasesDao(super.attachedDatabase);

  Stream<int> watchPurchaseCount() {
    final count = assetPurchases.id.count();
    return (selectOnly(assetPurchases)..addColumns([count]))
        .map((row) => row.read(count)!)
        .watchSingle()
        .distinct();
  }

  Stream<List<AssetPurchase>> watchPurchases() => watchPurchasesWithWallet()
      .map((rows) => [for (final row in rows) row.purchase]);

  Stream<List<AssetPurchaseItem>> watchPurchasesWithWallet() {
    final query =
        select(assetPurchases).join([
          leftOuterJoin(
            transactions,
            transactions.id.equalsExp(assetPurchases.transactionId),
            useColumns: false,
          ),
          leftOuterJoin(wallets, wallets.id.equalsExp(transactions.walletId)),
        ])..orderBy([
          OrderingTerm.desc(assetPurchases.purchasedOn),
          OrderingTerm.desc(assetPurchases.id),
        ]);
    return query
        .map(
          (row) => (
            purchase: row.readTable(assetPurchases),
            wallet: row.readTableOrNull(wallets),
          ),
        )
        .watch();
  }

  Future<AssetPurchase> _getPurchase(int id) async {
    final purchase = await (select(
      assetPurchases,
    )..where((row) => row.id.equals(id))).getSingleOrNull();
    if (purchase == null) throw StateError('This purchase was deleted.');
    return purchase;
  }

  Future<void> savePurchase({
    int? id,
    required String name,
    required String currency,
    required int amountMinor,
    required DateTime purchasedOn,
    int? categoryId,
    String? description,
    int? walletId,
  }) => transaction(() async {
    final previous = id == null ? null : await _getPurchase(id);
    final details = description?.trim() ?? '';
    final date = toDbLocal(purchasedOn).substring(0, 10);
    final category = categoryId == null
        ? null
        : await attachedDatabase.categoriesDao.getCategory(categoryId);
    if (categoryId != null && category?.type != CategoryType.asset) {
      throw StateError('Choose an asset category.');
    }

    final oldTransactionId = previous?.transactionId;
    int? transactionId;
    if (walletId != null) {
      final wallet = await attachedDatabase.walletsDao.getWallet(walletId);
      if (wallet == null || wallet.currency != currency) {
        throw StateError('Choose a wallet in $currency.');
      }
      if (wallet.isArchived) {
        final original = oldTransactionId == null
            ? null
            : await attachedDatabase.transactionsDao.getEntry(oldTransactionId);
        if (original?.walletId != walletId) {
          throw StateError('This wallet is archived.');
        }
      }
      final label = category == null
          ? 'Asset purchase'
          : 'Asset purchase (${category.name})';
      final expense = TransactionsCompanion.insert(
        type: TxType.expense,
        walletId: Value(walletId),
        amountMinor: amountMinor,
        occurredAt: '$date 00:00:00',
        note: Value('$label · ${name.trim()}'),
        description: Value(details.isEmpty ? null : details),
      );
      if (oldTransactionId == null) {
        transactionId = await into(transactions).insert(expense);
      } else {
        await (update(
          transactions,
        )..where((row) => row.id.equals(oldTransactionId))).write(expense);
        transactionId = oldTransactionId;
      }
    }

    final purchase = AssetPurchasesCompanion.insert(
      name: name.trim(),
      categoryId: Value(categoryId),
      description: Value(details.isEmpty ? null : details),
      transactionId: Value(transactionId),
      currency: currency,
      amountMinor: amountMinor,
      purchasedOn: date,
    );
    if (id == null) {
      await into(assetPurchases).insert(purchase);
    } else {
      await (update(
        assetPurchases,
      )..where((row) => row.id.equals(id))).write(purchase);
    }
    if (oldTransactionId != null && walletId == null) {
      await attachedDatabase.transactionsDao.deleteEntry(oldTransactionId);
    }
  });

  Future<void> deletePurchase(int id) => transaction(() async {
    final purchase = await _getPurchase(id);
    await (delete(assetPurchases)..where((row) => row.id.equals(id))).go();
    if (purchase.transactionId case final transactionId?) {
      await attachedDatabase.transactionsDao.deleteEntry(transactionId);
    }
  });
}
