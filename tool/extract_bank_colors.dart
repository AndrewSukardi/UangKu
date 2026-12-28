// Reads the most used colours from your bank SVG logos, to fill in / verify the brand colours
// in BankAssets.
//
//   dart run tool/extract_bank_colors.dart                # scans assets/bank
//   dart run tool/extract_bank_colors.dart path/to/svgs   # another folder
//
// Output example:   bca    #0060AF x14   #FFFFFF x2
// Copy the first colour into BankAssets (the 5th value). White, black and grays are skipped
// because they are almost never the brand colour. Pick by eye if a logo has several colours.
// Only hex colours (#RRGGBB / #RGB) are read; logos that use names or rgb() show "(none)".
import 'dart:io';
import 'dart:math';

void main(List<String> args) {
  final dir = Directory(args.isNotEmpty ? args.first : 'assets/bank');
  if (!dir.existsSync()) {
    stderr.writeln('Folder not found: ${dir.path}');
    exit(1);
  }

  final files = dir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.toLowerCase().endsWith('.svg'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  final hex = RegExp(r'#([0-9a-fA-F]{6}|[0-9a-fA-F]{3})\b');

  for (final f in files) {
    final svg = f.readAsStringSync();
    final counts = <String, int>{};
    for (final m in hex.allMatches(svg)) {
      var c = m.group(1)!.toUpperCase();
      if (c.length == 3) c = c.split('').map((x) => '$x$x').join();
      if (_isNeutral(c)) continue;
      counts[c] = (counts[c] ?? 0) + 1;
    }
    final top = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final name = f.uri.pathSegments.last.replaceAll(RegExp(r'\.svg$', caseSensitive: false), '');
    final line = top.isEmpty
        ? '(none)'
        : top.take(3).map((e) => '#${e.key} x${e.value}').join('   ');
    stdout.writeln('${name.padRight(22)}$line');
  }
  if (files.isEmpty) stdout.writeln('No .svg files in ${dir.path}');
}

/// white / black / grays: the channels are (almost) equal
bool _isNeutral(String c) {
  final r = int.parse(c.substring(0, 2), radix: 16);
  final g = int.parse(c.substring(2, 4), radix: 16);
  final b = int.parse(c.substring(4, 6), radix: 16);
  return max(r, max(g, b)) - min(r, min(g, b)) < 24;
}