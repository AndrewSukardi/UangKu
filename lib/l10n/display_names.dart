import 'package:UangKu/core/database/app_database.dart';
import 'app_language.dart';

// Only localize names shipped with the app. Database keys and user-defined
// names stay unchanged, even if they match other interface text.
const _currencyNames = {
  'IDR': 'Indonesian Rupiah',
  'USD': 'US Dollar',
  'EUR': 'Euro',
  'SGD': 'Singapore Dollar',
  'MYR': 'Malaysian Ringgit',
  'JPY': 'Japanese Yen',
  'GBP': 'British Pound',
  'AUD': 'Australian Dollar',
  'CYN': 'Chinese Yuan',
  'CNY': 'Chinese Yuan',
};

extension CurrencyDisplay on Currency {
  String get displayName => _currencyNames[code] == name ? tr(name) : name;
}

const _categoryNames = {
  CategoryType.expense: {
    'Food & Drink',
    'Groceries',
    'Transport',
    'Housing',
    'Bills & Utilities',
    'Health',
    'Entertainment',
    'Education',
    'Shopping',
    'Travel',
    'Receivable',
    'Debt repayment',
    'Other',
    'Coffee',
    'Fuel',
  },
  CategoryType.income: {
    'Salary',
    'Bonus',
    'Investment',
    'Debt',
    'Receivable repayment',
    'Other',
  },
  CategoryType.other: {'Transfer', 'Fee'},
  CategoryType.asset: {
    'Gold',
    'Silver',
    'Jewelry',
    'Property',
    'Stocks',
    'Other',
  },
};

String? categoryDisplayName(String? name, CategoryType type) =>
    name != null && _categoryNames[type]!.contains(name) ? tr(name) : name;

extension CategoryDisplay on Category {
  String get displayName => categoryDisplayName(name, type)!;
}

extension LoanDisplay on TransactionListItem {
  String? get displayLoanTitle {
    final person = normalizeLoanPerson(plan?.counterparty ?? '');
    if (person.isEmpty) return null;
    final action = switch (loanKind) {
      LoanEntryKind.borrow => tr('Borrowed from'),
      LoanEntryKind.repayDebt => tr('Repayment to'),
      LoanEntryKind.lend => tr('Lent to'),
      LoanEntryKind.receiveRepayment => tr('Repayment from'),
      null => null,
    };
    return action == null ? null : '$action $person';
  }
}
