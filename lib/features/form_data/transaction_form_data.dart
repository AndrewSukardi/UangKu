import 'package:UangKu/l10n/app_language.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/exchange_rates.dart';
import 'package:UangKu/core/database/daos/plans_dao.dart';
import 'package:UangKu/core/database/daos/transactions_dao.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/number_pad.dart';

enum TxStep { form, amountType, transferDetails, confirmation }

enum LoanAction {
  borrow(PlanKind.debt, TxType.income, false),
  payDebt(PlanKind.debt, TxType.expense, true),
  lend(PlanKind.receivable, TxType.expense, false),
  receiveRepayment(PlanKind.receivable, TxType.income, true);

  const LoanAction(this.kind, this.type, this.isRepayment);

  final PlanKind kind;
  final TxType type;
  final bool isRepayment;
}

/// One promo row in the installment list. Its start month is derived from the row above.
class FeeForm {
  FeeForm({required int from, required int to, required this.minorUnit})
    : fromCtrl = TextEditingController(text: '$from'),
      toCtrl = TextEditingController(text: '$to');

  final TextEditingController fromCtrl;
  final TextEditingController toCtrl;
  final ValueNotifier<int> fee = ValueNotifier<int>(0);

  final int Function() minorUnit;
  late final pad = MinorAmountPadController(fee, minorUnit, maxDigits: 15);
  late final Listenable changes = Listenable.merge([
    fromCtrl,
    toCtrl,
    fee,
    pad,
  ]);

  int get from => int.tryParse(fromCtrl.text) ?? 0;
  int get to => int.tryParse(toCtrl.text) ?? 0;

  void dispose() {
    fromCtrl.dispose();
    toCtrl.dispose();
    pad.dispose();
    fee.dispose();
  }
}

class InterestForm {
  InterestForm({required int from, required int to})
    : fromCtrl = TextEditingController(text: '$from'),
      toCtrl = TextEditingController(text: '$to');

  final TextEditingController fromCtrl;
  final TextEditingController toCtrl;
  final TextEditingController rateCtrl = TextEditingController(); // % per month

  late final Listenable changes = Listenable.merge([
    fromCtrl,
    toCtrl,
    rateCtrl,
  ]);

  int get from => int.tryParse(fromCtrl.text) ?? 0;
  int get to => int.tryParse(toCtrl.text) ?? 0;
  int get rateBp =>
      ((double.tryParse(rateCtrl.text.replaceAll(',', '.')) ?? 0) * 100)
          .round();

  void dispose() {
    fromCtrl.dispose();
    toCtrl.dispose();
    rateCtrl.dispose();
  }
}

class TransactionFormData extends ChangeNotifier {
  TxType type;
  LoanAction? _loanAction;
  LoanAction? get loanAction => _loanAction;
  final String defaultLoanCurrency;
  bool get walletOptional => loanAction != null;
  bool _showWallet = false;
  bool get showWallet => !walletOptional || _showWallet || walletId != null;

  void setShowWallet(bool visible) {
    if (!walletOptional) return;
    _showWallet = visible;
    if (!visible) _clearWallet();
    notifyListeners();
  }

  WalletType? transferToType;

  bool useFee = false;
  final ValueNotifier<int> fee = ValueNotifier<int>(0);

  static const maxAmount = 10000000000000000;
  final ValueNotifier<int> amount = ValueNotifier<int>(0);

  late final AmountPadController amountPad = AmountPadController(
    amount: amount,
    minValue: 0,
    maxValue: maxAmount,
  );
  MinorAmountPadController? _decimalPad;
  MinorAmountPadController get _decimalAmountPad =>
      _decimalPad ??= MinorAmountPadController(
        amount,
        () => sourceMinorUnit,
        maxDigits: 16,
      )..addListener(notifyListeners);
  AmountEntryController get amountEntry =>
      sourceMinorUnit == 0 ? amountPad : _decimalAmountPad;

  final Currency? Function(String?)? _findCurrency;
  Currency? get sourceCurrency => _findCurrency?.call(walletCurrency);
  int get sourceMinorUnit => sourceCurrency?.minorUnit ?? 0;
  bool get needsExchangeRate =>
      type == TxType.transfer &&
      !isCardPayment &&
      walletCurrency != null &&
      transferToCurrency != null &&
      walletCurrency != transferToCurrency;
  final exchangeRate = TextEditingController();
  late final exchangeRatePad = DecimalAmountPadController.rate(
    exchangeRate,
    separator: '.',
  );

  bool rememberRate = false;
  bool _rateReversed = false;
  bool get rateReversed => _rateReversed;
  String? get rateBase => rateReversed ? transferToCurrency : walletCurrency;
  String? get rateTarget => rateReversed ? walletCurrency : transferToCurrency;

  // Keep the exact forward ratio and the original entry while displaying
  // a rounded reciprocal or saved quote. An edit starts a new quote.
  ({ManualRate forward, String display, String? original})? _quotedRate;
  bool get usingSavedRate =>
      _quotedRate != null && _quotedRate!.original == null;

  void _rateChanged() {
    if (exchangeRate.text != _quotedRate?.display) _quotedRate = null;
    notifyListeners();
  }

  ManualRate? get _forwardRate {
    if (_quotedRate case final quote?) return quote.forward;
    final entered = ManualRate.parse(exchangeRate.text);
    return rateReversed ? entered?.inverse : entered;
  }

  void useSavedRate(ManualRate forward) {
    rememberRate = false;
    _showQuote(forward);
  }

  void _showQuote(ManualRate forward, {String? original}) {
    final display = (rateReversed ? forward.inverse : forward).compact;
    _quotedRate = (forward: forward, display: display, original: original);
    _setRateText(display);
  }

  void _setRateText(String display) {
    if (exchangeRate.text == display) {
      notifyListeners();
    } else {
      exchangeRate.text = display;
    }
  }

  void flipRate() {
    exchangeRatePad.commit();
    final rate = _forwardRate;
    _rateReversed = !_rateReversed;
    if (rate == null) {
      notifyListeners();
    } else if (_quotedRate?.original case final original?) {
      _quotedRate = null;
      _setRateText(original);
    } else {
      _showQuote(rate, original: usingSavedRate ? null : exchangeRate.text);
    }
  }

  void _resetExchangeRate() {
    rememberRate = false;
    _rateReversed = false;
    _quotedRate = null;
    exchangeRatePad.close();
    exchangeRate.clear();
  }

  late final feePad = MinorAmountPadController(
    fee,
    () => sourceMinorUnit,
    maxDigits: 16,
  );
  int get transferFeeMinor => useFee ? fee.value : 0;

  AmountEntryController get activePad {
    if (useFee && feePad.isOpen) return feePad;
    if (exchangeRatePad.isOpen) return exchangeRatePad;
    if (installmentActive) {
      for (final item in fees) {
        if (item.pad.isOpen) return item.pad;
      }
    }
    return amountEntry;
  }

  int? get convertedAmount {
    if (!needsExchangeRate) return null;
    final source = sourceCurrency;
    final destination = _findCurrency?.call(transferToCurrency);
    final rate = _forwardRate;
    if (source == null ||
        destination == null ||
        rate == null ||
        amount.value <= 0) {
      return null;
    }
    final received = rate.convert(
      BigInt.from(amount.value),
      source.minorUnit,
      destination.minorUnit,
    );
    return received > BigInt.zero ? int.tryParse(received.toString()) : null;
  }

  int? walletId; // expense/income wallet, or the "from" side of a transfer
  WalletType? walletType;
  String? walletCurrency;

  int? transferToWalletId; // transfer destination
  String? transferToCurrency;

  int? categoryId; // expense / income only
  String? note;
  String? description;
  // Null leaves persisted photos untouched. An empty draft removes them all.
  List<Uint8List>? _photos;
  List<Uint8List> get photos => _photos ?? const [];
  bool get photoChanged => _photos != null;
  Uint8List? get photo => photos.firstOrNull;
  void setPhoto(Uint8List? jpeg) => setPhotos([?jpeg]);

  void setPhotos(List<Uint8List> photos) {
    _photos = List.unmodifiable(photos);
    notifyListeners();
  }

  DateTime get date => dateField.value ?? DateTime.now();

  String? counterparty;
  ReceivableRow? _repayment;
  int? get repaymentPlanId => _repayment?.planId;
  String? get repaymentCurrency => _repayment?.currency;

  // ---- repeat (plain income / expense / transfer only) ----
  bool repeat = false;
  String repeatFrequency = RecurFreq.monthly;
  int repeatEvery = 1;
  final ValueNotifier<DateTime?> repeatEnd = ValueNotifier<DateTime?>(null);

  /// Bumped when the form is filled from outside (bookmark), so the page
  /// refreshes its text controllers.
  final ValueNotifier<int> fillTick = ValueNotifier<int>(0);

  String? get _repeatError {
    if (!repeatActive) return null;
    final end = repeatEnd.value;
    if (end != null && !end.isAfter(date)) {
      return tr('The end date must be after the first date');
    }
    return null;
  }

  bool get canRepeat =>
      loanAction == null && !isCardPayment && !installmentActive;
  bool get repeatActive => canRepeat && repeat;

  /// Bound to AppField.date. Never null (the field is required, so it has no clear button).
  final ValueNotifier<DateTime?> dateField = ValueNotifier<DateTime?>(
    DateTime.now(),
  );

  /// Picked day + current time, so entries on the same day keep a sensible order.
  /// Installment plans only use the day part.

  // ---- installments (expense on a credit card only) ----
  bool useInstallment = false;
  int? statementDay;
  CardInstallmentTiming timing = CardInstallmentTiming.statement;
  void setTiming(CardInstallmentTiming value) {
    timing = value;
    notifyListeners();
  }

  final TextEditingController termCtrl = TextEditingController(text: '12');
  final List<InterestForm> interests = [];
  final List<FeeForm> fees = [];

  TransactionFormData({
    LoanAction? loanAction,
    this.defaultLoanCurrency = 'IDR',
    Currency? Function(String?)? currencyFor,
  }) : _loanAction = loanAction,
       walletCurrency = loanAction == null ? null : defaultLoanCurrency,
       _findCurrency = currencyFor,
       type = loanAction?.type ?? TxType.expense {
    amount.addListener(notifyListeners);
    termCtrl.addListener(notifyListeners);
    dateField.addListener(notifyListeners);
    fee.addListener(notifyListeners);
    repeatEnd.addListener(notifyListeners);
    exchangeRatePad.addListener(_rateChanged);
    feePad.addListener(notifyListeners);
  }

  void loadInstallment(String? json) {
    timing = CardInstallmentTiming.statement;
    for (final i in [...interests]) {
      removeInterest(i);
    }
    for (final f in [...fees]) {
      removeFee(f);
    }
    if (json == null) {
      useInstallment = false;
      notifyListeners();
      return;
    }
    final m = jsonDecode(json) as Map<String, dynamic>;
    useInstallment = true;
    termCtrl.text = '${m['term']}';
    for (final r in (m['interests'] as List)) {
      final i = InterestForm(from: r['from'] as int, to: r['to'] as int)
        ..rateCtrl.text = r['rate'] as String;
      i.changes.addListener(notifyListeners);
      interests.add(i);
    }
    for (final r in (m['fees'] as List)) {
      final f = FeeForm(
        from: r['from'] as int,
        to: r['to'] as int,
        minorUnit: () => sourceMinorUnit,
      )..fee.value = r['fee'] as int;
      f.changes.addListener(notifyListeners);
      fees.add(f);
    }
    notifyListeners();
  }

  // ------------------------------------------------------------ rules
  bool get fromCredit => walletType == WalletType.creditCard;
  bool get isCardPayment => false;
  bool get allowsCreditWallet =>
      loanAction == null && !isCardPayment && type != TxType.income;
  bool get canInstallment =>
      allowsCreditWallet && type == TxType.expense && fromCredit;
  bool get installmentActive => canInstallment && useInstallment;

  bool get needsPlanPick => loanAction?.isRepayment ?? false;
  bool get needsCounterparty => loanAction != null && !needsPlanPick;

  // ------------------------------------------------------------ setters
  void setNote(String value) {
    if (note == value) return;
    note = value;
    notifyListeners();
  }

  void setReceiptAmount(int minor) => amount.value = minor;

  void setType(TxType newType) {
    if (loanAction != null || isCardPayment) return;
    _setType(newType);
  }

  void setLoanAction(LoanAction action) {
    if (action == loanAction || action.kind != loanAction?.kind) return;
    _loanAction = action;
    _setType(action.type);
  }

  void _setType(TxType newType) {
    if (type == newType) return;
    type = newType;

    // income and expense have different category lists
    categoryId = null;
    _repayment = null;
    if (walletOptional && walletId == null) {
      _setSourceCurrency(defaultLoanCurrency);
    }

    if (newType != TxType.transfer) {
      clearTransferTo();
      setUseFee(false);
    }
    if (!allowsCreditWallet && fromCredit) _clearWallet();
    if (newType != TxType.expense) useInstallment = false;

    if (!canRepeat) repeat = false;
    notifyListeners();
  }

  void setCategory(int? id) {
    if (categoryId == id) return;
    categoryId = id;
    notifyListeners();
  }

  void setCounterparty(String value) {
    if (counterparty == value) return;
    counterparty = value;
    notifyListeners();
  }

  void setWallet(int id, WalletType t, String currency, {int? statementDay}) {
    this.statementDay = statementDay;
    if (walletId != id) timing = CardInstallmentTiming.statement;
    _setSourceCurrency(currency);
    walletId = id;
    walletType = t;
    if (t != WalletType.creditCard) useInstallment = false;
    if (transferToWalletId == id) clearTransferTo();
    notifyListeners();
  }

  void setTransferTo(int id, WalletType type, String currency) {
    if ((type == WalletType.creditCard) != isCardPayment) return;
    if (transferToCurrency != currency) _resetExchangeRate();
    transferToWalletId = id;
    transferToType = type;
    transferToCurrency = currency;
    notifyListeners();
  }

  void setUseFee(bool value) {
    if (useFee == value) return;
    useFee = value;
    if (!value) {
      feePad.close();
      feePad.clear();
    }
    notifyListeners();
  }

  void setRepayment(ReceivableRow? r) {
    if (!needsPlanPick || repaymentPlanId == r?.planId) return;
    _repayment = r;
    if (r != null && walletId != null && walletCurrency != r.currency) {
      _showWallet = true;
      _clearWallet();
    }
    if (walletId == null) {
      _setSourceCurrency(r?.currency ?? defaultLoanCurrency);
    }
    if (r != null) amount.value = r.leftMinor;
    notifyListeners();
  }

  void setRepeat(bool v) {
    if (repeat == v) return;
    repeat = v;
    if (!v) {
      repeatFrequency = RecurFreq.monthly;
      repeatEvery = 1;
      repeatEnd.value = null;
    }
    notifyListeners();
  }

  void setRepeatFrequency(String f) {
    if (repeatFrequency == f) return;
    repeatFrequency = f;
    notifyListeners();
  }

  void setRepeatEvery(int n) {
    final v = n.clamp(1, 99);
    if (repeatEvery == v) return;
    repeatEvery = v;
    notifyListeners();
  }

  String get _unit => switch (repeatFrequency) {
    RecurFreq.daily => tr('day'),
    RecurFreq.weekly => tr('week'),
    RecurFreq.yearly => tr('year'),
    _ => tr('month'),
  };
  String get repeatUnitLabel => repeatEvery == 1 ? _unit : tr('{0}s', [_unit]);

  DateTime get repeatNext =>
      TransactionsDao.nextDate(date, repeatFrequency, repeatEvery, date.day);

  String get repeatSummary {
    final f = isChinese
        ? DateFormat.yMMMEd()
        : DateFormat('EEE, d MMM yyyy', appLocaleName);
    final every = repeatEvery == 1
        ? tr('Repeats every {0}', [_unit])
        : tr('Repeats every {0} {1}s', [repeatEvery, _unit]);
    final end = repeatEnd.value;
    return tr('{0}. Next: {1}{2}', [
      every,
      f.format(repeatNext),
      end == null ? '' : tr(', until {0}', [f.format(end)]),
    ]);
  }

  /// Fills the whole form from a bookmark. Only the date is new (now).
  void applyBookmark(
    TxBookmark b, {
    required WalletBalance from,
    WalletBalance? to,
  }) {
    setType(b.type);
    _resetExchangeRate();
    setWallet(
      from.walletId,
      from.type,
      from.currency,
      statementDay: from.statementDay,
    );
    if (b.type == TxType.transfer) {
      if (to != null) setTransferTo(to.walletId, to.type, to.currency);
      setUseFee(b.feeMinor > 0);
      if (b.feeMinor > 0) fee.value = b.feeMinor;
    } else {
      setCategory(b.categoryId);
    }
    loadInstallment(b.installmentJson); // after setWallet
    repeat = false;
    repeatEnd.value = null;
    amount.value = b.amountMinor;
    dateField.value = DateTime.now();
    note = b.note;
    description = b.description;
    _photos = null;
    fillTick.value++;
    notifyListeners();
  }

  void clearTransferTo() {
    transferToWalletId = null;
    transferToType = null;
    transferToCurrency = null;
    _resetExchangeRate();
  }

  bool get canSwap =>
      type == TxType.transfer &&
      !isCardPayment &&
      walletId != null &&
      transferToWalletId != null &&
      !fromCredit;

  void swapTransfer() {
    if (!canSwap) return;
    final id = walletId;
    final t = walletType;
    final c = walletCurrency;
    walletId = transferToWalletId;
    walletType = transferToType;
    _setSourceCurrency(transferToCurrency);
    transferToWalletId = id;
    transferToType = t;
    transferToCurrency = c;
    if (walletType != WalletType.creditCard) useInstallment = false;
    notifyListeners();
  }

  void _clearWallet() {
    walletId = null;
    walletType = null;
    _setSourceCurrency(
      walletOptional ? repaymentCurrency ?? defaultLoanCurrency : null,
    );
    useInstallment = false;
  }

  void _setSourceCurrency(String? currency) {
    if (walletCurrency == currency) return;
    final previousUnit = sourceMinorUnit;
    final previousFee = transferFeeMinor;
    final unit = _findCurrency?.call(currency)?.minorUnit ?? 0;
    if (unit != previousUnit) activePad.done();
    walletCurrency = currency;
    if (unit != previousUnit) {
      amount.value = rescaleMinorAmount(
        amount.value,
        previousUnit,
        unit,
        maxAmount,
      );
      fee.value = rescaleMinorAmount(
        previousFee,
        previousUnit,
        unit,
        maxAmount,
      );
      feePad.refresh();
      for (final installmentFee in fees) {
        installmentFee.fee.value = rescaleMinorAmount(
          installmentFee.fee.value,
          previousUnit,
          unit,
          maxAmount,
        );
        installmentFee.pad.refresh();
      }
      if (unit != 0) _decimalAmountPad.refresh();
    }
    _resetExchangeRate();
  }

  // ------------------------------------------------------------ installments
  void setUseInstallment(bool v) {
    if (useInstallment == v) return;
    if (!v) {
      termCtrl.clear();
      loadInstallment(null);
      return;
    }
    useInstallment = v;
    notifyListeners();
  }

  int get termMonths => int.tryParse(termCtrl.text) ?? 0;
  int get _nextInterestFrom => interests.isEmpty ? 1 : interests.last.to + 1;
  bool get canAddInterest => termMonths > 0 && _nextInterestFrom <= termMonths;

  int get _nextFeeFrom => fees.isEmpty ? 1 : fees.last.to + 1;
  bool get canAddFee => termMonths > 0 && _nextFeeFrom <= termMonths;

  /// New row covers the rest of the term (the usual "free first, then X% per month" case).
  void addInterest() {
    if (!canAddInterest) return;
    final i = InterestForm(from: _nextInterestFrom, to: termMonths);
    i.changes.addListener(notifyListeners);
    interests.add(i);
    notifyListeners();
  }

  void removeInterest(InterestForm i) {
    if (!interests.remove(i)) return;
    i.changes.removeListener(notifyListeners);
    notifyListeners();
    WidgetsBinding.instance.addPostFrameCallback((_) => i.dispose());
  }

  /// Highest monthly rate, saved on the plan for display only.
  int get maxRateBp =>
      interests.fold<int>(0, (m, i) => i.rateBp > m ? i.rateBp : m);

  void addFee() {
    if (!canAddFee) return;
    final from = _nextFeeFrom;
    final to = (from + 2) > termMonths ? termMonths : from + 2;
    final f = FeeForm(from: from, to: to, minorUnit: () => sourceMinorUnit);
    f.changes.addListener(notifyListeners);
    fees.add(f);
    notifyListeners();
  }

  void removeFee(FeeForm f) {
    if (!fees.remove(f)) return;
    f.changes.removeListener(notifyListeners);
    notifyListeners();
    // Dispose after the frame so the old text fields are unmounted first.
    WidgetsBinding.instance.addPostFrameCallback((_) => f.dispose());
  }

  int get totalFees => fees.fold<int>(
    0,
    (s, f) => s + f.fee.value * (f.to - f.from + 1).clamp(0, 600),
  );

  String? get installmentError {
    final term = termMonths;
    if (term < 1) return tr('Enter the number of months');
    if (term > 60) return tr('Maximum term is 60 months');
    if (amount.value > 0 && amount.value < term) {
      return tr('Amount is too small for {0} months', [term]);
    }
    for (final (index, fee) in fees.indexed) {
      if (fee.from < 1 || fee.to < fee.from || fee.to > term) {
        return tr('Check the months for fee {0}', [index + 1]);
      }
    }
    for (var i = 0; i < interests.length; i++) {
      final r = interests[i];
      if (r.from < 1 || r.to < r.from) {
        return tr('Interest {0}: check the months', [i + 1]);
      }
      if (r.to > term) {
        return tr('Interest {0}: cannot go past month {1}', [i + 1, term]);
      }
      for (var j = 0; j < i; j++) {
        if (r.from <= interests[j].to && r.to >= interests[j].from) {
          return tr('Interest {0} overlaps interest {1}', [i + 1, j + 1]);
        }
      }
    }
    return null;
  }

  List<InstallmentLine> _buildLines(int? day) => buildInstallmentSchedule(
    principal: amount.value,
    termMonths: termMonths,
    purchaseDate: date,
    statementDay: day,
    timing: timing,
    interests: [
      for (final i in interests)
        if (i.rateBp > 0)
          InstallmentInterest(
            fromMonth: i.from,
            toMonth: i.to,
            rateBp: i.rateBp,
          ),
    ],
    fees: [
      for (final f in fees)
        if (f.fee.value > 0)
          InstallmentFee(
            fromMonth: f.from,
            toMonth: f.to,
            amountMinor: f.fee.value,
          ),
    ],
  );

  /// For the preview. Null while the input is not valid yet.
  List<InstallmentLine>? get installmentPreview {
    if (!installmentActive || amount.value <= 0 || installmentError != null) {
      return null;
    }
    try {
      return _buildLines(statementDay);
    } on ArgumentError {
      return null;
    }
  }

  // ------------------------------------------------------------ steps
  List<TxStep> get steps {
    switch (type) {
      case TxType.transfer:
        return const [
          TxStep.amountType,
          TxStep.transferDetails,
          TxStep.confirmation,
        ];
      case TxType.expense:
      case TxType.income:
        return const [TxStep.form, TxStep.confirmation];
    }
  }

  int get _transferAmount => amount.value;

  String? stepError(TxStep step) {
    switch (step) {
      case TxStep.form:
        if (amount.value <= 0) return tr('Enter an amount');
        if (loanAction == null && categoryId == null) {
          return tr('Select a category');
        }
        if (!walletOptional && walletId == null) return tr('Select a wallet');
        if (!allowsCreditWallet && fromCredit) {
          return tr('Select a cash, bank, or e-wallet account');
        }
        if ((note?.length ?? 0) > 200) {
          return tr('Note is too long (max 200 characters)');
        }
        if ((description?.length ?? 0) > 500) {
          return tr('Description is too long (max 500 characters)');
        }
        if (needsCounterparty && (counterparty?.trim().isEmpty ?? true)) {
          return tr('Enter a name');
        }
        if (needsPlanPick) {
          final repayment = _repayment;
          if (repayment == null) return tr('Select the plan being repaid');
          if (amount.value > repayment.leftMinor) {
            return tr('Amount is more than what is still owed');
          }
          if (repayment.currency != walletCurrency) {
            return tr('Select a wallet in {0}', [repayment.currency]);
          }
        }
        if (repeatActive) {
          final repeatErr = _repeatError;
          if (repeatErr != null) return repeatErr;
        }
        if (installmentActive) return installmentError;
        return null;
      case TxStep.amountType:
        if (_transferAmount <= 0) return tr('Enter an amount');
        return null;
      case TxStep.transferDetails:
        if (walletId == null) return tr('Select a source wallet');
        if (transferToWalletId == null) {
          return tr('Select a destination wallet');
        }
        if (walletId == transferToWalletId) {
          return tr('Source and destination wallets must be different');
        }
        if (isCardPayment && walletCurrency != transferToCurrency) {
          return tr('Both wallets must use the same currency');
        }
        if (_transferAmount <= 0) return tr('Enter an amount');
        if (needsExchangeRate && convertedAmount == null) {
          return tr(
            'Enter an exchange rate that gives a valid received amount',
          );
        }
        final repeatErr = _repeatError;
        if (repeatErr != null) return repeatErr;
        return null;
      case TxStep.confirmation:
        return null;
    }
  }

  bool isStepValid(TxStep step) => stepError(step) == null;
  bool get isFormValid =>
      !(installmentActive && photos.isNotEmpty) && steps.every(isStepValid);

  // ------------------------------------------------------------ save
  /// Returns the new transaction id, or the new plan id for an installment purchase.
  Future<int> _saveCore(TransactionsDao dao, PlansDao plans) {
    if (!isFormValid) {
      throw StateError('save() called on an invalid TransactionFormData');
    }
    final cleanNote =
        (type != TxType.transfer && (note?.trim().isNotEmpty ?? false))
        ? note!.trim()
        : null;

    final cleanDescription = (description?.trim().isEmpty ?? true)
        ? null
        : description!.trim();

    if (type == TxType.transfer) {
      return dao.addTransfer(
        fromWalletId: walletId!,
        toWalletId: transferToWalletId!,
        amountMinor: amount.value,
        feeMinor: transferFeeMinor,
        toAmountMinor: convertedAmount,
        occurredAt: date,
        note: cleanNote,
        description: cleanDescription,
      );
    }
    if (loanAction case final action?) {
      if (action.isRepayment) {
        final repay = action == LoanAction.payDebt
            ? dao.payDebt
            : dao.receiveRepayment;
        return repay(
          planId: repaymentPlanId!,
          walletId: walletId,
          amountMinor: amount.value,
          occurredAt: date,
          note: cleanNote,
          description: cleanDescription,
        );
      }
      final openLoan = action == LoanAction.borrow
          ? dao.borrowMoney
          : dao.lendMoney;
      return openLoan(
        photos: photos,
        counterparty: counterparty!.trim(),
        walletId: walletId,
        currency: walletCurrency!,
        amountMinor: amount.value,
        occurredAt: date,
        note: cleanNote,
        description: cleanDescription,
      );
    }

    if (installmentActive) {
      final name = cleanNote ?? tr('Installment {0}x', [termMonths]);
      return plans.transaction(() async {
        final card = await plans.attachedDatabase.walletsDao.getWallet(
          walletId!,
        );
        final id = await plans.createPlan(
          name: name.length > 120 ? name.substring(0, 120) : name,
          kind: PlanKind.cardInstallment,
          currency: walletCurrency!,
          principalMinor: amount.value,
          startDate: date,
          lines: _buildLines(card?.statementDay),
          walletId: walletId,
          categoryId: categoryId,
          interestRateBp:
              maxRateBp, // info only, the real numbers are in the rows
          adminFeeMinor: totalFees,
          note: cleanNote,
        );
        await plans.postDueCardPayments(onlyPlanId: id);
        return id;
      });
    }

    return dao.addEntry(
      type: type,
      walletId: walletId!,
      amountMinor: amount.value,
      occurredAt: date,
      categoryId: categoryId,
      note: cleanNote,
      description: cleanDescription,
    );
  }

  Future<int> save(TransactionsDao dao, PlansDao plans) {
    if (!isFormValid) {
      throw StateError('save() called on an invalid TransactionFormData');
    }
    final saveRate = needsExchangeRate && rememberRate && !usingSavedRate;
    // Loan disbursements attach photos inside the DAO and return a plan ID.
    final attachments = loanAction?.isRepayment == false
        ? const <Uint8List>[]
        : photos;
    if (!repeatActive && !saveRate && attachments.isEmpty) {
      return _saveCore(dao, plans);
    }

    // Store exactly what was typed, even if the user flipped the display.
    final original = _quotedRate?.original;
    final reversed = original == null ? rateReversed : !rateReversed;
    final input = original ?? exchangeRate.text;
    return dao.transaction(() async {
      final id = await _saveCore(dao, plans);
      if (attachments.isNotEmpty) await dao.setPhotos(id, attachments);
      if (saveRate) {
        // The transfer fee is charged separately from the quoted exchange rate.
        await dao.attachedDatabase.saveRate(
          reversed ? transferToCurrency! : walletCurrency!,
          reversed ? walletCurrency! : transferToCurrency!,
          input,
        );
      }
      if (!repeatActive) return id;
      final cleanNote =
          (type != TxType.transfer && (note?.trim().isNotEmpty ?? false))
          ? note!.trim()
          : null;
      final cleanDesc = (description?.trim().isEmpty ?? true)
          ? null
          : description!.trim();

      final ruleId = await dao.createRule(
        type: type,
        walletId: walletId!,
        toWalletId: transferToWalletId,
        categoryId: categoryId,
        amountMinor: amount.value,
        feeMinor: type == TxType.transfer ? transferFeeMinor : 0,
        toAmountMinor: convertedAmount,
        note: cleanNote,
        description: cleanDesc,
        frequency: repeatFrequency,
        intervalCount: repeatEvery,
        startDate: date,
        endDate: repeatEnd.value,
        firstAlreadyPosted: true,
      );
      await dao.linkRecurringEntry(id, ruleId);
      return id;
    });
  }

  @override
  void dispose() {
    for (final f in fees) {
      f.changes.removeListener(notifyListeners);
      f.dispose();
    }
    for (final i in interests) {
      i.changes.removeListener(notifyListeners);
      i.dispose();
    }
    termCtrl.removeListener(notifyListeners);
    termCtrl.dispose();
    amountPad.dispose();
    _decimalPad?.dispose();
    amount.removeListener(notifyListeners);
    amount.dispose();
    feePad.dispose();
    fee.removeListener(notifyListeners);
    fee.dispose();
    dateField.removeListener(notifyListeners);
    dateField.dispose();
    repeatEnd.removeListener(notifyListeners);
    repeatEnd.dispose();
    fillTick.dispose();
    exchangeRatePad.dispose();
    exchangeRate.dispose();
    super.dispose();
  }
}

class CardPaymentFormData extends TransactionFormData {
  CardPaymentFormData(this._currencyFor) {
    type = TxType.transfer;
  }

  final Currency? Function(String? code) _currencyFor;
  Currency? _cardCurrency;
  final _amountInput = TextEditingController();
  late final _pad = DecimalAmountPadController(
    _amountInput,
    () => currency?.minorUnit ?? 0,
  );

  Currency? get currency => _cardCurrency ?? _currencyFor(walletCurrency);

  void selectCard(int id, Currency currency, int paymentDueMinor) {
    if (id == transferToWalletId || paymentDueMinor <= 0) return;
    _cardCurrency = currency;
    setTransferTo(id, WalletType.creditCard, currency.code);
    _amountInput.text = formatMinorAmount(
      paymentDueMinor,
      currency.minorUnit,
      grouping: false,
    );
  }

  @override
  AmountEntryController get amountEntry => _pad;

  @override
  bool get isCardPayment => true;

  @override
  int get _transferAmount {
    final unit = currency;
    return unit == null
        ? 0
        : parseMinorAmount(_amountInput.text, unit.minorUnit) ?? 0;
  }

  @override
  bool get isFormValid =>
      !fromCredit &&
      transferToType == WalletType.creditCard &&
      (description?.length ?? 0) <= 500 &&
      super.isFormValid;

  @override
  Future<int> save(TransactionsDao dao, PlansDao plans) {
    if (!isFormValid) {
      throw StateError(tr('Invalid credit card payment details.'));
    }
    final fromId = walletId!;
    final cardId = transferToWalletId!;
    final currencyCode = walletCurrency;
    final amountMinor = _transferAmount;
    final paymentDate = date;
    final details = description?.trim();
    return dao.transaction(() async {
      final wallets = dao.attachedDatabase.walletsDao;
      final from = await wallets.getWallet(fromId);
      final card = await wallets.getWallet(cardId);
      if (from == null ||
          from.isArchived ||
          from.type == WalletType.creditCard ||
          card == null ||
          card.isArchived ||
          card.type != WalletType.creditCard ||
          from.currency != currencyCode ||
          card.currency != currencyCode) {
        throw StateError(
          tr('Choose an active wallet and credit card in the same currency.'),
        );
      }
      final balance = await wallets.getWalletBalance(cardId);
      if (balance == null || balance.paymentDueMinor == 0) {
        throw StateError(tr('This credit card has no payment due.'));
      }
      if (amountMinor > balance.paymentDueMinor) {
        throw StateError(
          tr('Payment exceeds the remaining statement balance.'),
        );
      }
      final id = await dao.addTransfer(
        fromWalletId: fromId,
        toWalletId: cardId,
        amountMinor: amountMinor,
        occurredAt: paymentDate,
        note: tr('Credit card payment'),
        description: details == null || details.isEmpty ? null : details,
      );
      if (photos.isNotEmpty) await dao.setPhotos(id, photos);
      return id;
    });
  }

  @override
  void dispose() {
    _pad.dispose();
    _amountInput.dispose();
    super.dispose();
  }
}
