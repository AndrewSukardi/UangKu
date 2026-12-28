import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';

final savedLoanPeopleProvider = Provider.autoDispose<List<String>>((ref) {
  final saved = _decodeNames(ref.watch(settingProvider(savedLoanPeopleKey)));
  final counterparties = ref.watch(loanCounterpartiesProvider).value ?? [];
  final people = <String, String>{};
  for (final name in [...saved, ...counterparties]) {
    people.putIfAbsent(loanPersonKey(name), () => name);
  }
  final keys = people.keys.toList()..sort();
  return [for (final key in keys) people[key]!];
});

Future<String> saveLoanPerson(AppPreferences preferences, String name) async {
  var savedName = normalizeLoanPerson(name);
  final key = loanPersonKey(savedName);
  await preferences.update(savedLoanPeopleKey, (value) {
    final names = _decodeNames(value);
    for (final existing in names) {
      if (loanPersonKey(existing) == key) {
        savedName = existing;
        return value!;
      }
    }
    return jsonEncode([...names, savedName]);
  });
  return savedName;
}

List<String> _decodeNames(String? value) {
  if (value == null) return [];
  try {
    final decoded = jsonDecode(value);
    return decoded is List ? decoded.whereType<String>().toList() : [];
  } on FormatException {
    return [];
  }
}
