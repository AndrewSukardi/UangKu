import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:UangKu/core/database/app_database.dart';

void main() {
  test(
    'a fresh install creates the schema once and retains data on restart',
    () async {
      final directory = await Directory.systemTemp.createTemp('uangku-fresh-');
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/wallet.sqlite');

      Future<int> checkSchema(AppDatabase db) async {
        final keys = await db.customSelect('PRAGMA foreign_keys').getSingle();
        expect(keys.read<int>('foreign_keys'), 1);
        expect(
          await db.customSelect('PRAGMA foreign_key_check').get(),
          isEmpty,
        );
        final schema = await db
            .customSelect('PRAGMA schema_version')
            .getSingle();
        return schema.read<int>('schema_version');
      }

      final first = AppDatabase(NativeDatabase(file));
      final int revision;
      try {
        revision = await checkSchema(first);
        expect(await first.select(first.wallets).get(), isEmpty);
        expect(await first.select(first.transactions).get(), isEmpty);
        expect(await first.select(first.banks).get(), isNotEmpty);
        await first.walletsDao.addWallet(
          name: 'Reserve',
          type: WalletType.cash,
          currency: 'IDR',
          isEmergency: true,
        );
      } finally {
        await first.close();
      }

      final reopened = AppDatabase(NativeDatabase(file));
      addTearDown(reopened.close);
      expect(await checkSchema(reopened), revision);
      final wallets = await reopened.select(reopened.wallets).get();
      expect(wallets.single.name, 'Reserve');
      expect(wallets.single.isEmergency, isTrue);
    },
  );
}
