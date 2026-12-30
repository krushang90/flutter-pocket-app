import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/storage/pocket_ui_store.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../home/data/pocket_member_repository.dart';
import '../domain/favourite_rules.dart';

Future<void> toggleExerciseFavourite(
  WidgetRef ref,
  BuildContext context,
  Map<String, dynamic> exercise,
) async {
  if (!favouriteAllowed(exercise)) return;
  final name = favouriteTitle(exercise);
  final muscle = favouriteMuscle(exercise);
  final type = favouriteType(exercise);
  final ui = ref.read(pocketUiProvider);
  final details = Map<String, FavouriteSlot>.from(ui.favouriteDetails);
  var names = [...ui.favourites];

  if (names.contains(name)) {
    names.remove(name);
    details.remove(name);
  } else {
    final group = favouritesInGroup(names, details, muscle, type);
    if (group.length >= 3) {
      final replace = await showFavouriteCapSheet(
        context,
        muscle: muscle,
        type: type,
        current: group,
      );
      if (replace == null || replace.isEmpty) return;
      names.remove(replace);
      details.remove(replace);
    }
    names.add(name);
    details[name] = FavouriteSlot(
      name: name,
      muscle: muscle,
      type: type,
      exerciseId: '${exercise['exercise_id'] ?? exercise['id'] ?? ''}'.trim(),
      imageUrl: '${exercise['image_url'] ?? exercise['figure_url'] ?? ''}'.trim(),
    );
  }

  final next = ui.copyWith(favourites: names, favouriteDetails: details);
  await ref.read(pocketUiProvider.notifier).patch(next);
  try {
    final items = <Map<String, dynamic>>[
      for (final n in names)
        if ('${details[n]?.exerciseId ?? ''}'.trim().isNotEmpty)
          {
            'exercise_id': details[n]!.exerciseId,
            'exercise_type': (details[n]?.type ?? 'equipment').toLowerCase(),
          },
    ];
    await ref.read(pocketMemberRepositoryProvider).memberApi.putFavourites(items);
  } catch (_) {}
}

Future<String?> showFavouriteCapSheet(
  BuildContext context, {
  required String muscle,
  required String type,
  required List<FavouriteSlot> current,
}) {
  return showCanvasSheet<String>(
    context: context,
    child: CanvasSheetBody(
      title: favouriteCapMessage(muscle, type),
      children: [
        for (final slot in current) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  slot.name,
                  style: const TextStyle(
                    color: AppColors.navy,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              OutlinedButton(
                onPressed: () => Navigator.pop(context, slot.name),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.orange,
                  side: const BorderSide(color: AppColors.orange),
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                child: const Text(
                  'Replace',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        PocketGhostButton(
          label: 'Cancel',
          onPressed: () => Navigator.pop(context),
        ),
      ],
    ),
  );
}

class FavouriteHeart extends ConsumerWidget {
  const FavouriteHeart({
    super.key,
    required this.exercise,
    this.boxed = false,
  });

  final Map<String, dynamic>? exercise;
  final bool boxed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = exercise;
    if (current == null || !favouriteAllowed(current)) {
      return const SizedBox.shrink();
    }
    final name = favouriteTitle(current);
    final on = ref.watch(pocketUiProvider).favourites.contains(name);
    final icon = Icon(
      on ? Icons.favorite : Icons.favorite_border,
      color: AppColors.orange,
      size: boxed ? 18 : 24,
    );
    if (!boxed) {
      return IconButton(
        onPressed: () => toggleExerciseFavourite(ref, context, current),
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        icon: icon,
      );
    }
    return Material(
      color: on ? AppColors.peach : AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: on ? AppColors.peach : AppColors.cardLine),
      ),
      child: InkWell(
        onTap: () => toggleExerciseFavourite(ref, context, current),
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(width: 36, height: 36, child: Center(child: icon)),
      ),
    );
  }
}
