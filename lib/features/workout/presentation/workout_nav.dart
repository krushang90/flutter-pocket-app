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
  if (context.mounted) returnToWorkoutList(context);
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

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final rest = ref.read(workoutSessionProvider).rest;
      if (rest == null || rest.remainingSec() <= 0) {
        ref.read(workoutSessionProvider.notifier).onRestExpired();
        Navigator.of(context).pop();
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
    return AlertDialog(
      backgroundColor: AppColors.card,
      title: const Text(
        'Rest',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: AppColors.navy,
          fontWeight: FontWeight.w800,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            formatClock(left),
            style: const TextStyle(
              color: AppColors.navy,
              fontSize: 42,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                onPressed: left <= setRestSecondsMin
                    ? null
                    : () => ref
                        .read(workoutSessionProvider.notifier)
                        .adjustRest(-restSecondsStep),
                icon: const Icon(Icons.remove_circle_outline),
                color: AppColors.navy,
              ),
              IconButton(
                onPressed: (rest?.totalSec ?? 0) >= setRestSecondsMax
                    ? null
                    : () => ref
                        .read(workoutSessionProvider.notifier)
                        .adjustRest(restSecondsStep),
                icon: const Icon(Icons.add_circle_outline),
                color: AppColors.navy,
              ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            ref.read(workoutSessionProvider.notifier).skipRest();
            Navigator.of(context).pop();
          },
          child: const Text(
            'Skip rest',
            style: TextStyle(
              color: AppColors.orange,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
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
      if (rest == null || rest.remainingSec() <= 0) {
        ref.read(workoutSessionProvider.notifier).onRestExpired();
        _leave();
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

  void _leave() {
    if (!mounted) return;
    returnToWorkoutList(context);
  }

  @override
  Widget build(BuildContext context) {
    final ui = ref.watch(workoutSessionProvider);
    final rest = ui.rest;
    final left = rest?.remainingSec() ?? 0;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Rest',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.navy,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              Text(
                formatClock(left),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.navy,
                  fontSize: 56,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    onPressed: left <= exerciseRestSecondsMin
                        ? null
                        : () => ref
                            .read(workoutSessionProvider.notifier)
                            .adjustRest(-restSecondsStep),
                    icon: const Icon(Icons.remove_circle_outline, size: 32),
                    color: AppColors.navy,
                  ),
                  IconButton(
                    onPressed: (rest?.totalSec ?? 0) >= exerciseRestSecondsMax
                        ? null
                        : () => ref
                            .read(workoutSessionProvider.notifier)
                            .adjustRest(restSecondsStep),
                    icon: const Icon(Icons.add_circle_outline, size: 32),
                    color: AppColors.navy,
                  ),
                ],
              ),
              const Spacer(),
              PocketPrimaryButton(
                label: 'Skip rest',
                onPressed: () {
                  ref.read(workoutSessionProvider.notifier).skipRest();
                  _leave();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
