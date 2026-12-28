import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';
part 'banks_dao.g.dart';

/// Banks, digital banks and e-wallets used by wallets and credit cards.
/// Built-in ones come from BankAssets (SVG logo + brand colour). Users can add their own:
/// pick an icon (IconAssets / uploaded) + a colour, or supply their own SVG.
@DriftAccessor(tables: [Banks, AppIcons])
class BanksDao extends DatabaseAccessor<AppDatabase> with _$BanksDaoMixin {
  BanksDao(super.attachedDatabase);

  static const _customSortOrder = 1000; // custom banks after the built-in list
  static final _hex = RegExp(r'^#[0-9A-Fa-f]{6}$');

  // ------------------------------------------------------------------ built-in
  /// Upserts every BankAssets entry (by code): name, type, logo file and brand colour follow
  /// the enum in newer app versions, wallets keep pointing at the same row.
  /// Runs on every app start.
  Future<void> syncBuiltinBanks() async {
    // Avoid generating IDs, advancing SQLite sequences and touching timestamps
    // when the catalog has not changed since the previous launch.
    final catalog = BankAssets.values;
    final existing = await (select(
      banks,
    )..where((row) => row.code.isIn(catalog.map((a) => a.code)))).get();
    final byCode = {for (final bank in existing) bank.code: bank};
    final changed = catalog.where((a) {
      final bank = byCode[a.code];
      return bank == null ||
          bank.name != a.displayName ||
          bank.type != a.type ||
          bank.shortName != a.shortName ||
          bank.logoAsset != a.fileName ||
          bank.color != a.color ||
          bank.sortOrder != a.index;
    }).toList();
    if (changed.isEmpty) return;
    await batch((b) {
      for (final a in changed) {
        b.insert(
          banks,
          BanksCompanion.insert(
            name: a.displayName,
            type: a.type,
            code: Value(a.code),
            shortName: Value(a.shortName),
            logoAsset: Value(a.fileName),
            color: Value(a.color),
            isBuiltin: const Value(true),
            sortOrder: Value(a.index),
          ),
          onConflict: DoUpdate(
            (old) => BanksCompanion(
              name: Value(a.displayName),
              type: Value(a.type),
              shortName: Value(a.shortName),
              logoAsset: Value(a.fileName),
              color: Value(a.color),
              sortOrder: Value(a.index),
            ),
            target: [banks.code],
          ),
        );
      }
    });
  }

  // --------------------------------------------------------------------- reads
  /// Picker list with each bank's icon (needed to draw custom banks).
  /// [search] matches name or short name (case-insensitive). Filter by [type] (e.g. only
  /// ewallets) or pass [forWalletType] to show only the providers that fit that wallet.

  Stream<List<BankWithIcon>> watchBanks({
    bool includeArchived = false,
    String? search,
    BankType? type,
    WalletType? forWalletType,
  }) {
    final types = type != null ? [type] : forWalletType?.allowedBankTypes;
    final q = select(
      banks,
    ).join([leftOuterJoin(appIcons, appIcons.id.equalsExp(banks.iconId))]);

    final conds = <Expression<bool>>[];
    if (!includeArchived) conds.add(banks.isArchived.equals(false));
    if (types != null) conds.add(banks.type.isInValues(types));
    final s = search?.trim().toLowerCase();
    if (s != null && s.isNotEmpty) {
      conds.add(
        banks.name.lower().like('%$s%') | banks.shortName.lower().like('%$s%'),
      );
    }
    if (conds.isNotEmpty) q.where(conds.reduce((a, b) => a & b));
    q.orderBy([
      OrderingTerm.asc(banks.sortOrder),
      OrderingTerm.asc(banks.name),
    ]);

    return q.watch().map(
      (rows) => rows
          .map(
            (r) =>
                BankWithIcon(r.readTable(banks), r.readTableOrNull(appIcons)),
          )
          .toList(),
    );
  }

  Future<Bank?> getBank(int id) =>
      (select(banks)..where((t) => t.id.equals(id))).getSingleOrNull();

  Stream<Bank?> watchBank(int id) =>
      (select(banks)..where((t) => t.id.equals(id))).watchSingleOrNull();

  // ----------------------------------------------------------- add / edit custom
  /// A bank / digital bank / e-wallet that is not in the built-in list.
  ///  - [color]  '#RRGGBB' (brand colour; wallets of this bank follow it).
  ///  - [iconId] an icon from IconsDao.watchIcons() (IconAssets PNG or uploaded). If you pass
  ///    neither [iconId] nor [svg], a default is used: the bank icon (bank / digital bank) or
  ///    the phone icon (e-wallet).
  ///  - [svg]    optional SVG markup (not a file path) to use as the logo instead of an icon.
  Future<int> addCustomBank({
    required String name,
    required BankType type,
    String? shortName,
    String? color,
    int? iconId,
    String? svg,
    String country = 'ID',
  }) async {
    _validateSvg(svg);
    _validateColor(color);
    final icon = svg != null ? null : (iconId ?? await _defaultIconId(type));
    return into(banks).insert(
      BanksCompanion.insert(
        name: name,
        type: type,
        shortName: Value(shortName),
        color: Value(color?.toUpperCase()),
        iconId: Value(icon),
        logoSvg: Value(svg),
        country: Value(country),
        sortOrder: const Value(_customSortOrder),
      ),
    );
  }

  /// Change how a custom bank looks. Provide EITHER [svg] OR [iconId] (svg wins);
  /// [color] null removes the colour.
  Future<void> setCustomAppearance(
    int bankId, {
    String? color,
    int? iconId,
    String? svg,
  }) {
    _validateSvg(svg);
    _validateColor(color);
    return (update(
      banks,
    )..where((t) => t.id.equals(bankId) & t.isBuiltin.equals(false))).write(
      BanksCompanion(
        color: Value(color?.toUpperCase()),
        logoSvg: Value(svg),
        iconId: Value(svg != null ? null : iconId),
        logoAsset: const Value(null),
      ),
    );
  }

  Future<void> updateBank(int id, BanksCompanion changes) =>
      (update(banks)..where((t) => t.id.equals(id))).write(changes);

  /// Hide a bank from the picker without touching wallets that use it.
  Future<void> setArchived(int id, bool archived) =>
      updateBank(id, BanksCompanion(isArchived: Value(archived)));

  /// Built-in banks cannot be deleted (archive them). Wallets that used a deleted custom
  /// bank lose the link (bankId becomes null) but keep their own colour, if any.
  Future<int> deleteCustomBank(int id) => (delete(
    banks,
  )..where((t) => t.id.equals(id) & t.isBuiltin.equals(false))).go();

  // ------------------------------------------------------------------- helpers
  Future<int?> _defaultIconId(BankType type) async {
    final file =
        (type == BankType.ewallet ? IconAssets.eWallet : IconAssets.bank)
            .fileName;
    final row =
        await (select(appIcons)..where(
              (t) => t.kind.equalsValue(IconKind.asset) & t.value.equals(file),
            ))
            .getSingleOrNull();
    return row?.id;
  }

  void _validateSvg(String? svg) {
    if (svg == null) return;
    if (!svg.toLowerCase().contains('<svg')) {
      throw ArgumentError('this is not SVG markup (no <svg> tag)');
    }
    if (svg.length > 204800) {
      throw ArgumentError(
        'SVG is larger than 200 KB, please optimise it first',
      );
    }
  }

  void _validateColor(String? color) {
    if (color != null && !_hex.hasMatch(color)) {
      throw ArgumentError("colour must look like '#RRGGBB'");
    }
  }
}
