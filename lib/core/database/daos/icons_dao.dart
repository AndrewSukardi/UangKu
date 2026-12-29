import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'icons_dao.g.dart';

@DriftAccessor(tables: [AppIcons])
class IconsDao extends DatabaseAccessor<AppDatabase> with _$IconsDaoMixin {
  IconsDao(super.attachedDatabase);

  /// Inserts every IconAssets entry that is not in the table yet (existing rows are
  /// untouched, so wallets/categories keep their icon). Runs on every app start.
  Future<void> syncBuiltinIcons() {
    String humanize(String camel) {
      final t = camel.replaceAllMapped(
        RegExp('[A-Z]'),
        (m) => ' ${m[0]!.toLowerCase()}',
      );
      return t[0].toUpperCase() + t.substring(1);
    }

    return batch(
      (b) => b.insertAll(
        appIcons,
        [
          for (final a in IconAssets.values)
            AppIconsCompanion.insert(
              kind: IconKind.asset,
              name: humanize(a.name),
              value: Value(a.fileName),
              tags: Value(a.name),
              isBuiltin: const Value(true),
            ),
        ],
        mode: InsertMode.insertOrIgnore, // unique (kind, value) makes this safe
      ),
    );
  }

  Future<AppIcon?> getIcon(int id) =>
      (select(appIcons)..where((t) => t.id.equals(id))).getSingleOrNull();

  /// User uploads a PNG/JPEG/WEBP from the gallery. Max 256 KB (resize before saving).
  Future<int> addCustomIcon({
    required String name,
    required Uint8List bytes,
    String mimeType = 'image/png',
  }) {
    if (bytes.length > 262144) {
      throw ArgumentError('icon is larger than 256 KB, resize it first');
    }
    return into(appIcons).insert(
      AppIconsCompanion.insert(
        kind: IconKind.custom,
        name: name,
        image: Value(bytes),
        mimeType: Value(mimeType),
      ),
    );
  }
}
