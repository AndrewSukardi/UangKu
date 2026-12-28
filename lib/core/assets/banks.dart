// Built-in providers and their brand colours. BanksDao.syncBuiltinBanks upserts
// them on app start. Pickers show the shared bank or e-wallet icon.
//
// type : BankType.bank (conventional) | BankType.digitalBank | BankType.ewallet
// color: the brand colour '#RRGGBB' (optional). Wallets linked to the bank follow it unless the
//        user picks a custom colour for the wallet. Run `dart run tool/extract_bank_colors.dart`
//        to read the colour from your own SVG files and fill in the blanks / verify the guesses.
//
// Source logos in assets/bank/ are used by the colour extraction tool.
import 'package:UangKu/core/database/converters.dart';

enum BankAssets {
  // ---- banks
  bca('bca', BankType.bank, 'Bank Central Asia', 'BCA', '#0060AF'),
  mandiri('mandiri', BankType.bank, 'Bank Mandiri', 'Mandiri', '#003D79'),
  bni(
    'bni',
    BankType.bank,
    'Bank Negara Indonesia',
    'BNI',
    '#F15A23',
  ), // medium
  bri('bri', BankType.bank, 'Bank Rakyat Indonesia', 'BRI', '#00529C'),
  btn('btn', BankType.bank, 'Bank Tabungan Negara', 'BTN', '#015BFD'),
  cimbNiaga('cimb-niaga', BankType.bank, 'CIMB Niaga', 'CIMB Niaga', '#790008'),
  permata('permata', BankType.bank, 'Bank Permata', 'Permata', '#035DEE'),
  danamon(
    'danamon',
    BankType.bank,
    'Bank Danamon',
    'Danamon',
    '#FFA400',
  ), // medium
  ocbc('ocbc', BankType.bank, 'OCBC', 'OCBC', '#ED1C24'), // medium
  maybank('maybank', BankType.bank, 'Maybank Indonesia', 'Maybank', '#FFC20E'),
  panin('panin', BankType.bank, 'Bank Panin', 'Panin', '#0478BF'),
  mega('mega', BankType.bank, 'Bank Mega', 'Mega', '#fa9d1c'),
  uob('uob', BankType.bank, 'UOB Indonesia', 'UOB', '#0B3B8C'),
  hsbc('hsbc', BankType.bank, 'HSBC Indonesia', 'HSBC', '#DB0011'),
  bsi('bsi', BankType.bank, 'Bank Syariah Indonesia', 'BSI', '#00A39D'),
  smbc('smbc', BankType.bank, 'Bank SMBC Indonesia', 'SMBC', '#134939'),
  bjb('bjb', BankType.bank, 'Bank BJB', 'BJB', '#1B517E'),
  jatim('bank-jatim', BankType.bank, 'Bank Jatim', 'Jatim', '#D2272C'),
  sinarmas('sinarmas', BankType.bank, 'Bank Sinarmas', 'Sinarmas', '#ED1D24'),
  // ---- digital banks
  jenius('jenius', BankType.digitalBank, 'Jenius (BTPN)', 'Jenius', '#00A9E0'),
  jago('jago', BankType.digitalBank, 'Bank Jago', 'Jago', '#FFB300'),
  seabank('seabank', BankType.digitalBank, 'SeaBank', 'SeaBank', '#F15A29'),
  blu('blu', BankType.digitalBank, 'blu by BCA Digital', 'blu', '#00AEEF'),
  neo('neo', BankType.digitalBank, 'Bank Neo Commerce', 'Neo', '#FFBE00'),
  allo('allo', BankType.digitalBank, 'Allo Bank', 'Allo', '#FFB003'),
  raya('raya', BankType.digitalBank, 'Bank Raya Indonesia', 'Raya', '#08579B'),
  superbank(
    'superbank',
    BankType.digitalBank,
    'Superbank',
    'Superbank',
    '#AFEE00',
  ),
  krom('krom', BankType.digitalBank, 'Krom Bank', 'Krom', '#6834CD'),
  saqu('bank-saqu', BankType.digitalBank, 'Bank Saqu', 'Saqu', '#FF5564'),
  aladin(
    'aladin',
    BankType.digitalBank,
    'Bank Aladin Syariah',
    'Aladin',
    '#1B21CC',
  ),
  amar('amar-bank', BankType.digitalBank, 'Amar Bank', 'Amar', '#0A8474'),
  lineBank(
    'line-bank',
    BankType.digitalBank,
    'LINE Bank by Hana Bank',
    'LINE Bank',
    '#00D200',
  ),
  // ---- e-wallets
  gopay('gopay', BankType.ewallet, 'GoPay', 'GoPay', '#00AED6'),
  ovo('ovo', BankType.ewallet, 'OVO', 'OVO', '#4C2A86'),
  dana('dana', BankType.ewallet, 'DANA', 'DANA', '#118EEA'),
  shopeepay('shopeepay', BankType.ewallet, 'ShopeePay', 'ShopeePay', '#EE4D2D'),
  linkaja('linkaja', BankType.ewallet, 'LinkAja', 'LinkAja', '#E31E24'),
  astraPay('astrapay', BankType.ewallet, 'AstraPay', 'AstraPay', '#0045E5'),
  iSaku('i-saku', BankType.ewallet, 'i.saku', 'i.saku', '#3151B0'),
  sakuku('sakuku', BankType.ewallet, 'Sakuku', 'Sakuku', '#416884'),
  doku('doku', BankType.ewallet, 'DOKU Wallet', 'DOKU', '#E2261D'),
  pospay('pospay', BankType.ewallet, 'Pospay', 'Pospay', '#ED6A1D'),
  // ---- e-money
  eMoney('e-money', BankType.emoney, 'E-Money', 'E-Money', '#F36725'),
  flazz('flazz', BankType.emoney, 'Flazz', 'Flazz', '#0354A5'),
  brizzi('brizzi', BankType.emoney, 'Brizzi', 'Brizzi', '#0657C3'),
  tapCash('tap-cash', BankType.emoney, 'TapCash', 'TapCash', '#F17028');

  const BankAssets(
    this.code,
    this.type,
    this.displayName,
    this.shortName, [
    this.color,
  ]);

  final String code;
  final BankType type;
  final String displayName;
  final String shortName;
  final String? color; // '#RRGGBB'

  static const String basePath = 'assets/bank/';

  String get fileName => '$code.svg';
  String get path => '$basePath$fileName';
}
