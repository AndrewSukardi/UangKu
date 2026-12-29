import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/assets/category_icons.dart';
import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'support/wallet_fixture.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/local_day.dart';
import 'package:UangKu/features/chart/chart_history.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/features/page/wallet.dart' as wallet_form;
import 'package:UangKu/features/wallet/wallet_activity_chart.dart';
import 'package:UangKu/features/wallet/wallet_carousel_page.dart';
import 'package:UangKu/features/wallet/wallet_page.dart';
import 'package:UangKu/features/wallet/wallet_deck.dart';
import 'package:UangKu/features/wallet/wallet_history.dart';
import 'package:UangKu/features/wallet/wallet_history_row.dart';
import 'package:UangKu/features/wallet/wallet_loading.dart';
import 'package:UangKu/theme/app_colors.dart';
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/widgets/category_icon.dart';
import 'package:UangKu/widgets/color_picker_field.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/history_tile.dart';
import 'package:UangKu/widgets/initial_balance_row.dart';
import 'package:UangKu/widgets/number_input_box.dart';
import 'package:UangKu/widgets/number_pad.dart';
import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/widgets/picker_sheet_header.dart';
import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/widgets/transfer_swap_button.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/app_dimensions.dart';
import 'package:UangKu/theme/app_surface.dart';
import 'package:UangKu/widgets/wallet_card.dart';
import 'package:UangKu/widgets/wallet_icon.dart';
import 'package:UangKu/widgets/wallet_picker_field.dart';
import 'package:UangKu/widgets/wallet_picker_row.dart';

void main() {
  setUp(() => initializeDateFormatting('en'));

  testWidgets('wallet picker keeps Add wallet available while searching', (
    tester,
  ) async {
    var addRequested = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: WalletPickerField(
            label: 'Wallet',
            wallets: const [
              WalletBalance(
                walletId: 1,
                name: 'Daily cash',
                currency: 'IDR',
                type: WalletType.cash,
                balanceMinor: 500,
              ),
            ],
            selectedId: null,
            onSelected: (_) =>
                fail('The add button should open wallet creation'),
            onAddWallet: () => addRequested = true,
          ),
        ),
      ),
    );

    final picker = find.descendant(
      of: find.byType(WalletPickerField),
      matching: find.byType(FormPickerButton),
    );
    expect(
      find.descendant(of: picker, matching: find.byType(IconBadge)),
      findsNothing,
    );
    expect(
      find.descendant(
        of: picker,
        matching: find.byIcon(PhosphorIconsBold.wallet),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Wallet *'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.widgetWithText(WalletPickerRow, 'Daily cash'),
        matching: find.byIcon(PhosphorIconsRegular.circle),
      ),
      findsNothing,
    );
    final walletTile = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(CategoryEmoji),
    );
    expect(
      tester.widget<CategoryEmoji>(walletTile).glyph,
      CategoryGlyph.income,
    );
    expect(
      find.ancestor(of: walletTile, matching: find.byType(IconBadge)),
      findsNothing,
    );
    final addWallet = find.byTooltip('Add wallet');
    expect(
      find.ancestor(of: addWallet, matching: find.byType(PickerSheetHeader)),
      findsOneWidget,
    );
    expect(find.text('Add new wallet'), findsNothing);
    await tester.enterText(find.byType(TextField), 'Savings');
    await tester.pumpAndSettle();
    expect(find.text('No results'), findsOneWidget);
    await tester.tap(addWallet);
    await tester.pumpAndSettle();
    expect(addRequested, isTrue);
    expect(find.byType(BottomSheet), findsNothing);
  });

  test('wallet and bank pickers do not bundle legacy icon assets', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final icons = await db.select(db.appIcons).get();
    final pngFiles = icons
        .where((icon) => icon.isBuiltin && icon.kind == IconKind.asset)
        .map((icon) => icon.value)
        .whereType<String>()
        .where((file) => file.endsWith('.png'));
    expect(pngFiles, unorderedEquals(IconAssets.values.map((a) => a.fileName)));

    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    expect(
      manifest.listAssets().where(
        (path) =>
            path.startsWith(IconAssets.basePath) ||
            path.startsWith(BankAssets.basePath),
      ),
      isEmpty,
    );
  });

  test('seeded providers use their brand colors in the right picker', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    for (final (search, walletType, bankType, color) in [
      ('BSI', WalletType.bank, BankType.bank, '#00A39D'),
      ('Saqu', WalletType.creditCard, BankType.digitalBank, '#FF5564'),
      ('AstraPay', WalletType.ewallet, BankType.ewallet, '#0045E5'),
    ]) {
      final results = await db.banksDao
          .watchBanks(search: search, forWalletType: walletType)
          .first;
      expect(results.single.bank.type, bankType);
      expect(results.single.bank.color, color);
      expect(results.single.bank.isBuiltin, isTrue);
    }
  });

  for (final (kind, choose, providerLabel, expectedType, expectedWalletType)
      in [
        (
          'Bank',
          'Choose a bank',
          'bank',
          BankType.digitalBank,
          WalletType.bank,
        ),
        (
          'E-Wallet',
          'Choose an e-wallet',
          'e-wallet',
          BankType.ewallet,
          WalletType.ewallet,
        ),
      ]) {
    testWidgets('creates and selects a custom $providerLabel from the picker', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await tester.runAsync(() => db.select(db.banks).get());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: AppTheme.light,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => wallet_form.WalletPage.open(context),
                child: const Text('Open wallet form'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open wallet form'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(kind));
      await tester.pumpAndSettle();
      await tester.tap(find.text(choose));
      await tester.pumpAndSettle();

      final sheet = find.byType(BottomSheet);
      await tester.enterText(
        find.descendant(of: sheet, matching: find.byType(TextField)),
        'Custom Provider',
      );
      await tester.pumpAndSettle();
      expect(find.text('No results'), findsOneWidget);
      await tester.tap(find.byTooltip('Add $providerLabel'));
      await tester.pumpAndSettle();

      final saveProvider = find.widgetWithText(
        FilledButton,
        'Save $providerLabel',
      );
      expect(tester.widget<FilledButton>(saveProvider).onPressed, isNull);
      if (expectedType == BankType.digitalBank) {
        await tester.tap(find.text('Digital bank'));
        await tester.pumpAndSettle();
      }
      Finder providerField(String label) => find.descendant(
        of: find.byWidgetPredicate((w) => w is AppField && w.label == label),
        matching: find.byType(TextField),
      );
      final nameLabel = expectedType == BankType.ewallet
          ? 'E-wallet name'
          : 'Bank name';
      final nameInput = providerField(nameLabel);
      final shortNameInput = providerField('Short name');
      final addShortName = find.byTooltip('Add short name');
      final requiresColor = expectedType != BankType.ewallet;
      final colorField = find.byType(ColorPickerField);
      expect(
        tester.getBottomLeft(find.text('$nameLabel *')).dy,
        lessThan(tester.getTopLeft(nameInput).dy),
      );
      expect(shortNameInput, findsNothing);
      expect(
        find.descendant(
          of: colorField,
          matching: find.text(requiresColor ? 'Brand color *' : 'Brand color'),
        ),
        findsOneWidget,
      );
      expect(
        tester.getBottomLeft(addShortName).dy,
        lessThan(tester.getTopLeft(saveProvider).dy),
      );
      expect(
        tester.getTopLeft(colorField).dy,
        greaterThan(tester.getBottomLeft(nameInput).dy),
      );
      expect(
        tester.getBottomLeft(colorField).dy,
        lessThan(tester.getTopLeft(addShortName).dy),
      );

      await tester.enterText(nameInput, '  Custom Provider  ');
      await tester.tap(addShortName);
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(find.text('Short name')).dy,
        lessThan(tester.getTopLeft(shortNameInput).dy),
      );
      await tester.enterText(shortNameInput, '  Custom  ');
      final shortName = expectedType == BankType.ewallet ? null : 'Custom';
      if (shortName == null) {
        await tester.tap(find.byTooltip('Remove short name'));
        await tester.pumpAndSettle();
        expect(shortNameInput, findsNothing);
        expect(addShortName, findsOneWidget);
      }
      expect(
        tester.widget<FilledButton>(saveProvider).onPressed,
        requiresColor ? isNull : isNotNull,
      );
      await tester.tap(colorField);
      await tester.pumpAndSettle();
      final applyColor = find.text('Apply');
      if (requiresColor) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(tester.widget<FilledButton>(saveProvider).onPressed, isNull);
        await tester.tap(colorField);
        await tester.pumpAndSettle();
        await tester.ensureVisible(applyColor);
        await tester.pumpAndSettle();
        await tester.tap(applyColor);
        await tester.pumpAndSettle();
        expect(tester.widget<FilledButton>(saveProvider).onPressed, isNotNull);
        await tester.tap(colorField);
        await tester.pumpAndSettle();
      }

      final hexInput = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byWidgetPredicate(
          (w) => w is TextField && w.maxLength == 6,
        ),
      );
      final brightnessInput = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byWidgetPredicate(
          (w) => w is TextField && w.keyboardType == TextInputType.number,
        ),
      );
      expect(tester.widget<TextField>(hexInput).decoration!.prefixText, '#');
      final preview = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is AnimatedContainer &&
              widget.decoration is BoxDecoration &&
              (widget.decoration as BoxDecoration).color != null,
        ),
      );
      final previewDecoration =
          tester.widget<AnimatedContainer>(preview).decoration as BoxDecoration;
      expect(previewDecoration.borderRadius, AppDimensions.cardRadius);
      expect(
        tester.getTopLeft(hexInput).dx - tester.getTopLeft(preview).dx,
        closeTo(AppDimensions.space24, 1),
      );
      final hexEditor = tester.state<EditableTextState>(
        find.descendant(of: hexInput, matching: find.byType(EditableText)),
      );
      final hexRender = hexEditor.renderEditable;
      final copyIcon = find.descendant(
        of: find.byTooltip('Copy hex color'),
        matching: find.byIcon(PhosphorIconsRegular.copy),
      );
      expect(
        hexRender.localToGlobal(hexRender.size.center(Offset.zero)).dy,
        closeTo(tester.getCenter(copyIcon).dy, 1),
      );
      final numberSurface = find
          .ancestor(
            of: brightnessInput,
            matching: find.byType(FormFieldSurface),
          )
          .first;
      final numberDecoration =
          tester
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: numberSurface,
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      expect(numberDecoration.borderRadius, AppDimensions.controlRadius);
      expect(
        tester.getSize(numberSurface).height,
        AppDimensions.touchTarget - AppDimensions.space8,
      );
      final track = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is DecoratedBox &&
              widget.decoration is BoxDecoration &&
              (widget.decoration as BoxDecoration).gradient is LinearGradient,
        ),
      );
      final boxCenter = tester.getCenter(numberSurface);
      final brightnessLabel = find.text('BRIGHTNESS');
      expect(tester.getCenter(brightnessLabel).dy, closeTo(boxCenter.dy, 1));
      final trackBounds = tester.getRect(track);
      expect(
        trackBounds.top,
        greaterThan(tester.getBottomLeft(numberSurface).dy),
      );
      expect(
        trackBounds.left,
        closeTo(tester.getTopLeft(brightnessLabel).dx, 1),
      );
      expect(
        trackBounds.right,
        closeTo(tester.getTopRight(numberSurface).dx, 1),
      );
      final editable = tester.state<EditableTextState>(
        find.descendant(
          of: brightnessInput,
          matching: find.byType(EditableText),
        ),
      );
      final render = editable.renderEditable;
      expect(
        render.localToGlobal(render.size.center(Offset.zero)).dy,
        closeTo(boxCenter.dy, 1),
      );
      final digits = render.getBoxesForSelection(
        TextSelection(
          baseOffset: 0,
          extentOffset: editable.widget.controller.text.length,
        ),
      );
      expect(
        render.localToGlobal(digits.single.toRect().center).dx,
        closeTo(boxCenter.dx, 0.5),
      );
      await tester.tap(brightnessInput);
      await tester.pumpAndSettle();
      expect(tester.widget<FormFieldSurface>(numberSurface).border, isNotNull);
      await tester.enterText(hexInput, '42A5F5');
      await tester.ensureVisible(applyColor);
      await tester.pumpAndSettle();
      await tester.tap(applyColor);
      await tester.pumpAndSettle();
      expect(
        tester.widget<ColorPickerField>(colorField).selectedHex,
        '#42A5F5',
      );
      await tester.tap(saveProvider);
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsNothing);
      expect(
        find.widgetWithText(TextButton, 'Custom Provider'),
        findsOneWidget,
      );
      final walletName = shortName ?? 'Custom Provider';
      expect(
        tester.widget<TextField>(providerField('Wallet name')).controller!.text,
        walletName,
      );
      await tester.tap(find.text('Save Wallet'));
      await tester.pumpAndSettle();
      expect(find.text('Open wallet form'), findsOneWidget);

      final item = (await tester.runAsync(() async {
        final wallets = await db.walletsDao.watchWalletsWithIcon().first;
        return wallets.singleWhere((item) => item.wallet.name == walletName);
      }))!;
      expect(item.bank!.name, 'Custom Provider');
      expect(item.bank!.shortName, shortName);
      expect(item.bank!.type, expectedType);
      expect(item.bank!.color, '#42A5F5');
      expect(item.wallet.type, expectedWalletType);
      expect(item.wallet.color, '#42A5F5');
    });
  }

  testWidgets('saving typed or suggested wallet names shows no error', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() => db.select(db.banks).get());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => wallet_form.WalletPage.open(context),
              child: const Text('Open wallet form'),
            ),
          ),
        ),
      ),
    );
    Future<void> openBankWallet() async {
      await tester.tap(find.text('Open wallet form'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bank'));
      await tester.pumpAndSettle();
    }

    Future<void> chooseBank(String query, String name) async {
      await tester.tap(find.widgetWithText(FormPickerField, 'Bank provider *'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(TextField),
        ),
        query,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
    }

    await openBankWallet();
    final nameField = find.descendant(
      of: find.byKey(const ValueKey('wallet-name')),
      matching: find.byType(TextField),
    );
    TextEditingController nameController() =>
        tester.widget<TextField>(nameField).controller!;
    await tester.enterText(nameField, 'Temporary name');
    await tester.enterText(nameField, '');
    await tester.pumpAndSettle();
    final requiredName = find.text('Wallet name is required');
    expect(requiredName, findsOneWidget);

    await chooseBank('Central Asia', 'Bank Central Asia');
    expect(nameController().text, 'BCA');
    expect(
      nameController().selection,
      const TextSelection.collapsed(offset: 3),
    );
    expect(requiredName, findsNothing);

    final save = find.widgetWithText(FilledButton, 'Save Wallet');
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);

    Future<void> saveWithoutNameWarning() async {
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      // Check while the form slides out. pumpAndSettle alone misses the flash.
      await tester.pump();
      expect(requiredName, findsNothing);
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(requiredName, findsNothing);
        expect(
          find.textContaining('You already have a wallet named'),
          findsNothing,
        );
      }
      await tester.pumpAndSettle();
      expect(find.byType(wallet_form.WalletPage), findsNothing);
    }

    await saveWithoutNameWarning();
    expect(find.text('Open wallet form'), findsOneWidget);
    expect(requiredName, findsNothing);
    final wallets = await tester.runAsync(
      () => db.walletsDao.watchWalletsWithIcon().first,
    );
    final wallet = wallets!.singleWhere((item) => item.wallet.name == 'BCA');
    expect(wallet.bank?.code, 'bca');

    await openBankWallet();
    await chooseBank('CIMB', 'CIMB Niaga');
    expect(nameController().text, 'CIMB Niaga');
    await saveWithoutNameWarning();
    final saved = await tester.runAsync(
      () => db.walletsDao.watchWalletsWithIcon().first,
    );
    expect(
      saved!.singleWhere((item) => item.wallet.name == 'CIMB Niaga').bank?.code,
      'cimb-niaga',
    );

    await openBankWallet();
    await chooseBank('Mandiri', 'Bank Mandiri');
    expect(nameController().text, 'Mandiri');
    await chooseBank('Central Asia', 'Bank Central Asia');
    expect(nameController().text, isEmpty);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await tester.enterText(nameField, 'cimb niaga');
    await tester.pumpAndSettle();
    expect(
      find.textContaining('You already have a wallet named'),
      findsOneWidget,
    );
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await tester.enterText(nameField, 'Household');
    await chooseBank('Mandiri', 'Bank Mandiri');
    expect(nameController().text, 'Household');
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    await saveWithoutNameWarning();
    expect(find.text('Open wallet form'), findsOneWidget);

    await tester.tap(find.text('Open wallet form'));
    await tester.pumpAndSettle();
    await tester.enterText(nameField, 'Pocket cash');
    await tester.pumpAndSettle();
    await saveWithoutNameWarning();
    expect(await db.walletsDao.isNameTaken('Pocket cash'), isTrue);
  });

  testWidgets('editing a credit card saves both required billing days', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final item = (await tester.runAsync(() async {
      final id = await db.walletsDao.addWallet(
        name: 'Card',
        type: WalletType.creditCard,
        currency: 'IDR',
        statementDay: 25,
      );
      final wallets = await db.walletsDao.watchWalletsWithIcon().first;
      return wallets.singleWhere((item) => item.wallet.id == id);
    }))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => wallet_form.WalletPage.edit(context, item),
              child: const Text('Edit card'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Edit card'));
    await tester.pumpAndSettle();
    expect(find.text('Emergency fund'), findsNothing);

    Finder dayField(String key) => find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byType(TextField),
    );
    expect(
      tester.widget<TextField>(dayField('statement-day')).controller!.text,
      '25',
    );
    final save = find.widgetWithText(FilledButton, 'Save Wallet');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await tester.enterText(dayField('statement-day'), '31');
    await tester.enterText(dayField('due-day'), '1');
    await tester.pumpAndSettle();
    final add = find.text('Add reminders');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    final title = find.text('Choose reminders');
    final time = find.text('Around 09:00 local time');
    expect(time, findsOneWidget);
    expect(tester.getTopLeft(time).dx, tester.getTopLeft(title).dx);
    expect(
      tester.getTopLeft(time).dy,
      greaterThan(tester.getBottomLeft(title).dy),
    );
    expect(
      tester.getBottomLeft(time).dy,
      lessThan(tester.getTopLeft(find.byType(PickerChoiceRow).first).dy),
    );
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      ),
      findsNothing,
    );
    final apply = find.widgetWithText(FilledButton, 'Apply');
    expect(tester.widget<FilledButton>(apply).onPressed, isNull);
    Finder reminder(String label) =>
        find.widgetWithText(PickerChoiceRow, '$label before due date');
    for (final label in ['1 week', '5 days', '3 days']) {
      final row = reminder(label);
      await tester.ensureVisible(row);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(tester.widget<PickerChoiceRow>(row).selected, isTrue);
    }
    await tester.tap(apply);
    await tester.pumpAndSettle();
    final summary = find.text('1 week, 5 days, 3 days');
    expect(summary, findsOneWidget);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Edit card'), findsOneWidget);

    final saved = (await tester.runAsync(
      () => db.walletsDao.getWallet(item.wallet.id),
    ))!;
    expect(saved.statementDay, 31);
    expect(saved.dueDay, 1);
    final reminders = await tester.runAsync(
      () => db.creditCardsDao.watchReminders(saved.id).first,
    );
    expect(reminders!.map((r) => r.daysBefore), [3, 5, 7]);
    await tester.tap(find.text('Edit card'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(summary);
    await tester.tap(summary);
    await tester.pumpAndSettle();
    expect(tester.widget<PickerChoiceRow>(reminder('1 week')).selected, isTrue);
    expect(tester.widget<PickerChoiceRow>(reminder('1 day')).selected, isFalse);
    await tester.tap(reminder('1 week'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(summary, findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Remove payment reminders'));
    await tester.tap(find.byTooltip('Remove payment reminders'));
    await tester.pumpAndSettle();
    expect(find.text('Add reminders'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
    'credit wallets share the wallet card design and show payment details',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await tester.runAsync(() async {
        final cash = await createCashWallet(db);
        final card = await db.walletsDao.addWallet(
          name: 'Mandiri Visa',
          type: WalletType.creditCard,
          currency: 'IDR',
          creditLimitMinor: 20000000,
          dueDay: 31,
          color: '#375C85',
          includeInTotal: false,
        );
        await db.walletsDao.reorder([card, cash.id]);
        await db.walletsDao.addWallet(
          name: 'Paid Visa',
          type: WalletType.creditCard,
          currency: 'IDR',
          creditLimitMinor: 20000000,
        );
        await db.transactionsDao.addEntry(
          type: TxType.expense,
          walletId: card,
          amountMinor: 5800000,
          occurredAt: DateTime.now(),
        );
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(theme: AppTheme.light, home: const WalletPage()),
        ),
      );
      await tester.pumpAndSettle();

      final card = find
          .widgetWithText(WalletCard, 'Mandiri Visa')
          .hitTestable();
      final cardSize = tester.getSize(card);
      expect(cardSize.height, WalletCardSurface.activityHeight);
      final front = find.descendant(
        of: card,
        matching: find.byType(WalletCardSurface),
      );
      const tint = Color(0xFF375C85);
      expect(tester.widget<WalletCardSurface>(front).tint, tint);
      final now = DateTime.now();
      final dueDate = DateTime(now.year, now.month + 1, 0);
      final creditLabel = find.text(
        'Credit · Due ${DateFormat('d MMM', 'en').format(dueDate)}',
      );
      expect(creditLabel.hitTestable(), findsOneWidget);
      final cashCard = find.descendant(
        of: find.byType(WalletDeck),
        matching: find.widgetWithText(WalletCard, 'Cash'),
      );
      expect(tester.getSize(cashCard), cardSize);
      final used = find.text('Used Rp 5.800.000');
      final remaining = find.text('Rp 14.200.000');
      final percent = find.text('29% used');
      final progress = find.descendant(
        of: card,
        matching: find.byType(LinearProgressIndicator),
      );
      expect(used, findsOneWidget);
      expect(remaining, findsOneWidget);
      expect(percent, findsOneWidget);
      expect(
        tester.widget<LinearProgressIndicator>(progress).value,
        closeTo(0.29, 0.001),
      );

      await tester.tap(find.byTooltip('Hide balance').hitTestable());
      await tester.pumpAndSettle();
      expect(used, findsNothing);
      expect(remaining, findsNothing);
      expect(percent, findsNothing);
      expect(tester.widget<LinearProgressIndicator>(progress).value, 0);
      await tester.tap(find.byTooltip('Show balance').hitTestable());
      await tester.pumpAndSettle();
      expect(remaining, findsOneWidget);

      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.text('Last 7 days'), findsOneWidget);
      final back = find.ancestor(
        of: find.byTooltip('Activity period'),
        matching: find.byType(WalletCardSurface),
      );
      expect(tester.getSize(back), cardSize);
      expect(tester.widget<WalletCardSurface>(back).tint, tint);
      expect(creditLabel.hitTestable(), findsOneWidget);
      expect(find.text('Income'), findsNothing);
      expect(find.text('Expenses'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(WalletDeck),
          matching: find.text('Rp 5.800.000'),
        ),
        findsOneWidget,
      );
      final chart = tester.widget<WalletActivityChart>(
        find.byType(WalletActivityChart),
      );
      expect(chart.color, ExtraColors.light.rose.foreground);
      expect(chart.bars, [0, 0, 0, 0, 5800000]);
      expect(find.text('Adjust'), findsNothing);
      for (final action in ['Edit', 'Payment', 'Archive', 'Delete']) {
        expect(
          find.widgetWithText(TextButton, action).hitTestable(),
          findsOneWidget,
        );
      }
      await tester.tap(
        find.widgetWithText(TextButton, 'Payment').hitTestable(),
      );
      await tester.pumpAndSettle();
      expect(find.text('Pay credit card'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Mandiri Visa'), findsOneWidget);
      expect(find.text('Used Rp 5.800.000'), findsNothing);
      expect(
        tester
            .widget<NumberInputBox>(find.byType(NumberInputBox))
            .controller
            .displayText,
        '5.800.000',
      );
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Activity period'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(TextButton, 'Last 1 month').hitTestable(),
      );
      await tester.pumpAndSettle();
      expect(find.text('Last 1 month').hitTestable(), findsOneWidget);
      expect(find.text('Income'), findsNothing);
      expect(find.byType(WalletActivityChart), findsOneWidget);
      await tester.drag(back, const Offset(-110, 0));
      await tester.pumpAndSettle();
      final paid = find.widgetWithText(WalletCard, 'Paid Visa').hitTestable();
      await tester.tap(paid);
      await tester.pumpAndSettle();
      final payment = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Payment'),
      );
      expect(payment.onPressed, isNull);
      expect(
        payment.style?.foregroundColor?.resolve({WidgetState.disabled}),
        ExtraColors.light.disabledForeground,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'wallet history shows a spinner then reveals each day as one card',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final data = (await tester.runAsync(() async {
        await createCashWallet(db);
        final wallets = await db.walletsDao.watchWalletsWithIcon().first;
        final walletId = wallets.single.wallet.id;
        for (final (index, title) in [
          'Earlier payment',
          'Recent payment',
        ].indexed) {
          await db.transactionsDao.addEntry(
            walletId: walletId,
            type: TxType.expense,
            amountMinor: 100,
            note: title,
            occurredAt: DateTime(2026, 1, index + 1),
          );
        }
        return (
          wallets: wallets,
          balances: await db.walletsDao.watchWalletBalances().first,
          currencies: await db.select(db.currencies).get(),
          entries: await db.transactionsDao
              .watchTransactions(walletId: walletId)
              .first,
        );
      }))!;
      final walletId = data.wallets.single.wallet.id;
      final walletUpdates = StreamController<List<WalletWithIcon>>.broadcast();
      final transactions =
          StreamController<List<TransactionListItem>>.broadcast();
      final reconciliations =
          StreamController<List<WalletReconciliation>>.broadcast();
      addTearDown(walletUpdates.close);
      addTearDown(transactions.close);
      addTearDown(reconciliations.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            walletsWithIconProvider(
              const WalletFilter(),
            ).overrideWith((ref) => walletUpdates.stream),
            walletBalancesProvider.overrideWith(
              (ref) => Stream.value(data.balances),
            ),
            currenciesProvider.overrideWith(
              (ref) => Stream.value(data.currencies),
            ),
            transactionsProvider(
              TransactionFilter(walletId: walletId),
            ).overrideWith((ref) => transactions.stream),
            walletReconciliationsProvider(
              walletId,
            ).overrideWith((ref) => reconciliations.stream),
          ],
          child: MaterialApp(theme: AppTheme.dark, home: const WalletPage()),
        ),
      );
      expect(find.byType(WalletCardSkeleton), findsOneWidget);
      expect(find.byType(WalletHistoryLoading), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('No transactions yet.'), findsNothing);

      walletUpdates.add(data.wallets);
      await tester.pump();
      expect(find.byType(WalletCard), findsOneWidget);
      expect(find.byType(WalletCardSkeleton), findsNothing);
      expect(find.byType(WalletHistoryLoading), findsOneWidget);
      await tester.tap(find.byType(WalletCard));
      await tester.pump();
      await tester.pump(AppMotion.transition);
      expect(find.byType(WalletActivitySkeleton), findsOneWidget);

      transactions.add([]);
      await tester.pump();
      expect(find.byType(WalletHistoryLoading), findsOneWidget);
      expect(find.text('No transactions yet.'), findsNothing);

      reconciliations.add([]);
      await tester.pumpAndSettle();
      expect(find.byType(WalletHistoryLoading), findsNothing);
      expect(find.text('No transactions yet.'), findsOneWidget);

      Finder payment(String title) =>
          find.widgetWithText(WalletHistoryRow, title);
      double opacityOf(String title) {
        final transition = find.ancestor(
          of: payment(title),
          matching: find.byType(Reveal),
        );
        expect(transition, findsOneWidget);
        expect(
          find.descendant(of: transition, matching: find.byType(RaisedSurface)),
          findsOneWidget,
        );
        final fade = find.descendant(
          of: transition,
          matching: find.byType(FadeTransition),
        );
        return tester.widget<FadeTransition>(fade.first).opacity.value;
      }

      final recent = payment('Recent payment');
      final earlier = payment('Earlier payment');

      transactions.add(data.entries);
      await tester.pump();
      await tester.pump();
      expect(recent, findsOneWidget);
      expect(earlier, findsOneWidget);
      expect(recent.hitTestable(), findsOneWidget);
      expect(earlier.hitTestable(), findsOneWidget);
      expect(opacityOf('Recent payment'), 0);
      expect(opacityOf('Earlier payment'), 0);
      await tester.pump(const Duration(milliseconds: 32));
      expect(opacityOf('Recent payment'), greaterThan(0));
      expect(opacityOf('Earlier payment'), 0);
      await tester.pump(AppMotion.stagger);
      expect(opacityOf('Earlier payment'), greaterThan(0));
      expect(
        opacityOf('Earlier payment'),
        lessThan(opacityOf('Recent payment')),
      );
      await tester.pumpAndSettle();
      expect(opacityOf('Recent payment'), 1);
      expect(opacityOf('Earlier payment'), 1);
    },
  );

  testWidgets('two wallets share one preview and loop with reduced motion', (
    tester,
  ) async {
    var index = 0;
    var selections = 0;
    Future<void> show(int count) => tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: StatefulBuilder(
            builder: (context, update) => Center(
              child: WalletDeck(
                selectedIndex: index,
                walletIds: List.generate(count, (i) => i),
                onSelect: (i) => update(() {
                  index = i;
                  selections++;
                }),
                activeCard: SizedBox(height: 160, child: Text('Active $index')),
                previewBuilder: (i) =>
                    SizedBox(height: 160, child: Text('Preview $i')),
              ),
            ),
          ),
        ),
      ),
    );
    await show(1);
    final deck = find.byType(WalletDeck);
    await tester.drag(deck, const Offset(120, 0));
    expect(selections, 0);
    await show(2);
    expect(find.text('Preview 1'), findsOneWidget);
    await tester.drag(deck, const Offset(30, 0));
    await tester.pump();
    expect(selections, 0);
    for (final delta in [
      const Offset(-120, 0),
      const Offset(0, -120),
      const Offset(120, 0),
    ]) {
      await tester.drag(deck, delta);
      await tester.pump();
      expect(find.text('Active $index'), findsOneWidget);
      expect(find.text('Preview ${1 - index}'), findsOneWidget);
    }
    expect(selections, 3);
    expect(index, 1);
  });

  testWidgets(
    'a fourth wallet joins the swipe without fading the active card',
    (tester) async {
      var active = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, update) => WalletDeck(
                walletIds: const [0, 1, 2, 3],
                selectedIndex: active,
                onSelect: (next) => update(() => active = next),
                activeCard: SizedBox(
                  height: 176,
                  width: double.infinity,
                  child: Text('Active $active'),
                ),
                previewBuilder: (index) => SizedBox(
                  height: 176,
                  width: double.infinity,
                  child: Text('Preview $index'),
                ),
              ),
            ),
          ),
        ),
      );
      final first = find.text('Active 0');
      final next = find.text('Preview 1');
      final nextAfterThat = find.text('Preview 2');
      final incoming = find.text('Preview 3');
      expect(next, findsOneWidget);
      expect(nextAfterThat, findsOneWidget);
      expect(incoming, findsNothing);
      expect(
        tester.getTopLeft(nextAfterThat).dy,
        lessThan(tester.getTopLeft(next).dy),
      );
      expect(
        tester.getTopLeft(first).dy -
            tester.getTopLeft(find.text('Preview 1')).dy,
        lessThan(AppDimensions.space32),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(WalletDeck)),
      );
      await gesture.moveBy(const Offset(32, 0));
      await tester.pump();
      expect(incoming, findsOneWidget);
      expect(
        find.ancestor(of: first, matching: find.byType(Opacity)),
        findsNothing,
      );
      await gesture.moveBy(const Offset(80, 0));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('Active 1'), findsOneWidget);
      expect(incoming, findsOneWidget);
    },
  );

  testWidgets('wallet chooser searches labels and banks', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() async {
      await createCashWallet(db);
      final bankId = await db.banksDao.addCustomBank(
        name: 'Dana Nusantara',
        type: BankType.bank,
        shortName: 'DN',
      );
      for (final name in ['Daily spending', 'Travel stash']) {
        await db.walletsDao.addWallet(
          name: name,
          type: WalletType.bank,
          currency: 'IDR',
          bankId: bankId,
        );
      }
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(theme: AppTheme.light, home: const WalletPage()),
      ),
    );
    await tester.pumpAndSettle();

    final open = find.byTooltip('Switch wallet');
    final carousel = find.byType(WalletCarousel);
    final searchToggle = find.byTooltip('Search wallets');
    final searchControl = find.byKey(const ValueKey('wallet-chooser-search'));
    final searchSurface = find.descendant(
      of: searchControl,
      matching: find.byType(FormFieldSurface),
    );
    final search = find.descendant(
      of: searchControl,
      matching: find.byType(TextField),
    );
    final searchEditor = find.descendant(
      of: search,
      matching: find.byType(EditableText),
    );
    Finder card(String name) => find.descendant(
      of: carousel,
      matching: find.byWidgetPredicate(
        (widget) => widget is WalletCard && widget.name == name,
      ),
    );
    Future<void> type(String query) async {
      tester.testTextInput.enterText(query);
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(searchEditor).focusNode.hasFocus,
        isTrue,
      );
      expect(tester.testTextInput.isVisible, isTrue);
    }

    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(search, findsNothing);
    expect(
      tester.getSize(searchToggle),
      const Size.square(AppDimensions.touchTarget),
    );
    BorderRadius searchRadius() =>
        tester.widget<FormFieldSurface>(searchSurface).borderRadius;
    expect(searchRadius(), AppDimensions.iconButtonRadius);
    await tester.tap(searchToggle);
    await tester.pump();
    await tester.pump(AppMotion.transition ~/ 2);
    expect(
      searchRadius().topLeft.x,
      inExclusiveRange(
        AppDimensions.iconButtonRadius.topLeft.x,
        AppDimensions.controlRadius.topLeft.x,
      ),
    );
    await tester.pumpAndSettle();
    expect(searchRadius(), AppDimensions.controlRadius);
    expect(
      tester.getTopLeft(search).dy,
      greaterThan(tester.getBottomLeft(card('Cash')).dy),
    );
    expect(find.widgetWithText(FilledButton, 'Save'), findsNothing);
    final searchFocus = tester.widget<EditableText>(searchEditor).focusNode;
    expect(searchFocus.hasFocus, isTrue);
    await type('  TRAVEL  ');
    expect(
      tester.widget<EditableText>(searchEditor).focusNode,
      same(searchFocus),
    );
    expect(card('Travel stash'), findsOneWidget);
    expect(card('Daily spending'), findsNothing);
    expect(card('Cash'), findsNothing);
    expect(find.bySemanticsLabel('1 matching wallet'), findsOneWidget);
    final count = find.descendant(of: search, matching: find.text('1'));
    final countBackground = find
        .ancestor(of: count, matching: find.byType(Container))
        .first;
    final countStyle = tester.widget<Container>(countBackground);
    expect(
      (countStyle.decoration! as BoxDecoration).borderRadius,
      AppDimensions.controlRadius,
    );
    expect(
      tester.getRect(countBackground).height - tester.getRect(count).height,
      AppDimensions.space8,
    );
    expect(
      find.descendant(of: search, matching: find.byIcon(PhosphorIconsBold.x)),
      findsNothing,
    );
    await type('nusantara');
    expect(card('Daily spending'), findsWidgets);
    expect(card('Travel stash'), findsWidgets);
    expect(card('Cash'), findsNothing);
    await type('missing wallet');
    expect(find.text('No matching wallets.'), findsOneWidget);
    expect(find.bySemanticsLabel('0 matching wallets'), findsOneWidget);
    expect(find.text('Swipe a wallet up to reorder'), findsNothing);
    await type('');
    expect(card('Cash'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 470);
    await tester.pumpAndSettle();
    expect(
      tester.widget<EditableText>(searchEditor).focusNode,
      same(searchFocus),
    );
    expect(searchFocus.hasFocus, isTrue);
    await type('DN travel');
    expect(card('Travel stash'), findsOneWidget);
    expect(card('Daily spending'), findsNothing);
    await tester.tapAt(tester.getTopLeft(carousel) + const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(searchFocus.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(tester.widget<TextField>(search).controller!.text, 'DN travel');
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(card('Travel stash'), findsOneWidget);

    final positionIndicator = find.descendant(
      of: find.byKey(const ValueKey('wallet-reorder-position')),
      matching: find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.liveRegion == true,
      ),
    );
    String? currentPosition() =>
        tester.widget<Semantics>(positionIndicator).properties.label;

    Future<void> liftSearchResult() async {
      await tester.drag(card('Travel stash'), const Offset(0, -110));
      await tester.pumpAndSettle();
      expect(search, findsNothing);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(currentPosition(), 'Position 3 of 3');
      expect(card('Cash'), findsWidgets);
      expect(card('Daily spending'), findsWidgets);
    }

    await tester.tap(search);
    await tester.pumpAndSettle();
    expect(searchFocus.hasFocus, isTrue);
    await liftSearchResult();
    await tester.tapAt(tester.getTopLeft(carousel) + const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(search, findsNothing);
    expect(currentPosition(), 'Position 3 of 3');
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(search).controller!.text, 'DN travel');
    expect(card('Daily spending'), findsNothing);

    await liftSearchResult();
    await tester.tap(find.byTooltip('Previous position'));
    await tester.pumpAndSettle();
    expect(currentPosition(), 'Position 2 of 3');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    final order = await tester.runAsync(
      () => db.walletsDao.watchWallets().first,
    );
    expect(order!.map((wallet) => wallet.name), [
      'Cash',
      'Travel stash',
      'Daily spending',
    ]);
    expect(tester.widget<TextField>(search).controller!.text, 'DN travel');
    await tester.tap(card('Travel stash'));
    await tester.pumpAndSettle();
    expect(carousel, findsNothing);
    expect(
      tester.widget<WalletCard>(find.byType(WalletCard).hitTestable()).name,
      'Travel stash',
    );

    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(search, findsNothing);
    await tester.tap(searchToggle);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(search).controller!.text, isEmpty);
    expect(card('Cash'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('wallet previews stack before the carousel unfolds', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() async {
      await createCashWallet(db);
      for (final name in ['Bills', 'Savings', 'Travel']) {
        await db.walletsDao.addWallet(
          name: name,
          type: WalletType.cash,
          currency: 'IDR',
        );
      }
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(theme: AppTheme.light, home: const WalletPage()),
      ),
    );
    await tester.pumpAndSettle();

    final deck = find.byType(WalletDeck);
    final carousel = find.byType(WalletCarousel);
    Finder cardIn(Finder area, String name) => find.descendant(
      of: area,
      matching: find.byWidgetPredicate(
        (widget) => widget is WalletCard && widget.name == name,
      ),
    );

    final nextPreview = cardIn(deck, 'Bills');
    final secondPreview = cardIn(deck, 'Savings');
    final previousCard = cardIn(carousel, 'Travel');
    final movingCard = find.byKey(const ValueKey('moving-wallet-card'));
    Finder movingPreview(int slot, String name) =>
        cardIn(find.byKey(ValueKey(('moving-wallet-preview', slot))), name);
    final leftDeck = movingPreview(-1, 'Savings');
    final leftCarousel = movingPreview(-1, 'Travel');
    final right = movingPreview(1, 'Bills');
    final duration = AppMotion.emphasized + AppMotion.transition;
    final secondTop = tester.getTopLeft(secondPreview).dy;
    expect(secondTop, lessThan(tester.getTopLeft(nextPreview).dy));
    expect(cardIn(deck, 'Travel'), findsNothing);
    await tester.longPress(cardIn(deck, 'Cash'));
    await tester.pump();
    await tester.pump();
    final deckBounds = tester.getRect(movingCard);
    expect(tester.getTopLeft(leftDeck).dy, closeTo(secondTop, 1));
    expect(right, findsOneWidget);
    expect(leftCarousel, findsNothing);

    await tester.pump(duration ~/ 8);
    expect(tester.getTopLeft(leftDeck).dy, greaterThan(secondTop));
    expect(tester.getRect(movingCard), deckBounds);
    expect(leftCarousel, findsNothing);

    await tester.pump(duration ~/ 4);
    expect(leftDeck, findsNothing);
    expect(leftCarousel, findsNothing);
    expect(right, findsNothing);
    final centerBounds = tester.getRect(cardIn(carousel, 'Cash'));
    final travel = (centerBounds.center - deckBounds.center).distance;
    expect(
      (tester.getCenter(movingCard) - deckBounds.center).distance,
      inExclusiveRange(0, travel),
    );

    await tester.pump(duration ~/ 4);
    expect(
      (tester.getCenter(movingCard) - centerBounds.center).distance,
      lessThan(1),
    );
    expect(leftDeck, findsNothing);
    final centerX = centerBounds.center.dx;
    final midwayX = tester.getCenter(leftCarousel).dx;
    expect(midwayX, lessThan(centerX));
    expect(tester.getCenter(right).dx, greaterThan(centerX));
    await tester.pumpAndSettle();
    final leftX = tester.getCenter(previousCard).dx;
    expect(leftX, lessThan(midwayX));
    expect(
      tester.getCenter(cardIn(carousel, 'Bills')).dx,
      greaterThan(centerX),
    );
    expect(cardIn(carousel, 'Savings'), findsNothing);

    await tester.tap(find.byTooltip('Close wallet chooser'));
    await tester.pump();
    await tester.pump();
    await tester.pump(duration ~/ 4);
    expect(tester.getCenter(leftCarousel).dx, inExclusiveRange(leftX, centerX));
    expect(leftDeck, findsNothing);
    await tester.pump(duration ~/ 4);
    expect(leftCarousel, findsNothing);
    expect(right, findsNothing);
    await tester.pump(duration * 0.38);
    expect(leftDeck, findsOneWidget);
    expect(right, findsOneWidget);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(secondPreview).dy, secondTop);
    expect(cardIn(deck, 'Travel'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
    'wallet actions reconcile and archive history, and delete empty wallets',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      late int cash;
      late int reserve;
      await tester.runAsync(() async {
        cash = (await createCashWallet(db)).id;
        final bank = (await db.select(db.banks).get()).first;
        reserve = await db.walletsDao.addWallet(
          name: 'Reserve',
          type: WalletType.bank,
          currency: 'IDR',
          bankId: bank.id,
        );
        await db.transactionsDao.addEntry(
          type: TxType.income,
          walletId: cash,
          amountMinor: 1000,
          occurredAt: DateTime.now(),
        );
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(theme: AppTheme.light, home: const WalletPage()),
        ),
      );
      await tester.pumpAndSettle();
      final card = find.byType(WalletCard).hitTestable();
      final cashIcon = find.descendant(
        of: card,
        matching: find.byType(CategoryEmoji),
      );
      expect(
        tester.widget<CategoryEmoji>(cashIcon).glyph,
        CategoryGlyph.income,
      );
      final tint = tester.widget<WalletCard>(card).gradientTint!;
      final surface = AppTheme.light.colorScheme.surface;
      final gradient = find.descendant(
        of: card,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.decoration is BoxDecoration &&
              (widget.decoration as BoxDecoration).gradient is LinearGradient,
        ),
      );
      final decoration =
          tester.widget<Container>(gradient).decoration! as BoxDecoration;
      final stops = (decoration.gradient! as LinearGradient).colors;
      expect(stops.first, isNot(surface));
      expect(stops.first, isNot(stops.last));
      expect(stops.last, Color.lerp(surface, tint, 0.08));
      Future<void> choose(String label) async {
        await tester.tap(find.widgetWithText(TextButton, label).hitTestable());
        await tester.pumpAndSettle();
      }

      await tester.tap(card);
      await tester.pumpAndSettle();
      await choose('Adjust');
      final keypad = find.byType(NumberPad);
      final reconcile = find.widgetWithText(FilledButton, 'Reconcile');
      expect(keypad, findsOneWidget);
      expect(tester.widget<FilledButton>(reconcile).onPressed, isNull);
      await tester.tap(find.byTooltip('Clear amount'));
      for (final digit in ['3', '5', '0', '0']) {
        await tester.tap(
          find.descendant(of: keypad, matching: find.text(digit)),
        );
        await tester.pumpAndSettle();
      }
      await tester.tap(reconcile);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Expenses'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: card, matching: find.text('Rp 3.500')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('Rp 1.000')),
        findsNothing,
      );
      expect(find.text('Balance reconciled.'), findsOneWidget);
      expect(find.text('Balance adjustment'), findsOneWidget);
      final adjustmentAmount = find.text('+ Rp 2.500');
      expect(adjustmentAmount, findsOneWidget);
      final adjustment = find.descendant(
        of: find.byType(WalletReconciliationRow),
        matching: find.byType(HistoryTile),
      );
      expect(adjustment, findsOneWidget);
      expect(
        tester.getCenter(adjustmentAmount).dy,
        lessThan(tester.getCenter(adjustment).dy),
      );

      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.text('Rp 1.000').hitTestable(), findsWidgets);
      await choose('Delete');
      expect(
        find.text(
          'This wallet has transactions. Archive it to keep its history.',
        ),
        findsOneWidget,
      );
      expect(find.text('Last 7 days'), findsOneWidget);
      await choose('Archive');
      await tester.tap(find.widgetWithText(FilledButton, 'Archive'));
      await tester.pumpAndSettle();
      expect(tester.widget<WalletCard>(card).name, 'Reserve');
      final bankBadge = find.descendant(
        of: card,
        matching: find.byType(WalletIcon),
      );
      expect(tester.widget<WalletIcon>(bankBadge).type, WalletType.bank);
      expect(tester.getSize(bankBadge).width, 40);
      await tester.tap(card);
      await tester.pumpAndSettle();
      await choose('Delete');
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(find.text('No wallets yet.'), findsOneWidget);

      await tester.runAsync(() async {
        expect((await db.walletsDao.getWallet(cash))?.isArchived, isTrue);
        expect(await db.walletsDao.getWallet(reserve), isNull);
        expect(
          (await db.select(db.transactions).get()).single.amountMinor,
          1000,
        );
      });
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'negative fractional adjustment warns and leaves the balance unchanged',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      late int walletId;
      await tester.runAsync(() async {
        final cash = await createCashWallet(db);
        await db.walletsDao.setArchived(cash.id, true);
        walletId = await db.walletsDao.addWallet(
          name: 'Dollars',
          type: WalletType.cash,
          currency: 'USD',
          initialBalanceMinor: 120,
        );
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(theme: AppTheme.light, home: const WalletPage()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(WalletCard).hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Adjust'));
      await tester.pumpAndSettle();

      final keypad = find.byType(NumberPad);
      final dialog = find.byType(AlertDialog);
      final surface = find.descendant(
        of: dialog,
        matching: find.byWidgetPredicate(
          (widget) => widget is Material && widget.type == MaterialType.card,
        ),
      );
      final field = find.descendant(
        of: dialog,
        matching: find.byType(AppField),
      );
      final input = find.descendant(
        of: field,
        matching: find.byType(TextField),
      );
      final reconcile = find.widgetWithText(FilledButton, 'Reconcile');
      expect(dialog, findsOneWidget);
      expect(keypad, findsOneWidget);
      expect(find.descendant(of: dialog, matching: keypad), findsNothing);
      expect(tester.widget<AppField>(field).type, AppFieldType.number);
      expect(tester.widget<TextField>(input).keyboardType, TextInputType.none);
      expect(tester.getBottomLeft(keypad).dy, 740 - AppDimensions.space8);
      expect(
        tester.getBottomLeft(surface).dy,
        lessThan(tester.getTopLeft(keypad).dy),
      );
      await tester.tap(find.byTooltip('Clear amount'));
      await tester.tap(find.byTooltip('Change sign'));
      for (final digit in [',', '2', '5']) {
        await tester.tap(
          find.descendant(of: keypad, matching: find.text(digit)),
        );
        await tester.pumpAndSettle();
      }
      expect(tester.widget<TextField>(input).controller!.text, '-0,25');

      await tester.tap(find.byTooltip('Hide keypad'));
      await tester.pumpAndSettle();
      expect(keypad, findsNothing);
      expect(tester.getCenter(surface).dy, closeTo(370, 1));
      await tester.tap(input);
      await tester.pumpAndSettle();
      expect(keypad, findsOneWidget);
      expect(tester.getCenter(surface).dy, lessThan(370));
      await tester.tap(reconcile);
      await tester.pumpAndSettle();
      expect(find.text('Reconcile balance'), findsNothing);
      expect(find.text('Insufficient funds'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      final wallet = await tester.runAsync(
        () => db.walletsDao.getWallet(walletId),
      );
      expect(wallet?.initialBalanceMinor, 120);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  test('the reconciliation log persists without adding transactions', () async {
    final directory = await Directory.systemTemp.createTemp(
      'uangku-reconcile-',
    );
    final file = File(
      '${directory.path}${Platform.pathSeparator}wallet.sqlite',
    );
    addTearDown(() async {
      if (await file.exists()) await file.delete();
      await directory.delete();
    });

    final db = AppDatabase(NativeDatabase(file));
    late final int walletId;
    try {
      walletId = (await createCashWallet(db)).id;
      await db.transactionsDao.addEntry(
        type: TxType.income,
        walletId: walletId,
        amountMinor: 2000,
        occurredAt: DateTime(2026, 1, 1),
      );
      expect(
        (await db.walletsDao.watchWalletBalance(walletId).first)?.balanceMinor,
        2000,
      );
      expect(await db.walletsDao.watchReconciliations(walletId).first, isEmpty);
      await db.walletsDao.reconcileBalance(walletId, 5000);
      await db.walletsDao.reconcileBalance(walletId, 2000);
      await db.walletsDao.reconcileBalance(walletId, 2000);
    } finally {
      await db.close();
    }

    final reopened = AppDatabase(
      NativeDatabase.createBackgroundConnection(file),
    );
    try {
      expect(await reopened.plansDao.postDueCardPayments(), 0);
      final version = await reopened
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.read<int>('user_version'), reopened.schemaVersion);
      final logs = await reopened.walletsDao
          .watchReconciliations(walletId)
          .first;
      expect(
        logs.map((log) => (log.balanceBeforeMinor, log.balanceAfterMinor)),
        [(5000, 2000), (2000, 5000)],
      );
      expect(
        (await reopened.walletsDao.watchWalletBalance(walletId).first)
            ?.balanceMinor,
        2000,
      );
      expect(
        (await reopened.select(reopened.transactions).getSingle()).amountMinor,
        2000,
      );
    } finally {
      await reopened.close();
    }
  });

  testWidgets(
    'wallet flip, transfer history and editing follow the selected wallet',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final now = DateTime.now();
      late int travel;
      await tester.runAsync(() async {
        final cash = await createCashWallet(db);
        for (var day = 1; day <= 16; day++) {
          await db.transactionsDao.addEntry(
            type: TxType.expense,
            walletId: cash.id,
            amountMinor: day,
            occurredAt: DateTime(now.year, now.month - 1, day),
            note: 'Past expense $day',
          );
        }
        travel = await db.walletsDao.addWallet(
          name: 'Travel',
          type: WalletType.cash,
          currency: 'USD',
          color: '#2255EE',
          initialBalanceMinor: 100,
        );
        await db.transactionsDao.addEntry(
          type: TxType.income,
          walletId: travel,
          amountMinor: 1000,
          occurredAt: now,
          note: 'Pay',
        );
        await db.transactionsDao.addEntry(
          type: TxType.income,
          walletId: travel,
          amountMinor: 200,
          occurredAt: DateTime(now.year, now.month, now.day - 1),
          note: 'Extra pay',
        );
        await db.transactionsDao.addEntry(
          type: TxType.income,
          walletId: travel,
          amountMinor: 34,
          occurredAt: DateTime(now.year, now.month, now.day - 6),
          note: 'Earlier pay',
        );
        await db.walletsDao.addWallet(
          name: 'Savings',
          type: WalletType.cash,
          currency: 'IDR',
          color: '#668833',
          initialBalanceMinor: 400,
        );
        await db.transactionsDao.addEntry(
          type: TxType.expense,
          walletId: travel,
          amountMinor: 200,
          occurredAt: now,
          note: 'Lunch',
        );
        await db.transactionsDao.addEntry(
          type: TxType.expense,
          walletId: travel,
          amountMinor: 100,
          occurredAt: DateTime(now.year, now.month, now.day - 7),
          note: 'Earlier expense',
        );
        await db.transactionsDao.addEntry(
          type: TxType.income,
          walletId: travel,
          amountMinor: 400,
          occurredAt: DateTime(now.year, now.month, now.day - 20),
        );
        await db.transactionsDao.addEntry(
          type: TxType.expense,
          walletId: travel,
          amountMinor: 400,
          occurredAt: DateTime(now.year, now.month, now.day - 45),
        );
        await db.transactionsDao.addTransfer(
          fromWalletId: cash.id,
          toWalletId: travel,
          amountMinor: 80000,
          toAmountMinor: 500,
          feeMinor: 2000,
          occurredAt: now,
          note: 'Trip money',
        );
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: AppTheme.light.copyWith(platform: TargetPlatform.iOS),
            home: const WalletPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('- Rp 82.000'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('- Rp 82.000')).style?.color,
        ExtraColors.light.error.foreground,
      );
      expect(find.text('Lunch'), findsNothing);
      final transferTitle = find.text('Cash to Travel');
      expect(transferTitle, findsOneWidget);
      expect(find.text('Trip money'), findsOneWidget);
      await tester.tap(transferTitle);
      await tester.pumpAndSettle();
      final preview = find.byType(Dialog);
      for (final value in ['Rp 80.000', r'$ 5,00', 'Rp 2.000']) {
        expect(
          find.descendant(of: preview, matching: find.text(value)),
          findsWidgets,
        );
      }
      expect(find.byTooltip('Add bookmark'), findsNothing);
      expect(find.byTooltip('Remove bookmark'), findsNothing);
      final done = find.text('Done');
      final contentDivider = find.descendant(
        of: preview,
        matching: find.byType(Divider),
      );
      expect(
        tester.getTopRight(done).dx,
        closeTo(tester.getTopRight(contentDivider).dx, 0.5),
      );
      final dialogSurface = find
          .descendant(of: preview, matching: find.byType(Material))
          .first;
      final surface = tester.getRect(dialogSurface);
      expect(
        surface.right - tester.getRect(contentDivider).right,
        AppDimensions.space24,
      );
      expect(
        surface.bottom -
            tester.getRect(find.widgetWithText(TextButton, 'Done')).bottom,
        AppDimensions.space16,
      );
      await tester.tap(done);
      await tester.pumpAndSettle();
      final list = tester.state<ScrollableState>(find.byType(Scrollable).first);
      await tester.drag(transferTitle, const Offset(0, -96));
      await tester.pumpAndSettle();
      expect(list.position.pixels, greaterThan(0));
      list.position.jumpTo(0);
      await tester.pumpAndSettle();
      final allCards = find.byType(WalletCard);
      final card = allCards.hitTestable();
      expect(
        tester.widget<AppBar>(find.byType(AppBar)).backgroundColor,
        AppTheme.light.scaffoldBackgroundColor,
      );
      final cardBounds = tester.getRect(card);
      final switchWallet = find.byTooltip('Switch wallet');
      expect(switchWallet, findsOneWidget);
      expect(tester.getBottomLeft(switchWallet).dy, lessThan(cardBounds.top));
      expect(allCards, findsNWidgets(3));
      expect(tester.widget<WalletCard>(card).name, 'Cash');
      final previous = find.widgetWithText(WalletCard, 'Savings');
      final activeSize = tester.getSize(card);
      final historyTopBeforeSwipe = tester.getTopLeft(find.text('History')).dy;
      expect(tester.getSize(previous), activeSize);
      final previewEye = find.descendant(
        of: previous,
        matching: find.byTooltip('Hide balance'),
      );
      expect(previewEye, findsOneWidget);
      expect(previewEye.hitTestable(), findsNothing);
      expect(
        tester.getTopLeft(previous).dy,
        lessThan(tester.getTopLeft(card).dy),
      );
      await tester.tap(card);
      await tester.pumpAndSettle();
      final activityPeriod = find.byTooltip('Activity period').hitTestable();
      expect(activityPeriod, findsOneWidget);
      final walletDeck = find.byType(WalletDeck);
      final outgoingIndex = tester.widget<WalletDeck>(walletDeck).selectedIndex;
      await tester.dragFrom(cardBounds.center, const Offset(-110, 0));
      await tester.pump();
      const frame = Duration(milliseconds: 16);
      for (
        var time = Duration.zero;
        time < AppMotion.fast + frame * 2 &&
            tester.widget<WalletDeck>(walletDeck).selectedIndex ==
                outgoingIndex;
        time += frame
      ) {
        await tester.pump(frame);
      }
      expect(
        tester.widget<WalletDeck>(walletDeck).selectedIndex,
        isNot(outgoingIndex),
      );
      expect(activityPeriod, findsNothing);
      expect(tester.widget<WalletCard>(card).name, 'Savings');
      expect(
        tester.getRect(card),
        rectMoreOrLessEquals(cardBounds, epsilon: 0.05),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<WalletCard>(card).name, 'Savings');
      expect(tester.getSize(card), activeSize);
      expect(tester.getTopLeft(find.text('History')).dy, historyTopBeforeSwipe);
      await tester.drag(card, const Offset(110, 0));
      await tester.pumpAndSettle();
      expect(tester.widget<WalletCard>(card).name, 'Cash');
      await tester.drag(card, const Offset(110, 0));
      await tester.pumpAndSettle();
      expect(find.text(r'$ 15,34'), findsOneWidget);
      expect(find.text(r'+ $ 5,00'), findsOneWidget);
      expect(transferTitle, findsOneWidget);
      expect(
        tester.widget<Text>(find.text(r'+ $ 5,00')).style?.color,
        ExtraColors.light.success.foreground,
      );
      expect(find.text('Lunch'), findsOneWidget);
      expect(
        tester.widget<WalletCard>(card).gradientTint,
        const Color(0xFF2255EE),
      );
      final start = tester.getTopLeft(card);
      await tester.drag(card, const Offset(-110, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        tester.getTopLeft(find.widgetWithText(WalletCard, 'Travel')),
        isNot(start),
      );
      final stage = tester.getRect(find.byType(WalletDeck));
      for (final element in allCards.evaluate()) {
        final box = element.renderObject! as RenderBox;
        expect(box.size, activeSize);
        for (final point in [
          Offset.zero,
          box.size.topRight(Offset.zero),
          box.size.bottomLeft(Offset.zero),
          box.size.bottomRight(Offset.zero),
        ]) {
          expect(stage.contains(box.localToGlobal(point)), isTrue);
        }
      }
      await tester.pumpAndSettle();
      expect(tester.widget<WalletCard>(card).name, 'Cash');
      expect(find.text('Lunch'), findsNothing);
      await tester.drag(card, const Offset(0, 110));
      await tester.pumpAndSettle();
      expect(tester.widget<WalletCard>(card).name, 'Travel');
      await tester.drag(card, const Offset(0, -110));
      await tester.pumpAndSettle();
      expect(tester.widget<WalletCard>(card).name, 'Cash');
      await tester.drag(card, const Offset(110, 0));
      await tester.pumpAndSettle();
      expect(tester.widget<WalletCard>(card).name, 'Travel');
      expect(find.text('Lunch'), findsOneWidget);
      expect(find.text('Income this month'), findsNothing);
      expect(find.text('Expenses this month'), findsNothing);
      expect(find.byTooltip('Activity period').hitTestable(), findsNothing);
      expect(
        tester.getSize(card).height,
        greaterThanOrEqualTo(WalletCardSurface.activityHeight),
      );

      Finder frontText(String text) =>
          find.descendant(of: card, matching: find.text(text));
      final balance = frontText(r'$ 15,34');
      final hideBalance = find.byTooltip('Hide balance').hitTestable();
      expect(
        tester.getCenter(balance).dy,
        greaterThan(tester.getCenter(card).dy),
      );
      expect(
        tester.getCenter(hideBalance).dx,
        greaterThan(tester.getCenter(balance).dx),
      );
      await tester.tap(hideBalance);
      await tester.pumpAndSettle();
      expect(balance, findsNothing);
      expect(frontText('••••••'), findsOneWidget);
      expect(tester.widget<WalletCard>(card).name, 'Travel');

      final history = find.text('History');
      final historyTop = tester.getTopLeft(history).dy;
      double listTop() => MatrixUtils.transformPoint(
        tester.renderObject(find.byType(WalletHistory)).getTransformTo(null),
        Offset.zero,
      ).dy;
      void expectHistorySlide(double headingStart, double listStart) {
        final travel = tester.getTopLeft(history).dy - headingStart;
        expect(travel, greaterThan(0));
        expect(listTop() - listStart, closeTo(travel, 1));
      }

      final carousel = find.byType(WalletCarousel);
      Finder inCarousel(Finder finder) =>
          find.descendant(of: carousel, matching: finder);
      Finder walletCardNamed(String name) => find.byWidgetPredicate(
        (widget) => widget is WalletCard && widget.name == name,
      );
      Finder deckPreview(String name) => find.descendant(
        of: find.byType(WalletDeck),
        matching: walletCardNamed(name),
      );
      Finder movingPreview(int slot) => find.descendant(
        of: find.byKey(ValueKey(('moving-wallet-preview', slot))),
        matching: find.byType(WalletCard),
      );
      final rightPreview = movingPreview(1);
      final leftPreview = movingPreview(-1);
      final search = find.byKey(const ValueKey('wallet-chooser-search'));
      final chooserDuration = AppMotion.emphasized + AppMotion.transition;
      Future<void> openCarousel() async {
        final rightStart = tester.getCenter(deckPreview('Savings'));
        final leftStart = tester.getCenter(deckPreview('Cash'));
        final listStart = listTop();
        await tester.tap(switchWallet);
        await tester.pump();
        await tester.pump();
        expect(tester.widget<WalletCard>(rightPreview).name, 'Savings');
        expect(tester.widget<WalletCard>(leftPreview).name, 'Cash');
        expect(
          (tester.getCenter(rightPreview) - rightStart).distance,
          lessThan(1),
        );
        expect(
          (tester.getCenter(leftPreview) - leftStart).distance,
          lessThan(1),
        );
        await tester.pump(chooserDuration ~/ 4);
        expectHistorySlide(historyTop, listStart);
        await tester.pump(chooserDuration * 0.55);
        expect(tester.getCenter(rightPreview).dx, greaterThan(rightStart.dx));
        expect(tester.getCenter(leftPreview).dx, lessThan(leftStart.dx));
        await tester.pumpAndSettle();
        expect(rightPreview, findsNothing);
        expect(leftPreview, findsNothing);
        expect(find.byType(BottomSheet), findsNothing);
        expect(carousel, findsOneWidget);
        expect(search, findsOneWidget);
        expect(
          inCarousel(find.widgetWithText(FilledButton, 'Save')),
          findsNothing,
        );
        expect(history, findsNothing);
        expect(switchWallet, findsNothing);
        expect(find.widgetWithText(AppBar, 'Wallet'), findsOneWidget);
      }

      await openCarousel();
      Finder carouselCard(String name) => inCarousel(walletCardNamed(name));
      final center = tester.getCenter(carousel).dx;
      void expectCentered(String name) =>
          expect(tester.getCenter(carouselCard(name)).dx, closeTo(center, 1));

      expectCentered('Travel');
      final centeredCard = tester.getRect(carouselCard('Travel'));
      expect(centeredCard.height, closeTo(208, 0.05));
      final previousCaret = tester.getCenter(find.byTooltip('Previous wallet'));
      final nextCaret = tester.getCenter(find.byTooltip('Next wallet'));
      expect(previousCaret.dx, lessThan(centeredCard.left));
      expect(nextCaret.dx, greaterThan(centeredCard.right));
      expect(previousCaret.dy, closeTo(centeredCard.center.dy, 1));
      expect(nextCaret.dy, closeTo(centeredCard.center.dy, 1));
      expect(tester.getCenter(carouselCard('Cash')).dx, lessThan(center));
      expect(tester.getCenter(carouselCard('Savings')).dx, greaterThan(center));
      expect(inCarousel(find.text('••••••')), findsNWidgets(3));

      await tester.tap(find.byTooltip('Next wallet'));
      await tester.pumpAndSettle();
      expectCentered('Savings');
      await tester.tap(find.byTooltip('Next wallet'));
      await tester.pumpAndSettle();
      expectCentered('Cash');
      await tester.fling(carouselCard('Cash'), const Offset(150, 0), 600);
      await tester.pumpAndSettle();
      expectCentered('Savings');
      await tester.tap(find.byTooltip('Previous wallet'));
      await tester.pumpAndSettle();
      expectCentered('Travel');

      final rightEnd = tester.getTopRight(carouselCard('Savings'));
      final leftEnd = tester.getTopLeft(carouselCard('Cash'));
      await tester.tap(find.byTooltip('Close wallet chooser'));
      await tester.pump();
      await tester.pump();
      expect(
        (tester.getTopRight(rightPreview) - rightEnd).distance,
        lessThan(1),
      );
      expect((tester.getTopLeft(leftPreview) - leftEnd).distance, lessThan(1));
      await tester.pump(chooserDuration ~/ 4);
      expect(tester.getTopRight(rightPreview).dx, lessThan(rightEnd.dx));
      expect(tester.getTopLeft(leftPreview).dx, greaterThan(leftEnd.dx));
      await tester.pumpAndSettle();
      expect(rightPreview, findsNothing);
      expect(leftPreview, findsNothing);
      expect(tester.widget<WalletCard>(card).name, 'Travel');
      expect(tester.getTopLeft(history).dy, historyTop);

      await tester.drag(history, const Offset(0, 150));
      await tester.pumpAndSettle();
      expect(carousel, findsNothing);
      final holdHistoryTop = tester.getTopLeft(history).dy;
      final holdListTop = listTop();
      await tester.longPress(card);
      await tester.pump();
      await tester.pump();
      await tester.pump(chooserDuration ~/ 4);
      expectHistorySlide(holdHistoryTop, holdListTop);
      await tester.pumpAndSettle();
      expect(carousel, findsOneWidget);
      await tester.tap(find.byTooltip('Next wallet'));
      await tester.pumpAndSettle();
      expectCentered('Savings');
      await tester.tap(carouselCard('Savings'));
      await tester.pumpAndSettle();
      expect(tester.widget<WalletCard>(card).name, 'Savings');
      expect(find.text('Lunch'), findsNothing);
      expect(frontText('••••••'), findsOneWidget);
      expect(carousel, findsNothing);

      await tester.tap(switchWallet);
      await tester.pumpAndSettle();
      expect(carousel, findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expectCentered('Savings');
      await tester.tap(find.byTooltip('Previous wallet'));
      await tester.pumpAndSettle();
      await tester.tap(carouselCard('Travel'));
      await tester.pumpAndSettle();
      expect(tester.widget<WalletCard>(card).name, 'Travel');
      expect(find.text('Lunch'), findsOneWidget);
      await tester.tap(find.byTooltip('Show balance').hitTestable());
      await tester.pumpAndSettle();
      expect(balance, findsOneWidget);

      final summary = find.byType(WalletDeck);
      final deckBounds = tester.getRect(summary);
      final frontSize = tester.getSize(card);
      final frontSurface = find.descendant(
        of: card,
        matching: find.byType(WalletCardSurface),
      );
      final frontTint = tester.widget<WalletCardSurface>(frontSurface).tint;
      await tester.tap(card);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.getRect(summary), deckBounds);
      await tester.pumpAndSettle();
      expect(tester.getRect(summary), deckBounds);
      final periodControl = find.byTooltip('Activity period');
      expect(periodControl, findsOneWidget);
      final back = find.ancestor(
        of: periodControl,
        matching: find.byType(WalletCardSurface),
      );
      expect(tester.getSize(back), frontSize);
      expect(tester.widget<WalletCardSurface>(back).tint, frontTint);
      final periodButton = find.descendant(
        of: periodControl,
        matching: find.byType(TextButton),
      );
      final periodLabel = find.descendant(
        of: periodButton,
        matching: find.text('Last 7 days'),
      );
      final periodCaret = find.descendant(
        of: periodButton,
        matching: find.byIcon(PhosphorIconsBold.caretDown),
      );
      expect(
        tester.getRect(periodLabel).right,
        lessThan(tester.getRect(periodCaret).left),
      );
      final divider = find.descendant(of: back, matching: find.byType(Divider));
      final dividerBounds = tester.getRect(divider);
      final backBounds = tester.getRect(back);
      expect(
        tester.getRect(periodButton).right,
        greaterThan(backBounds.right - AppDimensions.touchTarget),
      );
      expect(
        tester.getRect(periodButton).bottom,
        lessThan(tester.getRect(divider).top),
      );
      expect(
        dividerBounds.left - backBounds.left,
        closeTo(AppDimensions.space16, 0.05),
      );
      expect(
        backBounds.right - dividerBounds.right,
        closeTo(AppDimensions.space16, 0.05),
      );
      final incomeTotal = find.descendant(
        of: back,
        matching: find.text(r'$ 12,34'),
      );
      expect(
        dividerBounds.top - tester.getRect(incomeTotal).bottom,
        greaterThanOrEqualTo(AppDimensions.space8 - 0.05),
      );
      final editAction = find.widgetWithText(TextButton, 'Edit').hitTestable();
      expect(
        tester.getRect(editAction).top - dividerBounds.bottom,
        closeTo(AppDimensions.space8, 0.05),
      );
      expect(
        find.descendant(of: summary, matching: find.text(r'$ 12,34')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: summary, matching: find.text(r'$ 2,00')),
        findsOneWidget,
      );
      expect(find.text('Last 7 days').hitTestable(), findsOneWidget);
      final charts = find.byType(WalletActivityChart);
      expect(charts, findsNWidgets(2));
      expect(
        tester.getRect(charts.first).right,
        lessThan(tester.getRect(charts.last).left),
      );
      expect(tester.widget<WalletActivityChart>(charts.first).values, [
        34,
        0,
        0,
        0,
        0,
        200,
        1000,
      ]);
      expect(tester.widget<WalletActivityChart>(charts.last).values, [
        0,
        0,
        0,
        0,
        0,
        0,
        200,
      ]);
      expect(tester.widget<WalletActivityChart>(charts.first).bars, [
        34,
        0,
        0,
        200,
        1000,
      ]);
      expect(tester.widget<WalletActivityChart>(charts.last).bars, [
        0,
        0,
        0,
        0,
        200,
      ]);
      expect(
        tester.widget<WalletActivityChart>(charts.first).color,
        ExtraColors.light.mint.foreground,
      );
      expect(
        tester.widget<WalletActivityChart>(charts.last).color,
        ExtraColors.light.rose.foreground,
      );
      const periodOptions = ['Last 7 days', 'Last 30 days', 'This month'];
      var currentPeriod = periodOptions.first;
      Finder periodRow(String label) => find
          .descendant(
            of: find.byKey(const ValueKey('wallet-period-list')),
            matching: find.widgetWithText(TextButton, label),
          )
          .hitTestable();

      Future<void> selectPeriod(String label, {VoidCallback? during}) async {
        await tester.tap(
          find.descendant(
            of: periodControl,
            matching: find.text(currentPeriod),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Expenses').hitTestable(), findsNothing);
        expect(find.text('Last 90 days'), findsNothing);
        expect(
          find.widgetWithText(TextButton, 'Delete').hitTestable(),
          findsNothing,
        );
        expect(tester.getRect(summary), deckBounds);
        final openBack = find.ancestor(
          of: find.byTooltip('Close activity periods'),
          matching: find.byType(WalletCardSurface),
        );
        expect(
          tester.getRect(openBack),
          rectMoreOrLessEquals(backBounds, epsilon: 0.001),
        );
        for (final option in periodOptions) {
          final row = periodRow(option);
          expect(row, findsOneWidget);
          final bounds = tester.getRect(row);
          expect(bounds.top, greaterThan(backBounds.top));
          expect(bounds.bottom, lessThan(backBounds.bottom));
          expect(bounds.left, greaterThan(backBounds.left));
          expect(bounds.right, lessThan(backBounds.right));
          final check = find.descendant(
            of: row,
            matching: find.byIcon(PhosphorIconsBold.check),
          );
          expect(
            check,
            option == currentPeriod ? findsOneWidget : findsNothing,
          );
          if (option == currentPeriod) {
            expect(tester.getCenter(check).dx, greaterThan(bounds.center.dx));
          }
          final button = tester.widget<TextButton>(row);
          expect(
            button.style?.backgroundColor?.resolve({}),
            Colors.transparent,
          );
        }
        await tester.tap(periodRow(label));
        await tester.pump();
        await tester.pump(AppMotion.transition ~/ 2);
        during?.call();
        await tester.pumpAndSettle();
        currentPeriod = label;
        expect(find.text(label).hitTestable(), findsOneWidget);
        expect(tester.getRect(summary), deckBounds);
      }

      final incomeChart = charts.first;
      final expenseChart = charts.last;
      int chartTotal(Finder chart) => tester
          .widget<WalletActivityChart>(chart)
          .values
          .fold(0, (total, value) => total + value);

      final shiftingBar = find
          .descendant(of: incomeChart, matching: find.byType(AnimatedContainer))
          .at(3);
      final weeklyHeight = tester.getSize(shiftingBar).height;
      late double midHeight;
      await selectPeriod(
        'Last 30 days',
        during: () {
          midHeight = tester.getSize(shiftingBar).height;
        },
      );
      final monthlyHeight = tester.getSize(shiftingBar).height;
      expect(midHeight, inExclusiveRange(monthlyHeight, weeklyHeight));
      expect(tester.widget<WalletActivityChart>(incomeChart).values.length, 30);
      expect(chartTotal(incomeChart), 1634);
      expect(chartTotal(expenseChart), 300);
      expect(
        find.descendant(of: summary, matching: find.text(r'$ 3,00')),
        findsOneWidget,
      );

      await selectPeriod('This month');
      expect(
        tester.widget<WalletActivityChart>(incomeChart).values.length,
        now.day,
      );
      await tester.tap(find.text('Expenses'));
      await tester.pumpAndSettle();
      expect(card, findsOneWidget);
      expect(find.byTooltip('Activity period').hitTestable(), findsNothing);
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.text('This month').hitTestable(), findsOneWidget);

      for (final label in ['Edit', 'Adjust', 'Archive', 'Delete']) {
        final action = find.widgetWithText(TextButton, label).hitTestable();
        expect(action, findsOneWidget);
        expect(
          tester.getTopLeft(action).dy,
          greaterThan(tester.getBottomLeft(find.text('Expenses')).dy),
        );
      }
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Edit wallet'), findsOneWidget);
      final name = find.descendant(
        of: find.byKey(const ValueKey('wallet-name')),
        matching: find.byType(TextField),
      );
      await tester.enterText(name, 'Cash');
      await tester.pumpAndSettle();
      final save = find.widgetWithText(FilledButton, 'Save Wallet');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.enterText(name, 'Holiday');
      await tester.tap(find.text('Wallet color *'));
      await tester.pumpAndSettle();
      final hex = find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(TextField),
          )
          .first;
      await tester.enterText(hex, 'AA3377');
      await tester.ensureVisible(find.text('Apply'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Expenses'));
      await tester.pumpAndSettle();
      expect(frontText('Holiday'), findsOneWidget);
      expect(find.widgetWithText(InitialBalanceRow, 'Holiday'), findsOneWidget);
      expect(
        tester.widget<WalletCard>(card).gradientTint,
        const Color(0xFFAA3377),
      );
      final saved = await tester.runAsync(
        () => db.walletsDao.getWallet(travel),
      );
      expect(saved!.name, 'Holiday');
      expect(saved.color, '#AA3377');
      expect(saved.initialBalanceMinor, 100);
      expect(saved.currency, 'USD');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets('wallet history groups local days and filters transfers', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final cash = (await tester.runAsync(() async {
      final cash = await createCashWallet(db);
      final bank = await db.walletsDao.addWallet(
        name: 'Bank',
        type: WalletType.cash,
        currency: cash.currency,
        initialBalanceMinor: 100000,
      );
      await db.transactionsDao.addTransfer(
        fromWalletId: bank,
        toWalletId: cash.id,
        amountMinor: 900,
        occurredAt: DateTime(2026, 12, 19, 14, 20),
      );
      await db.transactionsDao.addEntry(
        type: TxType.expense,
        walletId: cash.id,
        note: 'Lunch',
        amountMinor: 9000,
        occurredAt: DateTime(2026, 12, 19, 11, 5),
      );
      await db.transactionsDao.addTransfer(
        fromWalletId: cash.id,
        toWalletId: bank,
        amountMinor: 1000,
        occurredAt: DateTime(2026, 12, 18, 23, 59),
      );
      return cash;
    }))!;
    var today = DateTime(2026, 12, 19);
    var clock = AppTimeFormat.hour24;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          localDayProvider.overrideWith((ref) => today),
          timeFormatProvider.overrideWith((ref) => clock),
        ],
        child: MaterialApp(theme: AppTheme.dark, home: const WalletPage()),
      ),
    );
    await tester.pumpAndSettle();

    final recent = find.text('Today');
    final earlier = find.text('Yesterday');
    final incoming = find.text('Bank to Cash');
    final outgoing = find.text('Cash to Bank');
    final lunch = find.text('Lunch');
    expect(recent, findsOneWidget);
    expect(earlier, findsOneWidget);
    for (final (title, time, amount) in [
      ('Bank to Cash', '14:20', '+ Rp 900'),
      ('Cash to Bank', '23:59', '- Rp 1.000'),
      ('Lunch', '11:05', '- Rp 9.000'),
    ]) {
      final row = find.widgetWithText(WalletHistoryRow, title);
      final transfer = title != 'Lunch';
      final detail = find.descendant(
        of: row,
        matching: find.text(transfer ? 'Transfer' : 'Expense'),
      );
      final timeText = find.descendant(of: row, matching: find.text(time));
      final icon = find.descendant(
        of: row,
        matching: find.byType(TransactionIcon),
      );
      final price = find.descendant(of: row, matching: find.text(amount));
      final label = find.descendant(of: row, matching: find.text(title));
      expect(tester.getRect(icon).right, lessThan(tester.getRect(label).left));
      expect(tester.getRect(label).right, lessThan(tester.getRect(price).left));
      expect(
        tester.getRect(timeText).top,
        greaterThanOrEqualTo(tester.getRect(price).bottom - 0.1),
      );
      expect(
        tester.getRect(timeText).right,
        closeTo(tester.getRect(price).right, 0.1),
      );
      expect(tester.widget<Text>(label).maxLines, 1);
      expect(tester.widget<Text>(label).overflow, TextOverflow.ellipsis);
      expect(
        tester.widget<Text>(timeText).style,
        DefaultTextStyle.of(tester.element(detail)).style,
      );
      final down = find.descendant(
        of: icon,
        matching: find.byIcon(PhosphorIconsBold.arrowDownLeft),
      );
      final up = find.descendant(
        of: icon,
        matching: find.byIcon(PhosphorIconsBold.arrowUpRight),
      );
      expect(down, transfer ? findsOneWidget : findsNothing);
      expect(
        IconTheme.of(tester.element(up)).color,
        AppTheme.dark.colorScheme.onSurface,
      );
      if (transfer) {
        final center = tester.getCenter(icon);
        expect(tester.getCenter(up).dy, lessThan(center.dy));
        expect(tester.getCenter(down).dy, greaterThan(center.dy));
        expect(
          find.descendant(of: icon, matching: find.byType(Icon)),
          findsNWidgets(2),
        );
        expect(
          find.descendant(of: icon, matching: find.byType(CategorySymbol)),
          findsNothing,
        );
      }
      expect(
        find.descendant(of: row, matching: find.text(amount)),
        findsOneWidget,
      );
    }
    expect(tester.getCenter(incoming).dy, lessThan(tester.getCenter(lunch).dy));
    final card = find.ancestor(
      of: incoming,
      matching: find.byType(RaisedSurface),
    );
    expect(find.descendant(of: card, matching: lunch), findsOneWidget);
    expect(find.descendant(of: card, matching: outgoing), findsNothing);
    expect(
      find.descendant(of: card, matching: find.byType(Divider)),
      findsOneWidget,
    );

    await tester.tap(find.text('Money in'));
    await tester.pumpAndSettle();
    expect(incoming, findsOneWidget);
    expect(earlier, findsNothing);
    expect(lunch, findsNothing);
    expect(outgoing, findsNothing);
    await tester.tap(find.text('Money out'));
    await tester.pumpAndSettle();
    expect(incoming, findsNothing);
    expect(lunch, findsOneWidget);
    expect(outgoing, findsOneWidget);
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(incoming, findsOneWidget);
    expect(outgoing, findsOneWidget);
    await tester.tap(find.text('See all'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<ChartHistory>(find.byType(ChartHistory)).filter.walletId,
      cash.id,
    );
    expect(find.text('+ Rp 900'), findsOneWidget);
    expect(find.text('- Rp 1.000'), findsOneWidget);
    expect(recent, findsOneWidget);
    expect(earlier, findsOneWidget);
    expect(find.text('14:20'), findsOneWidget);
    expect(card, findsOneWidget);
    expect(find.descendant(of: card, matching: lunch), findsOneWidget);
    expect(find.descendant(of: card, matching: outgoing), findsNothing);
    expect(
      find.descendant(of: card, matching: find.byType(Divider)),
      findsOneWidget,
    );
    expect(find.text('Transfer'), findsNWidgets(2));
    final colors = AppTheme.dark.extension<ExtraColors>()!;
    for (final (amount, color) in [
      ('+ Rp 900', colors.success.foreground),
      ('- Rp 1.000', colors.error.foreground),
    ]) {
      expect(tester.widget<Text>(find.text(amount)).style?.color, color);
    }
    today = DateTime(2026, 12, 20);
    ProviderScope.containerOf(
      tester.element(find.byType(ChartHistory)),
      listen: false,
    ).invalidate(localDayProvider);
    await tester.pumpAndSettle();
    expect(recent, findsNothing);
    expect(earlier, findsOneWidget);
    expect(find.text('Fri, 18 Dec 2026'), findsOneWidget);
    clock = AppTimeFormat.hour12;
    ProviderScope.containerOf(
      tester.element(find.byType(ChartHistory)),
      listen: false,
    ).invalidate(timeFormatProvider);
    await tester.pumpAndSettle();
    expect(find.text('2:20 PM'), findsOneWidget);
    expect(find.text('11:59 PM'), findsOneWidget);
    expect(find.text('11:05 AM'), findsOneWidget);
    await tester.tap(find.text('+ Rp 900'));
    await tester.pumpAndSettle();
    final preview = find.byType(Dialog);
    expect(find.text('Dec 19, 2026 2:20 PM'), findsOneWidget);
    expect(
      find.descendant(of: preview, matching: find.text('+ Rp 900')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: preview,
        matching: find.byIcon(PhosphorIconsBold.arrowDownLeft),
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
    'history uses category badges and supports both swipe directions',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      late int expense;
      await tester.runAsync(() async {
        final cash = await createCashWallet(db);
        await db.walletsDao.reconcileBalance(cash.id, 30000);
        final category = await db.categoriesDao.createUserCategory(
          name: 'Cafe visits',
          type: CategoryType.expense,
          glyph: CategoryGlyph.coffee,
        );
        expense = await db.transactionsDao.addEntry(
          type: TxType.expense,
          walletId: cash.id,
          amountMinor: 12500,
          occurredAt: DateTime(2026, 3, 15, 12, 14, 50),
          categoryId: category.category.id,
          note: '   ',
          description: 'With a friend',
        );
      });
      final screen = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: screen,
          child: ProviderScope(
            overrides: [appDatabaseProvider.overrideWithValue(db)],
            child: MaterialApp(
              theme: AppTheme.light,
              darkTheme: AppTheme.dark,
              home: const WalletPage(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final row = find.widgetWithText(WalletHistoryRow, 'Cafe visits');
      expect(
        find.descendant(of: row, matching: find.text('Cash')),
        findsOneWidget,
      );
      final badge = find.descendant(
        of: row,
        matching: find.byType(CategorySymbol),
      );
      Future<void> checkBadgeGap(Finder parent) async {
        final icon = tester.getRect(
          find.descendant(of: parent, matching: find.byType(TransactionIcon)),
        );
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(screen),
        );
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          try {
            final pixels = (await image.toByteData())!;
            int pixel(double x, double y) {
              final col = ((icon.left + x * icon.width) * 2).floor();
              final line = ((icon.top + y * icon.height) * 2).floor();
              return pixels.getUint32((line * image.width + col) * 4);
            }

            // Compare the gap left of the badge with the exposed background.
            final background = pixel(0.05, 0.05);
            expect(pixel(0.6, 0.825), background);
            expect(pixel(0.5, 0.825), isNot(background));
          } finally {
            image.dispose();
          }
        });
      }

      final dispatcher = tester.binding.platformDispatcher;
      addTearDown(dispatcher.clearPlatformBrightnessTestValue);
      for (final brightness in [Brightness.light, Brightness.dark]) {
        dispatcher.platformBrightnessTestValue = brightness;
        await tester.pumpAndSettle();
        final colors = Theme.of(tester.element(badge)).colorScheme;
        expect(colors.brightness, brightness);
        await checkBadgeGap(row);
      }
      final amount = find.descendant(
        of: row,
        matching: find.text('- Rp 12.500'),
      );
      expect(find.widgetWithText(WalletCard, 'Rp 17.500'), findsOneWidget);
      final bounds = tester.getRect(row);
      expect(bounds.left, AppDimensions.space16);
      expect(bounds.right, 360 - AppDimensions.space16);
      final arrow = find.descendant(
        of: row,
        matching: find.byIcon(PhosphorIconsBold.arrowUpRight),
      );
      expect(
        tester.getCenter(badge).dx,
        greaterThan(tester.getCenter(arrow).dx),
      );
      expect(
        tester.getCenter(badge).dy,
        greaterThan(tester.getCenter(arrow).dy),
      );
      expect(bounds.right - tester.getTopRight(amount).dx, 16);
      expect(
        tester
            .widget<CategoryEmoji>(
              find.descendant(of: badge, matching: find.byType(CategoryEmoji)),
            )
            .glyph,
        CategoryGlyph.coffee,
      );

      await tester.tap(row);
      await tester.pumpAndSettle();
      final preview = find.byType(Dialog);
      await checkBadgeGap(preview);
      dispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpAndSettle();
      await checkBadgeGap(preview);
      expect(
        tester
            .widgetList<CategoryEmoji>(
              find.descendant(
                of: preview,
                matching: find.byType(CategoryEmoji),
              ),
            )
            .map((icon) => icon.glyph),
        [CategoryGlyph.coffee, CategoryGlyph.income],
      );
      final previewHeading = find.descendant(
        of: preview,
        matching: find.text('Transaction details'),
      );
      expect(previewHeading, findsOneWidget);
      for (final value in [
        'Cafe visits',
        'Expense',
        'Cash',
        'With a friend',
        '- Rp 12.500',
      ]) {
        expect(
          find.descendant(of: preview, matching: find.text(value)),
          findsWidgets,
        );
      }
      final addBookmark = find.byTooltip('Add bookmark');
      expect(
        tester.getCenter(addBookmark).dx,
        greaterThan(tester.getCenter(previewHeading).dx),
      );
      await tester.tap(addBookmark);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: preview, matching: find.text('Bookmark saved.')),
        findsNothing,
      );
      final removeBookmark = find.byTooltip('Remove bookmark');
      expect(removeBookmark, findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Done'));
      await tester.pumpAndSettle();
      final bookmarks = (await tester.runAsync(
        () => db.transactionsDao.watchBookmarks().first,
      ))!;
      final bookmark = bookmarks.single;
      expect(bookmark.name, 'Cafe visits');
      expect(bookmark.amountMinor, 12500);
      expect(bookmark.description, 'With a friend');
      final walletContext = tester.element(find.byType(WalletPage));
      final navigator = Navigator.of(walletContext);
      final addTransaction = TransactionPage.open(walletContext);
      await tester.pumpAndSettle();
      final addClose = tester.getRect(find.byType(CloseButton));
      final addSave = tester.getSize(find.widgetWithText(FilledButton, 'Save'));
      final bookmarkButton = find.byTooltip('Bookmarks');
      void checkBookmarkIcon(IconData glyph) {
        final star = find.byIcon(glyph);
        final close = find.descendant(
          of: find.byType(CloseButton),
          matching: find.byIcon(PhosphorIconsBold.x),
        );
        expect(star, findsOneWidget);
        final theme = IconTheme.of(tester.element(star));
        expect(
          tester.widget<Icon>(star).color ?? theme.color,
          IconTheme.of(tester.element(close)).color,
        );
        expect(theme.size, AppDimensions.iconSize);
        expect(
          tester.getSize(bookmarkButton),
          const Size.square(AppDimensions.touchTarget),
        );
      }

      checkBookmarkIcon(PhosphorIconsFill.star);
      expect(
        find.descendant(of: bookmarkButton, matching: find.byType(Badge)),
        findsNothing,
      );
      await tester.tap(find.widgetWithText(TextButton, 'Income'));
      await tester.pumpAndSettle();
      checkBookmarkIcon(PhosphorIconsBold.star);
      dispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      checkBookmarkIcon(PhosphorIconsBold.star);
      dispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Expense'));
      await tester.pumpAndSettle();
      await tester.tap(bookmarkButton);
      await tester.pumpAndSettle();
      expect(find.text('Expense bookmarks'), findsOneWidget);
      expect(find.text('Cafe visits'), findsOneWidget);
      navigator.pop();
      await tester.pumpAndSettle();
      navigator.pop();
      await tester.pumpAndSettle();
      await addTransaction;

      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(removeBookmark, findsOneWidget);
      await tester.tap(removeBookmark);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: preview, matching: find.text('Bookmark removed.')),
        findsOneWidget,
      );
      expect(addBookmark, findsOneWidget);
      expect(
        await tester.runAsync(() => db.transactionsDao.watchBookmarks().first),
        isEmpty,
      );
      await tester.tap(find.widgetWithText(TextButton, 'Done'));
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(addBookmark, findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Done'));
      await tester.pumpAndSettle();

      Future<void> swipe(Finder target, double dx) async {
        await tester.drag(target, Offset(dx, 0));
        await tester.pumpAndSettle();
        for (final action in ['Duplicate', 'Edit', 'Delete']) {
          expect(find.byTooltip(action).hitTestable(), findsOneWidget);
        }
      }

      await swipe(row, -140);
      await tester.tap(find.byTooltip('Duplicate'));
      await tester.pumpAndSettle();
      expect(find.text('Duplicate transaction?'), findsOneWidget);
      final cancel = find.widgetWithText(TextButton, 'Cancel');
      final duplicate = find.widgetWithText(FilledButton, 'Duplicate');
      expect(
        tester.getRect(duplicate).left - tester.getRect(cancel).right,
        AppDimensions.space8,
      );
      expect(find.byType(CloseButton), findsNothing);
      final dialogSurface = find
          .descendant(of: find.byType(Dialog), matching: find.byType(Material))
          .first;
      expect(
        tester.getTopRight(duplicate).dx,
        closeTo(
          tester.getTopRight(dialogSurface).dx - AppDimensions.space24,
          0.5,
        ),
      );
      expect(
        tester.getRect(dialogSurface).bottom - tester.getRect(duplicate).bottom,
        AppDimensions.space16,
      );
      expect(
        tester.widget<Material>(dialogSurface).color,
        AppTheme.light.colorScheme.surface,
      );
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      expect(find.text('Cafe visits'), findsOneWidget);

      await swipe(row, 140);
      await tester.tap(find.byTooltip('Duplicate'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Duplicate'));
      await tester.pumpAndSettle();
      expect(find.text('Cafe visits'), findsNWidgets(2));
      final feedback = find.text('Transaction duplicated.');
      final banner = find.ancestor(
        of: feedback,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Material &&
              widget.color == ExtraColors.light.success.container,
        ),
      );
      final bannerBounds = tester.getRect(banner);
      final header = tester.getRect(find.byType(AppBar));
      expect(bannerBounds.top, header.bottom + AppDimensions.space8);
      expect(bannerBounds.center.dx, header.center.dx);
      expect(bannerBounds.width, lessThan(header.width - 32));
      final bannerShape = tester.widget<Material>(banner).shape;
      expect(
        (bannerShape as RoundedRectangleBorder).borderRadius,
        AppDimensions.controlRadius,
      );
      expect(tester.widget<Text>(feedback).style?.fontSize, 14);
      final entries = (await tester.runAsync(
        () => db.select(db.transactions).get(),
      ))!;
      final original = entries.singleWhere((tx) => tx.id == expense);
      final copy = entries.singleWhere((tx) => tx.id != expense);
      expect(copy.uuid, isNot(original.uuid));
      expect(copy.amountMinor, original.amountMinor);
      expect(copy.occurredAt, original.occurredAt);
      expect(copy.categoryId, original.categoryId);
      expect(copy.note, original.note);
      expect(copy.description, original.description);

      final copyRow = find.byKey(ValueKey(copy.id));
      await swipe(copyRow, -140);
      await tester.tap(find.byTooltip('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Edit transaction'), findsOneWidget);
      final editor = find.byType(TransactionPage);
      final saveChanges = find.widgetWithText(FilledButton, 'Save changes');
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.getSize(editor), const Size(360, 740));
      expect(tester.getRect(find.byType(CloseButton)), addClose);
      expect(tester.getSize(saveChanges), addSave);
      expect(cancel, findsNothing);
      final viewport = find.ancestor(
        of: saveChanges,
        matching: find.byType(SingleChildScrollView),
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(tester.getSize(editor), const Size(360, 740));
      expect(tester.getBottomLeft(viewport).dy, lessThanOrEqualTo(440));
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextButton, 'Loan action'), findsNothing);
      expect(find.byType(TransactionDateField), findsOneWidget);
      expect(find.byTooltip('Add repeat'), findsNothing);
      expect(find.byType(NumberPad), findsNothing);
      await tester.tap(find.byType(TransactionEntryView));
      await tester.pumpAndSettle();
      final keypad = find.byType(NumberPad);
      expect(keypad, findsOneWidget);
      expect(tester.getSize(editor), const Size(360, 740));
      final keyboardBottom =
          tester.getBottomLeft(editor).dy - AppDimensions.space8;
      expect(tester.getBottomLeft(keypad).dy, keyboardBottom);
      expect(
        tester.getTopLeft(keypad).dy - tester.getBottomLeft(viewport).dy,
        AppDimensions.space8,
      );
      await tester.tap(find.byTooltip('Show calculator operations'));
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(keypad).dy, keyboardBottom);
      await tester.tap(find.byTooltip('Hide calculator operations'));
      await tester.pumpAndSettle();
      final backspace = find.byTooltip('Backspace');
      await tester.ensureVisible(backspace);
      await tester.tap(backspace);
      final five = find.descendant(of: keypad, matching: find.text('5'));
      await tester.ensureVisible(five);
      await tester.tap(five);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Hide keypad'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(saveChanges);
      await tester.tap(saveChanges);
      await tester.pumpAndSettle();
      expect(find.text('- Rp 12.505'), findsOneWidget);

      await swipe(copyRow, 140);
      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete transaction?'), findsOneWidget);
      final delete = find.widgetWithText(FilledButton, 'Delete');
      expect(
        tester.widget<FilledButton>(delete).style?.backgroundColor?.resolve({}),
        AppTheme.light.colorScheme.error,
      );
      expect(find.byType(CloseButton), findsNothing);
      expect(
        tester.getRect(cancel).right,
        lessThan(tester.getRect(delete).left),
      );
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      expect(copyRow, findsOneWidget);
      await swipe(copyRow, 140);
      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(delete);
      await tester.pumpAndSettle();
      expect(copyRow, findsNothing);
      expect(find.text('Cafe visits'), findsOneWidget);
      expect(find.text('Transaction deleted.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.text('Transaction deleted.'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'edit keypad saves the source amount, transfer fee and received amount independently',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      late final TransactionListItem transfer;
      late final Map<String, Currency> currencies;
      await tester.runAsync(() async {
        final cash = await createCashWallet(db);
        final dollarWallet = await db.walletsDao.addWallet(
          name: 'Dollars',
          type: WalletType.cash,
          currency: 'USD',
          initialBalanceMinor: 2250,
        );
        await db.transactionsDao.addTransfer(
          fromWalletId: dollarWallet,
          toWalletId: cash.id,
          amountMinor: 1234,
          feeMinor: 55,
          toAmountMinor: 180000,
          occurredAt: DateTime(2026, 3, 15, 12, 14, 50),
        );
        transfer = (await db.transactionsDao.watchTransactions().first).single;
        currencies = {
          for (final c in await db.select(db.currencies).get()) c.code: c,
        };
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => TransactionPage.edit(
                    context,
                    transfer,
                    currencies['USD']!,
                    currencies['IDR'],
                  ),
                  child: const Text('Open editor'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open editor'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(find.byType(TransactionPage), findsNothing);
      await tester.tap(find.text('Open editor'));
      await tester.pumpAndSettle();
      expect(find.text(r'$ 12,34'), findsOneWidget);
      expect(
        tester
            .widget<TransferSwapButton>(find.byType(TransferSwapButton))
            .enabled,
        isFalse,
      );
      final received = find.byWidgetPredicate(
        (widget) =>
            widget is AppField && widget.label == 'Amount received (IDR)',
      );
      final receivedField = tester.widget<AppField>(received);
      expect(receivedField.amountPad?.displayText, '180.000');
      final fee = find.byKey(const ValueKey('fee'));
      expect(tester.widget<AppField>(fee).amountPad?.displayText, '0,55');
      for (final (field, shortcut, digit) in [
        (received, '000', '1'),
        (fee, '00', '9'),
      ]) {
        final input = find.descendant(
          of: field,
          matching: find.byType(TextField),
        );
        expect(
          tester.widget<TextField>(input).keyboardType,
          TextInputType.none,
        );
        await tester.ensureVisible(input);
        await tester.tap(input);
        await tester.pumpAndSettle();
        final pad = find.byType(NumberPad);
        expect(tester.widget<NumberPad>(pad).zeroShortcut, shortcut);
        expect(
          tester.getBottomLeft(input).dy,
          lessThan(tester.getTopLeft(pad).dy),
        );
        await tester.tap(find.byTooltip('Clear amount'));
        await tester.pumpAndSettle();
        await tester.tap(find.descendant(of: pad, matching: find.text(digit)));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Hide keypad'));
        await tester.pumpAndSettle();
      }
      final addDescription = find.byTooltip('Add description');
      final saveChanges = find.widgetWithText(FilledButton, 'Save changes');
      await tester.ensureVisible(find.byType(TransactionEntryView));
      await tester.tap(find.byType(TransactionEntryView));
      await tester.pumpAndSettle();
      final keypad = find.byType(NumberPad);
      expect(keypad, findsOneWidget);
      expect(
        tester.getBottomLeft(addDescription).dy,
        lessThan(tester.getTopLeft(saveChanges).dy),
      );
      final clear = find.byTooltip('Clear amount');
      await tester.ensureVisible(clear);
      await tester.tap(clear);
      for (final digit in ['1', '3', ',', '5', '0']) {
        final key = find.descendant(of: keypad, matching: find.text(digit));
        await tester.ensureVisible(key);
        await tester.tap(key);
      }
      await tester.tap(find.byTooltip('Hide keypad'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(addDescription);
      await tester.tap(addDescription);
      await tester.pumpAndSettle();
      expect(keypad, findsNothing);
      expect(find.text(r'$ 13,50'), findsOneWidget);
      final description = find.descendant(
        of: find.byKey(const ValueKey('description')),
        matching: find.byType(TextField),
      );
      await tester.ensureVisible(description);
      await tester.enterText(description, 'Travel money');
      await tester.pumpAndSettle();
      await tester.ensureVisible(saveChanges);
      await tester.tap(saveChanges);
      await tester.pumpAndSettle();
      expect(find.byType(TransactionPage), findsNothing);
      final saved = await tester.runAsync(
        () => db.transactionsDao.getEntry(transfer.tx.id),
      );
      expect(saved?.amountMinor, 1350);
      expect(saved?.feeMinor, 900);
      expect(saved?.toAmountMinor, 1);
      expect(saved?.occurredAt, transfer.tx.occurredAt);
      expect(saved?.description, 'Travel money');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  test(
    'deleting an automatic card installment keeps it out of history',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final card = await db.walletsDao.addWallet(
        name: 'Card',
        type: WalletType.creditCard,
        currency: 'IDR',
      );
      await db.plansDao.createPlan(
        name: 'Installment',
        kind: PlanKind.cardInstallment,
        currency: 'IDR',
        walletId: card,
        principalMinor: 100,
        startDate: DateTime(2025, 1, 1),
        lines: buildSchedule(
          principal: 100,
          termMonths: 1,
          firstDueDate: DateTime(2025, 2, 1),
        ),
      );
      expect(await db.plansDao.postDueCardPayments(), 1);
      final payment = await db.select(db.transactions).getSingle();
      await db.transactionsDao.deleteEntry(payment.id);
      expect(await db.plansDao.postDueCardPayments(), 0);
      expect(await db.select(db.transactions).get(), isEmpty);
    },
  );
}
