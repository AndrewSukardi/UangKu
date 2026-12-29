import 'package:UangKu/l10n/app_language.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/daos/plans_dao.dart';
import 'package:UangKu/core/database/daos/transactions_dao.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/number_pad.dart';

import 'transaction_form_data.dart';

class TransactionEditFormData extends TransactionFormData {
  TransactionEditFormData(
    this.entry,
    this.source,
    this.destination, {
    this.editLoan = false,
  }) : super(
         defaultLoanCurrency: source.code,
         currencyFor: (code) => code == source.code ? source : destination,
       ) {
    final tx = entry.tx;
    type = tx.type;
    walletId = tx.walletId;
    walletType = entry.wallet?.type;
    walletCurrency = source.code;
    transferToWalletId = tx.toWalletId;
    transferToType = entry.toWallet?.type;
    transferToCurrency = entry.toWallet?.currency;
    categoryId = tx.categoryId;
    note = tx.note;
    description = tx.description;
    if (editLoan) counterparty = entry.plan?.counterparty;
    dateField.value = tx.occurredAtDate;
    amount.value = tx.amountMinor;
    fee.value = tx.feeMinor;
    useFee = tx.type == TxType.transfer && tx.feeMinor != 0;
    if (source.minorUnit > 0) {
      _sourceInput = _moneyInput(tx.amountMinor, source)
        ..addListener(_syncSourceAmount);
      _decimalPad = DecimalAmountPadController(
        _sourceInput!,
        () => source.minorUnit,
        maxDigits: 19,
      );
    }
    if (tx.toAmountMinor case final value?) {
      final currency = destination ?? source;
      receivedInput = _moneyInput(value, currency);
      receivedPad = DecimalAmountPadController(
        receivedInput!,
        () => currency.minorUnit,
        maxDigits: 19,
      )..addListener(notifyListeners);
    }
  }

  final TransactionDetails<Wallet?> entry;
  @override
  bool get walletOptional => entry.loanKind != null;
  final Currency source;
  final Currency? destination;
  final bool editLoan;

  bool get loanAmountLocked {
    final plan = entry.plan;
    return editLoan &&
        plan != null &&
        (plan.termMonths != 1 ||
            plan.interestRateBp != 0 ||
            plan.adminFeeMinor != 0);
  }

  TextEditingController? _sourceInput;
  DecimalAmountPadController? _decimalPad;
  TextEditingController? receivedInput;
  DecimalAmountPadController? receivedPad;

  @override
  AmountEntryController get activePad =>
      receivedPad?.isOpen == true ? receivedPad! : super.activePad;

  @override
  AmountEntryController get amountEntry => _decimalPad ?? super.amountEntry;

  @override
  bool get canSwap =>
      super.canSwap &&
      walletCurrency == transferToCurrency &&
      transferToType != WalletType.creditCard &&
      receivedInput == null;

  @override
  void setTransferTo(int id, WalletType type, String currency) {
    if (type == WalletType.creditCard && id == entry.toWallet?.id) {
      transferToWalletId = id;
      transferToType = type;
      transferToCurrency = currency;
      notifyListeners();
    } else {
      super.setTransferTo(id, type, currency);
    }
  }

  TextEditingController _moneyInput(int minor, Currency currency) =>
      TextEditingController(
        text: formatMinorAmount(minor, currency.minorUnit, grouping: false),
      );

  static int? parseAmount(String raw, Currency currency) =>
      parseMinorAmount(raw, currency.minorUnit);

  void _syncSourceAmount() {
    amount.value = parseAmount(_sourceInput!.text, source) ?? 0;
  }

  @override
  void setReceiptAmount(int minor) {
    if (_sourceInput == null) {
      super.setReceiptAmount(minor);
    } else {
      _sourceInput!.text = formatMinorAmount(
        minor,
        source.minorUnit,
        grouping: false,
      );
    }
  }

  int? get receivedMinor => receivedInput == null
      ? null
      : parseAmount(receivedInput!.text, destination ?? source);

  @override
  bool get isFormValid =>
      amount.value > 0 &&
      (!editLoan ||
          ((counterparty?.trim().isNotEmpty ?? false) &&
              normalizeLoanPerson(counterparty!).length <= 80)) &&
      (!loanAmountLocked || amount.value == entry.tx.amountMinor) &&
      (note?.length ?? 0) <= 200 &&
      (description?.length ?? 0) <= 500 &&
      (type != TxType.transfer ||
          (transferToWalletId != null &&
              transferToWalletId != walletId &&
              (receivedInput == null || (receivedMinor ?? 0) > 0)));

  String? _editedText(String? value, String? original) {
    if ((value ?? '') == (original ?? '')) return original;
    final trimmed = value?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  @override
  Future<int> save(TransactionsDao dao, PlansDao plans) async {
    if (!isFormValid) throw StateError(tr('Invalid transaction details.'));
    final tx = entry.tx;
    final changes = TransactionsCompanion(
      amountMinor: Value(amount.value),
      walletId: Value(walletId),
      toWalletId: Value(transferToWalletId),
      categoryId: Value(categoryId),
      feeMinor: type == TxType.transfer
          ? Value(transferFeeMinor)
          : const Value.absent(),
      toAmountMinor: receivedInput == null
          ? const Value.absent()
          : Value(receivedMinor),
      note: editLoan && (note ?? '') == (tx.note ?? '')
          ? const Value.absent()
          : Value(_editedText(note, tx.note)),
      description: Value(_editedText(description, tx.description)),
      occurredAt: Value(
        date == tx.occurredAtDate ? tx.occurredAt : toDbLocal(date),
      ),
    );
    if (!editLoan && !photoChanged) {
      await dao.updateEntry(tx.id, changes);
      return tx.id;
    }
    await dao.transaction(() async {
      if (editLoan) {
        final person = normalizeLoanPerson(counterparty!);
        final previous = normalizeLoanPerson(entry.plan?.counterparty ?? '');
        await plans.renameLoan(
          entry.plan!.id,
          person == previous ? null : person,
        );
      }
      await dao.updateEntry(tx.id, changes);
      if (photoChanged) await dao.setPhotos(tx.id, photos);
    });
    return tx.id;
  }

  @override
  void dispose() {
    _decimalPad?.dispose();
    _sourceInput?.dispose();
    receivedPad?.dispose();
    receivedInput?.dispose();
    super.dispose();
  }
}
