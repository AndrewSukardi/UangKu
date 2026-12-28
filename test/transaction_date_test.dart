import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'support/wallet_fixture.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/form_data/transaction_form_data.dart';
import 'package:UangKu/features/form_page_scaffold.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/theme/app_dimensions.dart';
import 'package:UangKu/theme/app_surface.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/widgets/app_calendar.dart';
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/widgets/choice_tile.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/form_type_tabs.dart';
import 'package:UangKu/widgets/history_tile.dart';
import 'package:UangKu/widgets/number_input_box.dart';
import 'package:UangKu/widgets/number_pad.dart';

void main() {
  setUp(() => initializeDateFormatting('en'));

  testWidgets('the menu switches tabs in place and preserves each draft', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() => createCashWallet(db));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(theme: AppTheme.dark, home: const TransactionPage()),
      ),
    );
    await tester.pumpAndSettle();

    final transfer = find.widgetWithText(TextButton, 'Transfer');
    final menu = find.byTooltip('More transaction options');
    final income = find.widgetWithText(TextButton, 'Income');
    final menuSurface = find.ancestor(
      of: menu,
      matching: find.byType(RaisedSurface),
    );
    final trackSurface = find.ancestor(
      of: income,
      matching: find.byType(RaisedSurface),
    );
    final circle = tester.widget<RaisedSurface>(menuSurface);
    final track = tester.widget<RaisedSurface>(trackSurface);
    expect(circle.color, track.color);
    expect(
      (circle.shape as CircleBorder).side,
      (track.shape as StadiumBorder).side,
    );
    expect(
      tester.getSize(menuSurface),
      Size.square(tester.getSize(trackSurface).height),
    );
    expect(tester.getCenter(menu).dy, tester.getCenter(trackSurface).dy);
    expect(tester.getSize(menu), const Size.square(AppDimensions.touchTarget));
    expect(transfer, findsNothing);
    expect(
      tester.getRect(menu).left - tester.getRect(income).right,
      greaterThanOrEqualTo(AppDimensions.space8),
    );
    await tester.tap(menu);
    await tester.pumpAndSettle();
    Finder popupFor(String label) => find.ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate(
        (widget) => widget is Material && widget.type == MaterialType.card,
      ),
    );
    final tabs = find.byKey(const ValueKey('transaction-tabs'));
    expect(
      tester.getTopLeft(popupFor('Loans')).dy,
      greaterThan(tester.getBottomLeft(tabs).dy),
    );

    final unavailablePayment = find.ancestor(
      of: find.text('Pay credit card'),
      matching: find.byWidgetPredicate((widget) => widget is PopupMenuItem),
    );
    expect(tester.widget<PopupMenuItem>(unavailablePayment).enabled, isFalse);
    await tester.tap(find.text('Pay credit card'));
    await tester.pumpAndSettle();
    expect(unavailablePayment, findsOneWidget);
    Navigator.of(tester.element(unavailablePayment)).pop();
    await tester.pumpAndSettle();

    Finder loanOption(String label) => find.widgetWithText(ChoiceTile, label);
    Future<void> selectLoanAction(String label) async {
      await tester.tap(loanOption(label));
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceTile>(loanOption(label)).selected, isTrue);
    }

    await tester.tap(income);
    final entry = find.byType(NumberInputBox);
    tester.widget<NumberInputBox>(entry).controller.tapDigit('9');
    await tester.pumpAndSettle();
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Loans'));
    await tester.pumpAndSettle();
    expect(find.text('Add Transaction'), findsOneWidget);
    final loans = find.widgetWithText(TextButton, 'Loans');
    expect(loans, findsOneWidget);
    expect(income, findsOneWidget);
    expect(find.text('Loan action *'), findsOneWidget);
    expect(find.byType(ChoiceTile), findsNWidgets(4));
    final first = tester.getRect(loanOption('Borrow'));
    expect(first.left, tester.getRect(tabs).left);
    expect(tester.getTopLeft(entry).dy - first.bottom, AppDimensions.space16);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('counterparty'))).dy -
          tester.getBottomLeft(entry).dy,
      AppDimensions.space16,
    );
    expect(
      tester.getRect(loanOption('Repay')).right,
      tester.getRect(tabs).right,
    );
    var left = first.left;
    for (final (label, description, icon) in [
      ('Borrow', 'You owe someone', PhosphorIconsRegular.wallet),
      ('Lend', 'Someone owes you', PhosphorIconsRegular.handCoins),
      ('Collect', 'Someone paid you back', PhosphorIconsRegular.arrowDown),
      ('Repay', 'You paid someone back', PhosphorIconsRegular.arrowUp),
    ]) {
      final option = loanOption(label);
      expect(tester.widget<ChoiceTile>(option).selected, label == 'Lend');
      expect(tester.getRect(option), Offset(left, first.top) & first.size);
      left += first.width + AppDimensions.space8;
      expect(find.byTooltip(description), findsOneWidget);
      expect(
        find.descendant(of: option, matching: find.byIcon(icon)),
        findsOneWidget,
      );
      final surface = tester.widget<FormFieldSurface>(
        find.descendant(of: option, matching: find.byType(FormFieldSurface)),
      );
      expect(surface.borderRadius, BorderRadius.circular(16));
    }
    await tester.tap(entry);
    await tester.pumpAndSettle();
    final keypad = find.byType(NumberPad);
    expect(keypad, findsOneWidget);
    expect(find.byTooltip('Show calculator operations'), findsNothing);
    expect(find.byTooltip('Clear amount'), findsOneWidget);
    await tester.tap(find.descendant(of: keypad, matching: find.text('4')));
    await tester.pumpAndSettle();
    await selectLoanAction('Borrow');
    expect(find.byType(BottomSheet), findsNothing);
    expect(keypad, findsNothing);
    expect(
      find.textContaining('Borrowed from', findRichText: true),
      findsOneWidget,
    );
    tester.widget<NumberInputBox>(entry).controller.tapDigit('7');
    await tester.pumpAndSettle();
    await selectLoanAction('Collect');
    expect(find.text('Select a receivable'), findsOneWidget);
    await selectLoanAction('Repay');
    expect(find.text('Select a debt'), findsOneWidget);
    await tester.tap(income);
    await tester.pumpAndSettle();
    expect(loans, findsOneWidget);
    expect(tester.widget<NumberInputBox>(entry).controller.displayText, '9');
    await tester.tap(loans);
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceTile>(loanOption('Repay')).selected, isTrue);
    expect(tester.widget<NumberInputBox>(entry).controller.displayText, '7');
    await selectLoanAction('Lend');
    expect(find.textContaining('Lent to', findRichText: true), findsOneWidget);
    expect(tester.widget<NumberInputBox>(entry).controller.displayText, '4');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
    'Pay credit card records a same-currency transfer in minor units',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final wallets = (await tester.runAsync(() async {
        await createCashWallet(db);
        final funding = await db.walletsDao.addWallet(
          name: 'USD checking',
          type: WalletType.bank,
          currency: 'USD',
          initialBalanceMinor: 1000,
        );
        final card = await db.walletsDao.addWallet(
          name: 'USD card',
          type: WalletType.creditCard,
          currency: 'USD',
          creditLimitMinor: 2000,
        );
        await db.transactionsDao.addEntry(
          type: TxType.expense,
          walletId: card,
          amountMinor: 550,
          occurredAt: DateTime.now(),
        );
        await db.walletsDao.addWallet(
          name: 'Paid card',
          type: WalletType.creditCard,
          currency: 'USD',
          creditLimitMinor: 2000,
        );
        return (funding: funding, card: card);
      }))!;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => TransactionPage.open(context),
                  child: const Text('Open Add Transaction'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open Add Transaction'));
      await tester.pumpAndSettle();
      final transfer = find.widgetWithText(TextButton, 'Transfer');
      final cardPayment = find.widgetWithText(TextButton, 'Pay credit card');
      final menu = find.byTooltip('More transaction options');
      expect(transfer, findsOneWidget);
      final sheet = find.byType(BottomSheet);
      Finder choice(String text) =>
          find.descendant(of: sheet, matching: find.text(text));
      await tester.tap(find.widgetWithText(FormPickerField, 'Wallet *'));
      await tester.pumpAndSettle();
      expect(choice(r'Used $ 5,50'), findsOneWidget);
      expect(choice(r'Used $ 0,00'), findsOneWidget);
      await tester.tap(choice('USD card'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextButton, 'USD card'), findsOneWidget);
      expect(find.text(r'Used $ 5,50'), findsNothing);

      Future<void> selectFromMenu(String label) async {
        await tester.tap(menu);
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).hitTestable());
        await tester.pumpAndSettle();
      }

      await selectFromMenu('Pay credit card');
      expect(find.text('Add Transaction'), findsOneWidget);
      expect(cardPayment, findsOneWidget);
      expect(transfer, findsNothing);
      await selectFromMenu('Transfer');
      expect(transfer, findsOneWidget);
      expect(find.byTooltip('Swap wallets'), findsOneWidget);
      expect(cardPayment, findsNothing);
      await selectFromMenu('Pay credit card');
      expect(cardPayment, findsOneWidget);
      expect(find.byType(TransactionDateField), findsOneWidget);
      expect(find.byTooltip('Swap wallets'), findsNothing);
      final save = find.widgetWithText(FilledButton, 'Save');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.tap(find.widgetWithText(FormPickerField, 'Credit card *'));
      await tester.pumpAndSettle();
      expect(choice('USD checking'), findsNothing);
      expect(choice('Paid card'), findsNothing);
      expect(choice(r'Used $ 5,50'), findsOneWidget);
      await tester.tap(choice('USD card'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextButton, 'USD card'), findsOneWidget);
      expect(find.text(r'Used $ 5,50'), findsNothing);
      await tester.tap(find.widgetWithText(FormPickerField, 'From *'));
      await tester.pumpAndSettle();
      expect(choice('Cash'), findsNothing);
      await tester.tap(choice('USD checking'));
      await tester.pumpAndSettle();

      final amount = tester.widget<NumberInputBox>(find.byType(NumberInputBox));
      expect(amount.prefixText, r'$');
      expect(find.text('Amount (USD) *'), findsOneWidget);
      expect(amount.controller.displayText, '5,50');
      amount.controller.clear();
      for (final digit in ['1', ',', '2', '5']) {
        amount.controller.tapDigit(digit);
      }
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('Open Add Transaction'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      final result = (await tester.runAsync(() async {
        final entries = await db.select(db.transactions).get();
        final balances = await db
            .customSelect(
              'SELECT wallet_id, balance_minor FROM v_wallet_balance',
            )
            .get();
        return (
          entry: entries.singleWhere((entry) => entry.type == TxType.transfer),
          balances: {
            for (final wallet in balances)
              wallet.read<int>('wallet_id'): wallet.read<int>('balance_minor'),
          },
        );
      }))!;
      expect(result.entry.type, TxType.transfer);
      expect(result.entry.walletId, wallets.funding);
      expect(result.entry.toWalletId, wallets.card);
      expect(result.entry.amountMinor, 125);
      expect(result.balances[wallets.funding], 875);
      expect(result.balances[wallets.card], -425);
    },
  );

  testWidgets(
    'installment interest and fees follow the selected card currency',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await tester.runAsync(() async {
        for (final currency in ['USD', 'JPY']) {
          await db.walletsDao.addWallet(
            name: '$currency card',
            type: WalletType.creditCard,
            currency: currency,
            creditLimitMinor: 20000,
          );
        }
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const TransactionPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> selectCard(String current, String next) async {
        final picker = find.widgetWithText(FormPickerField, current);
        await tester.ensureVisible(picker);
        await tester.tap(picker);
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text(next),
          ),
        );
        await tester.pumpAndSettle();
      }

      Finder field(String label) => find.descendant(
        of: find.byWidgetPredicate((w) => w is AppField && w.label == label),
        matching: find.byType(TextField),
      );

      Future<void> enter(String label, String value) async {
        final input = field(label);
        await tester.ensureVisible(input);
        await tester.enterText(input, value);
        await tester.pumpAndSettle();
      }

      await selectCard('Wallet *', 'USD card');
      final amount = tester.widget<NumberInputBox>(find.byType(NumberInputBox));
      for (final digit in ['1', '0', '0']) {
        amount.controller.tapDigit(digit);
      }
      amount.controller.done();
      await tester.pumpAndSettle();
      final interestButton = find.widgetWithText(TextButton, 'Add interest');
      final feeButton = find.widgetWithText(TextButton, 'Add fee');
      expect(interestButton, findsNothing);
      expect(feeButton, findsNothing);
      await tester.tap(find.byTooltip('Add installments'));
      await tester.pumpAndSettle();
      expect(find.textContaining('The first installment'), findsNothing);
      await enter('Installment term', '');
      expect(tester.widget<TextButton>(interestButton).onPressed, isNull);
      expect(tester.widget<TextButton>(feeButton).onPressed, isNull);
      await enter('Installment term', '2');

      final summary = find.ancestor(
        of: find.text('Standard monthly payment'),
        matching: find.byType(FormFieldSurface),
      );
      final interestBounds = tester.getRect(interestButton);
      final feeBounds = tester.getRect(feeButton);
      expect(interestBounds.top, feeBounds.top);
      expect(interestBounds.size, feeBounds.size);
      expect(feeBounds.left - interestBounds.right, AppDimensions.space8);
      expect(
        interestBounds.top,
        greaterThan(tester.getRect(find.text('Total to pay')).bottom),
      );
      expect(feeBounds.bottom, lessThan(tester.getRect(summary).bottom));
      for (final (button, input) in [
        (interestButton, 'Interest % per month'),
        (feeButton, 'Fee per month'),
      ]) {
        await tester.ensureVisible(button);
        expect(
          tester.getSize(button).height,
          greaterThanOrEqualTo(AppDimensions.touchTarget),
        );
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(field(input).hitTestable(), findsOneWidget);
        expect(tester.widget<TextButton>(button).onPressed, isNull);
      }
      await enter('Interest % per month', '2');
      final fee = field('Fee per month');
      await tester.ensureVisible(fee);
      await tester.tap(fee);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(fee).keyboardType, TextInputType.none);
      final keypad = find.byType(NumberPad);
      Future<void> digit(String key) async {
        await tester.tap(find.descendant(of: keypad, matching: find.text(key)));
        await tester.pumpAndSettle();
      }

      await digit('1');
      await digit(',');
      expect(tester.widget<TextField>(fee).controller!.text, '1,');
      await digit('2');
      await digit('5');
      await tester.tap(find.byTooltip('Hide keypad'));
      await tester.pumpAndSettle();

      expect(find.text(r'$ 52,00'), findsOneWidget);
      expect(find.text(r'2 × $ 1,25'), findsOneWidget);
      expect(find.text(r'$ 106,50'), findsOneWidget);
      expect(find.text('Rp 52'), findsNothing);

      await selectCard('USD card', 'JPY card');
      expect(tester.widget<TextField>(fee).controller!.text, '1');
      expect(find.text('2 × ¥ 1'), findsOneWidget);
      expect(find.text('¥ 52'), findsOneWidget);
      expect(find.text('¥ 106'), findsOneWidget);
      final remove = find.byTooltip('Remove installments');
      await tester.ensureVisible(remove);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Add installments'), findsOneWidget);
      expect(interestButton, findsNothing);
      expect(feeButton, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets('the tab indicator slides unless reduced motion is enabled', (
    tester,
  ) async {
    final selected = ValueNotifier(TxType.expense);
    addTearDown(selected.dispose);
    Future<void> showTabs({bool reduceMotion = false, ThemeData? theme}) =>
        tester.pumpWidget(
          MaterialApp(
            theme: theme ?? AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(disableAnimations: reduceMotion),
              child: child!,
            ),
            home: Scaffold(
              body: ValueListenableBuilder(
                valueListenable: selected,
                builder: (context, value, _) => FormTypeTabs(
                  labels: const {
                    TxType.expense: 'Expense',
                    TxType.income: 'Income',
                    TxType.transfer: 'Transfer',
                  },
                  selected: value,
                  onSelected: (type) => selected.value = type,
                ),
              ),
            ),
          ),
        );

    await showTabs();
    final indicator = find.byType(FractionallySizedBox);
    final expense = find.widgetWithText(TextButton, 'Expense');
    final income = find.widgetWithText(TextButton, 'Income');
    final transfer = find.widgetWithText(TextButton, 'Transfer');
    final activeFill = find.descendant(
      of: indicator,
      matching: find.byType(DecoratedBox),
    );
    final tabs = find.byType(FormTypeTabs<TxType>);
    final track = tester.getRect(tabs);
    final fill = tester.getRect(activeFill);
    const inset = AppDimensions.segmentedControlInset;
    expect(fill.top - track.top, inset);
    expect(track.bottom - fill.bottom, inset);
    expect(fill.left - track.left, inset);
    expect(tester.getTopLeft(income).dx - fill.right, closeTo(inset, 0.1));
    expect(tester.getSize(expense).height, AppDimensions.touchTarget);
    final trackSurface = tester.widget<RaisedSurface>(
      find.byType(RaisedSurface),
    );
    expect(trackSurface.shape, isA<StadiumBorder>());
    ShapeDecoration fillDecoration() =>
        tester.widget<DecoratedBox>(activeFill).decoration as ShapeDecoration;
    expect(fillDecoration().shape, isA<StadiumBorder>());
    expect(fillDecoration().color, AppTheme.light.colorScheme.primaryContainer);
    final start = tester.getCenter(expense).dx;
    final incomeCenter = tester.getCenter(income).dx;
    expect(tester.getCenter(indicator).dx, closeTo(start, 0.1));

    await tester.tap(income);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final middle = tester.getCenter(indicator).dx;
    expect(middle, greaterThan(start));
    expect(middle, lessThan(incomeCenter));

    await tester.tap(transfer);
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(indicator).dx,
      closeTo(tester.getCenter(transfer).dx, 0.1),
    );

    await showTabs(reduceMotion: true, theme: AppTheme.dark);
    await tester.pumpAndSettle();
    expect(fillDecoration().color, AppTheme.dark.colorScheme.primaryContainer);
    await tester.tap(expense);
    await tester.pump();
    expect(tester.getCenter(indicator).dx, closeTo(start, 0.1));
  });

  testWidgets('the full pad slides both ways and respects reduced motion', (
    tester,
  ) async {
    final form = TransactionFormData();
    final entry = form.amountEntry;
    addTearDown(form.dispose);
    Future<void> showForm({required bool reduceMotion}) => tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: reduceMotion),
          child: child!,
        ),
        home: FormPageScaffold<void>(
          title: 'Add Transaction',
          saveLabel: 'Save',
          listenable: entry,
          isValid: () => false,
          onSave: () async {},
          body: TransactionEntryView(formData: form),
          keyboardBuilder: (context) => NumberPad.docked(context, entry),
        ),
      ),
    );

    await showForm(reduceMotion: false);
    final amount = find.byType(NumberInputBox);
    final pad = find.byType(NumberPad);
    await tester.tap(amount);
    await tester.pump();
    final start = tester.getRect(pad);
    await tester.pump(const Duration(milliseconds: 60));
    final middle = tester.getRect(pad);
    await tester.pumpAndSettle();
    final end = tester.getRect(pad);
    expect(start.height, closeTo(end.height, 0.01));
    expect(middle.height, closeTo(end.height, 0.01));
    expect(middle.top, lessThan(start.top));
    expect(middle.top, greaterThan(end.top));
    expect(middle.bottom, greaterThan(end.bottom));

    await tester.tap(find.byTooltip('Hide keypad'));
    await tester.pump();
    expect(tester.getRect(pad), end);
    await tester.pump(const Duration(milliseconds: 75));
    final closing = tester.getRect(pad);
    expect(closing.height, closeTo(end.height, 0.01));
    expect(closing.top, greaterThan(end.top));
    expect(closing.top, lessThan(start.top));
    entry.open();
    await tester.pump();
    expect(tester.getRect(pad), closing);
    await tester.pumpAndSettle();
    expect(tester.getRect(pad), end);
    await tester.drag(amount, const Offset(0, 80));
    await tester.pumpAndSettle();
    expect(pad, findsNothing);
    await showForm(reduceMotion: true);
    await tester.tap(amount);
    await tester.pump();
    expect(tester.getRect(pad), end);
    await tester.drag(
      find.widgetWithText(TextButton, '2'),
      const Offset(0, 80),
    );
    await tester.pump();
    expect(pad, findsNothing);
    expect(entry.displayText, '0');
  });

  testWidgets('long amounts fit below the currency label with enlarged text', (
    tester,
  ) async {
    final form = TransactionFormData();
    addTearDown(form.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 700);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(body: TransactionEntryView(formData: form)),
      ),
    );
    form.amountPad.setValue(1234567890123);
    await tester.pump();
    final amount = find.text('Rp 1.234.567.890.123');
    final heading = tester.getRect(find.text('Amount (IDR) *'));
    final value = tester.getRect(amount);
    expect(value.left, closeTo(heading.left + AppDimensions.space16, 0.1));
    expect(value.right, lessThanOrEqualTo(320 - AppDimensions.space16 + 0.1));
    expect(value.top, greaterThan(heading.bottom));
    expect(find.text('+1K'), findsNothing);
    expect(form.amountPad.isOpen, isFalse);
    await tester.tap(amount);
    await tester.pump();
    expect(form.amountPad.isOpen, isTrue);
    expect(find.byTooltip('Reset amount'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('transfer stacks wallets beside Swap and shows the date below', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 700);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() => createCashWallet(db));
    await tester.runAsync(
      () => db.walletsDao.addWallet(
        name: 'Reserve',
        type: WalletType.cash,
        currency: 'IDR',
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const TransactionPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Transfer'));
    await tester.pumpAndSettle();

    final from = find.widgetWithText(FormPickerField, 'From *');
    final to = find.widgetWithText(FormPickerField, 'To *');
    final swap = find.byTooltip('Swap wallets');
    final swapSurface = find.descendant(
      of: swap,
      matching: find.byType(FormFieldSurface),
    );
    expect(swapSurface, findsNothing);
    expect(tester.getSize(swap), const Size.square(AppDimensions.touchTarget));
    final date = find.byKey(const ValueKey('date'));
    final fromBounds = tester.getRect(from);
    final toBounds = tester.getRect(to);
    final swapBounds = tester.getRect(swap);
    expect(fromBounds.left, toBounds.left);
    expect(fromBounds.right, toBounds.right);
    expect(toBounds.top - fromBounds.bottom, AppDimensions.space8);
    expect(swapBounds.left - fromBounds.right, AppDimensions.space8);
    expect(
      swapBounds.center.dy,
      inInclusiveRange(fromBounds.bottom, toBounds.top),
    );
    expect(tester.getTopLeft(date).dy - toBounds.bottom, AppDimensions.space16);

    await tester.tap(from);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cash'));
    await tester.pumpAndSettle();
    await tester.tap(to);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reserve'));
    await tester.pumpAndSettle();
    await tester.tap(swap);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: from, matching: find.text('Reserve')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: to, matching: find.text('Cash')),
      findsOneWidget,
    );
    final addFee = find.byTooltip('Add transfer fee');
    await tester.ensureVisible(addFee);
    await tester.tap(addFee);
    await tester.pumpAndSettle();
    final fee = find.descendant(
      of: find.byKey(const ValueKey('fee')),
      matching: find.byType(TextField),
    );
    await tester.tap(fee);
    await tester.pumpAndSettle();
    final keypad = find.byType(NumberPad);
    expect(tester.widget<TextField>(fee).keyboardType, TextInputType.none);
    expect(
      tester.getBottomLeft(fee).dy,
      lessThan(tester.getTopLeft(keypad).dy),
    );
    for (final key in ['5', '000']) {
      await tester.tap(find.descendant(of: keypad, matching: find.text(key)));
      await tester.pumpAndSettle();
    }
    expect(tester.widget<TextField>(fee).controller!.text, '5.000');
    await tester.tap(find.byTooltip('Remove transfer fee'));
    await tester.pumpAndSettle();
    expect(keypad, findsNothing);
    expect(fee, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('date fields update the clock without changing the date', (
    tester,
  ) async {
    final date = ValueNotifier<DateTime?>(DateTime(2026, 12, 4, 14, 5));
    addTearDown(date.dispose);
    Future<void> showFields(bool use24Hour) => tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: MediaQueryData(alwaysUse24HourFormat: use24Hour),
          child: Scaffold(
            body: Column(
              children: [
                AppField.date(label: 'Time', date: date, format: 'HH:mm'),
                AppField.date(
                  label: 'When',
                  date: date,
                  format: 'dd/MM/yyyy HH:mm',
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await showFields(true);
    expect(find.text('14:05'), findsNWidgets(2));
    await showFields(false);
    expect(find.text('2:05 PM'), findsNWidgets(2));
    expect(find.textContaining('04/12/2026'), findsOneWidget);
    await showFields(true);
    expect(find.text('14:05'), findsNWidgets(2));
    expect(date.value, DateTime(2026, 12, 4, 14, 5));
  });

  testWidgets('12-hour picker keeps midnight, noon and PM hours distinct', (
    tester,
  ) async {
    final form = TransactionFormData()
      ..dateField.value = DateTime(2026, 12, 4, 0, 5);
    addTearDown(form.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 700);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [timeFormatProvider.overrideWithValue(AppTimeFormat.hour12)],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: ListenableBuilder(
              listenable: form,
              builder: (context, _) => Column(
                children: [
                  TransactionDateField(formData: form),
                  HistoryTile(
                    date: form.date,
                    icon: const Icon(Icons.receipt),
                    title: 'Lunch',
                    detail: const Text('Cash'),
                    amount: '- Rp 5.000',
                    amountColor: AppTheme.dark.colorScheme.error,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.widgetWithText(HistoryTile, '12:05 AM'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '12:05 AM'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PM'));
    await tester.pumpAndSettle();
    expect(find.text('12:05 PM'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(form.date, DateTime(2026, 12, 4, 12, 5));
    expect(find.widgetWithText(HistoryTile, '12:05 PM'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '12:05 PM'));
    await tester.pumpAndSettle();
    final wheel = tester.widget<ListWheelScrollView>(
      find.byType(ListWheelScrollView).first,
    );
    (wheel.controller! as FixedExtentScrollController).jumpToItem(11);
    await tester.pumpAndSettle();
    expect(find.text('11:05 PM'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(form.date, DateTime(2026, 12, 4, 23, 5));
  });

  testWidgets('date and time share one heading and stack on narrow screens', (
    tester,
  ) async {
    final initialDate = DateTime(2026, 12, 4, 9, 12);
    final form = TransactionFormData()..dateField.value = initialDate;
    addTearDown(form.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 700);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(body: TransactionDateField(formData: form)),
        ),
      ),
    );
    final dateField = find.byKey(const ValueKey('date'));
    final surfaces = find.descendant(
      of: dateField,
      matching: find.byType(FormFieldSurface),
    );
    expect(surfaces, findsNWidgets(2));
    final calendar = tester.getRect(surfaces.first);
    final clock = tester.getRect(surfaces.last);
    expect(calendar.top, clock.top);
    expect(calendar.width, closeTo(clock.width * 2, 0.01));
    expect(clock.left - calendar.right, AppDimensions.space8);
    final header = find.byType(FormFieldHeader);
    expect(
      find.descendant(of: header, matching: find.byType(Text)),
      findsOneWidget,
    );
    expect(find.text('Date and time *'), findsOneWidget);
    expect(find.text('Dec 4, 2026'), findsOneWidget);
    expect(find.text('09:12'), findsOneWidget);

    await tester.tap(find.byIcon(PhosphorIconsBold.calendarBlank));
    await tester.pumpAndSettle();
    expect(find.byType(AppCalendar), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(form.date, initialDate);

    tester.view.physicalSize = const Size(260, 700);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(surfaces.first).bottom,
      lessThan(tester.getRect(surfaces.last).top),
    );
    expect(
      tester.getRect(surfaces.first).width,
      tester.getRect(surfaces.last).width,
    );
  });

  testWidgets('tapping the transaction minute opens the clock and saves it', (
    tester,
  ) async {
    final initialDate = DateTime(2026, 12, 4, 9, 12);
    final form = TransactionFormData()..dateField.value = initialDate;
    addTearDown(form.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 700);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: ListenableBuilder(
              listenable: form,
              builder: (context, _) => TransactionDateField(formData: form),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    final dateField = find.byKey(const ValueKey('date'));
    final dateButtons = find.descendant(
      of: dateField,
      matching: find.byType(TextButton),
    );
    expect(dateButtons, findsNWidgets(2));
    for (final button in [dateButtons.first, dateButtons.last]) {
      final overlay = tester.widget<TextButton>(button).style!.overlayColor!;
      expect(overlay.resolve({WidgetState.hovered}), Colors.transparent);
      expect(
        overlay.resolve({WidgetState.pressed, WidgetState.focused}),
        Colors.transparent,
      );
      expect(overlay.resolve({WidgetState.focused}), AppTheme.light.focusColor);
      final label = find.descendant(of: button, matching: find.byType(Text));
      final width = tester.getRect(label).width;
      final hold = await tester.startGesture(tester.getCenter(label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.getRect(label).width, closeTo(width * 0.96, 0.01));
      expect(find.byType(Dialog), findsNothing);
      await hold.cancel();
      await tester.pumpAndSettle();
      expect(tester.getRect(label).width, closeTo(width, 0.01));
    }

    final minute = find.descendant(
      of: dateField,
      matching: find.textContaining('12'),
    );
    final bounds = tester.getRect(minute);
    await tester.tapAt(Offset(bounds.right - 4, bounds.center.dy));
    await tester.pumpAndSettle();
    expect(find.text('Now'), findsOneWidget);
    final dialog = find.byType(Dialog);
    final surface = find.descendant(
      of: dialog,
      matching: find.byType(Material),
    );
    final dialogBounds = tester.getRect(surface.first);
    expect(dialogBounds.left, closeTo(16, 0.1));
    expect(dialogBounds.right, closeTo(374, 0.1));
    final tabs = find.descendant(
      of: dialog,
      matching: find.byType(FormTypeTabs<int>),
    );
    final tabsBounds = tester.getRect(tabs);
    final clockTab = find.descendant(
      of: tabs,
      matching: find.widgetWithText(TextButton, '09:12'),
    );
    expect(
      tester.widget<TextButton>(clockTab).style!.overlayColor!.resolve({
        WidgetState.pressed,
      }),
      Colors.transparent,
    );
    final now = tester.getRect(find.widgetWithText(TextButton, 'Now'));
    final cancel = tester.getRect(find.widgetWithText(TextButton, 'Cancel'));
    final okay = tester.getRect(find.widgetWithText(FilledButton, 'OK'));
    expect(now.left, tabsBounds.left);
    expect(okay.right, tabsBounds.right);
    expect(
      dialogBounds.bottom - okay.bottom,
      tabsBounds.top - dialogBounds.top,
    );
    for (final action in [now, cancel, okay]) {
      expect(action.height, tabsBounds.height);
      expect(action.center.dy, okay.center.dy);
    }

    await tester.tap(
      find.descendant(of: tabs, matching: find.text('04/12/2026')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
    expect(find.byType(AppCalendar), findsOneWidget);
    final month = find.text('December 2026');
    final rotation = find.descendant(
      of: find.byType(AppCalendar),
      matching: find.byType(RotationTransition),
    );
    double caretTurns() =>
        tester.widget<RotationTransition>(rotation).turns.value;
    expect(caretTurns(), -0.25);
    await tester.tap(month);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    expect(caretTurns(), allOf(greaterThan(-0.25), lessThan(0)));
    await tester.pumpAndSettle();
    expect(caretTurns(), 0);
    expect(find.byType(CalendarWheels), findsOneWidget);
    await tester.tap(month);
    await tester.pumpAndSettle();
    expect(caretTurns(), -0.25);
    expect(find.byType(CalendarWheels), findsNothing);
    await tester.tap(find.byKey(ValueKey(DateTime(2026, 12, 6))));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: tabs, matching: find.text('06/12/2026')),
      findsOneWidget,
    );
    await tester.tap(find.descendant(of: tabs, matching: find.text('09:12')));
    await tester.pumpAndSettle();
    expect(find.text('Now'), findsOneWidget);

    final minuteWheel = find.byType(ListWheelScrollView).last;
    await tester.drag(minuteWheel, const Offset(0, -132));
    await tester.pumpAndSettle();
    final controller =
        tester.widget<ListWheelScrollView>(minuteWheel).controller
            as FixedExtentScrollController;
    final selectedMinute = controller.selectedItem % 60;
    expect(selectedMinute, isNot(initialDate.minute));

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(form.date, DateTime(2026, 12, 6, 9, selectedMinute));
    expect(
      find.text('09:${selectedMinute.toString().padLeft(2, '0')}'),
      findsOneWidget,
    );
  });
}
