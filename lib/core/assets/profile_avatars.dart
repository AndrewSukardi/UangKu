import 'package:UangKu/l10n/app_language.dart';

enum ProfilePortrait {
  bear('Bear', 'animals/bear.png'),
  goldHeadband('Gold headband', 'people/gold-headband.png'),
  cat('Cat', 'animals/cat.png'),
  dog('Dog', 'animals/dog.png'),
  roundGlasses('Round glasses', 'people/round-glasses.png'),
  rabbit('Rabbit', 'animals/rabbit.png'),
  fox('Fox', 'animals/fox.png'),
  goldHoops('Gold hoops', 'people/gold-hoops.png'),
  panda('Panda', 'animals/panda.png'),
  koala('Koala', 'animals/koala.png'),
  greenShirt('Green shirt', 'people/green-shirt.png'),
  tiger('Tiger', 'animals/tiger.png'),
  hamster('Hamster', 'animals/hamster.png'),
  tealHoodie('Teal hoodie', 'people/teal-hoodie.png'),
  otter('Otter', 'animals/otter.png'),
  frog('Frog', 'animals/frog.png'),
  redBeanie('Red beanie', 'people/red-beanie.png'),
  penguin('Penguin', 'animals/penguin.png'),
  lavenderBraids('Braids', 'people/lavender-braids.png'),
  silverHair('Silver hair', 'people/silver-hair.png');

  const ProfilePortrait(this._label, this._file);

  final String _label;
  String get label => tr(_label);
  final String _file;

  String get assetPath => 'assets/avatars/$_file';
}
