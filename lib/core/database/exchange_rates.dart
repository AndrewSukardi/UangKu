import 'package:drift/drift.dart';

import 'app_database.dart';

/// A rate in major units, kept as a fraction through inversion and rounding.
class ManualRate {
  const ManualRate._(this.numerator, this.denominator, this.since);
  final BigInt numerator, denominator;
  final String since;
  static final _ten = BigInt.from(10);

  static ManualRate? parse(String input, {String since = ''}) {
    final match = RegExp(r'^(\d+)(?:[.,](\d+))?$').firstMatch(input.trim());
    if (match == null || input.length > 32) return null;
    final fraction = match[2] ?? '';
    final n = BigInt.parse('${match[1]}$fraction');
    if (n == BigInt.zero) return null;
    return ManualRate._(n, _ten.pow(fraction.length), since);
  }

  ManualRate get inverse => ManualRate._(denominator, numerator, since);

  BigInt convert(BigInt amount, int fromDigits, int toDigits) {
    final product = amount.abs() * numerator * _ten.pow(toDigits);
    final divisor = denominator * _ten.pow(fromDigits);
    final rounded = (product + divisor ~/ BigInt.two) ~/ divisor;
    return amount.isNegative ? -rounded : rounded;
  }

  String get display {
    final wholeLength = (numerator ~/ denominator).toString().length;
    // Retain tiny quotes and the pad's 32-character input limit. Inverse
    // quotes can be repeating decimals. Calculations use the exact ratio.
    final scale = (31 - wholeLength).clamp(0, 30);
    return _decimal(scale, ',');
  }

  /// Short transfer quotes keep at least three significant digits for
  /// very small rates. Never use this rounded text for conversion.
  String get compact {
    if (numerator >= denominator) {
      final wholeLength = (numerator ~/ denominator).toString().length;
      final scale = (5 - wholeLength).clamp(2, 4);
      return _decimal(scale, '.', keepZeros: scale == 2);
    }
    final leading = (denominator ~/ numerator).toString().length;
    return _decimal((leading + 2).clamp(5, 32), '.');
  }

  String _decimal(int scale, String separator, {bool keepZeros = false}) {
    final digits = convert(
      BigInt.one,
      0,
      scale,
    ).toString().padLeft(scale + 1, '0');
    final split = digits.length - scale;
    var decimal = digits.substring(split);
    if (!keepZeros || RegExp(r'^0+$').hasMatch(decimal)) {
      decimal = decimal.replaceFirst(RegExp(r'0+$'), '');
    }
    return digits.substring(0, split) +
        (decimal.isEmpty ? '' : '$separator$decimal');
  }
}

typedef CurrencyPair = ({Currency from, Currency to, ManualRate rate});

class RateBook {
  RateBook(List<Currency> units, List<ExchangeRate> records)
    : currencies = {for (final unit in units) unit.code: unit} {
    for (final row in records) {
      final rate = ManualRate.parse(row.rate, since: row.effectiveAt)!;
      (_history[(row.source, row.destination)] ??= []).add(rate);
      (_history[(row.destination, row.source)] ??= []).add(rate.inverse);
    }
  }

  final Map<String, Currency> currencies;
  final _history = <(String, String), List<ManualRate>>{};

  /// Each saved pair appears once, quoted in the base currency when possible.
  List<CurrencyPair> savedPairs(String base) {
    final pairs = <CurrencyPair>[];
    final seen = <(String, String)>{};
    for (final (from, to) in _history.keys) {
      if (from == base || seen.contains((to, from))) continue;
      seen.add((from, to));
      pairs.add((
        from: currencies[from]!,
        to: currencies[to]!,
        rate: rate(from, to)!,
      ));
    }
    return pairs..sort((a, b) => b.rate.since.compareTo(a.rate.since));
  }

  /// Rows arrive in effective-time order. The first quote also covers imported
  /// or older spending for which no earlier rate has ever been entered.
  ManualRate? rate(String from, String to, {String? at}) {
    final rates = _history[(from, to)];
    if (rates == null) return null;
    if (at == null) return rates.last;
    var lo = 0, hi = rates.length;
    while (lo + 1 < hi) {
      final mid = (lo + hi) ~/ 2;
      if (rates[mid].since.compareTo(at) <= 0) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return rates[lo];
  }

  BigInt? balance(BigInt amount, String from, String to) => from == to
      ? amount
      : rate(from, to)?.convert(
          amount,
          currencies[from]!.minorUnit,
          currencies[to]!.minorUnit,
        );

  int? convert(int amount, String from, String to, String at) {
    if (from == to) return amount;
    final value = rate(from, to, at: at)?.convert(
      BigInt.from(amount),
      currencies[from]!.minorUnit,
      currencies[to]!.minorUnit,
    );
    return value == null ? null : int.tryParse(value.toString());
  }
}

extension CurrencyShortcuts on AppDatabase {
  // Advance the persisted value atomically, including taps between rebuilds.
  Future<void> cycleZeroShortcut(String code) async {
    await customUpdate(
      """UPDATE currencies SET zero_shortcut = CASE zero_shortcut
        WHEN '0' THEN '00' WHEN '00' THEN '000' ELSE '0' END
        WHERE code = ?""",
      variables: [Variable.withString(code)],
      updates: {currencies},
    );
  }
}

extension LocalExchangeRates on AppDatabase {
  Future<void> saveRate(
    String from,
    String to,
    String input, {
    DateTime? effectiveAt,
  }) async {
    if (from == to || ManualRate.parse(input) == null) {
      throw ArgumentError('Enter a positive exchange rate.');
    }
    await into(exchangeRates).insert(
      ExchangeRatesCompanion.insert(
        source: from,
        destination: to,
        rate: input.trim().replaceAll(',', '.'),
        effectiveAt: toDbLocal(effectiveAt ?? DateTime.now()),
      ),
    );
  }

  SimpleSelectStatement<$ExchangeRatesTable, ExchangeRate> get _rates =>
      select(exchangeRates)..orderBy([
        (t) => OrderingTerm.asc(t.effectiveAt),
        (t) => OrderingTerm.asc(t.id),
      ]);

  Future<RateBook> loadRates() async =>
      RateBook(await select(currencies).get(), await _rates.get());

  Stream<RateBook> watchRates() => customSelect(
    'SELECT 1',
    readsFrom: {currencies, exchangeRates},
  ).watch().asyncMap((_) => loadRates());
}
