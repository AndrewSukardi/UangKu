import 'package:UangKu/core/database/app_database.dart';

/// A user-created wallet for tests that start after onboarding.
Future<Wallet> createCashWallet(AppDatabase db) async {
  final id = await db.walletsDao.addWallet(
    name: 'Cash',
    type: WalletType.cash,
    currency: 'IDR',
    color: '#34A867',
  );
  return (await db.walletsDao.getWallet(id))!;
}
