import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/exchange_rates.dart';

enum WalletStep { details }

/// Top-level tabs.
enum WalletMode { payNow, payLater }

/// Sub-category inside "Pay Now".
enum WalletKind {
  cash(WalletType.cash),
  bank(WalletType.bank),
  eWallet(WalletType.ewallet),
  creditCard(WalletType.creditCard);

  const WalletKind(this.type);

  final WalletType type;
}

const kCashColorHex = '#34A867';

String walletDefaultColorHex(WalletType type, Bank? bank) {
  final brand = bank?.color;
  if (walletColorFromHex(brand) != null) return brand!.toUpperCase();
  return switch (type) {
    WalletType.bank => '#1F86B5',
    WalletType.ewallet => '#F08A24',
    WalletType.creditCard => '#6A46B5',
    _ => kCashColorHex,
  };
}

Color? walletColorFromHex(String? hex) {
  if (hex == null) return null;
  final h = hex.replaceFirst('#', '');
  if (h.length != 6) return null;
  final v = int.tryParse(h, radix: 16);
  return v == null ? null : Color(0xFF000000 | v);
}

Color walletDisplayColor(WalletWithIcon item) =>
    walletColorFromHex(item.displayColor) ??
    walletColorFromHex(walletDefaultColorHex(item.wallet.type, item.bank))!;

class WalletFormData extends ChangeNotifier {
  WalletMode mode = WalletMode.payNow;
  WalletKind kind = WalletKind.cash;

  String currency;
  bool _emergency = false;
  bool get isEmergency => !isCredit && _emergency;

  void setEmergency(bool value) {
    _emergency = !isCredit && value;
    notifyListeners();
  }

  final nameController = TextEditingController();
  final ValueNotifier<int> initialBalance = ValueNotifier<int>(0);
  final ValueNotifier<int> creditLimit = ValueNotifier<int>(0);
  final statementDayController = TextEditingController();
  final dueDayController = TextEditingController();
  final ValueNotifier<Bank?> selectedBank = ValueNotifier<Bank?>(null);
  final noteController = TextEditingController();

  /// Name we auto-filled from the bank (so we can undo it if the bank changes).
  String? _autoName;
  String? customColorHex;

  Set<String> _takenNames = {};

  void setTakenNames(Iterable<String> names) {
    _takenNames = names.map((n) => n.trim().toLowerCase()).toSet();
    notifyListeners(); // re-run validation and the Next button
  }

  bool isNameTaken(String name) =>
      _takenNames.contains(name.trim().toLowerCase());

  final WalletWithIcon? existing;

  WalletFormData({this.existing, String currency = 'IDR'})
    : currency = existing?.wallet.currency ?? currency {
    if (existing case final item?) {
      _emergency = item.wallet.isEmergency;
      nameController.text = item.wallet.name;
      noteController.text = item.wallet.note ?? '';
      customColorHex = item.wallet.color;
      statementDayController.text = item.wallet.statementDay?.toString() ?? '';
      dueDayController.text = item.wallet.dueDay?.toString() ?? '';
    }
    creditLimit.addListener(notifyListeners);
    selectedBank.addListener(notifyListeners);
  }

  // ── Type helpers ─────────────────────────────────────────────────────
  bool get isCredit => type == WalletType.creditCard;
  bool get isCash => type == WalletType.cash;
  bool get isEWallet => type == WalletType.ewallet;

  /// Everything except cash is attached to a bank / provider.
  bool get hasBank => !isCash;

  void setCurrency(String value) {
    if (existing != null || currency == value) return;
    currency = value;
    notifyListeners();
  }

  WalletType get type => existing?.wallet.type ?? kind.type;

  // ── Bank selection ───────────────────────────────────────────────────
  void selectBank(Bank bank) {
    final shortName = bank.shortName?.trim();
    final label = shortName == null || shortName.isEmpty
        ? bank.name.trim()
        : shortName;
    final suggestion = isCredit ? tr('{0} Credit Card', [label]) : label;
    final current = name;

    if (current.isEmpty || current == _autoName) {
      _autoName = validateName(suggestion) == null ? suggestion : null;
      final text = _autoName ?? '';
      nameController.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
    customColorHex = null;
    selectedBank.value = bank;
  }

  void _clearBank() {
    customColorHex = null;
    selectedBank.value = null;
    if (nameController.text.trim() == _autoName) nameController.clear();
    _autoName = null;
  }

  /// Cash → green. Others → the bank's colour (kind fallback if it has none).
  String get defaultColorHex =>
      walletDefaultColorHex(type, existing?.bank ?? selectedBank.value);

  String get colorHex => customColorHex ?? defaultColorHex;
  Color get color => walletColorFromHex(colorHex)!;
  bool get isDefaultColor => customColorHex == null;

  /// What goes into wallets.color. null keeps following the bank's colour
  /// (WalletWithIcon.displayColor falls back to bank.color); cash stores green.
  String? get colorToSave => colorHex;

  void setColor(String? hex) {
    customColorHex = hex?.toUpperCase();
    notifyListeners();
  }

  String get note => noteController.text.trim();
  String? get noteOrNull => note.isEmpty ? null : note;

  String get bankLabel => isEWallet
      ? tr('E-wallet provider')
      : isCredit
      ? tr('Issuing bank')
      : tr('Bank provider');

  String get bankHint => isEWallet ? tr('Select e-wallet') : tr('Select bank');

  void setMode(WalletMode m) {
    if (mode == m) return;
    mode = m;
    _clearBank(); // credit cards and debit use different provider lists
    notifyListeners();
  }

  void setKind(WalletKind k) {
    if (kind == k) return;
    kind = k;
    _clearBank(); // each kind has its own provider list
    notifyListeners();
  }

  // ── Cleaned values ───────────────────────────────────────────────────
  String get name => nameController.text.trim();
  String? get issuer =>
      selectedBank.value?.shortName ?? selectedBank.value?.name;

  int? get statementDay => int.tryParse(statementDayController.text.trim());
  int? get dueDay => int.tryParse(dueDayController.text.trim());

  // ── Steps ────────────────────────────────────────────────────────────
  List<WalletStep> get steps => const [WalletStep.details];

  // ── Validation ───────────────────────────────────────────────────────
  String? validateName(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return tr('Wallet name is required');
    if (v.length > 80) return tr('Wallet name can be at most 80 characters');
    if (isNameTaken(v)) return tr('You already have a wallet named "{0}"', [v]);
    return null;
  }

  /// Required when creating a bank, e-wallet, or credit-card wallet.
  String? validateBank() {
    if (!hasBank) return null;
    return selectedBank.value == null
        ? (isEWallet ? tr('Select an e-wallet') : tr('Select a bank'))
        : null;
  }

  String? validateCreditLimit() =>
      creditLimit.value <= 0 ? tr('Credit limit must be greater than 0') : null;

  String? validateDay(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return tr('Enter a day');
    final day = int.tryParse(v);
    if (day == null || day < 1 || day > 31) {
      return tr('Enter a day between 1 and 31');
    }
    return null;
  }

  bool isStepValid(WalletStep step) {
    switch (step) {
      case WalletStep.details:
        if (validateName(name) != null) return false;
        if (existing == null && !isCredit && initialBalance.value < 0) {
          return false;
        }
        if (existing == null && validateBank() != null) return false;
        if (isCredit) {
          if (existing == null && validateCreditLimit() != null) return false;
          if (validateDay(statementDayController.text) != null) {
            return false;
          }
          if (validateDay(dueDayController.text) != null) {
            return false;
          }
        }
        return true;
    }
  }

  bool get isValid => steps.every(isStepValid);

  /// Both setup and Add Wallet commit the exchange rate with the wallet.
  Future<int> create(
    AppDatabase db, {
    required String base,
    required String rate,
  }) {
    if (existing != null || !isValid) {
      throw StateError(tr('Check the required wallet fields.'));
    }
    return db.transaction(() async {
      if (await db.walletsDao.isNameTaken(name)) {
        throw tr('You already have a wallet named "{0}".', [name]);
      }
      if (currency != base && rate.isNotEmpty) {
        await db.saveRate(currency, base, rate);
      }
      return db.walletsDao.addWallet(
        name: name,
        type: type,
        currency: currency,
        bankId: hasBank ? selectedBank.value?.id : null,
        color: colorToSave,
        note: noteOrNull,
        // A credit limit is not an opening balance.
        initialBalanceMinor: isCredit ? 0 : initialBalance.value,
        creditLimitMinor: isCredit ? creditLimit.value : null,
        statementDay: isCredit ? statementDay : null,
        dueDay: isCredit ? dueDay : null,
        isEmergency: isEmergency,
      );
    });
  }

  @override
  void dispose() {
    nameController.dispose();
    statementDayController.dispose();
    dueDayController.dispose();
    initialBalance.dispose();
    creditLimit.dispose();
    selectedBank.dispose();
    noteController.dispose();
    super.dispose();
  }
}
