import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_notice.dart';
import '../../plan_setup/data/final9_prefs_store.dart';
import '../domain/active_session.dart';
import '../domain/exercise_view.dart';
import 'exercise_thumb.dart';
import 'workout_nav.dart';
import 'workout_session_controller.dart';

/// Swap and Skip look off once a set is logged, but a tap still says why.
class SwapSkipGate extends StatelessWidget {
  const SwapSkipGate({super.key, required this.closed, required this.child});

  final bool closed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!closed) return child;
    return Semantics(
      enabled: false,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showSwapSkipClosed(context),
        child: Opacity(opacity: 0.45, child: AbsorbPointer(child: child)),
      ),
    );
  }
}

void showSwapSkipClosed(BuildContext context) =>
    showPocketNotice(context, swapSkipClosedMessage, error: true);

Future<String?> showWorkoutSwapSheet(
  BuildContext context,
  String title, {
  bool cardio = false,
}) {
  return showCanvasSheet<String>(
    context: context,
    child: CanvasSheetBody(
      title: 'Why swap $title?',
      children: [
        PocketChoiceCard(
          title: "I don't like it",
          subtitle: "Replaced in your plan and added to Don't show again",
          selected: false,
          onTap: () => Navigator.pop(context, 'dont_like'),
        ),
        PocketChoiceCard(
          title: 'Machine busy / not available today',
          subtitle: 'Replaced for today only',
          selected: true,
          onTap: () => Navigator.pop(context, 'busy'),
        ),
        PocketChoiceCard(
          title: 'Pain',
          subtitle: 'Never counted; we check your injuries first',
          selected: false,
          onTap: () => Navigator.pop(context, 'pain'),
        ),
        if (!cardio)
          const Text(
            "Up to 50% of today's Equipment and Core exercises can be swapped (pain swaps don't count). Same muscle, same type, allowed for your level.",
            style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
          ),
        const SizedBox(height: 8),
        PocketGhostButton(
          label: 'Cancel',
          onPressed: () => Navigator.pop(context),
        ),
      ],
    ),
  );
}

Future<String?> showWorkoutSwapListSheet(
  BuildContext context,
  List<Map<String, dynamic>> items,
) {
  return showCanvasSheet<String>(
    context: context,
    child: CanvasSheetBody(
      title: 'Choose a replacement',
      children: [
        const Text(
          'The first exercise is the plan pick. You can choose any exercise on this list.',
          style: TextStyle(color: AppColors.muted, height: 1.35),
        ),
        const SizedBox(height: 12),
        for (final item in items)
          InkWell(
            onTap: () => Navigator.pop(context, '${item['id'] ?? ''}'),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  ExerciseThumb(view: ExerciseView.fromMap(item), size: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${item['name'] ?? 'Exercise'}',
                          style: const TextStyle(
                            color: AppColors.navy,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (item['algorithm_pick'] == true)
                          const Text(
                            'Plan pick',
                            style: TextStyle(
                              color: AppColors.orange,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        PocketGhostButton(
          label: 'Cancel',
          onPressed: () => Navigator.pop(context),
        ),
      ],
    ),
  );
}

/// Loads the Nest list and returns the chosen catalog id. A refused or empty
/// list shows the Nest message.
Future<String?> pickWorkoutSwapReplacement(
  WidgetRef ref,
  BuildContext context,
  String rowId,
) async {
  try {
    final options =
        await ref.read(workoutSessionProvider.notifier).swapOptionsFor(rowId);
    if (!context.mounted) return null;
    if (options.items.isEmpty) {
      showPocketNotice(context, options.message, error: true);
      return null;
    }
    final picked = await showWorkoutSwapListSheet(context, options.items);
    return picked == null || picked.isEmpty ? null : picked;
  } on ApiFailure catch (e) {
    if (context.mounted) showPocketNotice(context, e.message, error: true);
    return null;
  }
}

Future<bool?> showWorkoutSkipConfirmSheet(BuildContext context) {
  return showCanvasSheet<bool>(
    context: context,
    child: CanvasSheetBody(
      title: 'Are you sure you want to skip this exercise?',
      children: [
        PocketPrimaryButton(
          label: 'Skip',
          onPressed: () => Navigator.pop(context, true),
        ),
        const SizedBox(height: 8),
        PocketGhostButton(
          label: 'Do the exercise',
          onPressed: () => Navigator.pop(context, false),
        ),
      ],
    ),
  );
}

Future<bool?> showWorkoutSkipSheet(BuildContext context) {
  return showCanvasSheet<bool>(
    context: context,
    child: CanvasSheetBody(
      title: 'Skip this exercise?',
      children: [
        const Text(
          "If you skip this exercise, more than half of today's workout is skipped. Today won't count as a workout day; you can repeat this day at your next session.",
          style: TextStyle(color: AppColors.muted, height: 1.35),
        ),
        const SizedBox(height: 8),
        const Text(
          "Shown only when this skip makes more than half of today's workout skipped; other skips need no pop-up.",
          style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
        ),
        const SizedBox(height: 14),
        PocketPrimaryButton(
          label: 'Skip it',
          onPressed: () => Navigator.pop(context, true),
        ),
        const SizedBox(height: 8),
        PocketGhostButton(
          label: 'Keep it',
          onPressed: () => Navigator.pop(context, false),
        ),
      ],
    ),
  );
}

Future<bool?> _showThreeSkipOffer(BuildContext context) {
  return showCanvasSheet<bool>(
    context: context,
    child: CanvasSheetBody(
      title: 'Swap this exercise?',
      children: [
        const Text(
          'You skipped this exercise 3 times. Swap it with the reason "I don\'t like it"? The swap is not automatic.',
          style: TextStyle(color: AppColors.muted, height: 1.35),
        ),
        const SizedBox(height: 14),
        PocketPrimaryButton(
          label: "Swap · I don't like it",
          onPressed: () => Navigator.pop(context, true),
        ),
        const SizedBox(height: 8),
        PocketGhostButton(
          label: 'Keep it',
          onPressed: () => Navigator.pop(context, false),
        ),
      ],
    ),
  );
}

/// Opens the screen for the exercise now on the current row. The old screen is
/// replaced, so its timer and typed sets go with it.
Future<void> _openSwappedExercise(
  BuildContext context,
  WidgetRef ref, {
  bool healthSafety = false,
}) async {
  final router = GoRouter.of(context);
  final session = ref.read(workoutSessionProvider).session;
  router.pushReplacement(workoutRouteForExercise(session?.currentExercise));
  if (!healthSafety) return;
  // The next push must start from the replaced page.
  await WidgetsBinding.instance.endOfFrame;
  router.push('/app/health-safety');
}

/// Nest already wrote Don't show again; this keeps the app's copy the same.
Future<void> _rememberDontShow(WidgetRef ref, String? catalogId) async {
  if (catalogId == null) return;
  final prefs = ref.read(final9PrefsProvider).prefs;
  if (prefs.dontShowAgainIds.contains(catalogId)) return;
  await ref.read(final9PrefsProvider.notifier).patch(
        prefs.copyWith(
          dontShowAgainIds: [...prefs.dontShowAgainIds, catalogId],
        ),
        markDirty: false,
      );
}

/// Rule 14 swap for one session row: reason, Nest list, swap, right screen.
Future<void> runWorkoutSwap(
  BuildContext context,
  WidgetRef ref,
  String rowId,
) async {
  final notifier = ref.read(workoutSessionProvider.notifier);
  if (notifier.hasUnloadedSwap(rowId)) {
    final loaded = await notifier.loadSwappedExercise();
    if (!context.mounted) return;
    if (!loaded.ok) {
      showPocketNotice(context, loaded.error!, error: true);
      return;
    }
    await _openSwappedExercise(context, ref);
    return;
  }
  if (notifier.swapSkipClosed(rowId)) {
    showSwapSkipClosed(context);
    return;
  }
  final exercise =
      ref.read(workoutSessionProvider).session?.exercisesById[rowId];
  if (!workoutCanSwap(exercise)) return;
  final reason = await showWorkoutSwapSheet(
    context,
    ExerciseView.fromMap(exercise!).title,
    cardio: workoutIsCardio(exercise),
  );
  if (reason == null || !context.mounted) return;
  final picked = await pickWorkoutSwapReplacement(ref, context, rowId);
  if (picked == null || !context.mounted) return;
  final result = await notifier.swapExercise(
    rowId,
    reason: reason,
    replacementId: picked,
  );
  if (!context.mounted) return;
  if (result.swapped && reason == 'dont_like') {
    await _rememberDontShow(ref, workoutCatalogId(exercise));
    if (!context.mounted) return;
  }
  final pain = result.swapped && reason == 'pain';
  if (!result.ok) {
    showPocketNotice(context, result.error!, error: true);
    if (pain) context.push('/app/health-safety');
    return;
  }
  await _openSwappedExercise(context, ref, healthSafety: pain);
}

/// Rule 15 skip for the open Equipment, Core or Floor row.
Future<void> runWorkoutSkip(BuildContext context, WidgetRef ref) async {
  final notifier = ref.read(workoutSessionProvider.notifier);
  final session = ref.read(workoutSessionProvider).session;
  final rowId = session?.currentId;
  if (session == null || rowId == null) return;
  if (notifier.swapSkipClosed(rowId)) {
    showSwapSkipClosed(context);
    return;
  }
  final sure = await showWorkoutSkipConfirmSheet(context);
  if (sure != true || !context.mounted) return;

  bool counts(String id) {
    final ex = session.exercisesById[id];
    return !workoutIsCardio(ex) && !workoutIsPro(ex);
  }

  final total = session.exerciseIds.where(counts).length;
  final skipped = session.exerciseIds
      .where(counts)
      .where((id) => session.outcomes[id] == ExerciseOutcome.skipped)
      .length;
  var confirmHalf = false;
  if (total > 0 && (skipped + 1) > total / 2) {
    final skip = await showWorkoutSkipSheet(context);
    if (skip != true || !context.mounted) return;
    confirmHalf = true;
  }
  final exercise = session.exercisesById[rowId];
  bool finished;
  try {
    finished = await notifier.skipCurrent(confirmHalf: confirmHalf);
  } on ApiFailure catch (e) {
    if (!context.mounted) return;
    final half = e.code == 'HALF_SKIP_WARNING' ||
        e.message.toLowerCase().contains('half');
    if (confirmHalf || !half) {
      showPocketNotice(context, e.message, error: true);
      return;
    }
    final skip = await showWorkoutSkipSheet(context);
    if (skip != true || !context.mounted) return;
    try {
      finished = await notifier.skipCurrent(confirmHalf: true);
    } on ApiFailure catch (e) {
      if (context.mounted) showPocketNotice(context, e.message, error: true);
      return;
    }
  }
  if (!context.mounted) return;
  if (notifier.lastSkipOfferSwap && workoutIsStrength(exercise)) {
    final opened = await _offerSwapAfterSkips(context, ref, rowId, exercise);
    if (opened || !context.mounted) return;
  }
  if (finished) {
    context.pushReplacement('/app/workout-summary');
  } else {
    await openNextPendingOrSummary(context, ref);
  }
}

/// True when the member swapped and the new exercise is open. On Keep it, a
/// closed list or an error the row stays skipped and the workout moves on.
Future<bool> _offerSwapAfterSkips(
  BuildContext context,
  WidgetRef ref,
  String rowId,
  Map<String, dynamic>? exercise,
) async {
  final accepted = await _showThreeSkipOffer(context);
  if (accepted != true || !context.mounted) return false;
  final picked = await pickWorkoutSwapReplacement(ref, context, rowId);
  if (picked == null || !context.mounted) return false;
  final result = await ref.read(workoutSessionProvider.notifier).swapExercise(
        rowId,
        reason: 'dont_like',
        replacementId: picked,
        redo: true,
      );
  if (!context.mounted) return false;
  if (result.swapped) {
    await _rememberDontShow(ref, workoutCatalogId(exercise));
    if (!context.mounted) return false;
  }
  if (!result.ok) {
    showPocketNotice(context, result.error!, error: true);
    return false;
  }
  await _openSwappedExercise(context, ref);
  return true;
}
