import 'package:UangKu/utils/format_minor_amount.dart';

class ReceiptDetails {
  const ReceiptDetails({
    required this.merchant,
    required this.amountMinor,
    required this.date,
    required this.category,
    required this.currencyMismatch,
  });

  final String? merchant;
  final int? amountMinor;
  final DateTime? date;
  final String? category;
  final bool currencyMismatch;
}

final _totalLabels = [
  RegExp(
    r'\b(grand\s*total|total\s*(?:akhir|pembayaran|bayar|tagihan|belanja|pesanan|harga|paid|due|amount|payment)|jumlah\s*(?:bayar|pembayaran)|amount\s*(?:due|paid)|harus dibayar)\b',
    caseSensitive: false,
  ),
  RegExp(r'\btotal\b', caseSensitive: false),
  RegExp(r'^(?:jumlah|tagihan|paid|dibayar)\b', caseSensitive: false),
];

final _excluded = RegExp(
  r'\b(?:sub\s*total|subtotal|discount|diskon|hemat|tax|pajak|ppn|service|kembali(?:an)?|change|cash|tunai|tendered|points?|poin|saldo|refund|tips?|ongkir|biaya|total\s*(?:items?|qty|produk|barang))\b',
  caseSensitive: false,
);
final _price = RegExp(
  r'^(?:(?:RP\.?|IDR|USD|EUR|SGD|MYR|AUD|GBP|JPY|RM|[AS]?\$|€|£|¥)\s*)?(\d+(?:[., ]\d+)*)\s*(?:[.,]-)?$',
  caseSensitive: false,
);
final _moneyMark = RegExp(
  r'(?:\b(?:IDR|RP|USD|EUR|SGD|MYR|AUD|GBP|JPY|RM)\.?(?=\s*\d)|[AS]?\$|€|£|¥)',
  caseSensitive: false,
);

int? _minor(String raw, int unit) {
  // Validate grouping before removing separators. Never use floating point
  // for money or turn a fractional price into an integer by dropping a dot.
  var whole = raw;
  var fraction = '';
  final decimal = RegExp(r'[.,](\d{1,2})$').firstMatch(raw);
  if (decimal != null) {
    whole = raw.substring(0, decimal.start);
    fraction = decimal[1]!;
    if (whole.contains(raw[decimal.start])) return null;
    if (unit == 0 && int.parse(fraction) == 0) fraction = '';
  }
  if (!RegExp(r'^(?:\d+|\d{1,3}([., ])\d{3}(?:\1\d{3})*)$').hasMatch(whole)) {
    return null;
  }
  final digits = whole.replaceAll(RegExp(r'\D'), '');
  return parseMinorAmount(
    fraction.isEmpty ? digits : '$digits.$fraction',
    unit,
  );
}

bool _matchesCurrency(String mark, String code) =>
    switch (mark.toUpperCase().replaceAll('.', '')) {
      'RP' => code == 'IDR',
      'RM' => code == 'MYR',
      '€' => code == 'EUR',
      '£' => code == 'GBP',
      '¥' => const {'JPY', 'CNY', 'CYN'}.contains(code),
      r'$' => const {'USD', 'SGD', 'AUD', 'CAD', 'NZD', 'HKD'}.contains(code),
      r'S$' => code == 'SGD',
      r'A$' => code == 'AUD',
      final marker => marker == code,
    };

DateTime? _date(String text, DateTime current) {
  const months = {
    'jan': 1,
    'feb': 2,
    'mar': 3,
    'apr': 4,
    'may': 5,
    'mei': 5,
    'jun': 6,
    'jul': 7,
    'aug': 8,
    'agu': 8,
    'ags': 8,
    'sep': 9,
    'oct': 10,
    'okt': 10,
    'nov': 11,
    'dec': 12,
    'des': 12,
  };
  final pattern = RegExp(
    r'\b(\d{4}|\d{1,2})[ ./-](\d{1,2}|[a-zA-Z]{3,9})[ ./-](\d{4}|\d{1,2})\b',
  );
  for (final match in pattern.allMatches(text)) {
    final iso = match[1]!.length == 4;
    final yearText = match[iso ? 1 : 3]!;
    final year = int.parse(yearText) + (yearText.length == 2 ? 2000 : 0);
    final monthText = match[2]!.toLowerCase();
    final month = int.tryParse(monthText) ?? months[monthText.substring(0, 3)];
    final day = int.parse(match[iso ? 3 : 1]!);
    if (month == null || year < 2000 || year > 2100) continue;
    final time = RegExp(
      r'\b([01]?\d|2[0-3]):([0-5]\d)(?::\d\d)?\s*(am|pm)?\b',
      caseSensitive: false,
    ).firstMatch(text);
    var hour = current.hour;
    var minute = current.minute;
    if (time != null) {
      hour = int.parse(time[1]!);
      minute = int.parse(time[2]!);
      if (time[3] != null) {
        hour = hour % 12 + (time[3]!.toLowerCase() == 'pm' ? 12 : 0);
      }
    }
    final value = DateTime(year, month, day, hour, minute);
    if (value.year == year && value.month == month && value.day == day) {
      return value;
    }
  }
  return null;
}

String? _merchant(List<String> lines) {
  final header = RegExp(
    r'^(?:jl\.?|jalan|telp?|phone|invoice|receipt|struk|nota|kasir|cashier|no\.?|tanggal|date|time|waktu|order|npwp|total|payment|transaksi|thank|terima kasih|www|https?|qris)\b',
    caseSensitive: false,
  );
  for (final line in lines.take(6)) {
    final name = line.replaceFirst(
      RegExp(
        r'^(?:merchant|nama toko|toko tujuan)\s*[:\-]\s*',
        caseSensitive: false,
      ),
      '',
    );
    if (name.length > 80 ||
        !RegExp(r'[A-Za-z]{3}').hasMatch(name) ||
        header.hasMatch(name) ||
        _excluded.hasMatch(name) ||
        _moneyMark.hasMatch(name) ||
        RegExp(r'\d{5}|[@:/]|\d[.,]\d{3}').hasMatch(name)) {
      continue;
    }
    return name;
  }
  return null;
}

String? _category(String text) {
  const rules = {
    'Food delivery': r'gofood|grabfood|shopeefood',
    'Groceries':
        r'indomaret|alfamart|alfamidi|supermarket|hypermart|minimarket|superindo',
    'Fuel': r'pertamina|pertalite|pertamax|spbu|shell',
    'Ride-hailing': r'goride|gocar|grabbike|grabcar',
    'Medicine': r'apotek|apotik|pharmacy|kimia farma',
    'Coffee': r'coffee|kopi|starbucks|espresso|latte',
    'Dining out':
        r'restaurant|restoran|warung|rumah makan|cafe|kafe|bakso|ayam|nasi|burger|pizza',
    'Shopping': r'shopee|tokopedia|lazada|blibli',
  };
  for (final rule in rules.entries) {
    if (RegExp('\\b(${rule.value})\\b', caseSensitive: false).hasMatch(text)) {
      return rule.key;
    }
  }
  return null;
}

ReceiptDetails parseReceipt(
  String text, {
  required String currency,
  required int minorUnit,
  required DateTime currentDate,
}) {
  final lines = text
      .split('\n')
      .map((s) => s.trim().replaceAll(RegExp(r'\s+'), ' '))
      .where((s) => s.isNotEmpty)
      .toList();
  int? total;
  var mismatch = false;
  // Prefer final payment labels. Cash handed over, change and order numbers
  // can all be larger than the amount actually spent.
  search:
  for (final label in _totalLabels) {
    for (var i = lines.length - 1; i >= 0; i--) {
      final line = lines[i];
      final match = label.firstMatch(line);
      if (match == null || _excluded.hasMatch(line)) continue;
      var value = line
          .substring(match.end)
          .replaceFirst(RegExp(r'^[\s:=]+'), '');
      if ((value.isEmpty ||
              RegExp(
                r'^(?:RP\.?|IDR)$',
                caseSensitive: false,
              ).hasMatch(value)) &&
          i + 1 < lines.length) {
        value += lines[i + 1];
      }
      final price = _price.firstMatch(value);
      if (price == null) continue;
      final mark =
          _moneyMark.firstMatch(value)?[0] ?? _moneyMark.firstMatch(text)?[0];
      mismatch = mark != null && !_matchesCurrency(mark, currency);
      total = mismatch ? null : _minor(price[1]!, minorUnit);
      if (total != null && (total <= 0 || total > 10000000000000000)) {
        total = null;
      }
      break search;
    }
  }
  return ReceiptDetails(
    merchant: _merchant(lines),
    amountMinor: total,
    date: _date(text, currentDate),
    category: _category(text),
    currencyMismatch: mismatch,
  );
}
