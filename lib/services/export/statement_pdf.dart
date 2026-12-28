import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/utils/format_minor_amount.dart';

import 'statement.dart';
import 'transaction_export.dart';

Future<Uint8List> generateStatement(
  TransactionExport data,
  String owner,
  String base,
  DateTime generated,
) async {
  final assets = await StatementAssets.load();
  return Isolate.run(() async {
    await initializeDateFormatting('en');
    return StatementPdf(
      Statement(data, base),
      owner,
      generated,
      assets,
    ).build();
  });
}

class StatementAssets {
  StatementAssets(this.logo, this.regular, this.bold);
  final ByteData logo, regular, bold;

  static Future<StatementAssets> load() async => StatementAssets(
    await rootBundle.load('assets/images/logo.png'),
    await rootBundle.load('assets/statement/roboto-regular.ttf'),
    await rootBundle.load('assets/statement/roboto-bold.ttf'),
  );
}

const _ink = PdfColor.fromInt(0xff102e53);
const _muted = PdfColor.fromInt(0xff546e8d);
const _line = PdfColor.fromInt(0xffdfe8f2);
const _green = PdfColor.fromInt(0xff00845e);
const _red = PdfColor.fromInt(0xffd93855);
const _aqua = PdfColor.fromInt(0xffd7f2f8);
const _palette = [
  PdfColor.fromInt(0xff46c8de),
  PdfColor.fromInt(0xff21a399),
  PdfColor.fromInt(0xff3995ed),
  PdfColor.fromInt(0xff7750d6),
];

/// Fixed-height history rows keep each transaction and both amounts together
/// across page breaks. All other wallets continue on a separate balance page.
class StatementPdf {
  StatementPdf(this.report, this.owner, this.generated, StatementAssets assets)
    : logo = pw.MemoryImage(
        assets.logo.buffer.asUint8List(
          assets.logo.offsetInBytes,
          assets.logo.lengthInBytes,
        ),
      ),
      doc = pw.Document(
        title: 'UangKu e-Statement',
        author: 'UangKu',
        theme: pw.ThemeData.withFont(
          base: pw.Font.ttf(assets.regular),
          bold: pw.Font.ttf(assets.bold),
        ),
      );

  final Statement report;
  final String owner;
  final DateTime generated;
  final pw.MemoryImage logo;
  final pw.Document doc;
  late final data = report.data;
  late final wallets = data.wallets.values.toList();
  late final rows = report.rows.reversed.toList();
  late final foreign = wallets.any((w) => w.currency != report.base.code);
  final day = DateFormat('dd MMM yyyy', 'en');
  final clock = DateFormat('HH:mm', 'en');
  final shortDate = DateFormat('dd MMM', 'en');

  static const _first = 6, _more = 14, _perWalletPage = 19;
  Future<Uint8List> build() async {
    final historyPages = 1 + (math.max(0, rows.length - _first) / _more).ceil();
    final count =
        historyPages +
        (math.max(0, wallets.length - 4) / _perWalletPage).ceil();
    for (var page = 0; page < count; page++) {
      final index = page;
      doc.addPage(
        pw.Page(
          pageTheme: pw.PageTheme(
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.all(21),
            buildBackground: (_) => pw.FullPage(
              ignoreMargins: true,
              child: pw.Container(
                decoration: pw.BoxDecoration(
                  gradient: pw.LinearGradient(
                    begin: pw.Alignment.topLeft,
                    end: const pw.Alignment(.1, .32),
                    colors: const [
                      PdfColor.fromInt(0xffcdf1f8),
                      PdfColor.fromInt(0xffeee8ff),
                      PdfColors.white,
                    ],
                    stops: const [0, .42, 1],
                  ),
                ),
              ),
            ),
          ),
          build: (_) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              _header(),
              _gap(14),
              if (index == 0) ...[
                _profile(),
                _gap(14),
                _summary(),
                _gap(14),
                _insights(),
                _gap(16),
              ],
              if (index < historyPages)
                _history(index)
              else
                _otherWallets(4 + (index - historyPages) * _perWalletPage),
              pw.Spacer(),
              _footer(index + 1, count),
            ],
          ),
        ),
      );
    }
    return doc.save();
  }

  String _money(BigInt n, [Currency? unit]) {
    final c = unit ?? report.base;
    return formatMoneyTotal(n, c.minorUnit, c.symbol).replaceFirst('- ', '-');
  }

  String _signed(BigInt n, [Currency? unit]) =>
      '${n > BigInt.zero ? '+' : ''}${_money(n, unit)}';
  String _clip(String value, int length) {
    final text = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    return text.runes.length <= length
        ? text
        : '${String.fromCharCodes(text.runes.take(length - 1))}…';
  }

  pw.Widget _gap(double height) => pw.SizedBox(height: height);
  pw.Widget _text(
    String text,
    double size, {
    PdfColor color = _ink,
    bool bold = false,
  }) => pw.Text(
    text,
    style: pw.TextStyle(
      fontSize: size,
      color: color,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    ),
  );

  pw.Widget _fit(
    String text,
    double size, {
    PdfColor color = _ink,
    bool bold = false,
    bool right = false,
  }) => pw.SizedBox(
    height: size * 1.2,
    child: pw.FittedBox(
      fit: pw.BoxFit.scaleDown,
      alignment: right ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
      child: _text(text.isEmpty ? ' ' : text, size, color: color, bold: bold),
    ),
  );

  pw.Widget _pill(String value, {PdfColor color = _aqua}) => pw.Container(
    padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: pw.BoxDecoration(
      color: color,
      borderRadius: pw.BorderRadius.circular(9),
    ),
    child: _text(value, 8, bold: true, color: _muted),
  );

  pw.Widget _panel(
    pw.Widget child, {
    PdfColor color = PdfColors.white,
    double? height,
    double inset = 11,
  }) => pw.Container(
    height: height,
    padding: pw.EdgeInsets.all(inset),
    decoration: pw.BoxDecoration(
      color: color,
      border: pw.Border.all(color: _line, width: .7),
      borderRadius: pw.BorderRadius.circular(14),
    ),
    child: child,
  );

  pw.Widget _header() {
    final start = data.start.year == data.end.year
        ? shortDate.format(data.start)
        : day.format(data.start);
    return pw.Container(
      height: 63,
      padding: const pw.EdgeInsets.only(bottom: 14),
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: _line)),
      ),
      child: pw.Row(
        children: [
          pw.Image(logo, width: 48, height: 48),
          pw.SizedBox(width: 4),
          pw.Column(
            mainAxisAlignment: pw.MainAxisAlignment.center,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                children: [
                  _text('UangKu', 20, bold: true),
                  pw.SizedBox(width: 7),
                  _pill('e-Statement'),
                ],
              ),
              _gap(3),
              _text(
                'Personal Finance Activity & Balance Summary',
                10,
                color: _muted,
              ),
            ],
          ),
          pw.Spacer(),
          pw.Column(
            mainAxisAlignment: pw.MainAxisAlignment.center,
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              _text('STATEMENT PERIOD', 8, color: _muted),
              _gap(2),
              _text('$start – ${day.format(data.end)}', 13, bold: true),
              _gap(3),
              _text(
                'ID: UANG-${DateFormat('yyyyMMdd-HHmmss', 'en').format(generated)}',
                8,
                color: _muted,
              ),
            ],
          ),
        ],
      ),
    );
  }

  pw.Widget _profile() {
    pw.Widget item(
      String label,
      String name,
      String hint, {
      bool right = false,
    }) => pw.Expanded(
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Align(
            alignment: right
                ? pw.Alignment.centerRight
                : pw.Alignment.centerLeft,
            child: _text(label, 8.5, color: _muted, bold: true),
          ),
          _gap(5),
          _fit(name, 12, bold: true, right: right),
          _gap(4),
          _fit(hint, 9, color: _muted, right: right),
        ],
      ),
    );
    final names = wallets.take(4).map((w) => w.name).join(', ');
    return _panel(
      pw.Row(
        children: [
          item(
            'ACCOUNT HOLDER',
            _clip(owner, 28),
            'Personal profile · ${report.base.code} base',
          ),
          pw.SizedBox(width: 10),
          item(
            'WALLETS INCLUDED (${wallets.length})',
            _clip(names, 34),
            wallets.length > 4
                ? '+ ${wallets.length - 4} more on following pages'
                : foreign
                ? 'Converted to ${report.base.code}'
                : 'All amounts in ${report.base.code}',
          ),
          pw.SizedBox(width: 10),
          item(
            'GENERATED ON',
            '${day.format(generated)}, ${clock.format(generated)}',
            data.transactions.length == 1
                ? '1 transaction in range'
                : '${data.transactions.length} transactions in range',
            right: true,
          ),
        ],
      ),
      color: const PdfColor.fromInt(0xffe7eafa),
      height: 76,
      inset: 13,
    );
  }

  pw.Widget _summary() {
    final change = report.closing - report.opening;
    final percent = report.opening == BigInt.zero
        ? null
        : change.toDouble() / report.opening.abs().toDouble() * 100;
    pw.Widget card(
      String name,
      String value,
      String hint, {
      PdfColor color = _ink,
      bool closing = false,
    }) => pw.Expanded(
      child: _panel(
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Row(
              children: [
                pw.Expanded(child: _fit(name, 10, bold: closing)),
                if (closing && percent != null && percent.abs() < 10000)
                  _pill(
                    '${percent > 0 ? '+' : ''}${percent.toStringAsFixed(1)}%',
                    color: PdfColors.white,
                  ),
              ],
            ),
            pw.Spacer(),
            _fit(value, 13.5, bold: true, color: color),
            _gap(4),
            _fit(hint, 8.5, color: _muted),
          ],
        ),
        height: 82,
        color: closing ? _aqua : PdfColors.white,
      ),
    );
    return pw.Row(
      children: [
        card(
          'Opening balance',
          _money(report.opening),
          'As of ${day.format(data.start)}',
        ),
        pw.SizedBox(width: 8),
        card(
          'Total income',
          _signed(report.income),
          report.incomes == 1
              ? '1 inflow entry'
              : '${report.incomes} inflow entries',
          color: _green,
        ),
        pw.SizedBox(width: 8),
        card(
          'Total expenses',
          _money(-report.expenses),
          report.outflows == 1
              ? '1 outflow entry'
              : '${report.outflows} outflow entries',
          color: _red,
        ),
        pw.SizedBox(width: 8),
        card(
          'Closing balance',
          _money(report.closing),
          'Net ${_signed(change)}',
          closing: true,
        ),
      ],
    );
  }

  pw.Widget _heading(String title, String hint) => pw.Row(
    children: [
      _text(title, 11.5, bold: true),
      pw.Spacer(),
      _text(hint, 8.5, color: _muted),
    ],
  );

  pw.Widget _insights() {
    final top = report.spending.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return pw.Row(
      children: [
        pw.Expanded(
          child: _panel(
            pw.Column(
              children: [
                _heading('Top spending categories', '% of expenses'),
                _gap(4),
                if (report.expenses == BigInt.zero)
                  pw.Expanded(
                    child: pw.Center(
                      child: _text(
                        'No expenses in this period',
                        10,
                        color: _muted,
                      ),
                    ),
                  )
                else
                  for (var i = 0; i < math.min(top.length, 4); i++)
                    _bar(top[i], _palette[i]),
              ],
            ),
            height: 172,
          ),
        ),
        pw.SizedBox(width: 11),
        pw.Expanded(
          child: _panel(
            pw.Column(
              children: [
                _heading('Closing balance by wallet', day.format(data.end)),
                _gap(4),
                for (var i = 0; i < math.min(wallets.length, 4); i++)
                  _wallet(i),
              ],
            ),
            height: 172,
          ),
        ),
      ],
    );
  }

  pw.Widget _bar(MapEntry<String, BigInt> entry, PdfColor color) {
    final fraction = entry.value.toDouble() / report.expenses.toDouble();
    return pw.Container(
      height: 32,
      padding: const pw.EdgeInsets.only(top: 6),
      child: pw.Column(
        children: [
          pw.Row(
            children: [
              pw.Expanded(child: _fit(_clip(entry.key, 24), 10)),
              pw.SizedBox(width: 5),
              pw.Expanded(
                child: _fit(
                  '${_money(entry.value)} (${(fraction * 100).round()}%)',
                  9.5,
                  right: true,
                  bold: true,
                ),
              ),
            ],
          ),
          _gap(5),
          pw.LayoutBuilder(
            builder: (_, box) => pw.Container(
              alignment: pw.Alignment.centerLeft,
              height: 5,
              color: _line,
              child: pw.Container(
                color: color,
                width: box!.maxWidth * fraction,
                height: 5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _wallet(int i) {
    final w = wallets[i];
    final n = report.balances[w.id]!;
    return pw.Container(
      height: 32,
      decoration: const pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: _line, width: .6)),
      ),
      child: pw.Row(
        children: [
          pw.Container(
            width: 7,
            height: 7,
            decoration: pw.BoxDecoration(
              shape: pw.BoxShape.circle,
              color: w.color == null
                  ? _palette[i % 4]
                  : PdfColor.fromHex(w.color!),
            ),
          ),
          pw.SizedBox(width: 6),
          pw.Expanded(
            flex: 6,
            child: _fit('${_clip(w.name, 27)} (${w.currency})', 10),
          ),
          pw.Expanded(
            flex: 5,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              mainAxisAlignment: pw.MainAxisAlignment.center,
              children: [
                _fit(
                  _money(n, data.units[w.currency]),
                  10,
                  bold: true,
                  right: true,
                ),
                if (w.currency != report.base.code)
                  _fit(
                    '≈ ${_money(report.convert(n, w, report.closingTime))}',
                    8,
                    color: _muted,
                    right: true,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _otherWallets(int start) => _panel(
    pw.Column(
      children: [
        _heading('Closing balance by wallet · continued', day.format(data.end)),
        _gap(9),
        for (
          var i = start;
          i < math.min(start + _perWalletPage, wallets.length);
          i++
        )
          _wallet(i),
      ],
    ),
  );

  pw.Widget _history(int page) {
    final first = page == 0 ? 0 : _first + (page - 1) * _more;
    final last = math.min(rows.length, first + (page == 0 ? _first : _more));
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        _heading(
          'Transaction history',
          rows.isEmpty
              ? ''
              : 'Newest first · Showing ${first + 1}–$last of ${rows.length} entries',
        ),
        _gap(8),
        pw.Container(
          decoration: pw.BoxDecoration(
            color: PdfColors.white,
            border: pw.Border.all(color: _line, width: .7),
            borderRadius: pw.BorderRadius.circular(11),
          ),
          child: pw.Column(
            children: [
              _row(null),
              if (rows.isEmpty)
                pw.Padding(
                  padding: const pw.EdgeInsets.all(20),
                  child: _text(
                    'No transactions in this period',
                    10,
                    color: _muted,
                  ),
                ),
              for (var i = first; i < last; i++) _row(rows[i]),
            ],
          ),
        ),
      ],
    );
  }

  pw.Widget _row(StatementRow? row) {
    pw.Widget cell(
      int flex,
      String title,
      String value, {
      String? detail,
      bool right = false,
      PdfColor color = _ink,
      bool bold = false,
    }) => pw.Expanded(
      flex: flex,
      child: pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 5),
        child: pw.Column(
          mainAxisAlignment: pw.MainAxisAlignment.center,
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            if (row == null)
              _fit(title, 8.5, color: _muted, bold: true, right: right)
            else ...[
              _fit(value, 10.5, bold: bold, color: color, right: right),
              if (detail != null && detail.isNotEmpty) ...[
                _gap(3),
                _fit(detail, 8.5, color: _muted, right: right),
              ],
            ],
          ],
        ),
      ),
    );
    final currency = data.units[row?.wallet.currency];
    final amount = row == null
        ? ''
        : row.neutral
        ? _money(row.amount.abs(), currency)
        : _signed(row.amount, currency);
    return pw.Container(
      height: row == null ? 30 : 43,
      padding: const pw.EdgeInsets.symmetric(horizontal: 6),
      decoration: row == null
          ? pw.BoxDecoration(
              color: const PdfColor.fromInt(0xffeff4fa),
              borderRadius: const pw.BorderRadius.vertical(
                top: pw.Radius.circular(11),
              ),
            )
          : const pw.BoxDecoration(
              border: pw.Border(top: pw.BorderSide(color: _line, width: .65)),
            ),
      child: pw.Row(
        children: [
          cell(
            14,
            'DATE & TIME',
            row == null
                ? ''
                : (data.start.year == data.end.year ? shortDate : day).format(
                    row.time,
                  ),
            detail: row == null ? null : clock.format(row.time),
            bold: true,
          ),
          cell(
            32,
            'DESCRIPTION & CATEGORY',
            _clip(row?.title ?? '', 38),
            detail: _clip(row?.detail ?? '', 47),
            bold: true,
          ),
          cell(16, 'WALLET', _clip(row?.wallet.name ?? '', 20)),
          cell(
            19,
            'AMOUNT',
            amount,
            bold: true,
            right: true,
            color: row == null || row.neutral
                ? _ink
                : row.amount.isNegative
                ? _red
                : _green,
            detail: row == null || currency == report.base
                ? null
                : '≈ ${_money(row.neutral ? row.converted.abs() : row.converted)}',
          ),
          cell(
            19,
            'BALANCE',
            row == null ? '' : _money(row.balance),
            right: true,
          ),
        ],
      ),
    );
  }

  pw.Widget _footer(int page, int count) => pw.Container(
    padding: const pw.EdgeInsets.only(top: 9),
    decoration: const pw.BoxDecoration(
      border: pw.Border(top: pw.BorderSide(color: _line)),
    ),
    child: pw.Row(
      children: [
        _text('Generated by UangKu · Page $page of $count', 8, color: _muted),
        pw.Spacer(),
        _text(
          foreign
              ? 'Totals use saved rates effective at each date.'
              : 'Balances include transfers and wallet adjustments.',
          8,
          color: _muted,
        ),
      ],
    ),
  );
}
