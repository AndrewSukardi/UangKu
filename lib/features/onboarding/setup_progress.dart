import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/exchange_rates.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/form_data/wallet_form_data.dart';

enum SetupStep { welcome, profile, currency, wallets, ready }

const setupComplete = 'complete';

final setupRequiredProvider = Provider<bool>((ref) {
  if (ref.watch(settingProvider(setupKey).select((v) => v == setupComplete))) {
    return false;
  }
  final progress = ref.watch(setupProgressProvider);
  return !progress.hasValue || progress.value != null;
});

// Read once per launch. The active form owns subsequent changes.
final setupProgressProvider = FutureProvider<SetupProgress?>((ref) async {
  final value = ref.read(settingProvider(setupKey));
  if (value == setupComplete) return null;
  final db = ref.read(appDatabaseProvider);
  // Older installations already have a wallet, including the old Cash seed.
  if (value == null &&
      await (db.select(db.wallets)..limit(1)).getSingleOrNull() != null) {
    return null;
  }
  final wallets = await (db.select(
    db.wallets,
  )..where((w) => w.isArchived.equals(false))).get();
  final saved = value == null
      ? <String, dynamic>{}
      : jsonDecode(value) as Map<String, dynamic>;
  final step = SetupStep.values.asNameMap()[saved['step']] ?? SetupStep.welcome;
  // An insert can commit before the next preference write. Discard the
  // submitted form in that case, but keep an unfinished draft after deletion.
  final previousCount = saved['count'] as int? ?? 0;
  final draft = wallets.length > previousCount ? <String, dynamic>{} : saved;
  final bankId = draft['bank'] as int?;
  return SetupProgress(
    step: step == SetupStep.ready && wallets.isEmpty ? SetupStep.wallets : step,
    wallets: wallets,
    rates: await db.loadRates(),
    draft: draft,
    bank: bankId == null ? null : await db.banksDao.getBank(bankId),
  );
}, retry: (_, _) => null);

class SetupProgress {
  const SetupProgress({
    required this.step,
    required this.wallets,
    required this.rates,
    required this.draft,
    this.bank,
  });
  final SetupStep step;
  final List<Wallet> wallets;
  final RateBook rates;
  final Map<String, dynamic> draft;
  final Bank? bank;

  WalletFormData restoreWallet(String base) {
    final code = draft['currency'] as String?;
    final form = WalletFormData(currency: rates.currencies[code]?.code ?? base)
      ..setTakenNames(wallets.map((w) => w.name))
      ..setKind(
        WalletKind.values.asNameMap()[draft['kind']] ?? WalletKind.cash,
      );
    if (bank != null && form.hasBank) form.selectBank(bank!);
    form.nameController.text = draft['name'] ?? '';
    form.initialBalance.value = draft['balance'] ?? 0;
    form.creditLimit.value = draft['limit'] ?? 0;
    form.statementDayController.text = draft['statement'] ?? '';
    form.dueDayController.text = draft['due'] ?? '';
    form.setColor(draft['color']);
    return form;
  }

  static String encode(
    SetupStep step,
    int count,
    WalletFormData form,
    String base,
    String rate,
  ) => jsonEncode({
    'step': step.name,
    'count': count,
    'kind': form.kind.name,
    'name': form.nameController.text,
    'bank': form.selectedBank.value?.id,
    'color': form.customColorHex,
    'currency': form.currency,
    'base': base,
    'rate': rate,
    'balance': form.initialBalance.value,
    'limit': form.creditLimit.value,
    'statement': form.statementDayController.text,
    'due': form.dueDayController.text,
  });
}
