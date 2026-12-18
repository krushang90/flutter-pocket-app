import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/navigation/pocket_back.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/pocket_ui_store.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../home/data/pocket_member_repository.dart';
import '../../home/presentation/member_data_controller.dart';
import '../../plan_setup/data/final9_prefs_store.dart';
import '../domain/active_session.dart';
import '../domain/exercise_view.dart';
import 'exercise_thumb.dart';
import 'favourite_actions.dart';
import 'workout_session_controller.dart';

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

bool _isPro(Map<String, dynamic>? exercise) {
  if (exercise == null) return false;
  final cat = '${exercise['category'] ?? exercise['block'] ?? ''}'.toLowerCase();
  final title = ExerciseView.fromMap(exercise).title.toLowerCase();
  return cat.contains('mobility') || cat.contains('pro') || title.contains('stretch');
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
  if (n is num) return n.round();
  return int.tryParse('$n') ?? 8;
}

List<(String, int)> _liveBurnRows(ActiveSession? session) {
  var equipment = 0;
  var core = 0;
  var cardio = 0;
  var pro = 0;
  for (final id in session?.exerciseIds ?? const <String>[]) {
    if (session?.outcomes[id] != ExerciseOutcome.completed) continue;
    final exercise = session?.exercisesById[id];
    final kcal = _exerciseKcal(exercise);
    if (_isCardio(exercise)) {
      cardio += kcal;
    } else if (_isPro(exercise)) {
      pro += kcal;
    } else {
      final title = ExerciseView.fromMap(exercise ?? const {}).title.toLowerCase();
      final cat = '${exercise?['category'] ?? exercise?['block'] ?? ''}'.toLowerCase();
      if (cat.contains('core') || cat.contains('abs') || title.contains('plank') || title.contains('crunch')) {
        core += kcal;
      } else {
        equipment += kcal;
      }
    }
  }
  return [
    ('Equipment', equipment),
    ('Core', core),
    ('Cardio', cardio),
    ('Pro Workout', pro),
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

List<int> _holdSeconds(String experience, int setCount) {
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

String _lastTimeLine(String title, Object? last) {
  if (last != null && '$last'.trim().isNotEmpty) return 'Last time: $last';
  final name = title.toLowerCase();
  if (name.contains('plank') || name.contains('hold')) {
    return 'Last time: 3 sets · 45 s, 38 s, 50 s';
  }
  if (name.contains('back extension')) return 'Last time: 3 × 20';
  return 'Last time: 3 × 12 @ 80 kg. You did 12 reps every set twice → try the next weight up.';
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
          "Up to 50% of today's exercises can be swapped (pain swaps don't count). Same muscle, same type, allowed for your level (Rule 14).",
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
          "If you skip this exercise, more than half of today's workout is skipped. Today won't count as a workout day; you can repeat Day 3 at your next session.",
          style: TextStyle(color: AppColors.muted, height: 1.35),
        ),
        const SizedBox(height: 8),
        const Text(
          'Shown only when this skip makes more than half skipped; other skips need no pop-up (Rule 15).',
          style: TextStyle(color: AppColors.muted, fontSize: 12),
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

String _progressLine(ActiveSession? session) {
  if (session == null) return 'Equipment 1 of 4';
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

class WorkoutMedicalScreen extends ConsumerWidget {
  const WorkoutMedicalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final problems = ref.watch(final9PrefsProvider).prefs.medicalProblems;
    final line = problems.any((p) => p.toLowerCase().contains('asthma'))
        ? 'You have Asthma on your profile. Keep your inhaler close, warm up well and stop if you feel breathless.'
        : 'You have ${problems.isEmpty ? 'a medical problem' : problems.first} on your profile. Warm up well and stop if you feel unwell.';
    return _SheetScaffold(
      title: "Today's workout",
      subtitle: 'Legs + Abs',
      sheet: CanvasSheetBody(
        title: 'A quick health reminder',
        children: [
          Text(line, style: const TextStyle(color: AppColors.muted, height: 1.35)),
          const SizedBox(height: 8),
          const Text(
            'Shown at the first workout of each week (Rule 7).',
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
          const SizedBox(height: 14),
          PocketPrimaryButton(
            label: "I'm ready",
            onPressed: () => context.pushReplacement('/app/workout-log'),
          ),
          const SizedBox(height: 8),
          PocketGhostButton(
            label: 'Update my health info',
            onPressed: () => context.push('/app/health-safety'),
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
  var _restLeft = 45;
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
    setState(() => _restLeft = 45);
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
      final finished = await ref
          .read(workoutSessionProvider.notifier)
          .skipCurrent(confirmHalf: confirmHalf);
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
        final finished = await ref
            .read(workoutSessionProvider.notifier)
            .skipCurrent(confirmHalf: true);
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
        const SnackBar(content: Text('Floor Work cannot be swapped (Rule 14).')),
      );
      return;
    }
    final title = exercise == null ? 'this exercise' : ExerciseView.fromMap(exercise).title;
    final reason = await showWorkoutSwapSheet(context, title);
    if (reason == null || !mounted) return;
    final candidates = ref.read(workoutSessionProvider.notifier).swapCandidates();
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No swap candidates available.')),
      );
      return;
    }
    if (reason == 'dont_like') {
      final prefs = ref.read(final9PrefsProvider).prefs;
      final current = ref.read(workoutSessionProvider).session?.currentId;
      if (current != null) {
        await ref.read(final9PrefsProvider.notifier).patch(
              prefs.copyWith(dontShowAgainIds: [...prefs.dontShowAgainIds, current]),
            );
      }
    }
    final id = '${candidates.first['_sessionId'] ?? ''}';
    if (id.isEmpty) return;
    final err = await ref
        .read(workoutSessionProvider.notifier)
        .swapCurrent(id, reason: reason);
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
              const Expanded(
                child: Center(child: Text('Start a workout from the Workout tab.')),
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
    final muscle = view.muscle ?? 'Quads';

    final muscles = view.title.toLowerCase().contains('leg press')
        ? 'Quads · Glutes · Adductors'
        : muscle;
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
                          TextSpan(text: '${_progressLine(ui.session)} · 6 min  '),
                          const TextSpan(
                            text: '≈ 0 kcal so far',
                            style: TextStyle(color: AppColors.orange, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                  ),
                  InkWell(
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
                      _lastTimeLine(view.title, last),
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
                  Row(
                    children: [
                      Expanded(
                        child: PocketGhostButton(
                          label: '− Remove set',
                          onPressed: () => ref.read(workoutSessionProvider.notifier).removeSet(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => ref.read(workoutSessionProvider.notifier).addSet(),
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
                    'At least 1 set, no upper limit. Extra sets use your spare 10% time; fewer sets still count as done (Rules 4, 15, 18).',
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
  var _setIndex = 1;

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
        const SnackBar(content: Text('Floor Work cannot be swapped (Rule 14).')),
      );
      return;
    }
    final title = exercise == null ? 'this exercise' : ExerciseView.fromMap(exercise).title;
    final reason = await showWorkoutSwapSheet(context, title);
    if (reason == null || !mounted) return;
    final candidates = ref.read(workoutSessionProvider.notifier).swapCandidates();
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No swap candidates available.')),
      );
      return;
    }
    if (reason == 'dont_like') {
      final prefs = ref.read(final9PrefsProvider).prefs;
      final current = ref.read(workoutSessionProvider).session?.currentId;
      if (current != null) {
        await ref.read(final9PrefsProvider.notifier).patch(
              prefs.copyWith(dontShowAgainIds: [...prefs.dontShowAgainIds, current]),
            );
      }
    }
    final id = '${candidates.first['_sessionId'] ?? ''}';
    if (id.isEmpty) return;
    final err = await ref
        .read(workoutSessionProvider.notifier)
        .swapCurrent(id, reason: reason);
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
      final finished = await ref
          .read(workoutSessionProvider.notifier)
          .skipCurrent(confirmHalf: confirmHalf);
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
        final finished = await ref
            .read(workoutSessionProvider.notifier)
            .skipCurrent(confirmHalf: true);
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
    final holds = _holdSeconds(experience, sets.isEmpty ? 3 : sets.length);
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
                          const TextSpan(
                            text: '≈ 196 kcal so far',
                            style: TextStyle(
                              color: AppColors.orange,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  InkWell(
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
                  const Text(
                    'Hold · 45 s, 45 s, 60 s · one side per set (Left, Right, Left) · 60 s rest',
                    style: TextStyle(color: AppColors.muted, height: 1.35),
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
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.peach,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Text(
                      'Last time: 3 sets · 45 s, 38 s, 50 s',
                      style: TextStyle(color: AppColors.orangeDeep, height: 1.35),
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
                  Row(
                    children: [
                      Expanded(
                        child: PocketGhostButton(
                          label: '− Remove set',
                          onPressed: () => ref.read(workoutSessionProvider.notifier).removeSet(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => ref.read(workoutSessionProvider.notifier).addSet(),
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
                    "Stopped early? Enter the seconds you held; it still counts as done. An added set lasts as long as your level's last set and takes the next side (Rules 3A, 15, 18).",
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
                      if (_setIndex + 1 < holds.length) {
                        if (sets.isNotEmpty) {
                          await ref.read(workoutSessionProvider.notifier).completeSet(_setIndex);
                        }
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
  const WorkoutSwapScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return _SheetScaffold(
      title: 'Leg Press',
      sheet: CanvasSheetBody(
        title: 'Why swap Leg Press?',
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
            "Up to 50% of today's exercises can be swapped (pain swaps don't count). Same muscle, same type, allowed for your level (Rule 14).",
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
  const WorkoutSkipScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return _SheetScaffold(
      title: 'Leg Press',
      sheet: CanvasSheetBody(
        title: 'Skip this exercise?',
        children: [
          const Text(
            "If you skip this exercise, more than half of today's workout is skipped. Today won't count as a workout day; you can repeat Day 3 at your next session.",
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 8),
          const Text(
            'Shown only when this skip makes more than half skipped; other skips need no pop-up (Rule 15).',
            style: TextStyle(color: AppColors.muted, fontSize: 12),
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
                'Come back today and you continue from the next unfinished exercise. At the end of the day the session closes, and unfinished exercises count as not done (Rule 16).',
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
              const Text(
                'Treadmill',
                style: TextStyle(
                  color: AppColors.navy,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Text(
                'Brisk walk or easy jog, steady pace.',
                style: TextStyle(color: AppColors.muted),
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
                '1–60 min · used for calories and "Last time" only, never changes the plan (Rules 13, 20)',
                style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
              ),
              const SizedBox(height: 6),
              const Text(
                'Used another machine or went outside? Change it before you log (Rule 13).',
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
    return 'Quadriceps Stretch';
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
                    '$_index of 4',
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
              Container(
                height: 140,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.canvasGrey,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Text(
                  'Stretch demo',
                  style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w800),
                ),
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
              const Text(
                "Stretches for today's muscles help recovery and flexibility (Rule 12).",
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              const Spacer(),
              PocketPrimaryButton(
                label: 'Next stretch',
                onPressed: () {
                  if (_index < 4) {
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
    final total = strengthIds.isEmpty ? 7 : strengthIds.length;
    final kcal = _sessionKcal(session);
    final sample = completed == 0 || (total > 0 && completed >= total);
    final burn = sample ? 320 : kcal;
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
                    'Day 3 · Legs + Abs · ${completed >= total && total > 0 ? total : (completed == 0 ? total : completed)} of $total exercises · 58 min',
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
                        if (sample) ...const [
                          _BurnRow(label: 'Equipment', value: '≈ 180 kcal'),
                          _BurnRow(label: 'Core', value: '≈ 40 kcal'),
                          _BurnRow(label: 'Rest between exercises', value: '≈ 20 kcal'),
                          _BurnRow(label: 'Cardio · 15 min', value: '≈ 75 kcal'),
                          _BurnRow(label: 'Pro Workout · 3 min 10 s', value: '≈ 5 kcal'),
                        ] else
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
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Muscle focus · this workout',
                          style: TextStyle(
                            color: AppColors.navy,
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                          ),
                        ),
                        SizedBox(height: 10),
                        _MuscleBar(label: 'Legs', value: 0.62, detail: '62% · ≈ 136 kcal'),
                        _MuscleBar(label: 'Abs', value: 0.30, detail: '30% · ≈ 66 kcal'),
                        _MuscleBar(label: 'Back', value: 0.08, detail: '8% · ≈ 18 kcal'),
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
                final checkIn = nestFlags['check_in'];
                final nestCheckIn = checkIn is Map && checkIn['show'] == true;
                final regenerated = nestFlags['plan_regenerated'] == true ||
                    nestFlags['needs_new_plan'] == true;
                if (regenerated) {
                  await ref.read(memberDashboardProvider.notifier).refresh();
                }
                if (!context.mounted) return;
                if (nestCheckIn) {
                  await showCanvasSheet<void>(
                    context: context,
                    child: CanvasSheetBody(
                      title: "We noticed your last few sessions weren't finished.",
                      children: [
                        Text(
                          '${checkIn['message'] ?? 'Want to adjust your plan?'}',
                          style: const TextStyle(
                            color: AppColors.muted,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 14),
                        PocketPrimaryButton(
                          label: 'OK',
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                  );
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
  final _weight = TextEditingController(text: '71.5');

  @override
  void dispose() {
    _weight.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _SheetScaffold(
      title: 'Workout done!',
      subtitle: 'Day 3 · Legs + Abs',
      sheet: CanvasSheetBody(
        title: 'Quick weight check',
        children: [
          const Text(
            "It's been 10 workouts. Has your weight changed? It keeps your calories accurate (Rule 19).",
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

class WorkoutWelcomeBackScreen extends StatelessWidget {
  const WorkoutWelcomeBackScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return _SheetScaffold(
      title: "Today's workout",
      subtitle: 'Legs + Abs',
      sheet: CanvasSheetBody(
        title: 'Welcome back!',
        children: [
          const Text(
            "You've been away 14 days. We'll check your health first, then you can ease back in (Rule 10).",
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
  int _stars = 0;

  @override
  Widget build(BuildContext context) {
    return _SheetScaffold(
      title: 'Workout done!',
      subtitle: 'Day 10 · Legs + Abs',
      sheet: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'SHOWN BY THE PHONE (APP STORE / GOOGLE PLAY)',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.muted,
              fontWeight: FontWeight.w800,
              fontSize: 11,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.card,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.border),
            ),
            child: Image.asset('assets/images/pocket-logo.png', height: 36),
          ),
          const SizedBox(height: 12),
          const Text(
            'Enjoying Pocket?',
            style: TextStyle(
              color: AppColors.navy,
              fontWeight: FontWeight.w800,
              fontSize: 22,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Tap a star to rate it on the store. You can also write a review.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  onPressed: () => setState(() => _stars = i),
                  icon: Icon(
                    i <= _stars ? Icons.star : Icons.star_border,
                    color: i <= _stars ? AppColors.orange : AppColors.calendarRest,
                  ),
                ),
            ],
          ),
          TextButton(
            onPressed: () async {
              final ui = ref.read(pocketUiProvider);
              final year = DateTime.now().year;
              await ref.read(pocketUiProvider.notifier).patch(
                    ui.copyWith(
                      ratingYear: year,
                      ratingCountYear:
                          (ui.ratingYear == year ? ui.ratingCountYear : 0) + 1,
                    ),
                  );
              if (context.mounted) context.go('/app/home');
            },
            child: const Text(
              'Not now',
              style: TextStyle(
                color: AppColors.orange,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const Text(
            'Rule 28: after the 10th counted workout day, then every 60 more; max 3 in 365 days; never during a workout or at app start. Pocket can’t change this card or see your stars.',
            style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
          ),
        ],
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
    final title = exercise == null ? 'Leg Press' : ExerciseView.fromMap(exercise).title;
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
                  Container(
                    height: 120,
                    decoration: BoxDecoration(
                      color: AppColors.navy,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Stack(
                      children: [
                        const Align(
                          alignment: Alignment.topLeft,
                          child: Padding(
                            padding: EdgeInsets.all(12),
                            child: Text(
                              'Loop · 4 s · muted',
                              style: TextStyle(
                                color: AppColors.onOrange,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                        Center(
                          child: CustomPaint(
                            size: const Size(88, 56),
                            painter: _PressFigurePainter(),
                          ),
                        ),
                        Align(
                          alignment: Alignment.bottomRight,
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: const BoxDecoration(
                                color: AppColors.card,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.pause, size: 16, color: AppColors.navy),
                            ),
                          ),
                        ),
                      ],
                    ),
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
                  const Text(
                    '1. Sit with your back flat on the pad and feet close together in the middle of the plate.\n2. Release the safety handles.\n3. Lower the plate slowly until your knees are at about 90°.\n4. Push through your heels until your legs are almost straight.',
                    style: TextStyle(color: AppColors.navy, height: 1.4),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Breathing: breathe in as you lower, breathe out as you push.',
                    style: TextStyle(color: AppColors.muted, height: 1.35),
                  ),
                  const Text.rich(
                    TextSpan(
                      style: TextStyle(color: AppColors.muted, height: 1.35),
                      children: [
                        TextSpan(
                          text: 'Common mistakes: ',
                          style: TextStyle(
                            color: AppColors.orange,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        TextSpan(
                          text: 'locking the knees at the top · lifting the hips off the seat.',
                        ),
                      ],
                    ),
                  ),
                  const Text.rich(
                    TextSpan(
                      style: TextStyle(color: AppColors.muted, height: 1.35),
                      children: [
                        TextSpan(
                          text: 'Safety: ',
                          style: TextStyle(
                            color: AppColors.orange,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        TextSpan(
                          text: 'never lock your knees; put the safety handles back when you finish.',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(child: _figure('Front', back: false)),
                      const SizedBox(width: 8),
                      Expanded(child: _figure('Back', back: true)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _legend(AppColors.legendPrimary, 'Quads', 'Primary · Light Coral · 60%'),
                  _legend(AppColors.legendSecondary, 'Glutes', 'Secondary 1 · Light Purple · 30%'),
                  _legend(AppColors.legendTertiary, 'Adductors', 'Secondary 2 · Sky Blue · 10%'),
                  const SizedBox(height: 8),
                  const Text(
                    'Tap an area to see its name and share. On the workout summary and Muscle focus page, darker means a bigger share of your sets. Display only; it never changes your plan (Rule 30).',
                    style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Video from the library\'s "Video (male)" / "Video (female)" columns (3-4 s, muted loop): male for Male and Prefer not to say, female for Female and Other; the other one if missing. The figure is chosen the same way (male or female body shape: same muscles and colours). How to do it from the Sheet tab "Exercise instructions", shown only once checked (Review OK). Missing: that part is hidden. Placeholder figure and video: the final art and clips come from your team (own or licensed).',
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

class _PressFigurePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final body = Paint()
      ..color = AppColors.bodyGrey
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final fill = Paint()..color = AppColors.bodyGrey;
    canvas.drawCircle(Offset(size.width * 0.28, size.height * 0.42), 7, fill);
    canvas.drawLine(Offset(size.width * 0.34, size.height * 0.48), Offset(size.width * 0.62, size.height * 0.42), body);
    canvas.drawLine(Offset(size.width * 0.48, size.height * 0.46), Offset(size.width * 0.42, size.height * 0.78), body);
    canvas.drawLine(Offset(size.width * 0.58, size.height * 0.44), Offset(size.width * 0.78, size.height * 0.72), body);
    final plate = Paint()..color = AppColors.orange;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.78, size.height * 0.18, 10, size.height * 0.64),
        const Radius.circular(3),
      ),
      plate,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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
