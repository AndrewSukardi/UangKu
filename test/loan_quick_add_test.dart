import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'support/wallet_fixture.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/chart/chart_transactions.dart';
import 'package:UangKu/features/form_data/transaction_form_data.dart';
import 'package:UangKu/features/form_data/transaction_edit_form_data.dart';
import 'package:UangKu/widgets/wallet_picker_field.dart';
import 'package:UangKu/features/page/loan_repayment.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/features/sheet/action_sheet.dart';
import 'package:UangKu/theme/app_colors.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/app_dimensions.dart';
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/widgets/category_icon.dart';
import 'package:UangKu/widgets/category_picker_field.dart';
import 'package:UangKu/widgets/choice_tile.dart';
import 'package:UangKu/widgets/history_transaction_row.dart';
import 'package:UangKu/widgets/number_pad.dart';

class _MemoryPreferences extends Fake implements SharedPreferencesAsync {
  final _values = <String, String>{};

  @override
  Future<Map<String, Object?>> getAll({Set<String>? allowList}) async => {
    for (final entry in _values.entries)
      if (allowList == null || allowList.contains(entry.key))
        entry.key: entry.value,
  };

  @override
  Future<void> setString(String key, String value) async =>
      _values[key] = value;
}

void main() {
  setUp(() async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('id_ID');
  });

  testWidgets('Quick Add opens loan history and the shared loan form', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    final preferences = _MemoryPreferences();
    addTearDown(db.close);
    await tester.runAsync(() => createCashWallet(db));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          appPreferencesStorageProvider.overrideWithValue(preferences),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => QuickAddSheet.show(context),
                child: const Text('Open Quick Add'),
              ),
            ),
          ),
        ),
      ),
    );

    final sheet = find.byType(BottomSheet);
    final contact = find.descendant(
      of: find.byKey(const ValueKey('counterparty')),
      matching: find.byTooltip('Saved people'),
    );
    final addPerson = find.descendant(
      of: sheet,
      matching: find.byTooltip('Add person'),
    );

    Finder choice(String label) => find.widgetWithText(ChoiceTile, label);
    Future<void> selectLoanAction(String label) async {
      await tester.ensureVisible(choice(label));
      await tester.tap(choice(label));
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceTile>(choice(label)).selected, isTrue);
    }

    await tester.tap(find.text('Open Quick Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Loans'));
    await tester.pumpAndSettle();
    expect(find.text('Loans'), findsOneWidget);
    expect(find.text('I owe'), findsOneWidget);
    expect(find.text('Owed to me'), findsOneWidget);
    expect(find.text('History'), findsNothing);
    expect(find.byType(Divider), findsNothing);
    expect(find.byType(DraggableScrollableSheet), findsNothing);
    await tester.tap(find.byTooltip('Add loan'));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceTile>(choice('Borrow')).selected, isTrue);
    expect(
      find.textContaining('Borrowed from', findRichText: true),
      findsOneWidget,
    );
    expect(find.byType(CategoryPickerField), findsNothing);
    expect(find.byTooltip('Bookmarks'), findsNothing);
    expect(find.byType(WalletPickerField), findsNothing);
    await tester.ensureVisible(find.byTooltip('Add wallet'));
    await tester.tap(find.byTooltip('Add wallet'));
    await tester.pumpAndSettle();
    expect(find.byType(WalletPickerField), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Remove wallet'));
    await tester.tap(find.byTooltip('Remove wallet'));
    await tester.pumpAndSettle();
    expect(find.byType(WalletPickerField), findsNothing);
    await tester.ensureVisible(contact);
    await tester.tap(contact);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: sheet, matching: find.text('No saved people yet')),
      findsOneWidget,
    );
    await tester.tap(addPerson);
    await tester.pumpAndSettle();
    final editor = find.descendant(of: sheet, matching: find.byType(AppField));
    final add = find.widgetWithText(FilledButton, 'Add');
    expect(tester.widget<FilledButton>(add).onPressed, isNull);
    await tester.enterText(
      find.descendant(of: editor, matching: find.byType(TextField)),
      '  Rani  Putri ',
    );
    await tester.pump();
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(find.text('Rani Putri'), findsOneWidget);
    final recentPayment = DateTime.now().subtract(const Duration(hours: 12));
    await tester.runAsync(
      () => db.transaction(() async {
        final wallet = await db.select(db.wallets).getSingle();
        await db.transactionsDao.borrowMoney(
          counterparty: 'Dina',
          walletId: wallet.id,
          currency: wallet.currency,
          amountMinor: 2000,
          occurredAt: DateTime(2026, 1, 1),
        );
        final repaidDebt = await db.transactionsDao.borrowMoney(
          counterparty: 'Budi',
          walletId: wallet.id,
          currency: wallet.currency,
          amountMinor: 1000,
          occurredAt: DateTime(2026, 1, 2),
        );
        await db.transactionsDao.payDebt(
          planId: repaidDebt,
          walletId: wallet.id,
          amountMinor: 1000,
          occurredAt: recentPayment,
        );
        final oldDebt = await db.transactionsDao.borrowMoney(
          counterparty: 'Old debt',
          walletId: wallet.id,
          currency: wallet.currency,
          amountMinor: 700,
          occurredAt: recentPayment.subtract(const Duration(days: 3)),
        );
        await db.transactionsDao.payDebt(
          planId: oldDebt,
          walletId: wallet.id,
          amountMinor: 700,
          occurredAt: recentPayment.subtract(const Duration(days: 1)),
        );
        await db.transactionsDao.lendMoney(
          counterparty: 'Tari',
          walletId: wallet.id,
          currency: wallet.currency,
          amountMinor: 3500,
          occurredAt: DateTime(2026, 1, 5),
        );
        await db.transactionsDao.borrowMoney(
          counterparty: 'Yuni',
          walletId: wallet.id,
          currency: wallet.currency,
          amountMinor: 900,
          occurredAt: DateTime(2026, 1, 6),
        );
        await db.transactionsDao.lendMoney(
          counterparty: 'Sari',
          walletId: wallet.id,
          currency: wallet.currency,
          amountMinor: 800,
          occurredAt: DateTime(2026, 1, 7),
        );
      }),
    );
    await selectLoanAction('Repay');
    expect(find.text('Select a debt'), findsOneWidget);
    expect(find.byType(CategoryPickerField), findsNothing);
    await selectLoanAction('Lend');
    expect(find.textContaining('Lent to', findRichText: true), findsOneWidget);
    expect(find.byType(CategoryPickerField), findsNothing);
    await tester.tap(contact);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: sheet, matching: find.text('Rani Putri')),
      findsOneWidget,
    );
    final search = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.decoration?.hintText == 'Search people',
    );
    await tester.enterText(search, 'unknown');
    await tester.pumpAndSettle();
    expect(find.text('No matching people'), findsOneWidget);
    expect(addPerson.hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('Rani Putri'), findsOneWidget);
    await tester.enterText(search, '  DIN  ');
    await tester.pumpAndSettle();
    expect(find.text('Rani Putri'), findsNothing);
    await tester.tap(find.text('Dina'));
    await tester.pumpAndSettle();
    expect(find.text('Dina'), findsOneWidget);
    await selectLoanAction('Collect');
    expect(find.text('Select a receivable'), findsOneWidget);
    expect(find.byType(CategoryPickerField), findsNothing);
    expect(find.byType(TransactionPage), findsOneWidget);

    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.text('Outstanding'), findsOneWidget);
    expect(find.text('Dina'), findsOneWidget);
    expect(find.text('Rp 2.900'), findsOneWidget);
    expect(find.text('Rp 2.000'), findsOneWidget);
    expect(find.text('Settled'), findsOneWidget);
    expect(find.text('Budi'), findsOneWidget);
    expect(
      find.text('Settled ${DateFormat.yMMMd('en').format(recentPayment)}'),
      findsOneWidget,
    );
    expect(find.text('Rp 1.000'), findsOneWidget);
    expect(find.text('Old debt'), findsNothing);
    expect(find.text('Rp 4.300'), findsNothing);
    expect(find.text('Total owed to you'), findsNothing);
    final bulkButton = find.text('Pay all');
    final headingStyle = tester.widget<Text>(find.text('Outstanding')).style;
    final bulkStyle = DefaultTextStyle.of(tester.element(bulkButton)).style;
    expect(bulkStyle.color, headingStyle?.color);
    expect(
      tester.getTopRight(find.widgetWithText(ElevatedButton, 'Pay all')).dx,
      closeTo(
        tester.view.physicalSize.width / tester.view.devicePixelRatio -
            AppDimensions.space16,
        0.5,
      ),
    );

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(333, 600);
    addTearDown(tester.view.reset);
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(dispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Owed to me'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add loan'));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceTile>(choice('Lend')).selected, isTrue);
    expect(find.textContaining('Lent to', findRichText: true), findsOneWidget);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.text('Tari'), findsOneWidget);
    expect(find.text('Dina'), findsNothing);
    expect(find.text('Rp 3.500'), findsOneWidget);
    expect(find.text('Rp 4.300'), findsOneWidget);
    expect(find.text('Total debt'), findsNothing);

    await tester.tap(find.text('Tari'));
    await tester.pumpAndSettle();
    final loanDetails = find.byType(AlertDialog);
    Finder detailText(String text) =>
        find.descendant(of: loanDetails, matching: find.text(text));
    void checkDetailSpacing(String type, String action) {
      final divider = find
          .descendant(of: loanDetails, matching: find.byType(Divider))
          .first;
      final surface = find
          .descendant(of: find.byType(Dialog), matching: find.byType(Material))
          .first;
      final content = tester.getRect(divider);
      final dialog = tester.getRect(surface);
      final actionLabel = tester.getRect(detailText(action));
      final doneLabel = tester.getRect(detailText('Done'));
      final actionTarget = tester.getRect(
        find.widgetWithText(TextButton, action),
      );

      expect(content.left - dialog.left, AppDimensions.space24);
      expect(dialog.right - content.right, AppDimensions.space24);
      expect(tester.getRect(detailText('Loan details')).left, content.left);
      expect(tester.getRect(detailText(type)).right, content.right);
      expect(actionLabel.right, content.right);
      expect(actionLabel.left - doneLabel.right, AppDimensions.space16);
      expect(dialog.bottom - actionTarget.bottom, AppDimensions.space16);
      expect(
        actionTarget.height,
        greaterThanOrEqualTo(AppDimensions.touchTarget),
      );
    }

    expect(detailText('Loan details'), findsOneWidget);
    expect(detailText('Tari'), findsOneWidget);
    expect(detailText('Outstanding balance'), findsOneWidget);
    expect(detailText('Receivable'), findsOneWidget);
    expect(find.text('Collect repayment'), findsNothing);
    final dialogAction = find.widgetWithText(TextButton, 'Collect');
    for (final brightness in [Brightness.light, Brightness.dark]) {
      dispatcher.platformBrightnessTestValue = brightness;
      await tester.pumpAndSettle();
      checkDetailSpacing('Receivable', 'Collect');
    }
    await tester.tap(dialogAction);
    await tester.pumpAndSettle();
    expect(find.text('Collect repayment'), findsOneWidget);
    expect(loanDetails, findsNothing);
    final amount = find.descendant(
      of: find.byKey(const ValueKey('repayment-amount')),
      matching: find.byType(TextField),
    );
    final keypad = find.byType(NumberPad);
    final recordCollection = find.widgetWithText(
      FilledButton,
      'Record collection',
    );
    expect(tester.widget<TextField>(amount).controller?.text, '3.500');
    expect(keypad, findsNothing);
    await tester.tap(amount);
    await tester.pumpAndSettle();
    expect(keypad, findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(find.byTooltip('Show calculator operations'), findsNothing);
    expect(recordCollection.hitTestable(), findsNothing);
    expect(amount.hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('Clear amount'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(recordCollection).onPressed, isNull);
    for (final digit in ['4', '000']) {
      await tester.tap(find.descendant(of: keypad, matching: find.text(digit)));
      await tester.pumpAndSettle();
    }
    expect(find.text('Amount exceeds the outstanding balance'), findsOneWidget);
    expect(tester.widget<FilledButton>(recordCollection).onPressed, isNull);
    await tester.tap(find.byTooltip('Clear amount'));
    await tester.pumpAndSettle();
    for (final digit in ['1', '000']) {
      await tester.tap(find.descendant(of: keypad, matching: find.text(digit)));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byTooltip('Hide keypad'));
    await tester.pumpAndSettle();
    expect(keypad, findsNothing);
    expect(tester.widget<TextField>(amount).controller?.text, '1.000');
    await tester.tap(recordCollection);
    await tester.pumpAndSettle();
    expect(find.text('Rp 2.500'), findsOneWidget);
    expect(find.text('Rp 3.300'), findsOneWidget);

    await tester.tap(find.text('Tari'));
    await tester.pumpAndSettle();
    expect(detailText('Rp 2.500'), findsOneWidget);
    expect(detailText('Rp 1.000'), findsOneWidget);
    await tester.tap(detailText('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Collect repayment'), findsNothing);

    await tester.tap(find.text('Collect all'));
    await tester.pumpAndSettle();
    expect(find.text('Collect all repayments'), findsOneWidget);
    // Explicitly fund the wallet used by the later debt deletion.
    await tester.tap(find.byTooltip('Add wallet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select a wallet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cash'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Record collection'));
    await tester.tap(find.text('Record collection'));
    await tester.pumpAndSettle();
    expect(find.text('Outstanding'), findsNothing);
    expect(find.text('Settled'), findsOneWidget);

    await tester.tap(find.text('I owe'));
    await tester.pumpAndSettle();
    for (final direction in [135.0, -135.0]) {
      await tester.drag(find.text('Dina'), Offset(direction, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Save contact').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Saved Dina to loan contacts.'), findsOneWidget);
    }
    await tester.tap(find.text('Dina'));
    await tester.pumpAndSettle();
    expect(detailText('Debt'), findsOneWidget);
    expect(find.text('Pay back debt'), findsNothing);
    final payButton = find.widgetWithText(TextButton, 'Pay');
    final doneButton = find.widgetWithText(TextButton, 'Done');
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      dispatcher.platformBrightnessTestValue = theme.brightness;
      await tester.pumpAndSettle();
      checkDetailSpacing('Debt', 'Pay');
      final colors = theme.colorScheme;
      final paySurface = find.descendant(
        of: payButton,
        matching: find.byType(Material),
      );
      final doneSurface = find.descendant(
        of: doneButton,
        matching: find.byType(Material),
      );
      expect(
        tester.widget<Material>(paySurface.first).color,
        Colors.transparent,
      );
      expect(
        tester.widget<TextButton>(payButton).style?.side?.resolve({}),
        BorderSide.none,
      );
      expect(
        tester.widget<Material>(doneSurface.first).color,
        Colors.transparent,
      );
      final payTextStyle = DefaultTextStyle.of(
        tester.element(detailText('Pay')),
      ).style;
      final doneTextStyle = DefaultTextStyle.of(
        tester.element(detailText('Done')),
      ).style;
      expect(payTextStyle.color, theme.extension<ExtraColors>()!.primaryAction);
      expect(doneTextStyle.color, colors.onSurfaceVariant);
      expect(payTextStyle.fontSize, doneTextStyle.fontSize);
      expect(payTextStyle.fontWeight, FontWeight.w600);
      expect(doneTextStyle.fontWeight, FontWeight.w600);
    }
    await tester.tap(payButton);
    await tester.pumpAndSettle();
    expect(find.text('Pay back debt'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Record payment'), findsOneWidget);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    await tester.drag(find.text('Dina'), const Offset(-135, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit loan').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Edit loan'), findsOneWidget);
    await tester.tap(find.byType(TransactionEntryView));
    await tester.pumpAndSettle();
    expect(keypad, findsOneWidget);
    expect(find.byTooltip('Clear amount'), findsOneWidget);
    expect(find.byTooltip('Show calculator operations'), findsNothing);
    await tester.tap(find.byTooltip('Hide keypad'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('counterparty')),
        matching: find.byType(TextField),
      ),
      'Dina Putri',
    );
    final saveChanges = find.widgetWithText(FilledButton, 'Save changes');
    await tester.ensureVisible(saveChanges);
    await tester.pumpAndSettle();
    await tester.tap(saveChanges);
    await tester.pumpAndSettle();
    expect(find.text('Dina Putri'), findsOneWidget);

    await tester.drag(find.text('Yuni'), const Offset(-135, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete loan').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Delete loan?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete loan'));
    await tester.pumpAndSettle();
    expect(find.text('Yuni'), findsNothing);
    expect(find.text('Rp 2.000'), findsNWidgets(2));

    await tester.tap(find.text('Pay all'));
    await tester.pumpAndSettle();
    expect(find.text('Pay all debts'), findsOneWidget);
    await tester.tap(find.text('Record payment'));
    await tester.pumpAndSettle();
    expect(find.text('Outstanding'), findsNothing);
    expect(find.text('Dina Putri'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    final restarted = ProviderContainer(
      overrides: [appPreferencesStorageProvider.overrideWithValue(preferences)],
    );
    addTearDown(restarted.dispose);
    await restarted.read(appPreferencesProvider.notifier).load();
    expect(
      restarted.read(settingProvider(savedLoanPeopleKey)),
      '["Rani Putri","Dina"]',
    );
  });

  for (final (action, repayment, kind, type, paymentType, categoryName) in [
    (
      LoanAction.borrow,
      LoanAction.payDebt,
      PlanKind.debt,
      TxType.income,
      TxType.expense,
      'Debt',
    ),
    (
      LoanAction.lend,
      LoanAction.receiveRepayment,
      PlanKind.receivable,
      TxType.expense,
      TxType.income,
      'Receivable',
    ),
  ]) {
    test(
      '${kind.sql} can be opened, edited and partially repaid without a wallet',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final dao = db.transactionsDao;
        final currencies = {
          for (final c in await db.select(db.currencies).get()) c.code: c,
        };
        Currency? lookup(String? code) => currencies[code];
        final form =
            TransactionFormData(
                loanAction: action,
                defaultLoanCurrency: 'USD',
                currencyFor: lookup,
              )
              ..setCounterparty('Dina')
              ..amount.value = 1250;
        addTearDown(form.dispose);
        expect(form.showWallet, isFalse);
        expect(form.isFormValid, isTrue);
        final planId = await form.save(dao, db.plansDao);
        final opening = (await dao.getLoanDisbursements(planId)).single;
        expect(opening.wallet, isNull);
        expect(opening.plan!.currency, 'USD');
        expect(opening.plan!.walletId, isNull);
        expect(opening.tx.type, type);
        final edit = TransactionEditFormData(
          opening,
          currencies['USD']!,
          null,
          editLoan: true,
        )..setReceiptAmount(1350);
        addTearDown(edit.dispose);
        await edit.save(dao, db.plansDao);
        expect(await dao.planOutstanding(planId), 1350);
        final pay = TransactionFormData(
          loanAction: repayment,
          currencyFor: lookup,
        )..setRepayment((await dao.watchOpenPlans(kind).first).single);
        addTearDown(pay.dispose);
        expect(pay.sourceMinorUnit, 2);
        expect(pay.amount.value, 1350);
        expect(pay.showWallet, isFalse);
        pay.amount.value = 350;
        final id = await pay.save(dao, db.plansDao);
        final payment = await dao.getEntry(id);
        expect(payment!.type, paymentType);
        expect(payment.walletId, isNull);
        expect(await dao.planOutstanding(planId), 1000);
        final history = await dao.planEntries(planId).get();
        expect(history, hasLength(2));
        expect(history.map((e) => e.wallet), everyElement(isNull));
        expect(await db.plansDao.watchLoanWallets().first, isEmpty);
        expect(await dao.watchTransactions(includeLoans: true).first, isEmpty);
        expect(await db.select(db.wallets).get(), isEmpty);
        await db.plansDao.recordLoanRepayments(
          kind: kind,
          amounts: {planId: 1000},
          occurredAt: DateTime.now(),
          settleAll: true,
        );
        expect(await dao.planOutstanding(planId), 0);
      },
    );

    test('${kind.sql} is recorded and repaid through its plan', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final wallet = await createCashWallet(db);
      final dao = db.transactionsDao;
      final form = TransactionFormData(loanAction: action)
        ..setWallet(wallet.id, wallet.type, wallet.currency)
        ..amount.value = 2000;
      addTearDown(form.dispose);

      expect(form.isFormValid, isFalse);
      form.setCounterparty('  Dina  ');
      final planId = await form.save(dao, db.plansDao);
      final plan = await db.select(db.paymentPlans).getSingle();
      expect(plan.kind, kind);
      expect(plan.counterparty, 'Dina');
      final opening = await db.select(db.transactions).getSingle();
      expect(opening.type, type);
      expect(opening.planId, planId);
      expect(
        (await db.categoriesDao.getCategory(opening.categoryId!))?.name,
        categoryName,
      );
      form.setCounterparty('  dina  ');
      form.amount.value = 3000;
      expect(await form.save(dao, db.plansDao), planId);
      expect(await dao.watchLoanPeople().first, ['Dina']);
      expect(await dao.planOutstanding(planId), 5000);

      form.setLoanAction(repayment);
      expect(form.isFormValid, isFalse);
      final openPlans = await dao.watchOpenPlans(kind).first;
      form.setRepayment(openPlans.single);
      expect(form.amount.value, 5000);
      form.amount.value = 5001;
      expect(form.isFormValid, isFalse);
      form.amount.value = 4000;
      form.description = 'First payment';
      final payment = await dao.getEntry(await form.save(dao, db.plansDao));
      expect(payment?.type, paymentType);
      expect(payment?.planId, planId);
      expect(payment?.planPaymentId, isNotNull);
      expect(
        payment?.note,
        kind == PlanKind.debt ? 'Repayment to Dina' : 'Repayment from Dina',
      );
      expect(payment?.description, 'First payment');
      expect(
        (await db.categoriesDao.getCategory(payment!.categoryId!))?.name,
        kind == PlanKind.debt ? 'Debt repayment' : 'Receivable repayment',
      );
      final history = await dao.watchTransactions(walletId: wallet.id).first;
      expect(
        history.singleWhere((item) => item.tx.id == payment.id).loanTitle,
        payment.note,
      );
      expect(await dao.planOutstanding(planId), 1000);

      final categories = await db.select(db.categories).get();
      final category = categories.singleWhere((c) => c.name == categoryName);
      final plain = TransactionFormData()
        ..setType(type)
        ..setCategory(category.id)
        ..setWallet(wallet.id, wallet.type, wallet.currency)
        ..amount.value = 50;
      addTearDown(plain.dispose);
      expect(plain.canRepeat, isTrue);
      expect(plain.needsCounterparty, isFalse);
      final entry = await dao.getEntry(await plain.save(dao, db.plansDao));
      expect(entry?.categoryId, category.id);
      expect(entry?.planId, isNull);
    });
  }

  test(
    'adding and removing a loan wallet changes only its wallet posting',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final dao = db.transactionsDao;
      final wallet = await createCashWallet(db);
      final currency = await (db.select(
        db.currencies,
      )..where((c) => c.code.equals(wallet.currency))).getSingle();
      final planId = await dao.borrowMoney(
        counterparty: 'Dina',
        currency: wallet.currency,
        amountMinor: 5000,
        occurredAt: DateTime(2026, 1, 1),
      );
      for (final link in [true, false]) {
        final entry = (await dao.getLoanDisbursements(planId)).single;
        final edit = TransactionEditFormData(
          entry,
          currency,
          null,
          editLoan: true,
        );
        addTearDown(edit.dispose);
        edit.setShowWallet(link);
        if (link) edit.setWallet(wallet.id, wallet.type, wallet.currency);
        await edit.save(dao, db.plansDao);
        expect(await dao.planOutstanding(planId), 5000);
        expect(
          (await db.walletsDao.getWalletBalance(wallet.id))!.balanceMinor,
          link ? 5000 : 0,
        );
        expect(
          (await db.select(db.paymentPlans).getSingle()).walletId,
          link ? wallet.id : null,
        );
      }
    },
  );

  testWidgets('history and details show the direction of each repayment', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final entries = await tester.runAsync(() async {
      final wallet = await createCashWallet(db);
      final dao = db.transactionsDao;
      for (final debt in [true, false]) {
        final open = debt ? dao.borrowMoney : dao.lendMoney;
        final repay = debt ? dao.payDebt : dao.receiveRepayment;
        final planId = await open(
          walletId: wallet.id,
          currency: wallet.currency,
          counterparty: debt ? 'Dina' : 'Tari',
          amountMinor: 1000,
          occurredAt: DateTime(2026, 1, 1),
        );
        await repay(
          planId: planId,
          walletId: wallet.id,
          amountMinor: 500,
          occurredAt: DateTime(2026, 1, 2),
        );
      }
      return dao.watchTransactions().first;
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                ChartTransactions(entries: entries!, currencies: const {}),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CategoryEmoji), findsNWidgets(2));
    for (final (title, arrow, badge) in [
      (
        'Repayment to Dina',
        PhosphorIconsBold.arrowUpRight,
        PhosphorIconsRegular.arrowUp,
      ),
      (
        'Repayment from Tari',
        PhosphorIconsBold.arrowDownLeft,
        PhosphorIconsRegular.arrowDown,
      ),
    ]) {
      final row = find.widgetWithText(HistoryTransactionRow, title);
      final direction = find.descendant(of: row, matching: find.byIcon(arrow));
      final tile = find.descendant(
        of: row,
        matching: find.byType(TransactionIcon),
      );
      expect(tester.getCenter(direction), tester.getCenter(tile));
      final accent = arrow == PhosphorIconsBold.arrowUpRight
          ? ExtraColors.light.error
          : ExtraColors.light.success;
      final circle = find.descendant(
        of: tile,
        matching: find.byType(IconBadge),
      );
      expect(tester.widget<IconBadge>(circle).background, accent.container);
      expect(IconTheme.of(tester.element(direction)).color, accent.onContainer);
      final symbol = find.descendant(of: tile, matching: find.byIcon(badge));
      expect(IconTheme.of(tester.element(symbol)).color, accent.onContainer);
      expect(
        tester.getCenter(symbol).dx,
        greaterThan(tester.getCenter(tile).dx),
      );
      expect(
        tester.getCenter(symbol).dy,
        greaterThan(tester.getCenter(tile).dy),
      );
      await tester.tap(find.descendant(of: row, matching: find.text(title)));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byType(Dialog), matching: find.byIcon(arrow)),
        findsOneWidget,
      );
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('the loan keypad records fractional repayments', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final (loan, currency) = (await tester.runAsync(() async {
      final wallet = await db.walletsDao.addWallet(
        name: 'Dollars',
        type: WalletType.cash,
        currency: 'USD',
      );
      await db.transactionsDao.borrowMoney(
        counterparty: 'Dina',
        walletId: wallet,
        currency: 'USD',
        amountMinor: 450,
        occurredAt: DateTime(2026, 1, 1),
      );
      final debts = await db.plansDao.watchPlans(kind: PlanKind.debt).first;
      final usd = await (db.select(
        db.currencies,
      )..where((row) => row.code.equals('USD'))).getSingle();
      return (debts.single, usd);
    }))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    LoanRepaymentPage.open(context, [loan], {'USD': currency}),
                child: const Text('Open repayment'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open repayment'));
    await tester.pumpAndSettle();
    expect(find.byType(WalletPickerField), findsNothing);
    await tester.tap(find.byTooltip('Add wallet'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<WalletPickerField>(find.byType(WalletPickerField))
          .selectedId,
      isNull,
    );
    await tester.tap(find.text('Select a wallet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dollars'));
    await tester.pumpAndSettle();
    expect(find.text('Dollars'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove wallet'));
    await tester.pumpAndSettle();
    expect(find.byType(WalletPickerField), findsNothing);
    final amount = find.descendant(
      of: find.byKey(const ValueKey('repayment-amount')),
      matching: find.byType(TextField),
    );
    expect(tester.widget<TextField>(amount).controller?.text, '4,50');
    await tester.tap(amount);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Clear amount'));
    await tester.pumpAndSettle();
    for (final digit in ['1', ',', '2', '5']) {
      await tester.tap(find.widgetWithText(TextButton, digit));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byTooltip('Hide keypad'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Record payment'));
    await tester.pumpAndSettle();
    expect(amount, findsNothing);
    expect(
      await tester.runAsync(
        () => db.transactionsDao.planOutstanding(loan.plan.id),
      ),
      325,
    );
    final entries = await tester.runAsync(
      () => db.select(db.transactions).get(),
    );
    expect(
      entries!.singleWhere((tx) => tx.planPaymentId != null).walletId,
      isNull,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  test(
    'existing loans for one person can be repaid with one transaction',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final wallet = await createCashWallet(db);
      final dao = db.transactionsDao;
      for (final (index, (person, amount)) in [
        ('Dina', 2000),
        (' DINA ', 3000),
      ].indexed) {
        final date = DateTime(2026, 1, index + 1);
        final id = await db.plansDao.createPlan(
          name: 'Debt to $person',
          kind: PlanKind.debt,
          currency: wallet.currency,
          principalMinor: amount,
          startDate: date,
          counterparty: person,
          lines: buildSchedule(
            principal: amount,
            termMonths: 1,
            firstDueDate: date,
          ),
        );
        await db.plansDao.recordDisbursement(
          planId: id,
          walletId: wallet.id,
          date: date,
        );
      }
      final usdWallet = await db.walletsDao.addWallet(
        name: 'Dollars',
        type: WalletType.cash,
        currency: 'USD',
      );
      await dao.borrowMoney(
        counterparty: 'Dina',
        walletId: usdWallet,
        currency: 'USD',
        amountMinor: 1000,
        occurredAt: DateTime(2026, 1, 2),
      );

      final balances = await dao.watchOpenPlans(PlanKind.debt).first;
      expect(balances, hasLength(2));
      final local = balances.singleWhere(
        (balance) => balance.currency == wallet.currency,
      );
      expect(local.leftMinor, 5000);
      final repaymentId = await dao.payDebt(
        planId: local.planId,
        walletId: wallet.id,
        amountMinor: 4500,
        occurredAt: DateTime(2026, 1, 3),
        note: 'Friday payment',
      );
      final history = await dao.watchTransactions(walletId: wallet.id).first;
      expect(history, hasLength(3));
      expect(history.map((entry) => entry.tx.planId).toSet(), {local.planId});
      final payment = history.singleWhere(
        (entry) => entry.tx.id == repaymentId,
      );
      expect(payment.loanTitle, 'Repayment to Dina');
      expect(payment.loanNote, 'Friday payment');
      expect(await dao.planOutstanding(local.planId), 500);

      final opening = history.singleWhere(
        (entry) => entry.tx.amountMinor == 2000,
      );
      await expectLater(
        dao.updateEntry(
          opening.tx.id,
          const TransactionsCompanion(amountMinor: Value(1000)),
        ),
        throwsArgumentError,
      );
      expect(await dao.planOutstanding(local.planId), 500);
      await dao.updateEntry(
        opening.tx.id,
        const TransactionsCompanion(amountMinor: Value(2500)),
      );
      expect(await dao.planOutstanding(local.planId), 1000);
      await dao.deleteEntry(repaymentId);
      expect(await dao.planOutstanding(local.planId), 5500);
    },
  );

  test(
    'bulk repayment settles schedules in each currency atomically',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final local = await createCashWallet(db);
      final dollars = await db.walletsDao.addWallet(
        name: 'Dollars',
        type: WalletType.cash,
        currency: 'USD',
      );
      final start = DateTime(2026, 1, 1);
      final plans = db.plansDao;
      final scheduled = await plans.createPlan(
        name: 'Scheduled loan',
        kind: PlanKind.debt,
        currency: local.currency,
        principalMinor: 2000,
        startDate: start,
        counterparty: 'Dina',
        lines: buildSchedule(
          principal: 2000,
          termMonths: 2,
          firstDueDate: start,
        ),
      );
      await plans.recordDisbursement(
        planId: scheduled,
        walletId: local.id,
        date: start,
      );
      final other = await db.transactionsDao.borrowMoney(
        counterparty: 'Tari',
        walletId: dollars,
        currency: 'USD',
        amountMinor: 450,
        occurredAt: start,
      );
      Future<void> settle(Map<int, int> amounts, Map<String, int> wallets) =>
          plans.recordLoanRepayments(
            kind: PlanKind.debt,
            amounts: amounts,
            walletIds: wallets,
            occurredAt: DateTime(2026, 2, 1),
            settleAll: true,
          );

      await expectLater(
        settle({scheduled: 2000}, {local.currency: local.id}),
        throwsStateError,
      );
      await expectLater(
        settle(
          {scheduled: 2000, other: 450},
          {local.currency: local.id, 'USD': local.id},
        ),
        throwsStateError,
      );
      expect(await db.select(db.transactions).get(), hasLength(2));

      await settle(
        {scheduled: 2000, other: 450},
        {local.currency: local.id, 'USD': dollars},
      );
      final debts = await plans.watchPlans(kind: PlanKind.debt).first;
      expect(debts.map((loan) => loan.remainingMinor), everyElement(0));
      final payments = (await db.select(db.transactions).get()).where(
        (entry) => entry.planPaymentId != null,
      );
      expect(
        payments.map((entry) => entry.amountMinor),
        unorderedEquals([1000, 1000, 450]),
      );
      expect(
        payments.where((entry) => entry.planId == other).single.walletId,
        dollars,
      );
    },
  );
}
