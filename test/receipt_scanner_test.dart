import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:intl/date_symbol_data_local.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/services/receipt_parser.dart';
import 'package:UangKu/services/receipt_scanner.dart';
import 'package:UangKu/services/transaction_photo.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/widgets/transaction_photo.dart';

import 'support/wallet_fixture.dart';

const sample = '''KOPI PAGI
Jl. Melati No 1
29 Des 2026 14:35
2 Latte 60.000
Sub Total 60.000
PPN 6.000
Grand Total Rp 66.000,00
Tunai 100.000
Kembali 34.000''';

ReceiptDetails parse(String value, {String currency = 'IDR', int unit = 0}) =>
    parseReceipt(
      value,
      currency: currency,
      minorUnit: unit,
      currentDate: DateTime(2026, 1, 1, 8, 10),
    );

void main() {
  test('receipt columns are reconstructed in reading order', () {
    final rows = receiptRows([
      (text: 'Rp 44.000', box: const Rect.fromLTWH(350, 49, 100, 20)),
      (text: '100.000', box: const Rect.fromLTWH(350, 80, 100, 20)),
      (text: 'Total', box: const Rect.fromLTWH(10, 50, 55, 18)),
      (text: 'Tunai', box: const Rect.fromLTWH(10, 80, 50, 19)),
    ]);
    expect(rows, 'Total Rp 44.000\nTunai 100.000');
    expect(parse(rows).amountMinor, 44000);
  });

  test('restaurant receipt ignores subtotal, tax, cash and change', () {
    final details = parse(sample);
    expect(details.amountMinor, 66000);
    expect(details.merchant, 'KOPI PAGI');
    expect(details.category, 'Coffee');
    expect(details.date, DateTime(2026, 12, 29, 14, 35));
  });

  test('electronic receipts, separated totals and decimal currencies', () {
    final details = parse('Shopee\n2026-02-28\nTotal Pembayaran\nRp1.050.500');
    expect(details.amountMinor, 1050500);
    expect(details.category, 'Shopping');
    expect(details.date, DateTime(2026, 2, 28, 8, 10));
    expect(parse('ALFAMART\nTOTAL : 25,900').amountMinor, 25900);
    expect(
      parse('29/12/26 3:12 PM\nJumlah Bayar 15 500').date,
      DateTime(2026, 12, 29, 15, 12),
    );
    expect(
      parse(r'Amount due $1,234.50', currency: 'USD', unit: 2).amountMinor,
      123450,
    );
    expect(parse('TOTAL 19,99', currency: 'EUR', unit: 2).amountMinor, 1999);
    expect(parse('Total Bayar Rp. 19.500,-').amountMinor, 19500);
  });

  test(
    'ambiguous totals, invalid dates and mismatched currencies stay blank',
    () {
      for (final text in [
        'SUBTOTAL 5000\nCASH 10000\nCHANGE 5000',
        'TOTAL ITEM 34\nNo. 1234567',
        'Total 20,50',
        'Total 0',
        'Total 10000000000000001',
        'Total 1.2.3',
        'Total -5000',
        'Total discount 5.000',
      ]) {
        expect(parse(text).amountMinor, isNull, reason: text);
      }
      expect(parse('31/02/2026').date, isNull);
      final mismatch = parse('Grand Total USD 500');
      expect(mismatch.currencyMismatch, isTrue);
      expect(mismatch.amountMinor, isNull);
    },
  );

  testWidgets(
    'scan is opt-in, review preserves existing fields and never auto-saves',
    (tester) async {
      await initializeDateFormatting('en');
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final wallet = await tester.runAsync(() => createCashWallet(db));
      final jpeg = img.encodeJpg(img.Image(width: 50, height: 100));
      var scans = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            photoPickerProvider.overrideWithValue((source, {onOriginal}) async {
              await onOriginal?.call('receipt.jpg');
              return jpeg;
            }),
            receiptReaderProvider.overrideWithValue((path) async {
              expect(path, 'receipt.jpg');
              scans++;
              if (scans == 3) throw StateError('OCR unavailable');
              return sample;
            }),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: TransactionPage(
              initial: (type: TxType.expense, wallet: wallet),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final form = tester
          .widget<TransactionEntryView>(find.byType(TransactionEntryView))
          .formData;
      form.note = 'Team lunch';
      form.fillTick.value++;
      await tester.pumpAndSettle();
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      Future<void> scan() async {
        await tap(find.text('Manage'));
        await tap(find.byTooltip('Photo options'));
        await tap(find.text('Replace photo'));
        final row = find.widgetWithText(PickerChoiceRow, 'Scan receipt');
        final toggle = find.descendant(of: row, matching: find.byType(Switch));
        expect(tester.widget<Switch>(toggle).value, isFalse);
        await tap(toggle);
        expect(tester.widget<Switch>(toggle).value, isTrue);
        await tap(find.text('Take a photo'));
      }

      await tap(find.byTooltip('Add photo'));
      final scanRow = tester.getRect(
        find.widgetWithText(PickerChoiceRow, 'Scan receipt'),
      );
      final camera = tester.getRect(
        find.widgetWithText(TextButton, 'Take a photo'),
      );
      final gallery = tester.getRect(
        find.widgetWithText(TextButton, 'Choose from gallery'),
      );
      expect(scanRow.bottom, lessThan(camera.top));
      expect(scanRow.left, camera.left);
      expect(scanRow.right, gallery.right);
      expect(camera.top, gallery.top);
      expect(camera.size, gallery.size);
      await tap(find.text('Scan receipt'));
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
      await tap(find.text('Scan receipt'));
      await tap(find.text('Choose from gallery'));
      expect(scans, 0);
      expect(find.text('Scan receipt'), findsOneWidget);
      await tap(find.bySemanticsLabel('View photo, Photo_01.jpg'));
      expect(find.text('Scan this receipt'), findsNothing);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(CloseButton),
        ),
      );
      expect(scans, 0);
      await scan();
      expect(find.text('Review receipt'), findsOneWidget);
      expect(find.text('IDR 66.000'), findsOneWidget);
      expect(form.amount.value, 0);
      await tap(find.widgetWithText(TextButton, 'Cancel'));
      expect(form.amount.value, 0);
      expect(form.note, 'Team lunch');
      await scan();
      await tap(find.widgetWithText(FilledButton, 'Apply'));
      expect(form.amount.value, 66000);
      expect(form.date, DateTime(2026, 12, 29, 14, 35));
      expect(form.categoryId, isNotNull);
      expect(form.note, 'Team lunch');
      expect(form.description, isNull);
      expect(form.photo, jpeg);
      expect(
        await tester.runAsync(() => db.select(db.transactions).get()),
        isEmpty,
      );
      await scan();
      expect(
        find.text('Could not scan receipt. Try another photo.'),
        findsOneWidget,
      );
      expect(form.amount.value, 66000);
      expect(find.byType(PhotoAttachments), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
