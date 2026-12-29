import 'dart:typed_data';

import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/features/page/receipt_review.dart';
import 'package:UangKu/features/page/transaction_camera.dart';
import 'package:image_picker/image_picker.dart' show ImageSource;
import 'package:UangKu/services/receipt_scanner.dart';
import 'package:UangKu/services/transaction_photo.dart';
import 'package:UangKu/widgets/transaction_photo.dart';
import 'package:UangKu/features/wallet/wallet_guard.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:flutter/material.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:UangKu/widgets/app_date_picker.dart';
import 'package:UangKu/widgets/number_input_box.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:UangKu/features/form_data/transaction_form_data.dart';
import 'package:UangKu/features/form_data/transaction_edit_form_data.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/features/form_page_scaffold.dart';
import 'package:UangKu/widgets/number_pad.dart';
import 'package:UangKu/features/page/wallet.dart';
import 'package:UangKu/features/page/budget_warning.dart';
import 'package:UangKu/widgets/installment_section.dart';
import 'package:UangKu/widgets/category_icon.dart';
import 'package:UangKu/widgets/category_picker_field.dart';
import 'package:UangKu/widgets/transfer_swap_button.dart';
import 'package:UangKu/widgets/transfer_rate_field.dart';
import 'package:UangKu/widgets/wallet_picker_field.dart';
import 'package:UangKu/widgets/recieveable_picker.dart';
import 'package:UangKu/widgets/loan_person_picker.dart';
import 'package:UangKu/widgets/repeat_card.dart';
import 'package:UangKu/widgets/bookmark_sheet.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/core/app_route.dart';
import 'package:UangKu/widgets/form_type_tabs.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/optional_action.dart';
import 'package:UangKu/widgets/choice_tile.dart';
import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/utils/format_minor_amount.dart';

class TransactionPage extends ConsumerStatefulWidget {
  const TransactionPage({super.key, this.initial})
    : _edit = null,
      _loanAction = null,
      _cardPayment = null;
  const TransactionPage._editing(this._edit)
    : initial = null,
      _loanAction = null,
      _cardPayment = null;
  const TransactionPage._loan(this._loanAction)
    : initial = null,
      _edit = null,
      _cardPayment = null;
  const TransactionPage._payCard(this._cardPayment)
    : initial = null,
      _edit = null,
      _loanAction = null;

  final ({TxType type, Wallet? wallet})? initial;
  final ({
    TransactionDetails<Wallet?> entry,
    Currency source,
    Currency? destination,
    bool loan,
  })?
  _edit;
  final LoanAction? _loanAction;
  final ({Wallet card, Currency currency, int paymentDueMinor})? _cardPayment;

  static Future<void> open(
    BuildContext context, {
    TxType type = TxType.expense,
    Wallet? wallet,
  }) => Navigator.of(context, rootNavigator: true).push<void>(
    AppRoute.slideUp<void>(
      TransactionPage(initial: (type: type, wallet: wallet)),
    ),
  );

  static Future<void> openLoan(BuildContext context, LoanAction action) =>
      Navigator.of(
        context,
      ).push<void>(AppRoute.slideUp<void>(TransactionPage._loan(action)));

  static Future<void> openCardPayment(
    BuildContext context, {
    required Wallet card,
    required Currency currency,
    required int paymentDueMinor,
  }) => Navigator.of(context, rootNavigator: true).push<void>(
    AppRoute.slideUp<void>(
      TransactionPage._payCard((
        card: card,
        currency: currency,
        paymentDueMinor: paymentDueMinor,
      )),
    ),
  );

  static Future<void> edit(
    BuildContext context,
    TransactionDetails<Wallet?> entry,
    Currency source,
    Currency? destination, {
    bool loan = false,
  }) => Navigator.of(context, rootNavigator: true).push<void>(
    AppRoute.slideUp<void>(
      TransactionPage._editing((
        entry: entry,
        source: source,
        destination: destination,
        loan: loan,
      )),
    ),
  );

  @override
  ConsumerState<TransactionPage> createState() => _TransactionPageState();
}

class _TransactionPageState extends ConsumerState<TransactionPage> {
  late final TransactionFormData _initialForm = switch ((
    widget._edit,
    widget._cardPayment,
  )) {
    (final edit?, _) => TransactionEditFormData(
      edit.entry,
      edit.source,
      edit.destination,
      editLoan: edit.loan,
    ),
    (_, final payment?) => CardPaymentFormData(
      _currencyFor,
    )..selectCard(payment.card.id, payment.currency, payment.paymentDueMinor),
    _ => TransactionFormData(
      loanAction: widget._loanAction,
      defaultLoanCurrency: _defaultCurrency,
      currencyFor: _currencyFor,
    ),
  };
  final _loanDrafts = <PlanKind, TransactionFormData>{};
  CardPaymentFormData? _cardPaymentDraft;
  var _lastLoanAction = LoanAction.lend;
  var _selectedTab = _TransactionTab.expense;
  var _thirdTab = _TransactionTab.transfer;
  late TransactionFormData _form = _initialForm;
  bool get _editing => widget._edit != null;
  late Listenable _merged = _changesFor(_form);
  Listenable _changesFor(TransactionFormData form) => Listenable.merge([
    form,
    form.amountEntry,
    if (_editing) _descriptionController,
  ]);
  late final _descriptionController = TextEditingController(
    text: _form.description,
  );
  final _expandedDescriptions = <TransactionFormData>{};
  bool _pickingPhoto = false;
  bool _scanning = false;

  bool get _canScan =>
      !_editing &&
      _form.type == TxType.expense &&
      _form.loanAction == null &&
      !_form.installmentActive &&
      ref.read(receiptReaderProvider) != null;

  Future<void> _reviewScan(TransactionFormData form, String? text) async {
    if (!mounted || _form != form || !_canScan) return;
    if (text == null || text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            text == null
                ? context.tr('Could not scan receipt. Try another photo.')
                : context.tr('No text found. Try a clearer photo.'),
          ),
        ),
      );
      return;
    }
    final categories = ref.read(categoriesProvider(CategoryType.expense)).value;
    await reviewReceipt(
      context,
      text: text.trim(),
      form: form,
      categories: categories?.map((item) => item.category) ?? const [],
      timeFormat: ref.read(timeFormatProvider),
    );
  }

  Future<void> _scanAttached(List<Uint8List> photos) async {
    if (_pickingPhoto || _scanning || !_canScan) return;
    final form = _form;
    FocusScope.of(context).unfocus();
    form.activePad.done();
    setState(() => _scanning = true);
    final reader = ref.read(receiptReaderProvider)!;
    final pages = <String>[];
    try {
      for (final jpeg in photos) {
        if (!mounted || _form != form) return;
        try {
          pages.add(await readAttachedReceipt(jpeg, reader));
        } catch (_) {
          // Keep scanning the other attachments if one page fails.
        }
      }
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
    await _reviewScan(form, pages.isEmpty ? null : pages.join('\n'));
  }

  Future<void> _pickPhoto(List<Uint8List> current, {int? replace}) async {
    if (_pickingPhoto || _scanning) return;
    final remaining = replace == null
        ? ref.read(transactionPhotoLimitProvider) - current.length
        : 1;
    if (remaining <= 0) return;
    final form = _form;
    FocusScope.of(context).unfocus();
    form.activePad.done();
    final choice = await choosePhotoSource(context, canScan: _canScan);
    if (!mounted || choice == null) return;
    final reader = choice.scan ? ref.read(receiptReaderProvider) : null;
    setState(() {
      _pickingPhoto = true;
      _scanning = reader != null;
    });
    String? text;
    try {
      Future<void> scan(String path) async {
        try {
          final page = await reader!(path);
          text = text == null ? page : '$text\n$page';
        } catch (_) {
          // A recognition failure should not discard a usable photo.
        }
      }

      final onOriginal = reader == null ? null : scan;
      final List<Uint8List> added;
      if (choice.source == ImageSource.camera && TransactionCamera.supported) {
        final camera = await TransactionCamera.open(
          context,
          maxPhotos: remaining,
          reader: reader,
        );
        if (!mounted || camera == null) return;
        added = camera.photos;
        text = camera.text;
      } else if (choice.source == ImageSource.gallery &&
          remaining > 1 &&
          TransactionCamera.supported) {
        added = await pickGalleryPhotos(
          limit: remaining,
          onOriginal: onOriginal,
        );
      } else {
        final jpeg = await ref.read(photoPickerProvider)(
          choice.source,
          onOriginal: onOriginal,
        );
        added = [?jpeg];
      }
      if (!mounted || _form != form || added.isEmpty) return;
      if (replace == null) {
        form.setPhotos([...current, ...added]);
      } else {
        form.setPhotos([...current]..[replace] = added.single);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is PhotoLimitExceeded
                  ? context.tr('Choose up to {0} more photos.', [remaining])
                  : context.tr(
                      'Could not attach photo. Check permissions or try another image.',
                    ),
            ),
          ),
        );
      }
      return;
    } finally {
      if (mounted) {
        setState(() {
          _pickingPhoto = false;
          _scanning = false;
        });
      }
    }
    if (reader != null) await _reviewScan(form, text);
  }

  bool get _descriptionVisible =>
      _expandedDescriptions.contains(_form) ||
      _descriptionController.text.isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (widget.initial case final initial?) {
      _selectedTab = _TransactionTab.values.firstWhere(
        (tab) => tab.type == initial.type,
      );
      _form.setType(initial.type);
      if (initial.wallet case final wallet?) {
        _form.setWallet(
          wallet.id,
          wallet.type,
          wallet.currency,
          statementDay: wallet.statementDay,
        );
      }
    }
    _descriptionController.addListener(_syncDescription);
    _form.fillTick.addListener(_refillDescription);
  }

  @override
  void dispose() {
    _form.fillTick.removeListener(_refillDescription);
    _descriptionController.dispose();
    _initialForm.dispose();
    _cardPaymentDraft?.dispose();
    for (final form in _loanDrafts.values) {
      form.dispose();
    }
    super.dispose();
  }

  void _syncDescription() => _form.description = _descriptionController.text;

  void _refillDescription() {
    _descriptionController.text = _form.description ?? '';
    setState(() {
      if (_descriptionController.text.isEmpty) {
        _expandedDescriptions.remove(_form);
      } else {
        _expandedDescriptions.add(_form);
      }
    });
  }

  void _removeDescription() {
    _descriptionController.clear();
    setState(() => _expandedDescriptions.remove(_form));
  }

  Future<int?> _addWallet() => WalletPage.open(context);

  Currency? _currencyFor(String? code) => ref
      .read(currenciesProvider)
      .value
      ?.where((currency) => currency.code == code)
      .firstOrNull;

  String get _defaultCurrency =>
      ref.read(settingProvider(defaultCurrencyKey)) ?? 'IDR';

  TransactionFormData _loanDraft(LoanAction action) {
    if (widget._loanAction?.kind == action.kind) return _initialForm;
    return _loanDrafts.putIfAbsent(
      action.kind,
      () => TransactionFormData(
        loanAction: action,
        defaultLoanCurrency: _defaultCurrency,
        currencyFor: _currencyFor,
      ),
    );
  }

  void _showForm(TransactionFormData nextForm) {
    FocusScope.of(context).unfocus();
    _form.activePad.done();
    if (_form == nextForm) return;
    _form.fillTick.removeListener(_refillDescription);
    _form = nextForm;
    _form.fillTick.addListener(_refillDescription);
    _descriptionController.text = _form.description ?? '';
    _merged = _changesFor(_form);
  }

  void _selectLoanAction(LoanAction action) {
    if (action == _form.loanAction) return;
    _showForm(_loanDraft(action));
    _form.setLoanAction(action);
    setState(() => _lastLoanAction = action);
  }

  void _selectTab(_TransactionTab tab, {bool fromMenu = false}) {
    if (tab == _selectedTab) return;
    _showForm(switch (tab) {
      _TransactionTab.loans => _loanDraft(_lastLoanAction),
      _TransactionTab.cardPayment => _cardPaymentDraft ??= CardPaymentFormData(
        _currencyFor,
      ),
      _ => _initialForm,
    });
    if (tab.type case final type?) _form.setType(type);
    setState(() {
      _selectedTab = tab;
      if (fromMenu) _thirdTab = tab;
    });
  }

  Widget _addTransactionTabs({
    required bool canTransfer,
    required bool canPayCard,
  }) {
    final third = _thirdTab == _TransactionTab.transfer && !canTransfer
        ? null
        : _thirdTab;
    return Row(
      key: const ValueKey('transaction-tabs'),
      spacing: AppDimensions.space8,
      children: [
        Expanded(
          child: FormTypeTabs(
            appearance: FormTypeTabsAppearance.pill,
            labels: {
              _TransactionTab.expense: _TransactionTab.expense.label,
              _TransactionTab.income: _TransactionTab.income.label,
              ?third: third.label,
            },
            selected: _selectedTab,
            disabled: {if (!canPayCard) _TransactionTab.cardPayment},
            onSelected: _selectTab,
          ),
        ),
        _TransactionActionsMenu(
          canPayCard: canPayCard,
          options: [
            for (final tab in _TransactionTab.values)
              if (tab != third &&
                  tab != _TransactionTab.expense &&
                  tab != _TransactionTab.income &&
                  (canTransfer || tab != _TransactionTab.transfer))
                tab,
          ],
          onSelected: (tab) => _selectTab(tab, fromMenu: true),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final form = _form;
    final loanAction = widget._loanAction;
    final photoLimit = ref.watch(transactionPhotoLimitProvider);
    final savedPhotos = widget._edit == null
        ? null
        : ref.watch(transactionPhotosProvider(widget._edit!.entry.tx.id));
    List<Uint8List> attachments() =>
        form.photoChanged ? form.photos : savedPhotos?.value ?? const [];
    final editingLoan =
        form is TransactionEditFormData &&
        (form.editLoan || form.entry.loanKind != null);
    final payment = form.isCardPayment;
    final addingTransaction =
        !_editing && loanAction == null && widget._cardPayment == null;
    final wallets = addingTransaction || payment
        ? ref.watch(walletBalancesProvider).value
        : null;
    if (addingTransaction) {
      ref.listen(walletBalancesProvider, (_, state) {
        if (state.value case final wallets?
            when wallets.length < 2 &&
                _selectedTab == _TransactionTab.transfer) {
          _selectTab(_TransactionTab.expense);
        }
      });
    }
    if (payment || form.walletOptional) ref.watch(currenciesProvider);
    return FormPageScaffold<void>(
      title: widget._edit?.loan == true
          ? context.tr('Edit loan')
          : _editing
          ? context.tr('Edit transaction')
          : widget._cardPayment != null
          ? context.tr('Pay credit card')
          : loanAction != null
          ? context.tr('Loans')
          : context.tr('Add Transaction'),
      saveLabel: _editing ? context.tr('Save changes') : context.tr('Save'),
      header: addingTransaction
          ? _addTransactionTabs(
              canTransfer: (wallets?.length ?? 0) > 1,
              canPayCard:
                  wallets?.any((wallet) => wallet.paymentDueMinor > 0) ?? false,
            )
          : null,
      trailing: addingTransaction && form == _initialForm
          ? _BookmarkButton(form: form)
          : null,
      listenable: _merged,
      isValid: () =>
          !_pickingPhoto &&
          !_scanning &&
          form.isFormValid &&
          (!payment ||
              (wallets?.any(
                    (wallet) =>
                        wallet.walletId == form.transferToWalletId &&
                        wallet.paymentDueMinor > 0,
                  ) ??
                  false)),
      confirmSave: () async {
        form.activePad.done();
        return _editing ||
            form.walletId == null ||
            form.type != TxType.expense ||
            await confirmBudgetOverrun(context, ref, form);
      },
      guardSave: (save) => runWalletAction(
        context,
        ref.read(appDatabaseProvider),
        {
          ?form.walletId,
          ?widget._edit?.entry.tx.walletId,
          ?widget._edit?.entry.tx.toWalletId,
        },
        save,
        warnEmergency: form.type != TxType.income,
      ),
      onSave: () async {
        await form.save(
          ref.read(transactionsDaoProvider),
          ref.read(plansDaoProvider),
        );
      },
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (form.loanAction case final action?) ...[
            Reveal(
              dy: 0,
              child: FormChoiceGrid<LoanAction>(
                label: context.tr('Loan action'),
                options: {
                  LoanAction.borrow: context.tr('Borrow'),
                  LoanAction.lend: context.tr('Lend'),
                  LoanAction.receiveRepayment: context.tr('Collect'),
                  LoanAction.payDebt: context.tr('Repay'),
                },
                descriptions: {
                  LoanAction.borrow: context.tr('You owe someone'),
                  LoanAction.lend: context.tr('Someone owes you'),
                  LoanAction.receiveRepayment: context.tr(
                    'Someone paid you back',
                  ),
                  LoanAction.payDebt: context.tr('You paid someone back'),
                },
                iconBuilder: (option) => Icon(switch (option) {
                  LoanAction.borrow => PhosphorIconsRegular.wallet,
                  LoanAction.lend => PhosphorIconsRegular.handCoins,
                  LoanAction.receiveRepayment || LoanAction.payDebt =>
                    repaymentIcon(isDebt: option == LoanAction.payDebt),
                }, size: AppDimensions.iconSize),
                selected: action,
                onSelected: _selectLoanAction,
              ),
            ),
            const SizedBox(height: AppDimensions.space16),
          ],
          Reveal(dy: 0, child: TransactionEntryView(formData: form)),
          CategoryDetailsStep(
            key: ObjectKey(form),
            formData: form,
            onAddWallet: _editing ? null : _addWallet,
            descriptionController: _descriptionController,
            showDescription: _descriptionVisible,
            onRemoveDescription: _removeDescription,
          ),
          ListenableBuilder(
            listenable: form,
            builder: (context, _) {
              final photos = attachments();
              return Collapse(
                visible: photos.isNotEmpty || _pickingPhoto,
                scrollIntoViewOnShow: true,
                padding: const EdgeInsets.only(top: AppDimensions.space16),
                builder: (_) => _scanning
                    ? Column(
                        spacing: AppDimensions.space8,
                        children: [
                          Text(context.tr('Scanning receipt…')),
                          const LinearProgressIndicator(),
                        ],
                      )
                    : _pickingPhoto
                    ? const LinearProgressIndicator()
                    : PhotoAttachments(
                        photos: photos,
                        limitReached: photos.length >= photoLimit,
                        onAdd: () => _pickPhoto(photos),
                        onClear: _editing
                            ? null
                            : () => form.setPhotos(const []),
                        onReplace: (index) =>
                            _pickPhoto(attachments(), replace: index),
                        onChanged: form.setPhotos,
                        onScan: _canScan ? _scanAttached : null,
                      ),
              );
            },
          ),
        ],
      ),
      optionalActions: ListenableBuilder(
        listenable: form,
        builder: (context, _) => Wrap(
          alignment: WrapAlignment.center,
          spacing: AppDimensions.space16,
          runSpacing: AppDimensions.space8,
          children: [
            if (!form.showWallet)
              OptionalAction(
                label: 'wallet',
                icon: PhosphorIconsBold.wallet,
                onPressed: () => form.setShowWallet(true),
              ),
            if (!_descriptionVisible)
              OptionalAction(
                label: 'description',
                icon: PhosphorIconsBold.notepad,
                onPressed: () =>
                    setState(() => _expandedDescriptions.add(form)),
              ),
            if (!_pickingPhoto &&
                !_scanning &&
                !form.installmentActive &&
                attachments().isEmpty)
              OptionalAction(
                label: 'photo',
                icon: PhosphorIconsBold.camera,
                onPressed: savedPhotos != null && !savedPhotos.hasValue
                    ? null
                    : () => _pickPhoto(attachments()),
              ),
            if (!_editing && form.canRepeat && !form.repeat)
              OptionalAction(
                label: 'repeat',
                icon: PhosphorIconsBold.repeat,
                onPressed: () => form.setRepeat(true),
              ),
            if (form.type == TxType.transfer && !payment && !form.useFee)
              OptionalAction(
                label: 'transfer fee',
                icon: PhosphorIconsBold.receipt,
                onPressed: () => form.setUseFee(true),
              ),
            if (!_editing &&
                form.canInstallment &&
                !form.useInstallment &&
                form.photos.isEmpty &&
                !_pickingPhoto)
              OptionalAction(
                label: 'installments',
                icon: PhosphorIconsBold.calendarDots,
                onPressed: () => form.setUseInstallment(true),
              ),
          ],
        ),
      ),
      keyboardBuilder: (context) {
        final pad = form.activePad;
        final currency = switch (form) {
          TransactionEditFormData edit when pad == edit.receivedPad =>
            edit.destination ?? edit.source,
          _ when pad == form.exchangeRatePad => _currencyFor(form.rateTarget),
          _ => _amountCurrency(form) ?? _currencyFor('IDR'),
        };
        return NumberPad.docked(
          context,
          pad,
          zeroShortcut: currency?.zeroShortcut,
          enableCalculator: form.loanAction == null && !editingLoan,
        );
      },
    );
  }
}

enum _TransactionTab {
  expense('Expense', type: TxType.expense),
  income('Income', type: TxType.income),
  transfer('Transfer', type: TxType.transfer),
  loans('Loans'),
  cardPayment('Pay credit card');

  const _TransactionTab(this._label, {this.type});

  final String _label;
  String get label => tr(_label);
  final TxType? type;
}

class _TransactionActionsMenu extends StatelessWidget {
  const _TransactionActionsMenu({
    required this.options,
    required this.onSelected,
    required this.canPayCard,
  });

  final List<_TransactionTab> options;
  final ValueChanged<_TransactionTab> onSelected;
  final bool canPayCard;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: AppDimensions.touchTarget,
    child: RaisedSurface(
      color: context.colors.surface,
      shape: CircleBorder(
        side: BorderSide(color: context.colors.outlineVariant),
      ),
      child: PopupMenuButton<_TransactionTab>(
        tooltip: context.tr('More transaction options'),
        icon: const Icon(PhosphorIconsBold.dotsThree),
        padding: const EdgeInsets.all(AppDimensions.space8),
        position: PopupMenuPosition.under,
        // The under position subtracts the icon padding from the offset.
        offset: const Offset(0, AppDimensions.space16),
        shape: RoundedRectangleBorder(
          borderRadius: AppDimensions.controlRadius,
          side: AppSurface.edge(context.colors),
        ),
        popUpAnimationStyle: AppMotion.sheet(context),
        onSelected: onSelected,
        itemBuilder: (context) => [
          for (final tab in options)
            PopupMenuItem(
              value: tab,
              enabled: tab != _TransactionTab.cardPayment || canPayCard,
              child: Text(tab.label),
            ),
        ],
      ),
    ),
  );
}

class TransactionDateField extends ConsumerWidget {
  const TransactionDateField({super.key, required this.formData});
  final TransactionFormData formData;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = Localizations.localeOf(context).languageCode;
    final date = formData.date;
    final time = ref.watch(timeFormatProvider).format(date);
    Future<void> pick(bool time) async {
      final result = await showAppDatePicker(
        context,
        initialDate: date,
        firstDate: formData is TransactionEditFormData
            ? DateTime(1900)
            : DateTime(2000),
        lastDate: DateTime(2100),
        mode: AppPickerMode.dateTime,
        startOnTime: time,
      );
      if (context.mounted && result != null) formData.dateField.value = result;
    }

    final dateLabel = DateFormat.yMMMd(locale).format(date);

    return Column(
      key: const ValueKey('date'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        FormFieldHeader(label: context.tr('Date and time'), isRequired: true),
        FormFieldPair(
          compactTrailing: true,
          leading: FormFieldSurface(
            child: FormPickerButton(
              value: dateLabel,
              semanticsLabel: context.tr('Change date, {0}', [dateLabel]),
              leading: const Icon(
                PhosphorIconsBold.calendarBlank,
                size: AppDimensions.iconSize,
              ),
              singleLine: true,
              onPressed: () => pick(false),
            ),
          ),
          trailing: FormFieldSurface(
            child: FormPickerButton(
              value: time,
              semanticsLabel: context.tr('Change time, {0}', [time]),
              leading: const Icon(
                PhosphorIconsBold.clock,
                size: AppDimensions.iconSize,
              ),
              trailing: null,
              singleLine: true,
              onPressed: () => pick(true),
            ),
          ),
        ),
      ],
    );
  }
}

Currency? _amountCurrency(TransactionFormData form) => switch (form) {
  TransactionEditFormData(:final source) => source,
  CardPaymentFormData(:final currency) => currency,
  _ => form.sourceCurrency,
};

class TransactionEntryView extends StatelessWidget {
  final TransactionFormData formData;

  const TransactionEntryView({super.key, required this.formData});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: formData,
    builder: (context, _) {
      final form = formData;
      final currency = _amountCurrency(form);
      return NumberInputBox(
        label: context.tr('Amount'),
        controller: form.amountEntry,
        currencyCode: currency?.code ?? 'IDR',
        prefixText: currency?.symbol ?? 'Rp',
        enabled: form is! TransactionEditFormData || !form.loanAmountLocked,
      );
    },
  );
}

class CategoryDetailsStep extends ConsumerStatefulWidget {
  final TransactionFormData formData;
  final Future<int?> Function()? onAddWallet;
  final TextEditingController descriptionController;
  final bool showDescription;
  final VoidCallback onRemoveDescription;

  const CategoryDetailsStep({
    super.key,
    required this.formData,
    required this.onAddWallet,
    required this.descriptionController,
    required this.showDescription,
    required this.onRemoveDescription,
  });

  @override
  ConsumerState<CategoryDetailsStep> createState() =>
      _CategoryDetailsStepState();
}

class _CategoryDetailsStepState extends ConsumerState<CategoryDetailsStep> {
  static const _gap = EdgeInsets.only(top: AppDimensions.space16);

  late final TextEditingController _controller = TextEditingController(
    text: widget.formData.note,
  );

  late final TextEditingController _counterpartyCtrl = TextEditingController(
    text: widget.formData.counterparty,
  );

  TransactionFormData get _form => widget.formData;
  TransactionEditFormData? get _edit => switch (_form) {
    final TransactionEditFormData edit => edit,
    _ => null,
  };
  bool get _isIncome => _form.type == TxType.income;
  bool get _isTransfer => _form.type == TxType.transfer;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_syncNote);
    _counterpartyCtrl.addListener(_syncCounterparty);
    _form.fillTick.addListener(_refill);
  }

  void _syncNote() => _form.setNote(_controller.text);
  void _syncCounterparty() => _form.setCounterparty(_counterpartyCtrl.text);

  void _refill() => _controller.text = _form.note ?? '';

  @override
  void dispose() {
    _form.fillTick.removeListener(_refill);
    _controller.removeListener(_syncNote);
    _controller.dispose();
    _counterpartyCtrl.removeListener(_syncCounterparty);
    _counterpartyCtrl.dispose();
    super.dispose();
  }

  /// Opens the wallet form, then puts the new wallet in the right slot.
  Future<void> _addWallet({required bool destination}) async {
    final newId = await widget.onAddWallet?.call();
    if (!mounted || newId == null) return;
    final w = await ref.read(walletsDaoProvider).getWallet(newId);
    if (!mounted || w == null) return;

    final isCredit = w.type == WalletType.creditCard;
    String? error;
    if (_form.isCardPayment) {
      final otherCurrency = destination
          ? _form.walletCurrency
          : _form.transferToCurrency;
      if (isCredit != destination) {
        error = destination
            ? tr('Choose a credit card.')
            : tr('Choose a funding wallet.');
      } else if (otherCurrency != null && w.currency != otherCurrency) {
        error = tr('Choose a wallet in {0}.', [otherCurrency]);
      }
    } else if (_form.repaymentCurrency case final code?
        when code != w.currency) {
      error = tr('Choose a wallet in {0}.', [code]);
    } else if (isCredit && (destination || !_form.allowsCreditWallet)) {
      error = tr("A credit card can't be used here.");
    }
    if (error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    destination
        ? _form.setTransferTo(w.id, w.type, w.currency)
        : _form.setWallet(
            w.id,
            w.type,
            w.currency,
            statementDay: w.statementDay,
          );
  }

  Widget _withGaps(List<Widget> sections) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: sections.staggered(dy: 0),
  );

  Widget _loanDetails(LoanAction action) {
    if (_form.needsCounterparty) {
      return AppField.text(
        key: const ValueKey('counterparty'),
        label: action == LoanAction.lend ? tr('Lent to') : tr('Borrowed from'),
        hint: tr('e.g. Raka'),
        controller: _counterpartyCtrl,
        isRequired: true,
        maxLength: 80,
        textCapitalization: TextCapitalization.words,
        suffixIcon: IconButton(
          tooltip: tr('Saved people'),
          icon: const Icon(
            PhosphorIconsBold.addressBook,
            size: AppDimensions.iconSize,
          ),
          onPressed: _chooseLoanPerson,
        ),
      );
    }
    final isDebt = action == LoanAction.payDebt;
    return Consumer(
      builder: (context, ref, _) {
        final plans = ref.watch(
          isDebt ? openDebtsProvider : openReceivablesProvider,
        );
        return ReceivablePickerField(
          icon: repaymentIcon(isDebt: isDebt),
          label: isDebt
              ? context.tr('Debt to repay')
              : context.tr('Receivable to repay'),
          emptyTitle: isDebt
              ? context.tr('Select a debt')
              : context.tr('Select a receivable'),
          emptyHint: isDebt
              ? context.tr('Choose who you paid')
              : context.tr('Choose who paid you'),
          emptyListText: isDebt
              ? context.tr('No open debts')
              : context.tr('No open receivables'),
          items: plans.value ?? const <ReceivableRow>[],
          selectedId: _form.repaymentPlanId,
          accent: context.extra.primaryAction,
          payAmount: _form.amount.value,
          onSelected: _form.setRepayment,
        );
      },
    );
  }

  Future<void> _chooseLoanPerson() async {
    final person = await LoanPersonPicker.show(context, _counterpartyCtrl.text);
    if (mounted && person != null) _counterpartyCtrl.text = person;
  }

  Widget _feeField() {
    final source = _amountCurrency(_form);
    return AppField.currency(
      key: const ValueKey('fee'),
      label: tr('Transfer fee'),
      currencySymbol: source?.symbol ?? 'Rp',
      amountPad: _form.feePad,
      textInputAction: TextInputAction.done,
      onClose: () => _form.setUseFee(false),
    );
  }

  Widget _optionalSection(WalletPickerField wallet) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Collapse(
          visible: _form.walletOptional && _form.showWallet,
          scrollIntoViewOnShow: true,
          padding: _gap,
          builder: (_) => wallet,
        ),
        Collapse(
          visible: _isTransfer && _form.useFee,
          scrollIntoViewOnShow: true,
          padding: _gap,
          builder: (_) => _feeField(),
        ),
        Collapse(
          visible: widget.showDescription,
          scrollIntoViewOnShow: true,
          padding: _gap,
          builder: (_) => AppField.text(
            key: const ValueKey('description'),
            label: tr('Description'),
            controller: widget.descriptionController,
            hint: tr('Add more details...'),
            maxLength: 500,
            minLines: 2,
            maxLines: 5,
            textInputAction: TextInputAction.newline,
            onClose: widget.onRemoveDescription,
          ),
        ),
        Collapse(
          visible: _edit == null && _form.repeatActive,
          scrollIntoViewOnShow: true,
          padding: _gap,
          builder: (_) => RepeatCard(form: _form),
        ),
      ],
    );
  }

  List<WalletBalance> _editWalletChoices(
    List<WalletBalance> wallets,
    Wallet original,
    int? otherId, {
    required bool allowCredit,
  }) => [
    for (final wallet in wallets)
      if (wallet.walletId != otherId &&
          wallet.currency == original.currency &&
          (wallet.walletId == original.id ||
              (_edit!.entry.tx.planId == null &&
                  (allowCredit || wallet.type != WalletType.creditCard))))
        wallet,
  ];

  // ── build ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final edit = _edit;
    final paymentForm = switch (_form) {
      final CardPaymentFormData form => form,
      _ => null,
    };
    final payment = paymentForm != null;
    final currencies = {
      for (final currency
          in ref.watch(currenciesProvider).value ?? const <Currency>[])
        currency.code: currency,
    };
    final rates = ref.watch(rateBookProvider).value;
    final showCategory =
        !payment && _form.loanAction == null && edit?.entry.loanKind == null;
    final incomeAsync = showCategory
        ? ref.watch(categoriesProvider(CategoryType.income))
        : null;
    final expenseAsync = showCategory
        ? ref.watch(categoriesProvider(CategoryType.expense))
        : null;
    final activeWallets =
        ref.watch(walletBalancesProvider).value ?? const <WalletBalance>[];
    final wallets = [
      ...activeWallets,
      if (edit != null)
        for (final id in [?edit.entry.wallet?.id, ?edit.entry.toWallet?.id])
          if (!activeWallets.any((wallet) => wallet.walletId == id))
            ?ref.watch(walletBalanceProvider(id)).value,
    ];
    return ListenableBuilder(
      listenable: _form,
      builder: (context, _) {
        final loanAction = _form.loanAction;
        final activeCategories =
            (_isIncome ? incomeAsync : expenseAsync)?.value ??
            const <CategoryWithIcon>[];
        final cats = [
          ...activeCategories,
          if (edit?.entry.category case final category?)
            if (!activeCategories.any(
              (item) => item.category.id == category.id,
            ))
              CategoryWithIcon(category, edit!.entry.categoryIcon),
        ];
        final fromWallets = _form.walletOptional
            ? [
                for (final w in wallets)
                  if (w.type != WalletType.creditCard &&
                      (edit == null || w.currency == edit.source.code) &&
                      (_form.repaymentCurrency == null ||
                          w.currency == _form.repaymentCurrency))
                    w,
              ]
            : edit != null
            ? _editWalletChoices(
                wallets,
                edit.entry.wallet!,
                _form.transferToWalletId,
                allowCredit: !_isIncome && !edit.editLoan,
              )
            : _form.allowsCreditWallet
            ? wallets
            : wallets
                  .where(
                    (w) =>
                        w.type != WalletType.creditCard &&
                        (!payment ||
                            _form.transferToCurrency == null ||
                            w.currency == _form.transferToCurrency),
                  )
                  .toList();
        final toWallet = edit?.entry.toWallet;
        final destinationCurrency = currencies[_form.transferToCurrency];
        final toWallets = toWallet != null
            ? _editWalletChoices(
                wallets,
                toWallet,
                _form.walletId,
                allowCredit: false,
              )
            : wallets
                  .where(
                    (w) =>
                        (w.type == WalletType.creditCard) == payment &&
                        (!payment ||
                            (w.paymentDueMinor > 0 &&
                                currencies.containsKey(w.currency))) &&
                        (!payment ||
                            _form.walletCurrency == null ||
                            w.currency == _form.walletCurrency) &&
                        w.walletId != _form.walletId,
                  )
                  .toList();

        final destinationWallet = toWallets
            .where((w) => w.walletId == _form.transferToWalletId)
            .firstOrNull;
        final paymentCard = payment ? destinationWallet : null;
        final wallet = WalletPickerField(
          key: const ValueKey('from-wallet'),
          onRemove: _form.walletOptional
              ? () => _form.setShowWallet(false)
              : null,
          label: _isTransfer ? context.tr('From') : context.tr('Wallet'),
          wallets: fromWallets,
          currencies: currencies,
          selectedId: _form.walletId,
          onSelected: (w) => _form.setWallet(
            w.walletId,
            w.type,
            w.currency,
            statementDay: w.statementDay,
          ),
          onAddWallet: edit == null
              ? () => _addWallet(destination: false)
              : null,
          helper: switch (_form.repaymentCurrency) {
            final currency? when currency != _form.walletCurrency => context.tr(
              'Choose a wallet in {0}',
              [currency],
            ),
            _ when _isTransfer && _form.fromCredit => context.tr(
              'Cash advance: the amount is added to this card as debt.',
            ),
            _ => null,
          },
        );
        final date = TransactionDateField(formData: _form);
        final fields = _withGaps([
          if (loanAction != null)
            Padding(padding: _gap, child: _loanDetails(loanAction)),
          if (edit?.editLoan == true)
            Padding(
              padding: _gap,
              child: AppField.text(
                key: const ValueKey('counterparty'),
                label: _isIncome
                    ? context.tr('Borrowed from')
                    : context.tr('Lent to'),
                hint: context.tr('e.g. Raka'),
                controller: _counterpartyCtrl,
                isRequired: true,
                maxLength: 80,
                textCapitalization: TextCapitalization.words,
              ),
            ),
          Collapse(
            visible: !_isTransfer || edit != null,
            padding: _gap,
            builder: (_) => AppField.text(
              key: const ValueKey('note'),
              label: context.tr('Title'),
              hint: context.tr('e.g. {0}', [
                if (_form.repaymentPlanId != null)
                  context.tr('Repayment')
                else if (loanAction != null || edit?.editLoan == true)
                  context.tr('Rent')
                else if (_isTransfer)
                  context.tr('Savings')
                else
                  context.tr(_isIncome ? 'Salary' : 'Groceries'),
              ]),
              controller: _controller,
              maxLength: 200,
              textInputAction: TextInputAction.next,
            ),
          ),
          Collapse(
            visible: showCategory && !_isTransfer,
            padding: _gap,
            builder: (_) => CategoryPickerField(
              items: cats,
              isRequired: edit == null,
              type: _isIncome ? CategoryType.income : CategoryType.expense,
              selectedId: _form.categoryId,
              onSelected: (item) => _form.setCategory(item?.category.id),
            ),
          ),
          const SizedBox(height: AppDimensions.space16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_isTransfer)
                Row(
                  spacing: AppDimensions.space8,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: AppDimensions.space8,
                        children: [
                          wallet,
                          WalletPickerField(
                            key: ValueKey(
                              'to-${_form.walletId}-${_form.transferToWalletId}',
                            ),
                            label: payment
                                ? context.tr('Credit card')
                                : context.tr('To'),
                            showStatementDue: payment,
                            wallets: toWallets,
                            currencies: currencies,
                            selectedId: _form.transferToWalletId,
                            onSelected: (w) {
                              if (paymentForm == null) {
                                _form.setTransferTo(
                                  w.walletId,
                                  w.type,
                                  w.currency,
                                );
                              } else {
                                paymentForm.selectCard(
                                  w.walletId,
                                  currencies[w.currency]!,
                                  w.paymentDueMinor,
                                );
                              }
                            },
                            onAddWallet: edit == null && !payment
                                ? () => _addWallet(destination: true)
                                : null,
                          ),
                          if (paymentCard?.statementDate
                              case final closed?) ...[
                            Text(
                              [
                                context.tr('Statement {0}', [
                                  DateFormat.yMMMd().format(closed),
                                ]),
                                if (paymentCard!.dueDate case final due?)
                                  context.tr('Due {0}', [
                                    DateFormat.yMMMd().format(due),
                                  ]),
                              ].join(' · '),
                              style: context.text.bodySmall,
                            ),
                            if (destinationCurrency case final unit?)
                              MoneyText(
                                context.tr('Remaining {0} {1}', [
                                  unit.symbol,
                                  formatMinorAmount(
                                    paymentCard.paymentDueMinor,
                                    unit.minorUnit,
                                  ),
                                ]),
                                symbol: unit.symbol,
                                style: context.text.labelMedium,
                              ),
                          ],
                        ],
                      ),
                    ),
                    if (!payment)
                      TransferSwapButton(
                        enabled: _form.canSwap,
                        onTap: _form.swapTransfer,
                      ),
                  ],
                )
              else if (!_form.walletOptional)
                wallet,
              if (!_form.walletOptional)
                const SizedBox(height: AppDimensions.space16),
              date,
              if (_isTransfer) ...[
                if (edit == null &&
                    _form.needsExchangeRate &&
                    destinationCurrency != null) ...[
                  const SizedBox(height: AppDimensions.space16),
                  TransferRateField(
                    key: const ValueKey('exchange-rate'),
                    form: _form,
                    destination: destinationCurrency,
                    walletName:
                        destinationWallet?.name ?? destinationCurrency.code,
                    saved: rates?.rate(
                      _form.walletCurrency!,
                      destinationCurrency.code,
                    ),
                  ),
                ],
                if (edit != null && edit.receivedPad != null) ...[
                  const SizedBox(height: AppDimensions.space16),
                  AppField.currency(
                    label: context.tr('Amount received ({0})', [
                      (edit.destination ?? edit.source).code,
                    ]),
                    currencySymbol: (edit.destination ?? edit.source).symbol,
                    amountPad: edit.receivedPad!,
                    isRequired: true,
                    validator: (_) => (edit.receivedMinor ?? 0) > 0
                        ? null
                        : context.tr('Enter a valid amount'),
                  ),
                ],
              ],
            ],
          ),

          Collapse(
            visible: _form.installmentActive,
            scrollIntoViewOnShow: true,
            padding: _gap,
            builder: (_) => InstallmentSection(form: _form),
          ),
          _optionalSection(wallet),
        ]);
        final tabPosition = _TransactionTab.values
            .indexWhere((tab) => tab.type == _form.type)
            .toDouble();
        final duration = AppMotion.transitionFor(context);
        final direction = Directionality.of(context) == TextDirection.ltr
            ? 1
            : -1;
        return TweenAnimationBuilder<double>(
          tween: Tween(end: tabPosition),
          duration: duration,
          curve: Curves.easeOutCubic,
          child: fields,
          builder: (context, position, child) => Transform.translate(
            offset: Offset(
              duration == Duration.zero
                  ? 0
                  : (tabPosition - position) * 12 * direction,
              0,
            ),
            child: child,
          ),
        );
      },
    );
  }
}

class _BookmarkButton extends ConsumerWidget {
  final TransactionFormData form;
  const _BookmarkButton({required this.form});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(bookmarksProvider).value ?? const <TxBookmark>[];

    return ListenableBuilder(
      listenable: form,
      builder: (context, _) {
        final hasBookmarks = all.any((bookmark) => bookmark.type == form.type);
        final icon = Icon(
          hasBookmarks ? PhosphorIconsFill.star : PhosphorIconsBold.star,
        );
        return IconButton(
          style: AppTheme.secondaryIconButton,
          tooltip: context.tr('Bookmarks'),
          onPressed: () => showBookmarkSheet(context, form),
          icon: context.glass?.toolbarIcon(icon) ?? icon,
        );
      },
    );
  }
}
