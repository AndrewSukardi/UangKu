/// Legacy icon IDs used by saved wallets and custom bank profiles.
enum IconAssets {
  money('money.png'),
  bank('bank-building.png'),
  eWallet('phone.png'),
  creditCard('credit-card.png');

  const IconAssets(this.fileName);

  final String fileName;

  static const String basePath = 'assets/icon/';

  String get path => '$basePath$fileName';
}
