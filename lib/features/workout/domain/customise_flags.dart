import 'exercise_kind.dart';

/// Row fields Nest recounts after a set is logged. `planned_sets` is left out
/// on purpose: on a logged row it is the number of logged sets.
const customiseFlagKeys = [
  'can_adjust_sets',
  'can_swap',
  'can_skip',
  'skip_needs_confirm',
  'sets_min',
];

/// What the Customise exercise slider may show for one session row.
class CustomiseFlags {
  const CustomiseFlags({
    required this.canAdjustSets,
    required this.canSwap,
    required this.canSkip,
    required this.skipNeedsConfirm,
    required this.setsMin,
  });

  /// Nest flags win. An older server sends none, so the app's own rules fill
  /// in. [logged] closes Swap and Skip before Nest's new flags arrive.
  factory CustomiseFlags.of(
    Map<String, dynamic>? exercise, {
    required bool logged,
  }) {
    if (exercise == null) return none;
    bool flag(String key, bool fallback) {
      final value = exercise[key];
      return value is bool ? value : fallback;
    }

    final min = int.tryParse('${exercise['sets_min']}') ?? 1;
    return CustomiseFlags(
      canAdjustSets: flag('can_adjust_sets', workoutIsStrength(exercise)),
      canSwap: !logged && flag('can_swap', workoutCanSwap(exercise)),
      canSkip: !logged && flag('can_skip', true),
      skipNeedsConfirm: flag('skip_needs_confirm', true),
      setsMin: min < 1 ? 1 : min,
    );
  }

  static const none = CustomiseFlags(
    canAdjustSets: false,
    canSwap: false,
    canSkip: false,
    skipNeedsConfirm: true,
    setsMin: 1,
  );

  final bool canAdjustSets;
  final bool canSwap;
  final bool canSkip;
  final bool skipNeedsConfirm;
  final int setsMin;

  bool get any => canAdjustSets || canSwap || canSkip;
}
