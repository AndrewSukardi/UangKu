import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:drift/drift.dart' show Value;

import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/action_footer.dart';
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/services/notification_service.dart';
import 'package:UangKu/widgets/app_snack_bar.dart';
import 'package:UangKu/widgets/number_pad.dart';
import 'package:UangKu/features/form_data/wallet_form_data.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/exchange_rates.dart';
import 'package:UangKu/widgets/currency_rate_field.dart';
import 'package:UangKu/features/form_page_scaffold.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:UangKu/widgets/bank_picker_field.dart';
import 'package:UangKu/widgets/choice_tile.dart';
import 'package:UangKu/widgets/color_picker_field.dart';
import 'package:UangKu/widgets/wallet_icon.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/app_route.dart';
import 'package:UangKu/widgets/optional_action.dart';
import 'package:UangKu/widgets/option_picker_field.dart';
import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/widgets/picker_sheet.dart';
import 'package:UangKu/widgets/picker_sheet_header.dart';
import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

class WalletPage extends ConsumerStatefulWidget {
  const WalletPage({super.key, this.existing});

  final WalletWithIcon? existing;

  static Future<int?> edit(BuildContext context, WalletWithIcon item) =>
      Navigator.of(
        context,
      ).push<int>(AppRoute.slideUp<int>(WalletPage(existing: item)));

  /// Resolves to the new wallet id, or null if closed.
  static Future<int?> open(BuildContext context) => Navigator.of(
    context,
    rootNavigator: true,
  ).push<int>(AppRoute.slideUp<int>(const WalletPage()));

  @override
  ConsumerState<WalletPage> createState() => _WalletPageState();
}

class _WalletPageState extends ConsumerState<WalletPage> {
  static const _maxAmount = 999999999999999;
  late final _base = ref.read(settingProvider(defaultCurrencyKey)) ?? 'IDR';
  late final form = WalletFormData(existing: widget.existing, currency: _base);
  final _rate = TextEditingController();
  late final _ratePad = DecimalAmountPadController.rate(_rate);
  bool get _needsRate => widget.existing == null && form.currency != _base;

  bool get _valid {
    if (!form.isValid) return false;
    if (!_needsRate) return true;
    if (_rate.text.isNotEmpty) return ManualRate.parse(_rate.text) != null;
    return ref.read(rateBookProvider).value?.rate(form.currency, _base) != null;
  }

  Currency? get _currency => ref
      .read(currenciesProvider)
      .value
      ?.where((item) => item.code == form.currency)
      .firstOrNull;
  int get _minorUnit => _currency?.minorUnit ?? 0;
  late final _balancePad = AmountPadController(
    amount: form.initialBalance,
    minValue: 0,
    maxValue: _maxAmount,
  );
  late final _creditPad = AmountPadController(
    amount: form.creditLimit,
    minValue: 0,
    maxValue: _maxAmount,
  );
  late final _balanceDecimal = MinorAmountPadController(
    form.initialBalance,
    () => _minorUnit,
    maxDigits: 15,
  );
  late final _creditDecimal = MinorAmountPadController(
    form.creditLimit,
    () => _minorUnit,
    maxDigits: 15,
  );
  AmountEntryController get _initialPad =>
      _minorUnit == 0 ? _balancePad : _balanceDecimal;
  late final _changes = Listenable.merge([
    form,
    form.nameController,
    form.statementDayController,
    form.dueDayController,
    _balancePad,
    _creditPad,
    _balanceDecimal,
    _creditDecimal,
    _ratePad,
  ]);
  AmountEntryController get _amountPad => form.isCredit
      ? (_minorUnit == 0 ? _creditPad : _creditDecimal)
      : _initialPad;
  bool _showInitialBalance = false;
  bool _showNote = false;
  Set<int>? _reminderDays;
  late final ProviderSubscription<AsyncValue<List<String>>> _walletNames;

  @override
  void initState() {
    super.initState();
    _walletNames = ref.listenManual(
      activeWalletNamesProvider,
      (_, next) => next.whenData(
        (names) => form.setTakenNames(
          names.where((name) => name != widget.existing?.wallet.name),
        ),
      ),
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _ratePad.dispose();
    _rate.dispose();
    _balancePad.dispose();
    _creditPad.dispose();
    _balanceDecimal.dispose();
    _creditDecimal.dispose();
    form.dispose();
    super.dispose();
  }

  void _addInitialBalance() {
    _ratePad.done();
    setState(() => _showInitialBalance = true);
    _initialPad.open();
  }

  Future<void> _chooseReminders(Set<int> days) async {
    final reminderTime = ref
        .read(timeFormatProvider)
        .format(DateTime(2000, 1, 1, 9));
    _amountPad.done();
    FocusManager.instance.primaryFocus?.unfocus();
    final draft = Set<int>.of(days);
    final options = {7, 5, 3, 1, ...days}.toList()
      ..sort((a, b) => b.compareTo(a));
    final picked = await showPickerSheet<Set<int>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => PickerSheetBody(
          title: context.tr('Choose reminders'),
          subtitle: context.tr('Around {0} local time', [reminderTime]),
          footer: PickerApplyFooter(
            onApply: draft.isEmpty && days.isEmpty
                ? null
                : () => Navigator.pop(context, draft),
          ),
          child: PickerChoiceList(
            hasFooter: true,
            itemCount: options.length,
            itemBuilder: (context, index) {
              final day = options[index];
              final selected = draft.contains(day);
              return PickerChoiceRow(
                key: ValueKey(day),
                leading: const Icon(PhosphorIconsRegular.bell),
                title: Text(
                  day == 0
                      ? _reminderLabel(day)
                      : context.tr('{0} before due date', [
                          _reminderLabel(day),
                        ]),
                ),
                multiSelect: true,
                selected: selected,
                onTap: () => update(() {
                  if (selected) {
                    draft.remove(day);
                  } else {
                    draft.add(day);
                  }
                }),
              );
            },
          ),
        ),
      ),
    );
    if (mounted && picked != null) setState(() => _reminderDays = picked);
  }

  void _removeInitialBalance() {
    _initialPad.close();
    _initialPad.clear();
    setState(() => _showInitialBalance = false);
  }

  void _selectCurrency(Currency next) {
    if (form.currency == next.code) return;
    final previousUnit = _minorUnit;
    _amountPad.done();
    _ratePad.close();
    _rate.clear();
    form.setCurrency(next.code);
    form.initialBalance.value = rescaleMinorAmount(
      form.initialBalance.value,
      previousUnit,
      next.minorUnit,
      _maxAmount,
    );
    form.creditLimit.value = rescaleMinorAmount(
      form.creditLimit.value,
      previousUnit,
      next.minorUnit,
      _maxAmount,
    );
    _balanceDecimal.refresh();
    _creditDecimal.refresh();
  }

  Future<int?> _save() async {
    _amountPad.done();
    _ratePad.done();
    if (!_valid) throw StateError(tr('Check the required wallet fields.'));

    // The committed name can reach the form while it is still sliding out.
    // Keep the transaction's duplicate check authoritative during the save.
    _walletNames.pause();
    try {
      final id = await _writeWallet();
      if (form.isCredit && (_reminderDays?.isNotEmpty ?? false)) {
        final allowed = await NotificationService.requestPermission();
        if (allowed && mounted) ref.invalidate(cardAlertsProvider);
        if (!allowed && mounted) {
          AppSnackBarHost.maybeOf(context)?.show(
            tr(
              'Reminders saved. Enable notifications on a supported device to receive them.',
            ),
          );
        }
      }
      return id;
    } catch (_) {
      if (mounted) _walletNames.resume();
      rethrow;
    }
  }

  Future<int> _writeWallet() {
    final f = form;
    final name = f.name;
    final note = f.noteOrNull;
    final existing = widget.existing?.wallet;
    final color = f.customColorHex;
    final statementDay = f.isCredit ? f.statementDay : null;
    final dueDay = f.isCredit ? f.dueDay : null;
    final walletsDao = ref.read(walletsDaoProvider);
    final cardsDao = ref.read(creditCardsDaoProvider);
    final days = f.isCredit ? _reminderDays : null;
    return walletsDao.transaction(() async {
      final int id;
      if (existing != null) {
        if (await walletsDao.isNameTaken(name, exceptId: existing.id)) {
          throw tr('You already have a wallet named "{0}".', [name]);
        }
        await walletsDao.updateWallet(
          existing.id,
          WalletsCompanion(
            name: Value(name),
            color: Value(color),
            note: Value(note),
            isEmergency: Value(f.isEmergency),
            statementDay: statementDay == null
                ? const Value.absent()
                : Value(statementDay),
            dueDay: dueDay == null ? const Value.absent() : Value(dueDay),
          ),
        );
        id = existing.id;
      } else {
        id = await f.create(
          walletsDao.attachedDatabase,
          base: _base,
          rate: _rate.text,
        );
      }
      if (days != null) await cardsDao.setDueReminders(id, days);
      return id;
    });
  }

  @override
  Widget build(BuildContext context) {
    final noteVisible = _showNote || form.noteController.text.isNotEmpty;
    final existing = widget.existing?.wallet;
    final saved = existing?.type == WalletType.creditCard
        ? ref.watch(cardRemindersProvider(existing!.id)).value
        : const <CardReminder>[];
    final days =
        _reminderDays ??
        {
          for (final r in saved ?? const <CardReminder>[])
            if (r.event == CardEvent.due && r.isEnabled) r.daysBefore,
        };
    final currencies =
        ref.watch(currenciesProvider).value ?? const <Currency>[];
    final rates = existing == null ? ref.watch(rateBookProvider).value : null;
    return FormPageScaffold<int>(
      title: widget.existing == null
          ? context.tr('Add Wallet')
          : context.tr('Edit wallet'),
      saveLabel: context.tr('Save Wallet'),
      backHeader: true,
      listenable: _changes,
      isValid: () => _valid,
      onSave: _save,
      body: ListenableBuilder(
        listenable: form,
        builder: (context, _) => WalletDetailsView(
          formData: form,
          amountPad: _amountPad,
          currencies: currencies,
          currency: _currency,
          rateField: _needsRate
              ? CurrencyRateField(
                  key: ValueKey('rate-${form.currency}'),
                  source: form.currency,
                  base: _base,
                  pad: _ratePad,
                  saved: rates?.rate(form.currency, _base),
                  allowSaved: true,
                )
              : null,
          onCurrencySelected: _selectCurrency,
          banksFor: ref.read(banksDaoProvider).watchBanks,
          showInitialBalance: _showInitialBalance,
          onRemoveInitialBalance: _removeInitialBalance,
          showNote: noteVisible,
          reminders: days.isNotEmpty
              ? _DueReminders(
                  days: days,
                  onPressed: () => _chooseReminders(days),
                  onRemove: () => setState(() => _reminderDays = {}),
                )
              : null,
          onRemoveNote: () => setState(() {
            form.noteController.clear();
            _showNote = false;
          }),
        ),
      ),
      keyboardBuilder: (context) => NumberPad.docked(
        context,
        _ratePad.isOpen ? _ratePad : _amountPad,
        zeroShortcut: _ratePad.isOpen
            ? currencies
                  .where((unit) => unit.code == _base)
                  .firstOrNull
                  ?.zeroShortcut
            : _currency?.zeroShortcut,
        enableCalculator: false,
      ),
      optionalActions: ListenableBuilder(
        listenable: form,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          spacing: AppDimensions.space16,
          children: [
            if (widget.existing == null &&
                !form.isCredit &&
                !_showInitialBalance)
              Flexible(
                child: OptionalAction(
                  label: 'initial balance',
                  icon: PhosphorIconsBold.money,
                  showLabel: true,
                  onPressed: _addInitialBalance,
                ),
              ),
            if (form.isCredit && days.isEmpty)
              Flexible(
                child: OptionalAction(
                  label: 'reminders',
                  icon: PhosphorIconsBold.bell,
                  showLabel: true,
                  onPressed: saved == null
                      ? null
                      : () => _chooseReminders(days),
                ),
              ),
            if (!form.isCredit && !form.isEmergency)
              OptionalAction(
                label: 'emergency fund',
                icon: PhosphorIconsBold.shieldCheck,
                onPressed: () => form.setEmergency(true),
              ),
            if (!noteVisible)
              OptionalAction(
                label: 'wallet note',
                icon: PhosphorIconsBold.notepad,
                onPressed: () => setState(() => _showNote = true),
              ),
          ],
        ),
      ),
    );
  }
}

class WalletDetailsView extends StatelessWidget {
  final bool setup;
  final Widget? rateField;
  final Widget? reminders;
  final WalletFormData formData;
  final AmountEntryController amountPad;
  final List<Currency> currencies;
  final Currency? currency;
  final ValueChanged<Currency> onCurrencySelected;
  final BanksFor banksFor;
  final bool showInitialBalance;
  final VoidCallback? onRemoveInitialBalance;
  final bool showNote;
  final VoidCallback? onRemoveNote;

  const WalletDetailsView({
    super.key,
    this.setup = false,
    required this.rateField,
    this.reminders,
    required this.formData,
    required this.amountPad,
    required this.currencies,
    required this.currency,
    required this.onCurrencySelected,
    required this.banksFor,
    required this.showInitialBalance,
    this.onRemoveInitialBalance,
    this.showNote = false,
    this.onRemoveNote,
  });

  @override
  Widget build(BuildContext context) {
    // Switching providers can clear an auto-filled suggestion. Reset the
    // field's interaction state but keep user-entered text in its controller.
    final nameField = KeyedSubtree(
      key: ValueKey(formData.type),
      child: AppField.text(
        key: const ValueKey('wallet-name'),
        label: context.tr('Wallet name'),
        hint: context.tr('e.g. {0}', [
          switch (formData.type) {
            WalletType.cash => context.tr('Cash'),
            WalletType.bank => 'BCA',
            WalletType.ewallet => 'GoPay',
            WalletType.creditCard => 'Visa',
            _ => context.tr('Savings'),
          },
        ]),
        isRequired: true,
        controller: formData.nameController,
        validator: formData.validateName,
        maxLength: 80,
        textCapitalization: TextCapitalization.words,
      ),
    );
    final currencyField = OptionPickerField<String>(
      label: context.tr('Currency'),
      isRequired: true,
      searchHint: context.tr('Search currencies'),
      options: {
        for (final item in currencies)
          item.code: '${item.code} (${item.symbol})',
      },
      value: formData.currency,
      selectedLabel: formData.currency,
      onSelected: (code) => onCurrencySelected(
        currencies.firstWhere((item) => item.code == code),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (formData.existing == null) ...[
          FormChoiceGrid<WalletKind>(
            label: context.tr('Wallet type'),
            options: {
              WalletKind.cash: context.tr('Cash'),
              WalletKind.bank: context.tr('Bank'),
              WalletKind.eWallet: context.tr('E-Wallet'),
              WalletKind.creditCard: context.tr('Card'),
            },
            iconBuilder: (kind) => WalletSymbol(type: kind.type),
            selected: formData.kind,
            onSelected: formData.setKind,
          ),
          const SizedBox(height: AppDimensions.space16),
          if (currencies.isNotEmpty)
            FormFieldPair(
              leading: nameField,
              compactTrailing: true,
              trailing: currencyField,
            )
          else
            nameField,
          const SizedBox(height: AppDimensions.space16),
          if (rateField != null) ...[
            rateField!,
            const SizedBox(height: AppDimensions.space16),
          ],
          if (formData.isCredit) ...[
            AppField.number(
              key: const ValueKey('credit-limit'),
              label: context.tr('Credit limit'),
              isRequired: true,
              amountPad: amountPad,
              prefixText: '${currency?.symbol ?? 'Rp'} ',
            ),
            const SizedBox(height: AppDimensions.space16),
          ],
          if (formData.hasBank) ...[
            BankPickerField(
              key: ValueKey('bank-${formData.type.name}'),
              formData: formData,
              banksFor: banksFor,
            ),
            const SizedBox(height: AppDimensions.space16),
          ],
        ] else ...[
          nameField,
          const SizedBox(height: AppDimensions.space16),
        ],
        if (formData.isCredit) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppField.number(
                  key: const ValueKey('statement-day'),
                  label: context.tr('Statement date'),
                  isRequired: true,
                  hint: context.tr('e.g. 25'),
                  controller: formData.statementDayController,
                  validator: formData.validateDay,
                  maxLength: 2,
                ),
              ),
              const SizedBox(width: AppDimensions.space8),
              Expanded(
                child: AppField.number(
                  key: const ValueKey('due-day'),
                  label: context.tr('Due date'),
                  isRequired: true,
                  hint: context.tr('e.g. 15'),
                  controller: formData.dueDayController,
                  validator: formData.validateDay,
                  maxLength: 2,
                  textInputAction: TextInputAction.done,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimensions.space16),
        ],
        ColorPickerField(
          label: context.tr('Wallet color'),
          isRequired: true,
          defaultHex: formData.defaultColorHex,
          selectedHex: formData.customColorHex,
          onChanged: formData.setColor,
        ),
        if (formData.isCredit)
          Collapse(
            visible: reminders != null,
            scrollIntoViewOnShow: true,
            padding: const EdgeInsets.only(top: AppDimensions.space16),
            builder: (_) => reminders ?? const SizedBox.shrink(),
          ),
        if (formData.existing == null && !formData.isCredit)
          Collapse(
            visible: showInitialBalance,
            scrollIntoViewOnShow: true,
            scrollAlignmentPolicy:
                ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
            padding: const EdgeInsets.only(top: AppDimensions.space16),
            builder: (_) => AppField.number(
              key: const ValueKey('initial-balance'),
              label: context.tr(setup ? 'Starting balance' : 'Initial balance'),
              amountPad: amountPad,
              prefixText: '${currency?.symbol ?? 'Rp'} ',
              onClose: onRemoveInitialBalance,
            ),
          ),
        Collapse(
          visible: showNote,
          scrollIntoViewOnShow: true,
          padding: const EdgeInsets.only(top: AppDimensions.space16),
          builder: (_) => AppField.text(
            onClose: onRemoveNote,
            key: const ValueKey('wallet-note'),
            label: context.tr('Note'),
            hint: context.tr('Add more details...'),
            controller: formData.noteController,
            validator: (_) => null,
            maxLength: 200,
            textCapitalization: TextCapitalization.sentences,
          ),
        ),
        if (!setup && !formData.isCredit)
          Collapse(
            key: const ValueKey('emergency-fund'),
            visible: formData.isEmergency,
            scrollIntoViewOnShow: true,
            scrollAlignmentPolicy:
                ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
            padding: const EdgeInsets.only(top: AppDimensions.space16),
            builder: (context) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FormFieldHeader(
                  label: context.tr('Emergency fund'),
                  onClose: () => formData.setEmergency(false),
                ),
                FormFieldSurface(
                  child: Padding(
                    padding: const EdgeInsets.all(AppDimensions.space16),
                    child: Text(
                      context.tr(
                        'You’ll be asked to confirm before spending from this emergency fund.',
                      ),
                      style: context.text.bodyMedium,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ].staggered(dy: 0),
    );
  }
}

String _reminderLabel(int day) => switch (day) {
  7 => tr('1 week'),
  1 => tr('1 day'),
  0 => tr('On due date'),
  _ => tr('{0} days', [day]),
};

class _DueReminders extends StatelessWidget {
  final Set<int> days;
  final VoidCallback onPressed;
  final VoidCallback onRemove;
  const _DueReminders({
    required this.days,
    required this.onPressed,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FormFieldHeader(
        label: context.tr('Payment reminders'),
        onClose: onRemove,
      ),
      FormFieldSurface(
        child: TextButton(
          style: FormFieldSurface.pickerStyle(context),
          onPressed: onPressed,
          child: Row(
            spacing: AppDimensions.space8,
            children: [
              const Icon(PhosphorIconsRegular.bell),
              Expanded(
                child: Text(
                  (days.toList()..sort((a, b) => b.compareTo(a)))
                      .map(_reminderLabel)
                      .join(', '),
                ),
              ),
              const Icon(
                PhosphorIconsBold.caretDown,
                size: AppDimensions.iconSize,
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

// ════════════════════════════════════════════════════════════════════════
