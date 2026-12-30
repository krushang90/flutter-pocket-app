import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_exception_mapper.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_notice.dart';
import '../domain/active_session.dart';
import '../domain/exercise_timer.dart';
import '../domain/exercise_view.dart';
import 'workout_session_controller.dart';

bool workoutIsHold(Map<String, dynamic>? exercise) {
  if (exercise == null) return false;
  if (exercise['hold'] == true) return true;
  final title = ExerciseView.fromMap(exercise).title.toLowerCase();
  final reps = '${exercise['reps'] ?? exercise['duration'] ?? ''}'.toLowerCase();
  return title.contains('hold') ||
      title.contains('plank') ||
      reps.contains('sec') ||
      reps.contains(' s');
}

bool workoutIsCardio(Map<String, dynamic>? exercise) {
  if (exercise == null) return false;
  final cat =
      '${exercise['category'] ?? exercise['block'] ?? exercise['plan_block'] ?? ''}'
          .toLowerCase();
  final title = ExerciseView.fromMap(exercise).title.toLowerCase();
  return cat.contains('cardio') ||
      title.contains('treadmill') ||
      title.contains('elliptical') ||
      title.contains('rowing') ||
      title.contains('stair') ||
      title.contains('skierg') ||
      title.contains('bicycle');
}

bool workoutIsPro(Map<String, dynamic>? exercise) {
  if (exercise == null) return false;
  final cat =
      '${exercise['category'] ?? exercise['block'] ?? exercise['plan_block'] ?? ''}'
          .toLowerCase();
  final title = ExerciseView.fromMap(exercise).title.toLowerCase();
  return cat.contains('mobility') ||
      cat.contains('pro') ||
      title.contains('stretch');
}

String workoutRouteForExercise(Map<String, dynamic>? exercise) {
  if (workoutIsCardio(exercise)) return '/app/workout-cardio';
  if (workoutIsPro(exercise)) return '/app/workout-pro';
  if (workoutIsHold(exercise)) return '/app/workout-hold';
  return '/app/workout-log';
}

void returnToWorkoutList(BuildContext context) {
  context.go('/app/workout');
}

int? sessionIndexForListRow(
  ActiveSession session,
  Map<String, dynamic> raw,
) {
  final keys = [
    '${raw['session_exercise_id'] ?? ''}'.trim(),
    '${raw['id'] ?? ''}'.trim(),
  ];
  for (var i = 0; i < session.exerciseIds.length; i++) {
    final id = session.exerciseIds[i];
    final ex = session.exercisesById[id];
    if (keys.contains(id)) return i;
    if (ex == null) continue;
    final sex = '${ex['session_exercise_id'] ?? ex['id'] ?? ''}'.trim();
    if (sex.isNotEmpty && keys.contains(sex)) return i;
    final exerciseId = '${raw['exercise_id'] ?? ''}'.trim();
    final sessionExerciseId = '${ex['exercise_id'] ?? ''}'.trim();
    if (exerciseId.isNotEmpty && exerciseId == sessionExerciseId) return i;
    final name = ExerciseView.fromMap(raw).title.trim().toLowerCase();
    final sessionName = ExerciseView.fromMap(ex).title.trim().toLowerCase();
    if (name.isNotEmpty && name == sessionName) return i;
  }
  return null;
}

Future<void> openRemainingSessionExercise({
  required WidgetRef ref,
  required BuildContext context,
  required int index,
}) async {
  final session = ref.read(workoutSessionProvider).session;
  if (session == null) return;
  if (index < 0 || index >= session.exerciseIds.length) return;
  final id = session.exerciseIds[index];
  if (session.outcomes[id] != ExerciseOutcome.pending) {
    final raw = session.exercisesById[id];
    if (raw != null && context.mounted) {
      context.push('/app/workout-body', extra: raw);
    }
    return;
  }
  ref.read(workoutSessionProvider.notifier).focusExercise(index);
  if (!context.mounted) return;
  context.push(workoutRouteForExercise(session.exercisesById[id]));
}

Future<void> leaveFinishedExercise(
  BuildContext context,
  WidgetRef ref,
) async {
  final ui = ref.read(workoutSessionProvider);
  final session = ui.session;
  final pending = session?.outcomes.values
          .any((o) => o == ExerciseOutcome.pending) ??
      false;
  if (!pending) {
    if (context.mounted) context.pushReplacement('/app/workout-summary');
    return;
  }
  final rest = ui.rest;
  if (rest != null &&
      rest.kind == RestKind.exerciseRest &&
      rest.remainingSec() > 0) {
    if (context.mounted) context.pushReplacement('/app/workout-rest');
    return;
  }
  if (context.mounted) {
    await openNextPendingOrSummary(context, ref);
  }
}

Future<void> openNextPendingOrSummary(
  BuildContext context,
  WidgetRef ref,
) async {
  final session = ref.read(workoutSessionProvider).session;
  if (session == null) {
    if (context.mounted) returnToWorkoutList(context);
    return;
  }
  final next = pendingExerciseIndexToOpen(session);
  if (next == null) {
    if (context.mounted) context.pushReplacement('/app/workout-summary');
    return;
  }
  ref.read(workoutSessionProvider.notifier).focusExercise(next);
  if (!context.mounted) return;
  final live = ref.read(workoutSessionProvider).session ?? session;
  final id = live.exerciseIds[next.clamp(0, live.exerciseIds.length - 1)];
  context.pushReplacement(workoutRouteForExercise(live.exercisesById[id]));
}

Future<void> showSetRestPopup(BuildContext context, WidgetRef ref) async {
  final rest = ref.read(workoutSessionProvider).rest;
  if (rest == null || rest.kind != RestKind.setRest) return;
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => const _SetRestDialog(),
  );
}

Future<void> showWorkoutExitSheet(
  BuildContext context,
  WidgetRef ref,
) async {
  final choice = await showCanvasSheet<String>(
    context: context,
    child: CanvasSheetBody(
      title: 'Exit workout',
      children: [
        const Text(
          'Pause keeps this session open until the end of the day. End workout closes it now.',
          style: TextStyle(color: AppColors.muted, height: 1.35),
        ),
        const SizedBox(height: 14),
        PocketPrimaryButton(
          label: 'Pause workout',
          onPressed: () => Navigator.pop(context, 'pause'),
        ),
        const SizedBox(height: 8),
        PocketGhostButton(
          label: 'End workout',
          onPressed: () => Navigator.pop(context, 'end'),
        ),
      ],
    ),
  );
  if (!context.mounted || choice == null) return;
  if (choice == 'pause') {
    await ref.read(workoutSessionProvider.notifier).persistPaused();
    try {
      await ref.read(workoutSessionProvider.notifier).pauseRemoteSession();
    } catch (e) {
      if (context.mounted) {
        showPocketNotice(
          context,
          memberFacingError(e, 'Could not pause this workout. Try again.'),
          error: true,
        );
      }
    }
    if (context.mounted) context.push('/app/workout-paused');
    return;
  }
  if (choice == 'end') {
    await ref.read(workoutSessionProvider.notifier).finishWorkout();
    if (context.mounted) returnToWorkoutList(context);
  }
}

class _SetRestDialog extends ConsumerStatefulWidget {
  const _SetRestDialog();

  @override
  ConsumerState<_SetRestDialog> createState() => _SetRestDialogState();
}

class _SetRestDialogState extends ConsumerState<_SetRestDialog> {
  Timer? _tick;
  var _closed = false;

  void _closeDialog() {
    if (_closed || !mounted) return;
    _closed = true;
    _tick?.cancel();
    Navigator.of(context).pop();
  }

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _closed) return;
      final rest = ref.read(workoutSessionProvider).rest;
      if (rest == null || (!rest.paused && rest.remainingSec() <= 0)) {
        ref.read(workoutSessionProvider.notifier).onRestExpired();
        _closeDialog();
        return;
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rest = ref.watch(workoutSessionProvider).rest;
    final left = rest?.remainingSec() ?? 0;
    final total = rest?.totalSec ?? setRestSecondsDefault;
    final progress = total <= 0 ? 0.0 : (left / total).clamp(0.0, 1.0);
    return Dialog(
      backgroundColor: AppColors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PocketHeroCard(
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const PocketHeroPill(label: 'REST TIMER'),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: 180,
                    height: 180,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 180,
                          height: 180,
                          child: CircularProgressIndicator(
                            value: progress,
                            strokeWidth: 12,
                            strokeCap: StrokeCap.round,
                            backgroundColor: const Color(0x33FFFFFF),
                            color: AppColors.orange,
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              formatClock(left),
                              style: const TextStyle(
                                color: AppColors.onNavy,
                                fontSize: 40,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'of ${formatClock(total)} total',
                              style: const TextStyle(
                                color: AppColors.orange,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _RestAdjustRow(
                    left: left,
                    paused: rest?.paused == true,
                    minSec: setRestSecondsMin,
                    maxReached: (rest?.totalSec ?? 0) >= setRestSecondsMax,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            PocketGradientButton(
              onPressed: () {
                ref.read(workoutSessionProvider.notifier).skipRest();
                _closeDialog();
              },
              child: const Text('Skip rest'),
            ),
          ],
        ),
      ),
    );
  }
}

class WorkoutRestScreen extends ConsumerStatefulWidget {
  const WorkoutRestScreen({super.key});

  @override
  ConsumerState<WorkoutRestScreen> createState() => _WorkoutRestScreenState();
}

class _WorkoutRestScreenState extends ConsumerState<WorkoutRestScreen> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final rest = ref.read(workoutSessionProvider).rest;
      if (rest == null || (!rest.paused && rest.remainingSec() <= 0)) {
        ref.read(workoutSessionProvider.notifier).onRestExpired();
        unawaited(_leave());
        return;
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _leave() async {
    if (!mounted) return;
    await openNextPendingOrSummary(context, ref);
  }

  @override
  Widget build(BuildContext context) {
    final ui = ref.watch(workoutSessionProvider);
    final rest = ui.rest;
    final left = rest?.remainingSec() ?? 0;
    final total = rest?.totalSec ?? exerciseRestSecondsDefault;
    final progress = total <= 0 ? 0.0 : (left / total).clamp(0.0, 1.0);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        returnToWorkoutList(context);
      },
      child: Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 8),
            PocketNavHeader(
              title: 'Rest',
              onBack: () => returnToWorkoutList(context),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: PocketHeroCard(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                  radius: 28,
                  child: Column(
                    children: [
                      const PocketHeroPill(label: 'REST TIMER'),
                      const SizedBox(height: 22),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final size =
                              constraints.maxWidth.clamp(160.0, 240.0);
                          return SizedBox(
                            width: size,
                            height: size,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                SizedBox(
                                  width: size,
                                  height: size,
                                  child: CircularProgressIndicator(
                                    value: progress,
                                    strokeWidth: 16,
                                    strokeCap: StrokeCap.round,
                                    backgroundColor: const Color(0x33FFFFFF),
                                    color: AppColors.orange,
                                  ),
                                ),
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      formatClock(left),
                                      style: TextStyle(
                                        color: AppColors.onNavy,
                                        fontSize: size < 220 ? 44 : 52,
                                        fontWeight: FontWeight.w800,
                                        height: 1,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    const Text(
                                      'REMAINING',
                                      style: TextStyle(
                                        color: AppColors.whiteMuted,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.8,
                                        fontSize: 12,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'of ${formatClock(total)} total',
                                      style: const TextStyle(
                                        color: AppColors.orange,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Deep breath in · Relax your shoulders',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.whiteMuted),
                      ),
                      const SizedBox(height: 16),
                      _RestAdjustRow(
                        left: left,
                        paused: rest?.paused == true,
                        minSec: exerciseRestSecondsMin,
                        maxReached:
                            (rest?.totalSec ?? 0) >= exerciseRestSecondsMax,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              decoration: const BoxDecoration(
                color: AppColors.card,
                border: Border(top: BorderSide(color: AppColors.cardLine)),
              ),
              child: PocketGradientButton(
                onPressed: () {
                  ref.read(workoutSessionProvider.notifier).skipRest();
                  unawaited(_leave());
                },
                child: const Text('Skip rest'),
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }
}

class _RestAdjustRow extends ConsumerWidget {
  const _RestAdjustRow({
    required this.left,
    required this.paused,
    required this.minSec,
    required this.maxReached,
  });

  final int left;
  final bool paused;
  final int minSec;
  final bool maxReached;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      children: [
        Expanded(
          child: _RestChip(
            label: '-15s',
            onTap: left <= minSec
                ? null
                : () => ref
                    .read(workoutSessionProvider.notifier)
                    .adjustRest(-restSecondsStep),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _RestChip(
            label: paused ? 'Resume' : 'Pause',
            icon: paused ? Icons.play_arrow : Icons.pause,
            accent: true,
            onTap: () {
              final notifier = ref.read(workoutSessionProvider.notifier);
              if (paused) {
                notifier.resumeRest();
              } else {
                notifier.pauseRest();
              }
            },
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _RestChip(
            label: '+15s',
            onTap: maxReached
                ? null
                : () => ref
                    .read(workoutSessionProvider.notifier)
                    .adjustRest(restSecondsStep),
          ),
        ),
      ],
    );
  }
}

class _RestChip extends StatelessWidget {
  const _RestChip({
    required this.label,
    required this.onTap,
    this.accent = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onTap;
  final bool accent;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final color = onTap == null
        ? AppColors.whiteMuted
        : accent
            ? AppColors.orange
            : AppColors.onNavy;
    return Material(
      color: accent ? const Color(0x33F26522) : const Color(0x22FFFFFF),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: accent ? const Color(0x66F26522) : const Color(0x22FFFFFF),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
