final _thousands = RegExp(r'\B(?=(\d{3})+(?!\d))');

String groupAmountDigits(String digits) => digits.replaceAll(_thousands, '.');

int? parseMinorAmount(String raw, int minorUnit) {
  final match = RegExp(r'^(\d+)(?:[.,](\d+))?$').firstMatch(raw.trim());
  if (match == null) return null;
  final fraction = match[2] ?? '';
  if (fraction.length > minorUnit) return null;
  return int.tryParse('${match[1]}${fraction.padRight(minorUnit, '0')}');
}

int rescaleMinorAmount(int amount, int fromUnit, int toUnit, int maxAmount) {
  final ten = BigInt.from(10);
  final scaled = BigInt.from(amount) * ten.pow(toUnit) ~/ ten.pow(fromUnit);
  final limit = BigInt.from(maxAmount);
  return (scaled > limit ? limit : scaled).toInt();
}

final _exchangeRate = RegExp(r'^(\d+)(?:[.,](\d+))?$');

/// Converts source minor units at a positive destination-per-source rate.
int? convertMinorAmount(
  int amount,
  int sourceUnit,
  int destinationUnit,
  String rate,
) {
  final match = _exchangeRate.firstMatch(rate.trim());
  if (match == null || amount <= 0) return null;
  final fraction = match[2] ?? '';
  final rateDigits = BigInt.parse('${match[1]}$fraction');
  if (rateDigits == BigInt.zero) return null;

  final ten = BigInt.from(10);
  final divisor = ten.pow(sourceUnit + fraction.length);
  final product = BigInt.from(amount) * rateDigits * ten.pow(destinationUnit);
  final converted = int.tryParse(
    ((product + divisor ~/ BigInt.two) ~/ divisor).toString(),
  );
  return converted != null && converted > 0 ? converted : null;
}

String formatMinorAmount(int minor, int minorUnit, {bool grouping = true}) =>
    _formatMinorDigits(minor.toString(), minorUnit, grouping: grouping);

/// Display amounts put the sign before the currency. Inputs use [formatMinorAmount].
String formatMoney(
  int minor,
  int minorUnit,
  String symbol, {
  bool showPlus = false,
}) => _moneyDigits(minor.toString(), minorUnit, symbol, showPlus: showPlus);

/// A sum of valid transaction amounts can exceed a single 64-bit amount.
String formatMoneyTotal(BigInt minor, int minorUnit, String symbol) =>
    _moneyDigits(minor.toString(), minorUnit, symbol, showPlus: false);

String _moneyDigits(
  String minor,
  int minorUnit,
  String symbol, {
  required bool showPlus,
}) {
  final negative = minor.startsWith('-');
  final sign = negative
      ? '- '
      : showPlus && minor != '0'
      ? '+ '
      : '';
  final amount = _formatMinorDigits(
    negative ? minor.substring(1) : minor,
    minorUnit,
  );
  return '$sign$symbol $amount';
}

String formatBalanceChange(
  int before,
  int after,
  int minorUnit,
  String symbol,
) {
  final difference = BigInt.from(after) - BigInt.from(before);
  return _moneyDigits(difference.toString(), minorUnit, symbol, showPlus: true);
}

String _formatMinorDigits(String minor, int minorUnit, {bool grouping = true}) {
  final sign = minor.startsWith('-') ? '-' : '';
  final digits = minor.substring(sign.length).padLeft(minorUnit + 1, '0');
  final whole = digits.substring(0, digits.length - minorUnit);
  final formattedWhole = grouping ? groupAmountDigits(whole) : whole;
  final fraction = minorUnit == 0
      ? ''
      : ',${digits.substring(digits.length - minorUnit)}';
  return '$sign$formattedWhole$fraction';
}
