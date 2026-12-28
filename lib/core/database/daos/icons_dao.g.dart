// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'icons_dao.dart';

// ignore_for_file: type=lint
mixin _$IconsDaoMixin on DatabaseAccessor<AppDatabase> {
  $AppIconsTable get appIcons => attachedDatabase.appIcons;
  IconsDaoManager get managers => IconsDaoManager(this);
}

class IconsDaoManager {
  final _$IconsDaoMixin _db;
  IconsDaoManager(this._db);
  $$AppIconsTableTableManager get appIcons =>
      $$AppIconsTableTableManager(_db.attachedDatabase, _db.appIcons);
}
