// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'banks_dao.dart';

// ignore_for_file: type=lint
mixin _$BanksDaoMixin on DatabaseAccessor<AppDatabase> {
  $AppIconsTable get appIcons => attachedDatabase.appIcons;
  $BanksTable get banks => attachedDatabase.banks;
  BanksDaoManager get managers => BanksDaoManager(this);
}

class BanksDaoManager {
  final _$BanksDaoMixin _db;
  BanksDaoManager(this._db);
  $$AppIconsTableTableManager get appIcons =>
      $$AppIconsTableTableManager(_db.attachedDatabase, _db.appIcons);
  $$BanksTableTableManager get banks =>
      $$BanksTableTableManager(_db.attachedDatabase, _db.banks);
}
