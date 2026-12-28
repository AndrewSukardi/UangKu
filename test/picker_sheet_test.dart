import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/app_dimensions.dart';
import 'package:UangKu/widgets/option_picker_field.dart';
import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/widgets/picker_sheet_header.dart';
import 'package:UangKu/widgets/wallet_picker_field.dart';

void main() {
  for (final theme in [AppTheme.light, AppTheme.dark]) {
    testWidgets('wallet choices, search and dismissal in ${theme.brightness}', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(376, 680);
      addTearDown(tester.view.reset);
      int? picked;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: WalletPickerField(
              label: 'Wallet',
              wallets: const [
                WalletBalance(
                  walletId: 1,
                  name: 'Cash',
                  type: WalletType.cash,
                  currency: 'IDR',
                  balanceMinor: -8100,
                ),
                WalletBalance(
                  walletId: 2,
                  name: 'BCA Everyday',
                  type: WalletType.bank,
                  currency: 'IDR',
                  balanceMinor: 4500000,
                ),
              ],
              selectedId: null,
              onSelected: (wallet) => picked = wallet.walletId,
            ),
          ),
        ),
      );
      await tester.tap(find.text('Wallet *'));
      await tester.pumpAndSettle();
      expect(find.byType(PickerChoiceRow), findsNWidgets(2));
      final close = find.byType(CloseButton);
      final handle = find.byType(PickerGrabHandle);
      final sheet = find.byType(BottomSheet);
      final title = find.text('Choose a wallet');
      expect(handle, findsOneWidget);
      expect(close, findsNothing);
      final line = find.descendant(
        of: handle,
        matching: find.byType(DecoratedBox),
      );
      expect(
        tester.getTopLeft(title).dy - tester.getBottomLeft(line).dy,
        AppDimensions.space8,
      );
      expect(
        tester.getTopLeft(title).dx,
        tester.getTopLeft(find.byIcon(PhosphorIconsBold.magnifyingGlass)).dx,
      );
      final cash = find.widgetWithText(PickerChoiceRow, 'Cash');
      expect(
        tester.getSize(cash).height,
        greaterThanOrEqualTo(AppDimensions.touchTarget),
      );
      final detail = find.text('Rp 4.500.000');
      expect(
        tester.getTopLeft(detail).dx,
        tester.getTopLeft(find.text('BCA Everyday')).dx,
      );
      expect(
        tester.getTopLeft(detail).dy,
        greaterThan(tester.getTopLeft(find.text('BCA Everyday')).dy),
      );
      await tester.enterText(find.byType(TextField), 'every');
      await tester.pumpAndSettle();
      expect(cash, findsNothing);
      final initialHeight = tester.getSize(sheet).height;
      await tester.drag(find.text('BCA Everyday'), const Offset(0, -100));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(
        tester.getSize(sheet).height,
        inExclusiveRange(initialHeight, 680),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(sheet).height, 680);
      expect(tester.getCenter(title).dx, closeTo(188, 1));
      expect(
        tester.getCenter(close).dx,
        AppDimensions.space16 + AppDimensions.touchTarget / 2,
      );
      expect(
        tester.getSize(close).shortestSide,
        greaterThanOrEqualTo(AppDimensions.touchTarget),
      );
      expect(handle, findsNothing);
      await tester.drag(title, const Offset(0, 42));
      await tester.pumpAndSettle();
      expect(close, findsOneWidget);
      await tester.drag(title, const Offset(0, 130));
      await tester.pumpAndSettle();
      expect(tester.getSize(sheet).height, initialHeight);
      expect(handle, findsOneWidget);
      expect(close, findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'every',
      );
      await tester.drag(handle, const Offset(0, -95));
      await tester.pumpAndSettle();
      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(picked, isNull);
      await tester.tap(find.text('Wallet *'));
      await tester.pumpAndSettle();
      await tester.tap(cash);
      await tester.pumpAndSettle();
      expect(picked, 1);
    });
  }

  testWidgets(
    'options keep search and selection when keyboard reduces available space',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 560);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      String? picked;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: OptionPickerField(
              label: 'Currency',
              options: const {'IDR': 'Indonesian rupiah', 'USD': 'US dollar'},
              value: 'IDR',
              onSelected: (value) => picked = value,
            ),
          ),
        ),
      );
      await tester.tap(find.text('Currency'));
      await tester.pumpAndSettle();
      expect(find.byIcon(PhosphorIconsFill.checkCircle), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'dollar');
      tester.view.viewInsets = const FakeViewPadding(bottom: 390);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'dollar',
      );
      expect(find.byType(PickerChoiceRow), findsOneWidget);
      expect(find.byType(CloseButton), findsNothing);
      expect(find.byType(PickerGrabHandle), findsOneWidget);
      await tester.drag(find.byType(PickerGrabHandle), const Offset(0, -95));
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.byType(CloseButton)).dx,
        lessThan(tester.getTopLeft(find.byType(TextField)).dx),
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'dollar',
      );
      await tester.tap(find.text('US dollar'));
      await tester.pumpAndSettle();
      expect(picked, 'USD');
    },
  );

  testWidgets(
    'reduced motion snaps between states and keeps the filtered choices',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(375, 720);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: Scaffold(
            body: OptionPickerField(
              label: 'Currency',
              options: {for (var i = 1; i <= 15; i++) i: 'Currency $i'},
              value: 1,
              onSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.tap(find.text('Currency'));
      await tester.pumpAndSettle();
      final sheet = find.byType(BottomSheet);
      await tester.drag(find.text('Currency 2'), const Offset(0, -80));
      await tester.pump();
      expect(tester.getSize(sheet).height, 720);
      expect(find.byType(CloseButton), findsOneWidget);
      await tester.enterText(find.byType(TextField), '15');
      await tester.pumpAndSettle();
      expect(tester.getSize(sheet).height, 720);
      await tester.drag(find.text('Currency 15'), const Offset(0, 135));
      await tester.pump();
      expect(tester.getSize(sheet).height, lessThan(360));
      expect(find.byType(PickerGrabHandle), findsOneWidget);
      expect(find.byType(PickerChoiceRow), findsOneWidget);
      expect(find.text('Currency 15'), findsOneWidget);
    },
  );

  testWidgets(
    'scroll the long list only after expanding, pull past the top to collapse',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 700);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: WalletPickerField(
              label: 'Wallet',
              wallets: [
                for (var i = 0; i < 30; i++)
                  WalletBalance(
                    walletId: i,
                    name: 'Card $i',
                    type: WalletType.bank,
                    currency: 'IDR',
                    balanceMinor: 100,
                  ),
              ],
              selectedId: null,
              onSelected: (_) {},
              onAddWallet: () {},
            ),
          ),
        ),
      );
      await tester.tap(find.text('Wallet *'));
      await tester.pumpAndSettle();
      final rows = find.byType(ListView);
      final sheet = find.byType(BottomSheet);
      final title = find.text('Choose a wallet');
      final scroll = find.descendant(
        of: rows,
        matching: find.byType(Scrollable),
      );
      double offset() => tester.state<ScrollableState>(scroll).position.pixels;
      expect(tester.getSize(sheet).height, 525);
      final row = tester.getRect(find.byType(PickerChoiceRow).first);
      final addIcon = find.byIcon(PhosphorIconsBold.plus);
      expect(tester.getTopLeft(title).dx, row.left + PickerChoiceRow.inset);
      expect(tester.getTopRight(addIcon).dx, row.right - PickerChoiceRow.inset);
      expect(
        tester.getSize(find.byType(PickerSheetAddButton)).shortestSide,
        greaterThanOrEqualTo(AppDimensions.touchTarget),
      );
      await tester.drag(rows, const Offset(0, -140));
      await tester.pumpAndSettle();
      expect(tester.getSize(sheet).height, 700);
      expect(tester.getCenter(title).dx, closeTo(195, 1));
      expect(
        tester.getCenter(find.byType(CloseButton)).dx,
        lessThan(tester.getTopLeft(title).dx),
      );
      expect(
        tester.getCenter(find.byTooltip('Add wallet')).dx,
        greaterThan(tester.getTopRight(title).dx),
      );
      expect(offset(), 0);
      await tester.drag(rows, const Offset(0, -180));
      await tester.pumpAndSettle();
      expect(offset(), greaterThan(100));
      await tester.drag(rows, const Offset(0, 90));
      await tester.pumpAndSettle();
      expect(tester.getSize(sheet).height, 700);
      tester.state<ScrollableState>(scroll).position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.drag(rows, const Offset(0, 40));
      await tester.pumpAndSettle();
      expect(tester.getSize(sheet).height, 700);
      await tester.drag(rows, const Offset(0, 125));
      await tester.pumpAndSettle();
      expect(tester.getSize(sheet).height, 525);
      await tester.drag(find.byType(PickerGrabHandle), const Offset(0, 130));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
    },
  );
}
