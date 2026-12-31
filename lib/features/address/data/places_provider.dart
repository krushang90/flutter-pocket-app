import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Country values from `GET /catalog/options` that have a bundled place file.
const _placeFiles = {
  'India': 'IN',
  'United Arab Emirates': 'AE',
  'United States': 'US',
  'United Kingdom': 'GB',
  'Singapore': 'SG',
  'Australia': 'AU',
  'Canada': 'CA',
  'Nepal': 'NP',
  'Bangladesh': 'BD',
  'Sri Lanka': 'LK',
  'Saudi Arabia': 'SA',
  'Qatar': 'QA',
  'Kuwait': 'KW',
  'Oman': 'OM',
  'Malaysia': 'MY',
};

/// States with their cities for one country, loaded only when needed.
/// Empty when there is no list; the member can then type the name.
final placesProvider =
    FutureProvider.family<Map<String, List<String>>, String>((
  ref,
  country,
) async {
  final code = _placeFiles[country.trim()];
  if (code == null) return const {};
  try {
    final raw = await rootBundle.loadString('assets/places/$code.json');
    return {
      for (final entry in (jsonDecode(raw) as Map<String, dynamic>).entries)
        entry.key: (entry.value as List).cast<String>(),
    };
  } catch (_) {
    return const {};
  }
});

List<String> citiesForState(Map<String, List<String>> places, String state) {
  final wanted = state.trim().toLowerCase();
  for (final entry in places.entries) {
    if (entry.key.toLowerCase() == wanted) return entry.value;
  }
  return const [];
}
