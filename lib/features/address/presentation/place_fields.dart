import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/validation/field_validators.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../catalog/data/catalog_providers.dart';
import '../data/places_provider.dart';

typedef PlaceSelection = ({String country, String state, String city});

/// Country, State and City, each depending on the one above it.
class PlaceFields extends ConsumerWidget {
  const PlaceFields({
    super.key,
    required this.country,
    required this.state,
    required this.city,
    required this.onChanged,
    this.errors = const {},
  });

  final String country;
  final String state;
  final String city;
  final ValueChanged<PlaceSelection> onChanged;
  final Map<AddressField, String> errors;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentCountry = country.trim().isEmpty ? 'India' : country.trim();
    final countries =
        ref.watch(catalogOptionsProvider).value?.countries ?? const [];
    final hasState = state.trim().isNotEmpty;

    // Warm the list so the State sheet opens without a wait.
    ref.watch(placesProvider(currentCountry));

    Future<void> pickCountry() async {
      final picked = await showPlaceSearchSheet(
        context: context,
        title: 'Country',
        selected: currentCountry,
        options: countries.isEmpty
            ? const ['India']
            : [for (final item in countries) item.value],
      );
      if (picked == null || picked == currentCountry) return;
      onChanged((country: picked, state: '', city: ''));
    }

    Future<void> pickState() async {
      final places = await ref.read(placesProvider(currentCountry).future);
      if (!context.mounted) return;
      final picked = await showPlaceSearchSheet(
        context: context,
        title: 'State',
        selected: state,
        options: places.keys.toList(),
        allowTyped: true,
      );
      if (picked == null || picked == state) return;
      onChanged((country: currentCountry, state: picked, city: ''));
    }

    Future<void> pickCity() async {
      final places = await ref.read(placesProvider(currentCountry).future);
      if (!context.mounted) return;
      final picked = await showPlaceSearchSheet(
        context: context,
        title: 'City',
        selected: city,
        options: citiesForState(places, state),
        allowTyped: true,
      );
      if (picked == null) return;
      onChanged((country: currentCountry, state: state, city: picked));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PocketFieldLabel('Country'),
        PocketSelectField(
          value: currentCountry,
          errorText: errors[AddressField.country],
          onTap: pickCountry,
        ),
        const SizedBox(height: 12),
        const PocketFieldLabel('State'),
        PocketSelectField(
          value: hasState ? state : 'Select state',
          placeholder: !hasState,
          errorText: errors[AddressField.state],
          onTap: pickState,
        ),
        const SizedBox(height: 12),
        const PocketFieldLabel('City'),
        PocketSelectField(
          value: city.trim().isNotEmpty
              ? city
              : hasState
                  ? 'Select city'
                  : 'Select state first',
          placeholder: city.trim().isEmpty,
          errorText: errors[AddressField.city],
          onTap: hasState ? pickCity : null,
        ),
      ],
    );
  }
}

/// Scrollable list with search. With [allowTyped], a name that is not in the
/// list can be typed and used.
Future<String?> showPlaceSearchSheet({
  required BuildContext context,
  required String title,
  required List<String> options,
  required String selected,
  bool allowTyped = false,
}) {
  FocusManager.instance.primaryFocus?.unfocus();
  return showCanvasSheet<String>(
    context: context,
    child: _PlaceSearchSheet(
      title: title,
      options: options,
      selected: selected,
      allowTyped: allowTyped,
    ),
  );
}

class _PlaceSearchSheet extends StatefulWidget {
  const _PlaceSearchSheet({
    required this.title,
    required this.options,
    required this.selected,
    required this.allowTyped,
  });

  final String title;
  final List<String> options;
  final String selected;
  final bool allowTyped;

  @override
  State<_PlaceSearchSheet> createState() => _PlaceSearchSheetState();
}

class _PlaceSearchSheetState extends State<_PlaceSearchSheet> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Widget _row(String label, {required VoidCallback onTap, bool on = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: on ? AppColors.peach : AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: on ? AppColors.orange : AppColors.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: on ? AppColors.orangeDeep : AppColors.navy,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (on)
                  const Icon(Icons.check, color: AppColors.orange, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Commas separate the parts of the saved address line.
    final typed = _query.text
        .replaceAll(',', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final q = typed.toLowerCase();
    final matches = [
      for (final option in widget.options)
        if (option.toLowerCase().contains(q)) option,
    ];
    if (q.isNotEmpty) {
      // Names that start with the search come first.
      final starts = matches.where((m) => m.toLowerCase().startsWith(q));
      final rest = matches.where((m) => !m.toLowerCase().startsWith(q));
      final sorted = [...starts, ...rest];
      matches
        ..clear()
        ..addAll(sorted);
    }
    final exact = matches.any((m) => m.toLowerCase() == q);
    final canUseTyped =
        widget.allowTyped && !exact && placeNameError(typed, '') == null;
    final hint = widget.allowTyped && q.isEmpty
        ? 'Not in the list? Type it in the box above.'
        : matches.isEmpty && !canUseTyped
            ? 'No match found.'
            : null;
    final media = MediaQuery.of(context);
    final height = math.max(
      150.0,
      math.min(
        media.size.height * 0.7,
        media.size.height - media.viewInsets.bottom - 110,
      ),
    );
    return SizedBox(
      height: height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.title,
            style: const TextStyle(
              color: AppColors.navy,
              fontWeight: FontWeight.w800,
              fontSize: 20,
            ),
          ),
          if (widget.allowTyped)
            const Text(
              'Data: Countries States Cities Database (ODbL)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: AppColors.muted, fontSize: 10),
            ),
          const SizedBox(height: 8),
          PocketTextField(
            controller: _query,
            hint: 'Search',
            maxLength: maxPlaceLength,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              itemCount: matches.length + 1,
              itemBuilder: (context, index) {
                // The help line leads; the typed name follows the matches.
                if (hint != null && index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      hint,
                      style: const TextStyle(color: AppColors.muted),
                    ),
                  );
                }
                final at = hint == null ? index : index - 1;
                if (at < matches.length) {
                  final option = matches[at];
                  return _row(
                    option,
                    on: option == widget.selected,
                    onTap: () => Navigator.pop(context, option),
                  );
                }
                if (!canUseTyped) return const SizedBox.shrink();
                return _row(
                  'Not in the list? Use "$typed"',
                  onTap: () => Navigator.pop(context, typed),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
