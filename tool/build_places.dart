// Builds assets/places/<ISO2>.json from the pinned dataset release.
//
// Usage: dart run tool/build_places.dart <path to countries+states+cities.json>
// Source and licence: see assets/places/NOTICE.txt
import 'dart:convert';
import 'dart:io';

const _codes = {
  'IN', 'AE', 'US', 'GB', 'SG', 'AU', 'CA', 'NP', 'BD', 'LK', 'SA', 'QA', //
  'KW', 'OM', 'MY',
};

void main(List<String> args) {
  final countries =
      jsonDecode(File(args.single).readAsStringSync()) as List<dynamic>;
  final out = Directory('assets/places')..createSync(recursive: true);
  final missing = {..._codes};
  for (final country in countries.cast<Map<String, dynamic>>()) {
    final code = '${country['iso2']}';
    if (!missing.remove(code)) continue;
    final states = <String, List<String>>{};
    for (final state
        in (country['states'] as List).cast<Map<String, dynamic>>()) {
      // Commas would break the joined address line.
      final name = _clean(state['name']);
      final cities = {
        for (final city in (state['cities'] as List? ?? const []))
          _clean((city as Map)['name']),
      }.where((c) => c.isNotEmpty).toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      // These countries list districts or territories that hold no cities.
      if (cities.isEmpty && const {'GB', 'LK', 'US'}.contains(code)) continue;
      states[name] = cities;
    }
    final names = states.keys.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final file = File('${out.path}/$code.json')
      ..writeAsStringSync(jsonEncode({for (final n in names) n: states[n]}));
    final count = states.values.fold<int>(0, (sum, c) => sum + c.length);
    final empty = states.values.where((c) => c.isEmpty).length;
    stdout.writeln(
      '$code states=${names.length} cities=$count '
      'statesWithoutCities=$empty bytes=${file.lengthSync()}',
    );
  }
  if (missing.isNotEmpty) {
    stderr.writeln('Missing countries: $missing');
    exitCode = 1;
  }
}

String _clean(Object? raw) =>
    '${raw ?? ''}'.replaceAll(',', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
