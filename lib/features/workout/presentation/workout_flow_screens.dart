import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/navigation/pocket_back.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception_mapper.dart';
import '../../catalog/data/catalog_providers.dart';
import '../../../core/storage/pocket_ui_store.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_network_image.dart';
import '../../home/data/pocket_member_repository.dart';
import '../../home/presentation/member_data_controller.dart';
import '../../plan_setup/data/final9_prefs_store.dart';
import '../../plan_setup/data/medical_copy.dart';
import 'package:in_app_review/in_app_review.dart';
import '../domain/active_session.dart';
import '../domain/exercise_view.dart';
import 'exercise_demo_player.dart';
import 'exercise_thumb.dart';
import 'favourite_actions.dart';
import 'workout_session_controller.dart';

Future<void> offerDontShowAfterSkip(
  WidgetRef ref,
  BuildContext context,
  String exerciseId,
) async {
  if (exerciseId.trim().isEmpty) return;
  final ui = ref.read(pocketUiProvider);
  final nextCount = (ui.skipCounts[exerciseId] ?? 0) + 1;
  await ref.read(pocketUiProvider.notifier).patch(
        ui.copyWith(skipCounts: {...ui.skipCounts, exerciseId: nextCount}),
      );
  final nestOffer =
      ref.read(workoutSessionProvider.notifier).lastSkipOfferSwap;
  if ((nextCount < 3 && !nestOffer) || !context.mounted) return;
  final swap = await showCanvasSheet<bool>(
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
  if (swap == true && context.mounted) {
    final err = await ref
        .read(workoutSessionProvider.notifier)
        .swapSkipped(exerciseId, reason: 'dont_like');
    if (err != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    final prefs = ref.read(final9PrefsProvider).prefs;
    await ref.read(final9PrefsProvider.notifier).patch(
          prefs.copyWith(
            dontShowAgainIds: [...prefs.dontShowAgainIds, exerciseId],
          ),
        );
  }
}

bool _isHold(Map<String, dynamic>? exercise) {
  if (exercise == null) return false;
  if (exercise['hold'] == true) return true;
  final title = ExerciseView.fromMap(exercise).title.toLowerCase();
  final reps = '${exercise['reps'] ?? exercise['duration'] ?? ''}'.toLowerCase();
  return title.contains('hold') ||
      title.contains('plank') ||
      reps.contains('sec') ||
      reps.contains(' s');
}

bool _isCardio(Map<String, dynamic>? exercise) {
  if (exercise == null) return false;
  final cat = '${exercise['category'] ?? exercise['block'] ?? ''}'.toLowerCase();
  final title = ExerciseView.fromMap(exercise).title.toLowerCase();
  return cat.contains('cardio') ||
      title.contains('treadmill') ||
      title.contains('elliptical') ||
      title.contains('rowing') ||
      title.contains('stair') ||
      title.contains('skierg') ||
      title.contains('bicycle');
}

bool _isFloor(Map<String, dynamic>? exercise) {
  if (exercise == null) return false;
  final cat =
      '${exercise['category'] ?? exercise['block'] ?? exercise['plan_block'] ?? ''}'
          .toLowerCase();
  if (cat.contains('floor')) return true;
  final title = ExerciseView.fromMap(exercise).title.toLowerCase();
  return title.contains('skater') ||
      title.contains('mountain climber') ||
      title.contains('jumping jack');
}

bool _isPro(Map<String, dynamic>? exercise) {
  if (exercise == null) return false;
  final cat = '${exercise['category'] ?? exercise['block'] ?? ''}'.toLowerCase();
  final title = ExerciseView.fromMap(exercise).title.toLowerCase();
  return cat.contains('mobility') || cat.contains('pro') || title.contains('stretch');
}

Future<void> _changeSetCount(
  BuildContext context,
  WidgetRef ref, {
  required bool add,
}) async {
  final notifier = ref.read(workoutSessionProvider.notifier);
  final message = add ? await notifier.addSet() : await notifier.removeSet();
  if (message == null || !context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

bool _isFloorLocked(Map<String, dynamic>? exercise) {
  if (exercise == null) return false;
  final cat =
      '${exercise['category'] ?? exercise['block'] ?? exercise['plan_block'] ?? ''}'
          .toLowerCase();
  if (cat.contains('floor')) return true;
  final title = ExerciseView.fromMap(exercise).title.toLowerCase();
  return title.contains('skater') ||
      title.contains('mountain climber') ||
      title.contains('jumping jack');
}

Map<String, dynamic>? _currentExercise(WorkoutSessionUi ui) =>
    ui.session?.currentExercise;

int _exerciseKcal(Map<String, dynamic>? exercise) {
  if (exercise == null) return 8;
  final n = exercise['kcal'] ?? exercise['calories'] ?? exercise['cal'];
  if (n is num && n > 0) return n.round();
  final parsed = int.tryParse('$n');
  if (parsed != null && parsed > 0) return parsed;
  final seconds = exercise['planned_seconds'] ?? exercise['plan_planned_seconds'];
  final minutes = seconds is num
      ? seconds / 60
      : (double.tryParse('$seconds') ?? 0) / 60;
  if (minutes <= 0) return 0;
  const met = 5.0;
  const weightKg = 70.0;
  return ((met * 3.5 * weightKg) / 200 * minutes).round().clamp(1, 999);
}

List<(String, int)> _liveBurnRows(ActiveSession? session) {
  var equipment = 0;
  var core = 0;
  var floor = 0;
  var cardio = 0;
  var pro = 0;
  var mainDone = 0;
  for (final id in session?.exerciseIds ?? const <String>[]) {
    if (session?.outcomes[id] != ExerciseOutcome.completed) continue;
    final exercise = session?.exercisesById[id];
    final kcal = _exerciseKcal(exercise);
    if (_isCardio(exercise)) {
      cardio += kcal;
    } else if (_isPro(exercise)) {
      pro += kcal;
    } else if (_isFloor(exercise)) {
      floor += kcal;
    } else {
      final title = ExerciseView.fromMap(exercise ?? const {}).title.toLowerCase();
      final cat = '${exercise?['category'] ?? exercise?['block'] ?? ''}'.toLowerCase();
      mainDone += 1;
      if (cat.contains('core') || cat.contains('abs') || title.contains('plank') || title.contains('crunch')) {
        core += kcal;
      } else {
        equipment += kcal;
      }
    }
  }
  // Rule 20: 120 s rest MET 1.3 from the 2nd Equipment/Core exercise on.
  final rest = mainDone >= 2 ? (mainDone - 1) * 3 : 0;
  return [
    ('Equipment', equipment),
    ('Core', core),
    ('Rest between exercises', rest),
    ('Floor Work', floor),
    ('Cardio', cardio),
    ('Pro Workout', pro),
  ];
}

List<(String, double, int)> _liveMuscleRows(ActiveSession? session) {
  final kcalByMuscle = <String, int>{};
  var total = 0;
  for (final id in session?.exerciseIds ?? const <String>[]) {
    if (session?.outcomes[id] != ExerciseOutcome.completed) continue;
    final exercise = session?.exercisesById[id];
    if (exercise == null || _isCardio(exercise) || _isPro(exercise)) continue;
    final muscle = '${exercise['muscle'] ?? exercise['main_muscle_code'] ?? 'Other'}';
    final label = muscle.isEmpty
        ? 'Other'
        : '${muscle[0].toUpperCase()}${muscle.substring(1)}';
    final kcal = _exerciseKcal(exercise);
    kcalByMuscle[label] = (kcalByMuscle[label] ?? 0) + kcal;
    total += kcal;
  }
  if (kcalByMuscle.isEmpty) return const [('No completed sets', 0, 0)];
  final rows = kcalByMuscle.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return [
    for (final row in rows)
      (
        row.key,
        total == 0 ? 0.0 : row.value / total,
        row.value,
      ),
  ];
}

int _sessionKcal(ActiveSession? session) {
  if (session == null) return 0;
  var total = 0;
  for (final id in session.exerciseIds) {
    if (session.outcomes[id] == ExerciseOutcome.completed) {
      total += _exerciseKcal(session.exercisesById[id]);
    }
  }
  return total;
}

int? _asSeconds(Object? value) {
  if (value is num) return value.round();
  return int.tryParse('$value');
}

int _restSetSeconds(Map<String, dynamic>? exercise) {
  final plan = exercise?['plan_exercise'];
  return _asSeconds(
        exercise?['rest_set_sec'] ??
            (plan is Map ? plan['rest_set_sec'] : null),
      ) ??
      60;
}

String _exerciseHowTo(Map<String, dynamic>? exercise) {
  final catalog = exercise?['catalog'];
  for (final raw in [
    exercise?['instructions'],
    exercise?['how_to'],
    if (catalog is Map) catalog['instructions'],
  ]) {
    final s = '${raw ?? ''}'.trim();
    if (s.isEmpty || s == 'null' || s.startsWith('http')) continue;
    return s;
  }
  return 'Follow the demo for this exercise. Stop if you feel pain.';
}

List<int> _holdSeconds(
  String experience,
  int setCount, {
  Map<String, dynamic>? exercise,
}) {
  final rawSets = exercise?['hold_set_seconds'];
  if (rawSets is List && rawSets.isNotEmpty) {
    return [
      for (var i = 0; i < setCount; i++)
        _asSeconds(rawSets[i < rawSets.length ? rawSets[i] : rawSets.last]) ??
            45,
    ];
  }
  final fromPlan = _asSeconds(
    exercise?['hold_seconds'] ??
        exercise?['plan_hold_seconds'] ??
        exercise?['sec_per_rep'] ??
        exercise?['plan_sec_per_rep'],
  );
  if (fromPlan != null && fromPlan > 0) {
    if (experience.toLowerCase().contains('inter') && setCount >= 3) {
      return [
        for (var i = 0; i < setCount; i++) i == setCount - 1 ? 60 : 45,
      ];
    }
    return List<int>.filled(setCount, fromPlan);
  }
  switch (experience) {
    case 'advanced':
      return List<int>.filled(setCount, 60);
    case 'intermediate':
      return [
        for (var i = 0; i < setCount; i++) i == setCount - 1 && setCount >= 3 ? 60 : 45,
      ];
    default:
      return List<int>.filled(setCount, 45);
  }
}

bool _showSafetyWarning(WidgetRef ref) {
  final prefs = ref.read(final9PrefsProvider).prefs;
  return prefs.safetyWarningEnabled || prefs.medicalProblems.isNotEmpty;
}

String _blockLabel(Map<String, dynamic>? exercise) {
  if (_isPro(exercise)) return 'Pro Workout';
  if (_isCardio(exercise)) return 'Cardio';
  final cat = '${exercise?['category'] ?? exercise?['block'] ?? exercise?['muscle'] ?? ''}'.toLowerCase();
  final title = exercise == null ? '' : ExerciseView.fromMap(exercise).title.toLowerCase();
  if (_isHold(exercise) ||
      cat.contains('core') ||
      cat.contains('abs') ||
      title.contains('crunch') ||
      title.contains('plank') ||
      title.contains('back extension')) {
    return 'Core';
  }
  return 'Equipment';
}

String? _lastTimeLine(Object? last) {
  if (last != null && '$last'.trim().isNotEmpty) return 'Last time: $last';
  return null;
}

Future<String?> showWorkoutSwapSheet(BuildContext context, String title) {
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
        const Text(
          "Up to 50% of today's exercises can be swapped (pain swaps don't count). Same muscle, same type, allowed for your level.",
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

String _nextAfterLog(WorkoutSessionUi ui) {
  final session = ui.session;
  if (session == null) return '/app/workout';
  final pending = session.exerciseIds.where(
    (id) => session.outcomes[id] == ExerciseOutcome.pending,
  );
  if (pending.isEmpty) return '/app/workout-summary';
  final nextId = pending.first;
  final next = session.exercisesById[nextId];
  if (_isCardio(next)) return '/app/workout-cardio';
  if (_isPro(next)) return '/app/workout-pro';
  if (_isHold(next)) return '/app/workout-hold';
  return '/app/workout-log';
}

int _proCount(ActiveSession? session) {
  var n = 0;
  for (final id in session?.exerciseIds ?? const <String>[]) {
    if (_isPro(session?.exercisesById[id])) n += 1;
  }
  return n == 0 ? 1 : n;
}

String _progressLine(ActiveSession? session) {
  if (session == null) return 'Workout';
  final current = session.currentExercise;
  final label = _blockLabel(current);
  final ids = session.exerciseIds.where((id) {
    final ex = session.exercisesById[id];
    return _blockLabel(ex) == label;
  }).toList();
  final index = ids.indexOf(session.currentId ?? '');
  final n = index < 0 ? 1 : index + 1;
  return '$label $n of ${ids.isEmpty ? 1 : ids.length}';
}

double _blockProgress(ActiveSession? session) {
  if (session == null) return 0.25;
  final current = session.currentExercise;
  final label = _blockLabel(current);
  final ids = session.exerciseIds.where((id) {
    final ex = session.exercisesById[id];
    return _blockLabel(ex) == label;
  }).toList();
  if (ids.isEmpty) return 0;
  final index = ids.indexOf(session.currentId ?? '');
  final n = index < 0 ? 1 : index + 1;
  return (n / ids.length).clamp(0, 1);
}

String _todayFocusSubtitle(WidgetRef ref) {
  final dash = ref.watch(memberDashboardProvider).value;
  final days = dash?.planDays ?? const <Map<String, dynamic>>[];
  final idx = dash?.todayDayIndex ?? 0;
  Map<String, dynamic>? day;
  final due = idx + 1;
  for (final row in days) {
    final n = row['day_index'] ?? row['day'] ?? row['index'];
    if (n is num && n.toInt() == due) {
      day = row;
      break;
    }
  }
  day ??= (idx >= 0 && idx < days.length) ? days[idx] : null;
  final dayNo = planDayNumber(day, fallbackIndex: idx);
  final focus = planDayFocus(day, fallback: '');
  if (dash?.isRestDay == true) return 'Rest day';
  if (focus.isEmpty) return 'Day $dayNo';
  return 'Day $dayNo · $focus';
}

class WorkoutMedicalScreen extends ConsumerWidget {
  const WorkoutMedicalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final problems = ref.watch(final9PrefsProvider).prefs.medicalProblems;
    final content = ref.watch(memberDashboardProvider).value?.content ?? const {};
    final title = contentCopy(content, 'medical.title', 'A quick health reminder');
    final line = contentCopy(
      content,
      'medical.body',
      medicalReminderLine(problems),
    );
    return _SheetScaffold(
      title: "Today's workout",
      subtitle: _todayFocusSubtitle(ref),
      sheet: CanvasSheetBody(
        title: title,
        children: [
          Text(line, style: const TextStyle(color: AppColors.muted, height: 1.35)),
          const SizedBox(height: 14),
          PocketPrimaryButton(
            label: 'OK',
            onPressed: () async {
              final dash = ref.read(memberDashboardProvider).value;
              final exercises = dash?.exercises ?? const <Map<String, dynamic>>[];
              try {
                await ref
                    .read(workoutSessionProvider.notifier)
                    .startWorkout(exercises);
                if (context.mounted) {
                  context.pushReplacement('/app/workout-log');
                }
              } catch (e) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      memberFacingError(
                        e,
                        'Could not start this workout. Try again.',
                      ),
                    ),
                  ),
                );
              }
            },
          ),
          const SizedBox(height: 8),
          PocketGhostButton(
            label: "I've recovered, remove it",
            onPressed: () async {
              final prefs = ref.read(final9PrefsProvider).prefs;
              try {
                await ref
                    .read(pocketMemberRepositoryProvider)
                    .recoverMedicalProblems(prefs.medicalProblems);
                await ref.read(final9PrefsProvider.notifier).patch(
                      prefs.copyWith(
                        medicalProblems: const [],
                        medicalConsent: true,
                      ),
                    );
                await ref.read(memberDashboardProvider.notifier).refresh();
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(memberFacingError(e))),
                  );
                }
                return;
              }
              if (context.mounted) context.push('/app/health-safety');
            },
          ),
        ],
      ),
    );
  }
}

class WorkoutLogScreen extends ConsumerStatefulWidget {
  const WorkoutLogScreen({super.key});

  @override
  ConsumerState<WorkoutLogScreen> createState() => _WorkoutLogScreenState();
}

class _WorkoutLogScreenState extends ConsumerState<WorkoutLogScreen> {
  var _openedHold = false;
  final _reps = <int, TextEditingController>{};
  final _kg = <int, TextEditingController>{};
  var _restLeft = 60;
  Timer? _rest;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(workoutSessionProvider.notifier).bootstrap();
    });
  }

  @override
  void dispose() {
    _rest?.cancel();
    for (final c in _reps.values) {
      c.dispose();
    }
    for (final c in _kg.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _startRest() {
    _rest?.cancel();
    final session = ref.read(workoutSessionProvider).session;
    final current = session == null || session.currentId == null
        ? null
        : session.exercisesById[session.currentId];
    setState(() => _restLeft = _restSetSeconds(current));
    _rest = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_restLeft <= 0) {
        timer.cancel();
        return;
      }
      setState(() => _restLeft -= 1);
    });
  }

  Future<void> _skip() async {
    final ui = ref.read(workoutSessionProvider);
    final session = ui.session;
    final total = session == null
        ? 0
        : session.exerciseIds.where((id) {
            final ex = session.exercisesById[id];
            return !_isCardio(ex) && !_isPro(ex);
          }).length;
    final skipped = session == null
        ? 0
        : session.outcomes.entries.where((e) {
            final ex = session.exercisesById[e.key];
            return e.value == ExerciseOutcome.skipped && !_isCardio(ex) && !_isPro(ex);
          }).length;
    var confirmHalf = false;
    final wouldPass = total > 0 && (skipped + 1) > total / 2;
    if (wouldPass) {
      final skip = await showWorkoutSkipSheet(context);
      if (skip != true) return;
      confirmHalf = true;
    }
    try {
      final skippedId =
          ref.read(workoutSessionProvider).session?.currentId ?? '';
      final finished = await ref
          .read(workoutSessionProvider.notifier)
          .skipCurrent(confirmHalf: confirmHalf);
      if (!mounted) return;
      await offerDontShowAfterSkip(ref, context, skippedId);
      if (!mounted) return;
      context.pushReplacement(
        finished
            ? '/app/workout-summary'
            : _nextAfterLog(ref.read(workoutSessionProvider)),
      );
    } on ApiFailure catch (e) {
      if (!mounted) return;
      if (e.code == 'HALF_SKIP_WARNING' ||
          e.message.toLowerCase().contains('half')) {
        final skip = await showWorkoutSkipSheet(context);
        if (skip != true || !mounted) return;
        final skippedId =
            ref.read(workoutSessionProvider).session?.currentId ?? '';
        final finished = await ref
            .read(workoutSessionProvider.notifier)
            .skipCurrent(confirmHalf: true);
        if (!mounted) return;
        await offerDontShowAfterSkip(ref, context, skippedId);
        if (!mounted) return;
        context.pushReplacement(
          finished
              ? '/app/workout-summary'
              : _nextAfterLog(ref.read(workoutSessionProvider)),
        );
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    }
  }

  Future<void> _swap() async {
    final exercise = _currentExercise(ref.read(workoutSessionProvider));
    if (_isFloorLocked(exercise)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Floor Work cannot be swapped.')),
      );
      return;
    }
    final title = exercise == null ? 'this exercise' : ExerciseView.fromMap(exercise).title;
    final reason = await showWorkoutSwapSheet(context, title);
    if (reason == null || !mounted) return;
    if (reason == 'dont_like') {
      final prefs = ref.read(final9PrefsProvider).prefs;
      final current = ref.read(workoutSessionProvider).session?.currentId;
      if (current != null) {
        await ref.read(final9PrefsProvider.notifier).patch(
              prefs.copyWith(dontShowAgainIds: [...prefs.dontShowAgainIds, current]),
            );
      }
    }
    final currentId = ref.read(workoutSessionProvider).session?.currentId ?? '';
    final err = await ref
        .read(workoutSessionProvider.notifier)
        .swapCurrent(currentId, reason: reason);
    if (!mounted) return;
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    if (reason == 'pain') context.push('/app/health-safety');
  }

  @override
  Widget build(BuildContext context) {
    final ui = ref.watch(workoutSessionProvider);
    final exercise = _currentExercise(ui);
    if (exercise == null) {
      return Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          child: Column(
            children: [
              PocketNavHeader(
                title: 'Exercise',
                onBack: () => pocketBack(context, fallback: '/app/workout'),
              ),
              Expanded(
                child: Center(
                  child: TextButton(
                    onPressed: () => context.go('/app/workout'),
                    child: const Text("Open Workout to start today's session."),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (_isCardio(exercise)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.pushReplacement('/app/workout-cardio');
      });
    } else if (_isPro(exercise)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.pushReplacement('/app/workout-pro');
      });
    } else if (_isHold(exercise) && !_openedHold) {
      _openedHold = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.pushReplacement('/app/workout-hold');
      });
    }

    final view = ExerciseView.fromMap(exercise);
    final id = ui.session!.currentId!;
    final sets = ui.session!.byExerciseId[id]?.sets ?? const <SetLog>[];
    final last = exercise['last'] ?? exercise['last_time'];
    final muscle = view.muscle ?? view.block ?? 'Muscles';
    final muscles = muscle;
    final progress = _blockProgress(ui.session);

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => context.push('/app/workout-paused'),
                    icon: const Icon(Icons.chevron_left, color: AppColors.navy, size: 28),
                  ),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                        children: [
                          TextSpan(text: '${_progressLine(ui.session)}  '),
                          TextSpan(
                            text: '≈ ${_sessionKcal(ui.session)} kcal so far',
                            style: const TextStyle(color: AppColors.orange, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: 'Pause',
                    child: InkWell(
                      onTap: () => context.push('/app/workout-paused'),
                      customBorder: const CircleBorder(),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.border),
                        ),
                        child: const Icon(Icons.pause, color: AppColors.navy, size: 18),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  minHeight: 6,
                  value: progress,
                  backgroundColor: AppColors.border,
                  color: AppColors.orange,
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                children: [
                  ExerciseDemoPlayer(view: view, height: 160),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ExerciseThumb(view: view, size: 64),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          view.title,
                          style: const TextStyle(
                            color: AppColors.navy,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      FavouriteHeart(exercise: exercise),
                    ],
                  ),
                  Text(
                    view.detailsLine.contains('min')
                        ? view.detailsLine
                        : '${exercise['sets'] ?? 3} sets × ${exercise['reps'] ?? '10-12'} reps · 60 s rest',
                    style: const TextStyle(color: AppColors.muted),
                  ),
                  Text(
                    '≈ ${_exerciseKcal(exercise)} kcal this exercise',
                    style: const TextStyle(
                      color: AppColors.orange,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: InkWell(
                      onTap: () => context.push('/app/workout-body', extra: exercise),
                      borderRadius: BorderRadius.circular(99),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.peach,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          'Muscles worked: $muscles ›',
                          style: const TextStyle(
                            color: AppColors.orange,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      onPressed: () => context.push('/app/workout-body', extra: exercise),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.orange,
                        side: const BorderSide(color: AppColors.orange),
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
                      ),
                      child: const Text('How to ›', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.peach,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      _lastTimeLine(last) ??
                          'Choose a weight you can lift for 10–12 reps with good form.',
                      style: const TextStyle(color: AppColors.orangeDeep, height: 1.35),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Row(
                    children: [
                      SizedBox(width: 52),
                      Expanded(
                        child: Text(
                          'Reps',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700),
                        ),
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'kg',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700),
                        ),
                      ),
                      SizedBox(width: 52),
                    ],
                  ),
                  for (var i = 0; i < sets.length; i++) _setRow(i, sets[i]),
                  const SizedBox(height: 12),
                  if (!_isFloor(exercise) && !_isPro(exercise))
                    Row(
                      children: [
                        Expanded(
                          child: PocketGhostButton(
                            label: '− Remove set',
                            onPressed: () => _changeSetCount(context, ref, add: false),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _changeSetCount(context, ref, add: true),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.orange,
                              backgroundColor: AppColors.peach,
                              side: const BorderSide(color: AppColors.orange),
                            ),
                            child: const Text('+ Add set', style: TextStyle(fontWeight: FontWeight.w800)),
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  const Text(
                    'At least 1 set, no upper limit. Extra sets use your spare 10% time; fewer sets still count as done.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: AppColors.canvasGrey,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Rest ${formatClock(_restLeft)}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.navy,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: PocketGhostButton(
                          label: 'Swap',
                          onPressed: _isFloorLocked(exercise) ? null : _swap,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: PocketGhostButton(label: 'Skip', onPressed: _skip)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  PocketPrimaryButton(
                    label: 'Next exercise',
                    onPressed: () async {
                      final finished = await ref
                          .read(workoutSessionProvider.notifier)
                          .completeCurrentExercise();
                      if (!context.mounted) return;
                      context.pushReplacement(
                        finished
                            ? '/app/workout-summary'
                            : _nextAfterLog(ref.read(workoutSessionProvider)),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  if (_showSafetyWarning(ref))
                    const Text(
                      'Stop if you feel chest pain, dizziness or severe breathlessness, and seek medical help.',
                      style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _setRow(int i, SetLog set) {
    _reps.putIfAbsent(i, () => TextEditingController(text: set.reps));
    _kg.putIfAbsent(
      i,
      () => TextEditingController(
        text: set.weightKg == null
            ? ''
            : set.weightKg! % 1 == 0
                ? set.weightKg!.toInt().toString()
                : '${set.weightKg}',
      ),
    );
    final done = set.status == SetStatus.done;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            child: Text(
              'Set ${i + 1}',
              style: const TextStyle(color: AppColors.navy, fontWeight: FontWeight.w700),
            ),
          ),
          Expanded(
            child: TextField(
              controller: _reps[i],
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(hintText: ''),
              onChanged: (v) =>
                  ref.read(workoutSessionProvider.notifier).updateSetReps(i, v),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _kg[i],
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(hintText: ''),
              onChanged: (v) => ref
                  .read(workoutSessionProvider.notifier)
                  .updateSetWeight(i, double.tryParse(v)),
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: done
                ? null
                : () async {
                    await ref.read(workoutSessionProvider.notifier).completeSet(i);
                    if (mounted) _startRest();
                  },
            customBorder: done
                ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))
                : const CircleBorder(),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: done ? AppColors.orange : AppColors.card,
                shape: done ? BoxShape.rectangle : BoxShape.circle,
                borderRadius: done ? BorderRadius.circular(10) : null,
                border: Border.all(color: AppColors.orange),
              ),
              child: Icon(
                Icons.check,
                size: 20,
                color: done ? AppColors.onOrange : AppColors.orange,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class WorkoutHoldScreen extends ConsumerStatefulWidget {
  const WorkoutHoldScreen({super.key});

  @override
  ConsumerState<WorkoutHoldScreen> createState() => _WorkoutHoldScreenState();
}

class _WorkoutHoldScreenState extends ConsumerState<WorkoutHoldScreen> {
  var _left = 28;
  var _started = true;
  var _running = false;
  Timer? _timer;
  var _setIndex = 0;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _start(int seconds) {
    _timer?.cancel();
    setState(() {
      _left = seconds;
      _started = true;
      _running = true;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_left <= 1) {
        timer.cancel();
        setState(() {
          _left = 0;
          _running = false;
        });
        return;
      }
      setState(() => _left -= 1);
    });
  }

  Future<void> _swap() async {
    final exercise = _currentExercise(ref.read(workoutSessionProvider));
    if (_isFloorLocked(exercise)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Floor Work cannot be swapped.')),
      );
      return;
    }
    final title = exercise == null ? 'this exercise' : ExerciseView.fromMap(exercise).title;
    final reason = await showWorkoutSwapSheet(context, title);
    if (reason == null || !mounted) return;
    if (reason == 'dont_like') {
      final prefs = ref.read(final9PrefsProvider).prefs;
      final current = ref.read(workoutSessionProvider).session?.currentId;
      if (current != null) {
        await ref.read(final9PrefsProvider.notifier).patch(
              prefs.copyWith(dontShowAgainIds: [...prefs.dontShowAgainIds, current]),
            );
      }
    }
    final currentId = ref.read(workoutSessionProvider).session?.currentId ?? '';
    final err = await ref
        .read(workoutSessionProvider.notifier)
        .swapCurrent(currentId, reason: reason);
    if (!mounted) return;
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    if (reason == 'pain') context.push('/app/health-safety');
  }

  Future<void> _skip() async {
    final ui = ref.read(workoutSessionProvider);
    final session = ui.session;
    final total = session == null
        ? 0
        : session.exerciseIds.where((id) {
            final ex = session.exercisesById[id];
            return !_isCardio(ex) && !_isPro(ex);
          }).length;
    final skipped = session == null
        ? 0
        : session.outcomes.entries.where((e) {
            final ex = session.exercisesById[e.key];
            return e.value == ExerciseOutcome.skipped && !_isCardio(ex) && !_isPro(ex);
          }).length;
    var confirmHalf = false;
    final wouldPass = total > 0 && (skipped + 1) > total / 2;
    if (wouldPass) {
      final skip = await showWorkoutSkipSheet(context);
      if (skip != true) return;
      confirmHalf = true;
    }
    try {
      final skippedId =
          ref.read(workoutSessionProvider).session?.currentId ?? '';
      final finished = await ref
          .read(workoutSessionProvider.notifier)
          .skipCurrent(confirmHalf: confirmHalf);
      if (!mounted) return;
      await offerDontShowAfterSkip(ref, context, skippedId);
      if (!mounted) return;
      context.pushReplacement(
        finished
            ? '/app/workout-summary'
            : _nextAfterLog(ref.read(workoutSessionProvider)),
      );
    } on ApiFailure catch (e) {
      if (!mounted) return;
      if (e.code == 'HALF_SKIP_WARNING' ||
          e.message.toLowerCase().contains('half')) {
        final skip = await showWorkoutSkipSheet(context);
        if (skip != true || !mounted) return;
        final skippedId =
            ref.read(workoutSessionProvider).session?.currentId ?? '';
        final finished = await ref
            .read(workoutSessionProvider.notifier)
            .skipCurrent(confirmHalf: true);
        if (!mounted) return;
        await offerDontShowAfterSkip(ref, context, skippedId);
        if (!mounted) return;
        context.pushReplacement(
          finished
              ? '/app/workout-summary'
              : _nextAfterLog(ref.read(workoutSessionProvider)),
        );
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = ref.watch(workoutSessionProvider);
    final exercise = _currentExercise(ui);
    final title = exercise == null ? 'Hold' : ExerciseView.fromMap(exercise).title;
    final experience =
        '${ref.watch(memberDashboardProvider).value?.profile['experience'] ?? 'intermediate'}';
    final id = ui.session?.currentId;
    final sets = id == null ? const <SetLog>[] : ui.session!.byExerciseId[id]?.sets ?? const [];
    final holds = _holdSeconds(
      experience,
      sets.isEmpty ? 3 : sets.length,
      exercise: exercise,
    );
    final target = holds[_setIndex.clamp(0, holds.length - 1)];
    final side = _setIndex.isEven ? 'Left' : 'Right';

    final ring = target <= 0 ? 0.0 : ((_started ? _left : target) / target).clamp(0.0, 1.0);

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => context.push('/app/workout-paused'),
                    icon: const Icon(Icons.chevron_left, color: AppColors.navy, size: 28),
                  ),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                        children: [
                          TextSpan(text: '${_progressLine(ui.session)} · hold  '),
                          TextSpan(
                            text: '≈ ${_sessionKcal(ui.session)} kcal so far',
                            style: const TextStyle(
                              color: AppColors.orange,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: 'Pause',
                    child: InkWell(
                      onTap: () => context.push('/app/workout-paused'),
                      customBorder: const CircleBorder(),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.border),
                        ),
                        child: const Icon(Icons.pause, color: AppColors.navy, size: 18),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  minHeight: 6,
                  value: _blockProgress(ui.session),
                  backgroundColor: AppColors.border,
                  color: AppColors.orange,
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            color: AppColors.navy,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      FavouriteHeart(exercise: exercise),
                    ],
                  ),
                  Text(
                    'Hold · ${holds.map((s) => '$s s').join(', ')} · one side per set (Left, Right, Left) · ${_restSetSeconds(exercise)} s rest',
                    style: const TextStyle(color: AppColors.muted, height: 1.35),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      onPressed: exercise == null
                          ? null
                          : () => context.push('/app/workout-body', extra: exercise),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.orange,
                        side: const BorderSide(color: AppColors.orange),
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
                      ),
                      child: const Text('How to ›', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_lastTimeLine(exercise?['last'] ?? exercise?['last_time']) !=
                      null)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.peach,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        _lastTimeLine(exercise?['last'] ?? exercise?['last_time'])!,
                        style: const TextStyle(
                          color: AppColors.orangeDeep,
                          height: 1.35,
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Center(
                    child: GestureDetector(
                      onTap: _running ? null : () => _start(_left),
                      child: SizedBox(
                        width: 168,
                        height: 168,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox(
                              width: 168,
                              height: 168,
                              child: CircularProgressIndicator(
                                value: ring,
                                strokeWidth: 10,
                                color: AppColors.orange,
                                backgroundColor: AppColors.ringTrack,
                              ),
                            ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '$side side',
                                  style: const TextStyle(
                                    color: AppColors.orange,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  formatClock(_started ? _left : target),
                                  style: const TextStyle(
                                    color: AppColors.navy,
                                    fontSize: 36,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'of ${formatClock(target)}',
                                  style: const TextStyle(color: AppColors.muted),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Row(
                    children: [
                      SizedBox(width: 52),
                      Expanded(
                        child: Text(
                          'Target',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700),
                        ),
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Seconds held',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700),
                        ),
                      ),
                      SizedBox(width: 52),
                    ],
                  ),
                  for (var i = 0; i < holds.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 52,
                            child: Text(
                              'Set ${i + 1}',
                              style: const TextStyle(
                                color: AppColors.navy,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: AppColors.canvasGrey,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '${i.isEven ? 'Left' : 'Right'} · ${holds[i]} s',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: AppColors.navy,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: AppColors.card,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Text(
                                i < _setIndex ? '${holds[i]}' : '',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: AppColors.navy,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: i < _setIndex ? AppColors.orange : AppColors.card,
                              shape: i < _setIndex ? BoxShape.rectangle : BoxShape.circle,
                              borderRadius: i < _setIndex ? BorderRadius.circular(10) : null,
                              border: Border.all(color: AppColors.orange),
                            ),
                            child: Icon(
                              Icons.check,
                              size: 20,
                              color: i < _setIndex ? AppColors.onOrange : AppColors.orange,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  if (!_isFloor(exercise) && !_isPro(exercise))
                    Row(
                      children: [
                        Expanded(
                          child: PocketGhostButton(
                            label: '− Remove set',
                            onPressed: () => _changeSetCount(context, ref, add: false),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _changeSetCount(context, ref, add: true),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.orange,
                              backgroundColor: AppColors.peach,
                              side: const BorderSide(color: AppColors.orange),
                            ),
                            child: Text(
                              '+ Add set (${holds.last} s)',
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  const Text(
                    "Stopped early? Enter the seconds you held; it still counts as done. An added set lasts as long as your level's last set and takes the next side.",
                    style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: PocketGhostButton(
                          label: 'Swap',
                          onPressed: _swap,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: PocketGhostButton(
                          label: 'Skip',
                          onPressed: _skip,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  PocketPrimaryButton(
                    label: 'Next exercise',
                    onPressed: () async {
                      if (!_started) _start(target);
                      if (sets.isNotEmpty) {
                        await ref.read(workoutSessionProvider.notifier).completeSet(_setIndex);
                      }
                      if (_setIndex + 1 < holds.length) {
                        setState(() {
                          _setIndex += 1;
                          _started = false;
                          _left = holds[_setIndex];
                        });
                        _start(holds[_setIndex]);
                        return;
                      }
                      final finished = await ref
                          .read(workoutSessionProvider.notifier)
                          .completeCurrentExercise();
                      if (context.mounted) {
                        context.pushReplacement(
                          finished
                              ? '/app/workout-summary'
                              : _nextAfterLog(ref.read(workoutSessionProvider)),
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  if (_showSafetyWarning(ref))
                    const Text(
                      'Stop if you feel chest pain, dizziness or severe breathlessness, and seek medical help.',
                      style: TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class WorkoutSwapScreen extends StatelessWidget {
  const WorkoutSwapScreen({super.key, this.title = 'Exercise'});

  final String title;

  @override
  Widget build(BuildContext context) {
    return _SheetScaffold(
      title: title,
      sheet: CanvasSheetBody(
        title: 'Why swap $title?',
        children: [
          PocketChoiceCard(
            title: "I don't like it",
            subtitle: "Replaced in your plan and added to Don't show again",
            selected: false,
            onTap: () => context.pop(),
          ),
          PocketChoiceCard(
            title: 'Machine busy / not available today',
            subtitle: 'Replaced for today only',
            selected: true,
            onTap: () => context.pop(),
          ),
          PocketChoiceCard(
            title: 'Pain',
            subtitle: 'Never counted; we check your injuries first',
            selected: false,
            onTap: () => context.pop(),
          ),
          const Text(
            "Up to 50% of today's exercises can be swapped (pain swaps don't count). Same muscle, same type, allowed for your level.",
            style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
          ),
          const SizedBox(height: 8),
          PocketGhostButton(label: 'Cancel', onPressed: () => context.pop()),
        ],
      ),
    );
  }
}

class WorkoutSkipScreen extends StatelessWidget {
  const WorkoutSkipScreen({super.key, this.title = 'Exercise'});

  final String title;

  @override
  Widget build(BuildContext context) {
    return _SheetScaffold(
      title: title,
      sheet: CanvasSheetBody(
        title: 'Skip this exercise?',
        children: [
          const Text(
            "If you skip this exercise, more than half of today's workout is skipped. Today won't count as a workout day; you can repeat this day at your next session.",
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 12),
          PocketPrimaryButton(label: 'Skip it', onPressed: () => context.pop()),
          const SizedBox(height: 8),
          PocketGhostButton(label: 'Keep it', onPressed: () => context.pop()),
        ],
      ),
    );
  }
}

class WorkoutPausedScreen extends ConsumerStatefulWidget {
  const WorkoutPausedScreen({super.key});

  @override
  ConsumerState<WorkoutPausedScreen> createState() => _WorkoutPausedScreenState();
}

class _WorkoutPausedScreenState extends ConsumerState<WorkoutPausedScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(workoutSessionProvider.notifier).pauseRemoteSession();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Center(
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: const BoxDecoration(
                    color: AppColors.peach,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.pause, color: AppColors.orange, size: 34),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Workout paused',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.navy,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Come back today and you continue from the next unfinished exercise. At the end of the day the session closes, and unfinished exercises count as not done.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, height: 1.4),
              ),
              const Spacer(),
              PocketPrimaryButton(
                label: 'Resume',
                onPressed: () => context.pop(),
              ),
              const SizedBox(height: 8),
              PocketGhostButton(
                label: 'End workout now',
                onPressed: () async {
                  await ref.read(workoutSessionProvider.notifier).finishWorkout();
                  if (context.mounted) context.go('/app/workout');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class WorkoutCardioScreen extends ConsumerStatefulWidget {
  const WorkoutCardioScreen({super.key});

  @override
  ConsumerState<WorkoutCardioScreen> createState() => _WorkoutCardioScreenState();
}

class _WorkoutCardioScreenState extends ConsumerState<WorkoutCardioScreen> {
  int _minutes = 15;
  int _left = 15 * 60;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _left <= 0) return;
      setState(() => _left -= 1);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Widget _stepButton({
    required String label,
    required bool accent,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 52,
        height: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: accent ? AppColors.orange : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: accent ? AppColors.orange : AppColors.navy,
            fontSize: 24,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: PocketNavHeader(
                      title: 'Cardio',
                      onBack: () => context.push('/app/workout-paused'),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppColors.peach,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: const Text(
                      '15 min',
                      style: TextStyle(color: AppColors.orange, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              Builder(
                builder: (context) {
                  final session = ref.watch(workoutSessionProvider).session;
                  Map<String, dynamic>? cardio;
                  for (final id in session?.exerciseIds ?? const <String>[]) {
                    final ex = session?.exercisesById[id];
                    if (_isCardio(ex)) {
                      cardio = ex;
                      break;
                    }
                  }
                  final view = ExerciseView.fromMap(cardio ?? const {'name': 'Cardio'});
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ExerciseDemoPlayer(view: view, height: 140),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          ExerciseThumb(view: view, size: 52),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              view.title,
                              style: const TextStyle(
                                color: AppColors.navy,
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        view.detailsLine.isEmpty
                            ? 'Steady pace for the planned minutes.'
                            : view.detailsLine,
                        style: const TextStyle(color: AppColors.muted),
                      ),
                    ],
                  );
                },
              ),
              const Spacer(),
              Center(
                child: SizedBox(
                  width: 180,
                  height: 180,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 180,
                        height: 180,
                        child: CircularProgressIndicator(
                          value: 1 - (_left / (15 * 60)),
                          strokeWidth: 12,
                          color: AppColors.orange,
                          backgroundColor: AppColors.ringTrack,
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            formatClock(_left),
                            style: const TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                              color: AppColors.navy,
                            ),
                          ),
                          const Text('of 15:00', style: TextStyle(color: AppColors.muted)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              const Text(
                'Minutes done',
                style: TextStyle(color: AppColors.navy, fontWeight: FontWeight.w800),
              ),
              Row(
                children: [
                  _stepButton(
                    label: '−',
                    accent: false,
                    onTap: () => setState(() => _minutes = (_minutes - 1).clamp(1, 60)),
                  ),
                  Expanded(
                    child: Text(
                      '$_minutes min',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.navy,
                        fontWeight: FontWeight.w800,
                        fontSize: 28,
                      ),
                    ),
                  ),
                  _stepButton(
                    label: '+',
                    accent: true,
                    onTap: () => setState(() => _minutes = (_minutes + 1).clamp(1, 60)),
                  ),
                ],
              ),
              const Text(
                '1–60 min · used for calories and "Last time" only, never changes the plan',
                style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
              ),
              const SizedBox(height: 6),
              const Text(
                'Used another machine or went outside? Change it before you log.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              PocketPrimaryButton(
                label: 'Log cardio',
                onPressed: () async {
                  try {
                    await ref.read(pocketMemberRepositoryProvider).postWorkoutProgress({
                      'date': DateTime.now().toIso8601String().split('T').first,
                      'cardio_minutes': _minutes,
                      'source': 'flutter_pocket',
                    });
                  } catch (_) {}
                  if (context.mounted) context.push('/app/workout-pro');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class WorkoutProScreen extends ConsumerStatefulWidget {
  const WorkoutProScreen({super.key});

  @override
  ConsumerState<WorkoutProScreen> createState() => _WorkoutProScreenState();
}

class _WorkoutProScreenState extends ConsumerState<WorkoutProScreen> {
  var _phase = 'Left';
  var _left = 30;
  var _index = 1;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _stretchTitle() {
    final session = ref.read(workoutSessionProvider).session;
    final names = <String>[
      for (final id in session?.exerciseIds ?? const <String>[])
        if (_isPro(session?.exercisesById[id]))
          ExerciseView.fromMap(session!.exercisesById[id]!).title,
    ];
    if (_index >= 1 && _index <= names.length) return names[_index - 1];
    return 'Stretch';
  }

  void _run() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_left > 1) {
        setState(() => _left -= 1);
        return;
      }
      if (_phase == 'Left') {
        setState(() {
          _phase = 'Switch';
          _left = 5;
        });
      } else if (_phase == 'Switch') {
        setState(() {
          _phase = 'Right';
          _left = 30;
        });
      } else {
        timer.cancel();
        setState(() => _left = 0);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PocketNavHeader(title: 'Pro Workout', onBack: () => context.pop()),
              Align(
                alignment: Alignment.centerRight,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.peach,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '$_index of ${_proCount(ref.read(workoutSessionProvider).session)}',
                    style: const TextStyle(color: AppColors.orange, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _stretchTitle(),
                      style: const TextStyle(
                        color: AppColors.navy,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  FavouriteHeart(
                    exercise: _currentExercise(ref.read(workoutSessionProvider)) ??
                        {
                          'name': _stretchTitle(),
                          'category': 'mobility',
                          'muscle': 'Legs',
                        },
                  ),
                ],
              ),
              const Text(
                'One side at a time · 30 s left, 5 s to switch, 30 s right · breathe slowly, no bouncing',
                style: TextStyle(color: AppColors.muted, height: 1.35),
              ),
              const SizedBox(height: 16),
              Builder(
                builder: (context) {
                  final session = ref.read(workoutSessionProvider).session;
                  Map<String, dynamic>? current;
                  var seen = 0;
                  for (final id in session?.exerciseIds ?? const <String>[]) {
                    final ex = session?.exercisesById[id];
                    if (!_isPro(ex)) continue;
                    seen += 1;
                    if (seen == _index) {
                      current = ex;
                      break;
                    }
                  }
                  return ExerciseDemoPlayer(
                    view: ExerciseView.fromMap(
                      current ?? {'name': _stretchTitle()},
                    ),
                    height: 160,
                  );
                },
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  for (final phase in const ['Left', 'Switch', 'Right'])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: PocketPill(
                          label: phase == 'Switch' ? 'Switch 0:05' : phase,
                          selected: _phase == phase,
                          solid: _phase == phase && phase == 'Left',
                          onTap: () {},
                        ),
                      ),
                    ),
                ],
              ),
              const Spacer(),
              Text(
                formatClock(_left),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 42,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              const Text(
                'When the left side ends, a 5 s Switch side countdown runs, then 30 s for the right side. Two-sided stretches show one 30 s timer and no Left · Switch · Right.',
                style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
              ),
              const SizedBox(height: 6),
              Text(
                () {
                  final focus = _todayFocusSubtitle(ref);
                  if (focus.isEmpty || focus == 'Rest day') {
                    return "Stretches for today's muscles help recovery and flexibility.";
                  }
                  return '$focus stretches help recovery and flexibility.';
                }(),
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              const Spacer(),
              PocketPrimaryButton(
                label: 'Next stretch',
                onPressed: () {
                  final total = _proCount(ref.read(workoutSessionProvider).session);
                  if (_index < total) {
                    setState(() {
                      _index += 1;
                      _phase = 'Left';
                      _left = 30;
                    });
                    _run();
                    return;
                  }
                  context.push('/app/workout-summary');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class WorkoutSummaryScreen extends ConsumerWidget {
  const WorkoutSummaryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(workoutSessionProvider).session;
    final strengthIds = session?.exerciseIds.where((id) {
          final ex = session.exercisesById[id];
          return !_isCardio(ex) && !_isPro(ex);
        }).toList() ??
        const <String>[];
    final completed = strengthIds
        .where((id) => session?.outcomes[id] == ExerciseOutcome.completed)
        .length;
    final total = strengthIds.length;
    final kcal = _sessionKcal(session);
    final burn = kcal;
    final minutes = ref.watch(final9PrefsProvider).prefs.sessionMinutes;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                children: [
                  Center(
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: const BoxDecoration(
                        color: AppColors.peach,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.check, color: AppColors.orange, size: 34),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Workout done!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.navy,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '${_todayFocusSubtitle(ref)} · $completed of $total exercises · $minutes min',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.muted),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.peach,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Burned (estimate)',
                                style: TextStyle(
                                  color: AppColors.navy,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Text(
                              '≈ $burn kcal',
                              style: const TextStyle(
                                color: AppColors.orange,
                                fontWeight: FontWeight.w800,
                                fontSize: 22,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        for (final row in _liveBurnRows(session))
                          _BurnRow(label: row.$1, value: '≈ ${row.$2} kcal'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Muscle focus · this workout',
                          style: TextStyle(
                            color: AppColors.navy,
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                          ),
                        ),
                        const SizedBox(height: 10),
                        for (final row in _liveMuscleRows(session))
                          _MuscleBar(
                            label: row.$1,
                            value: row.$2,
                            detail: '${(row.$2 * 100).round()}% · ≈ ${row.$3} kcal',
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: PocketPrimaryButton(
                label: 'Done',
                onPressed: () async {
                final ui = ref.read(pocketUiProvider);
                final skipped = session?.outcomes.values
                        .where((o) => o == ExerciseOutcome.skipped)
                        .length ??
                    0;
                final counted = total == 0 || skipped <= total / 2;
                final nextCount = counted ? ui.countedWorkouts + 1 : ui.countedWorkouts;
                await ref.read(pocketUiProvider.notifier).patch(
                      ui.copyWith(
                        countedWorkouts: nextCount,
                        unfinishedRecent: counted ? 0 : ui.unfinishedRecent + 1,
                        lastSessionDate: DateTime.now().toIso8601String(),
                      ),
                    );
                try {
                  await ref.read(pocketMemberRepositoryProvider).updateRuntime({
                    'workout_days_done': nextCount,
                  });
                } catch (_) {}
                final nestFlags =
                    await ref.read(workoutSessionProvider.notifier).finishWorkout();
                await ref.read(memberDashboardProvider.notifier).refresh();
                if (!context.mounted) return;
                final nestWeight = nestFlags['weight_check_due'] == true;
                final regenerated = nestFlags['plan_regenerated'] == true ||
                    nestFlags['needs_new_plan'] == true;
                if (regenerated) {
                  await ref.read(memberDashboardProvider.notifier).refresh();
                }
                if (!context.mounted) return;
                final after = ref.read(pocketUiProvider);
                if (nestWeight || after.weightCheckDue) {
                  context.push('/app/workout-weight');
                } else if (after.ratingDue) {
                  context.push('/app/workout-rating');
                } else {
                  context.go('/app/home');
                }
              },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MuscleBar extends StatelessWidget {
  const _MuscleBar({
    required this.label,
    required this.value,
    required this.detail,
  });

  final String label;
  final double value;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.navy, fontWeight: FontWeight.w700),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: value,
                minHeight: 8,
                color: AppColors.orange,
                backgroundColor: AppColors.border,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(detail, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
        ],
      ),
    );
  }
}

class _BurnRow extends StatelessWidget {
  const _BurnRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(color: AppColors.navy))),
          Text(value, style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class WorkoutWeightScreen extends ConsumerStatefulWidget {
  const WorkoutWeightScreen({super.key});

  @override
  ConsumerState<WorkoutWeightScreen> createState() => _WorkoutWeightScreenState();
}

class _WorkoutWeightScreenState extends ConsumerState<WorkoutWeightScreen> {
  final _weight = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final profile = ref.read(memberDashboardProvider).value?.profile ?? {};
      final nested = profile['member'] is Map
          ? Map<String, dynamic>.from(profile['member'] as Map)
          : profile['profile'] is Map
              ? Map<String, dynamic>.from(profile['profile'] as Map)
              : profile;
      final w = nested['weight_kg'] ?? profile['weight_kg'];
      if (w != null && '$w'.trim().isNotEmpty && mounted) {
        _weight.text = '$w';
      }
    });
  }

  @override
  void dispose() {
    _weight.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _SheetScaffold(
      title: 'Workout done!',
      subtitle: _todayFocusSubtitle(ref),
      sheet: CanvasSheetBody(
        title: 'Quick weight check',
        children: [
          const Text(
            "It's been 10 workouts. Has your weight changed? It keeps your calories accurate.",
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 12),
          const PocketFieldLabel('Body weight (kg)'),
          PocketTextField(controller: _weight, keyboardType: TextInputType.number),
          const SizedBox(height: 12),
          PocketPrimaryButton(label: 'Update', onPressed: () => _save(update: true)),
          const SizedBox(height: 8),
          PocketGhostButton(label: 'Same as before', onPressed: () => _save(update: false)),
          TextButton(
            onPressed: () async {
              final ui = ref.read(pocketUiProvider);
              await ref.read(pocketUiProvider.notifier).patch(
                    ui.copyWith(weightCheckLaters: ui.weightCheckLaters + 1),
                  );
              if (context.mounted) _next();
            },
            child: const Text('Later'),
          ),
        ],
      ),
    );
  }

  Future<void> _save({required bool update}) async {
    final ui = ref.read(pocketUiProvider);
    final value = double.tryParse(_weight.text);
    if (update && value != null) {
      try {
        await ref.read(pocketMemberRepositoryProvider).updateProfile({'weight_kg': value});
      } catch (_) {}
      await ref.read(pocketUiProvider.notifier).patch(
            ui.copyWith(
              lastWeightKg: value,
              lastWeightCheckCount: ui.countedWorkouts,
              weightCheckLaters: 0,
            ),
          );
    } else {
      await ref.read(pocketUiProvider.notifier).patch(
            ui.copyWith(
              lastWeightCheckCount: ui.countedWorkouts,
              weightCheckLaters: 0,
            ),
          );
    }
    if (mounted) _next();
  }

  void _next() {
    final ui = ref.read(pocketUiProvider);
    if (ui.ratingDue) {
      context.pushReplacement('/app/workout-rating');
    } else {
      context.go('/app/home');
    }
  }
}

class WorkoutWelcomeBackScreen extends ConsumerWidget {
  const WorkoutWelcomeBackScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _SheetScaffold(
      title: "Today's workout",
      subtitle: _todayFocusSubtitle(ref),
      sheet: CanvasSheetBody(
        title: 'Welcome back!',
        children: [
          const Text(
            "You've been away 10 or more days. We'll check your health first, then you can ease back in.",
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 12),
          PocketChoiceCard(
            title: '2 Full Body return sessions (recommended)',
            subtitle: 'Lighter sessions, then your plan',
            selected: true,
            onTap: () => context.go('/app/workout'),
          ),
          PocketChoiceCard(
            title: 'Continue my plan',
            subtitle: "Start today's workout as planned",
            selected: false,
            onTap: () => context.go('/app/workout'),
          ),
          const SizedBox(height: 8),
          const Text(
            "30+ days away: return sessions are required, and we'll ask about your equipment and weight.",
            style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
          ),
        ],
      ),
    );
  }
}

class WorkoutRatingScreen extends ConsumerStatefulWidget {
  const WorkoutRatingScreen({super.key});

  @override
  ConsumerState<WorkoutRatingScreen> createState() => _WorkoutRatingScreenState();
}

class _WorkoutRatingScreenState extends ConsumerState<WorkoutRatingScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _requestStoreRating());
  }

  Future<void> _requestStoreRating() async {
    final ui = ref.read(pocketUiProvider);
    final year = DateTime.now().year;
    await ref.read(pocketUiProvider.notifier).patch(
          ui.copyWith(
            ratingYear: year,
            ratingCountYear:
                (ui.ratingYear == year ? ui.ratingCountYear : 0) + 1,
          ),
        );
    try {
      final review = InAppReview.instance;
      if (await review.isAvailable()) {
        await review.requestReview();
      } else {
        await review.openStoreListing();
      }
    } catch (_) {}
    if (mounted) context.go('/app/home');
  }

  @override
  Widget build(BuildContext context) {
    return _SheetScaffold(
      title: 'Workout done!',
      subtitle: _todayFocusSubtitle(ref),
      sheet: const Padding(
        padding: EdgeInsets.only(top: 12),
        child: Text(
          'Pocket asks the store for a rating after your 10th counted workout, then every 60 more.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted, height: 1.35),
        ),
      ),
    );
  }
}

class WorkoutBodyMapScreen extends ConsumerWidget {
  const WorkoutBodyMapScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final extra = GoRouterState.of(context).extra;
    final exercise = extra is Map ? Map<String, dynamic>.from(extra) : null;
    final title = exercise == null ? 'Exercise' : ExerciseView.fromMap(exercise).title;
    final view = exercise == null ? null : ExerciseView.fromMap(exercise);
    final muscle = view?.muscle ?? view?.block;
    final howTo = _exerciseHowTo(exercise);
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: 'Muscles worked',
              onBack: () => pocketBack(context, fallback: '/app/workout-log'),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Text(
                    'Where this exercise works',
                    style: TextStyle(color: AppColors.muted),
                  ),
                  const SizedBox(height: 12),
                  if (exercise != null)
                    ExerciseDemoPlayer(view: ExerciseView.fromMap(exercise), height: 160)
                  else
                    const Text(
                      'Open an exercise to see its muscles and demo.',
                      style: TextStyle(color: AppColors.muted),
                    ),
                  const SizedBox(height: 14),
                  const Text(
                    'How to do it',
                    style: TextStyle(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    howTo,
                    style: const TextStyle(color: AppColors.navy, height: 1.4),
                  ),
                  const SizedBox(height: 14),
                  Builder(
                    builder: (context) {
                      final figure =
                          '${exercise?['figure_url'] ?? ''}'.trim();
                      if (figure.startsWith('http')) {
                        return ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: PocketNetworkImage(
                            url: figure,
                            size: 220,
                          ),
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: _figure('Front', back: false)),
                          const SizedBox(width: 8),
                          Expanded(child: _figure('Back', back: true)),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  Builder(
                    builder: (context) {
                      final regions =
                          ref.watch(bodyMapCatalogProvider).value ?? const [];
                      if (regions.isEmpty) return const SizedBox.shrink();
                      final front = [
                        for (final row in regions)
                          if ('${row['view_side']}' != 'back')
                            '${row['name'] ?? row['code'] ?? ''}',
                      ].where((s) => s.trim().isNotEmpty).join(', ');
                      final back = [
                        for (final row in regions)
                          if ('${row['view_side']}' == 'back')
                            '${row['name'] ?? row['code'] ?? ''}',
                      ].where((s) => s.trim().isNotEmpty).join(', ');
                      return Text(
                        [
                          if (front.isNotEmpty) 'Front: $front',
                          if (back.isNotEmpty) 'Back: $back',
                        ].join('\n'),
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  ..._muscleRoleLegends(exercise, muscle),
                  const SizedBox(height: 8),
                  const Text(
                    'Tap an area to see its name and share. On the workout summary and Muscle focus page, darker means a bigger share of your sets. Display only; it never changes your plan.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'The figure and demo clip follow your profile. If a clip is missing, that part stays hidden.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: PocketPrimaryButton(
                label: 'Back to exercise',
                onPressed: () => pocketBack(context, fallback: '/app/workout-log'),
              ),
            ),
            const PocketMemberTabs(selected: 1),
          ],
        ),
      ),
    );
  }

  List<String> _muscleNames(Map<String, dynamic>? exercise, String key) {
    final raw = exercise?[key];
    if (raw is! List) return const [];
    return [
      for (final row in raw)
        '$row'.trim().replaceAll('_', ' '),
    ].where((s) => s.isNotEmpty).toList();
  }

  List<Widget> _muscleRoleLegends(
    Map<String, dynamic>? exercise,
    String? fallback,
  ) {
    final primary = _muscleNames(exercise, 'primary_muscles');
    final secondary = _muscleNames(exercise, 'secondary_muscles');
    final third = _muscleNames(exercise, 'third_muscles');
    if (primary.isEmpty && secondary.isEmpty && third.isEmpty) {
      if (fallback == null || fallback.trim().isEmpty) return const [];
      return [
        _legend(
          AppColors.legendPrimary,
          fallback,
          'Primary muscle for this exercise',
        ),
      ];
    }
    return [
      for (final name in primary)
        _legend(AppColors.legendPrimary, name, 'Primary'),
      for (final name in secondary)
        _legend(AppColors.legendSecondary, name, 'Secondary 1'),
      for (final name in third)
        _legend(AppColors.legendTertiary, name, 'Secondary 2'),
    ];
  }

  Widget _legend(Color color, String name, String share) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(name, style: const TextStyle(color: AppColors.navy, fontWeight: FontWeight.w700)),
          ),
          Text(share, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _figure(String side, {required bool back}) {
    return Container(
      height: 180,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Expanded(
            child: CustomPaint(
              painter: _BodyFigurePainter(back: back),
              child: const SizedBox.expand(),
            ),
          ),
          Text(side, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
        ],
      ),
    );
  }
}

class _BodyFigurePainter extends CustomPainter {
  const _BodyFigurePainter({required this.back});

  final bool back;

  @override
  void paint(Canvas canvas, Size size) {
    final body = Paint()..color = AppColors.bodyGrey;
    final cx = size.width / 2;
    canvas.drawCircle(Offset(cx, size.height * 0.12), size.width * 0.09, body);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, size.height * 0.38),
          width: size.width * 0.28,
          height: size.height * 0.32,
        ),
        const Radius.circular(16),
      ),
      body,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.18, size.height * 0.28, size.width * 0.12, size.height * 0.28),
        const Radius.circular(10),
      ),
      body,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.70, size.height * 0.28, size.width * 0.12, size.height * 0.28),
        const Radius.circular(10),
      ),
      body,
    );
    final thigh = Paint()..color = back ? AppColors.legendSecondary : AppColors.legendPrimary;
    final inner = Paint()..color = AppColors.legendTertiary;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.34, size.height * 0.52, size.width * 0.13, size.height * 0.28),
        const Radius.circular(10),
      ),
      thigh,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.53, size.height * 0.52, size.width * 0.13, size.height * 0.28),
        const Radius.circular(10),
      ),
      thigh,
    );
    if (!back) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(size.width * 0.46, size.height * 0.54, size.width * 0.08, size.height * 0.16),
          const Radius.circular(8),
        ),
        inner,
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.36, size.height * 0.78, size.width * 0.10, size.height * 0.16),
        const Radius.circular(8),
      ),
      body,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.54, size.height * 0.78, size.width * 0.10, size.height * 0.16),
        const Radius.circular(8),
      ),
      body,
    );
  }

  @override
  bool shouldRepaint(covariant _BodyFigurePainter oldDelegate) => oldDelegate.back != back;
}

class _SheetScaffold extends StatelessWidget {
  const _SheetScaffold({
    required this.title,
    required this.sheet,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final Widget sheet;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.navy,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.topLeft,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                  child: Opacity(
                    opacity: 0.35,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            color: AppColors.card,
                            fontWeight: FontWeight.w800,
                            fontSize: 28,
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            subtitle!,
                            style: const TextStyle(
                              color: AppColors.card,
                              fontWeight: FontWeight.w800,
                              fontSize: 24,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              decoration: const BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: sheet,
            ),
          ],
        ),
      ),
    );
  }
}
