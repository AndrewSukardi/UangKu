import 'card_billing.dart';

enum CardInstallmentTiming { statement, conversion, followingStatement }

// Pure Dart (no Drift) so it is easy to unit-test.
// All money is in minor units (integers). Rounding remainders go to the LAST payment,
// so the principal parts always add up exactly to the purchase amount.
class InstallmentLine {
  final int seq;
  final String chargeDate;
  final int principal, interest, fee;
  const InstallmentLine({
    required this.seq,
    required this.chargeDate,
    required this.principal,
    required this.interest,
    required this.fee,
  });
  int get total => principal + interest + fee;
}

/// A fee charged in EACH month from [fromMonth] to [toMonth] (inclusive).
class InstallmentFee {
  final int fromMonth, toMonth, amountMinor;
  const InstallmentFee({
    required this.fromMonth,
    required this.toMonth,
    required this.amountMinor,
  });
}

class InstallmentInterest {
  final int fromMonth, toMonth, rateBp;
  const InstallmentInterest({
    required this.fromMonth,
    required this.toMonth,
    required this.rateBp,
  });
}

/// Builds the payment schedule.
///  - [rateBp]        interest in basis points: 5% = 500
///  - [monthlyAmount] optional exact monthly amount printed by the bank. When given,
///                    the interest part is derived from it (monthly - principal part).
///  - [adminFee]      one-time fee, added to payment #1.
List<InstallmentLine> buildSchedule({
  required int principal,
  required int termMonths,
  required DateTime firstDueDate,
  int rateBp = 0,
  int adminFee = 0,
  List<({int months, int amount})> fixed = const [],
}) {
  final amounts = <int>[
    for (final f in fixed) ...List.filled(f.months, f.amount),
  ];
  final restMonths = termMonths - amounts.length;
  if (restMonths < 0) {
    throw ArgumentError('fixed payments cover more than $termMonths months');
  }
  final fixedSum = amounts.fold<int>(0, (s, a) => s + a);

  final int interest;
  final int total;
  if (restMonths == 0) {
    total = fixedSum;
    interest = total - principal - adminFee;
    if (interest < 0) {
      throw ArgumentError('payments are lower than the purchase amount');
    }
  } else {
    interest = principal * rateBp * termMonths ~/ 120000;
    total = principal + interest + adminFee;
    final rest = total - fixedSum;
    if (rest <= 0) {
      throw ArgumentError('fixed payments already cover the whole amount');
    }
    final each = rest ~/ restMonths;
    for (var i = 0; i < restMonths; i++) {
      amounts.add(i == restMonths - 1 ? rest - each * (restMonths - 1) : each);
    }
  }

  var interestLeft = interest;
  final lines = <InstallmentLine>[];
  for (var i = 0; i < amounts.length; i++) {
    final last = i == amounts.length - 1;
    final fee = i == 0 ? adminFee : 0;
    final intr = last
        ? interestLeft
        : (interest * amounts[i] ~/ total).clamp(0, interestLeft).toInt();
    final prin = amounts[i] - intr - fee;
    if (prin < 0) {
      throw ArgumentError(
        'payment ${i + 1} is smaller than its interest + fee',
      );
    }
    interestLeft -= intr;
    lines.add(
      InstallmentLine(
        seq: i + 1,
        chargeDate: _addMonths(firstDueDate, i),
        principal: prin,
        interest: intr,
        fee: fee,
      ),
    );
  }
  return lines;
}

/// Principal is split evenly (remainder on the last month). Interest per month is
/// original principal times the flat monthly rate entered for that tier.
List<InstallmentLine> buildInstallmentSchedule({
  required int principal,
  required int termMonths,
  required DateTime purchaseDate,
  int? statementDay,
  CardInstallmentTiming timing = CardInstallmentTiming.statement,
  List<InstallmentInterest> interests = const [],
  List<InstallmentFee> fees = const [],
}) {
  if (termMonths < 1) throw ArgumentError('term must be at least 1 month');
  if (principal < termMonths) {
    throw ArgumentError('amount is too small for $termMonths months');
  }
  for (final f in fees) {
    if (f.fromMonth < 1 || f.toMonth < f.fromMonth || f.toMonth > termMonths) {
      throw ArgumentError('fee months must be within 1..$termMonths');
    }
  }
  for (final i in interests) {
    if (i.fromMonth < 1 || i.toMonth < i.fromMonth || i.toMonth > termMonths) {
      throw ArgumentError('interest months must be within 1..$termMonths');
    }
  }
  final each = principal ~/ termMonths;
  String chargeDate(int month) {
    if (statementDay == null) return _addMonths(purchaseDate, month);
    final close = statementForCharge(purchaseDate, statementDay);
    DateTime cycle(int offset) =>
        cardDay(close.year, close.month + offset, statementDay);
    final day = switch (timing) {
      CardInstallmentTiming.statement => cycle(month - 1),
      CardInstallmentTiming.followingStatement => cycle(month),
      CardInstallmentTiming.conversion when month == 1 => purchaseDate,
      CardInstallmentTiming.conversion => DateTime(
        close.year,
        close.month + month - 2,
        cycle(month - 2).day + 1,
      ),
    };
    return day.toIso8601String().substring(0, 10);
  }

  return [
    for (var m = 1; m <= termMonths; m++)
      InstallmentLine(
        seq: m,
        chargeDate: chargeDate(m),
        principal: m == termMonths ? principal - each * (termMonths - 1) : each,
        interest: interests
            .where((i) => m >= i.fromMonth && m <= i.toMonth)
            .fold<int>(
              0,
              (s, i) =>
                  s +
                  (principal ~/ 10000) * i.rateBp +
                  (principal % 10000) * i.rateBp ~/ 10000,
            ),
        fee: fees
            .where((f) => m >= f.fromMonth && m <= f.toMonth)
            .fold<int>(0, (s, f) => s + f.amountMinor),
      ),
  ];
}

String _addMonths(DateTime d, int n) {
  final lastDay = DateTime(
    d.year,
    d.month + n + 1,
    0,
  ).day; // clamp 31 -> month end
  final r = DateTime(d.year, d.month + n, d.day > lastDay ? lastDay : d.day);
  return '${r.year.toString().padLeft(4, '0')}-'
      '${r.month.toString().padLeft(2, '0')}-'
      '${r.day.toString().padLeft(2, '0')}';
}
