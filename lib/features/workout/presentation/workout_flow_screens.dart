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
import '../../../core/widgets/pocket_notice.dart';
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
import 'workout_nav.dart';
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
    final picked = await pickWorkoutSwapReplacement(ref, context, exerciseId);
    if (picked == null || !context.mounted) return;
    final err = await ref
        .read(workoutSessionProvider.notifier)
        .swapSkipped(exerciseId, reason: 'dont_like', replacementId: picked);
    if (err != null && context.mounted) {
      showPocketNotice(context, err, error: true);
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
  showPocketNotice(context, message);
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

String? _exerciseText(Map<String, dynamic>? exercise, List<String> keys) {
  final catalog = exercise?['catalog'];
  for (final key in keys) {
    for (final raw in [
      exercise?[key],
      if (catalog is Map) catalog[key],
    ]) {
      final s = '${raw ?? ''}'.trim();
      if (s.isEmpty || s == 'null' || s.startsWith('http')) continue;
      return s;
    }
  }
  return null;
}

String _exerciseHowTo(Map<String, dynamic>? exercise) {
  return _exerciseText(exercise, const ['how_to', 'instructions']) ??
      'Follow the demo for this exercise. Stop if you feel pain.';
}

List<String> _howToSteps(String howTo) {
  final lines = howTo
      .split(RegExp(r'[\n\r]+'))
      .map((s) => s.replaceFirst(RegExp(r'^\d+[\).\s-]+'), '').trim())
      .where((s) => s.isNotEmpty)
      .toList();
  if (lines.length > 1) return lines;
  final sentences = howTo
      .split(RegExp(r'(?<=[.!?])\s+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  return sentences.isEmpty ? [howTo] : sentences;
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

String? _lastTimeLine(Object? last, [Object? hint]) {
  final lastText = last == null ? '' : '$last'.trim();
  final hintText = hint == null ? '' : '$hint'.trim();
  if (lastText.isEmpty && hintText.isEmpty) return null;
  if (lastText.isEmpty) return hintText;
  if (hintText.isEmpty) return 'Last time: $lastText';
  return 'Last time: $lastText. $hintText.';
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

Future<String?> showWorkoutSwapListSheet(
  BuildContext context,
  List<Map<String, dynamic>> items,
) {
  if (items.isEmpty) return Future<String?>.value(null);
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
        for (final item in items) ...[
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
        ],
        const SizedBox(height: 8),
        PocketGhostButton(
          label: 'Cancel',
          onPressed: () => Navigator.pop(context),
        ),
      ],
    ),
  );
}

Future<String?> pickWorkoutSwapReplacement(
  WidgetRef ref,
  BuildContext context,
  String exerciseId,
) async {
  try {
    final items = await ref
        .read(workoutSessionProvider.notifier)
        .swapOptionsFor(exerciseId);
    if (!context.mounted) return null;
    if (items.isEmpty) {
      showPocketNotice(
        context,
        'The exercise library has no allowed replacement for this swap.',
        error: true,
      );
      return null;
    }
    return await showWorkoutSwapListSheet(context, items);
  } on ApiFailure catch (e) {
    if (context.mounted) {
      showPocketNotice(context, e.message, error: true);
    }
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

String _exerciseOrdinal(ActiveSession? session) {
  if (session == null || session.exerciseIds.isEmpty) return '1 of 1';
  final i = session.currentIndex.clamp(0, session.exerciseIds.length - 1);
  return '${i + 1} of ${session.exerciseIds.length}';
}

String? _nextExerciseTitle(ActiveSession? session) {
  if (session == null) return null;
  final next = nextPendingExerciseIndex(session);
  if (next == null) return null;
  final id = session.exerciseIds[next];
  final raw = session.exercisesById[id];
  final title = raw == null ? '' : ExerciseView.fromMap(raw).title.trim();
  return title.isEmpty ? null : title;
}

class _LogActionButton extends StatelessWidget {
  const _LogActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.busy = false,
  });

  final IconData icon;
  final String label;
  final FutureOr<void> Function()? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: busy || onPressed == null
          ? null
          : () {
              final result = onPressed!();
              if (result is Future) {
                unawaited(result);
              }
            },
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.navy,
        backgroundColor: AppColors.card,
        side: const BorderSide(color: AppColors.border),
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: busy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18),
                const SizedBox(width: 6),
                Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
              ],
            ),
    );
  }
}

class _NextExerciseButton extends StatelessWidget {
  const _NextExerciseButton({
    required this.title,
    required this.onPressed,
    this.busy = false,
  });

  final String? title;
  final Future<void> Function() onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final finish = title == null;
    return PocketGradientButton(
      height: 56,
      busy: busy,
      onPressed: onPressed,
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  finish ? 'Finish workout' : 'Next exercise',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                if (!finish)
                  Text(
                    'Up next: $title',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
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
            label: "I'm ready",
            onPressed: () async {
              final dash = ref.read(memberDashboardProvider).value;
              final exercises = dash?.exercises ?? const <Map<String, dynamic>>[];
              try {
                await ref
                    .read(workoutSessionProvider.notifier)
                    .startWorkout(exercises);
                if (context.mounted) {
                  context.go('/app/workout');
                }
              } catch (e) {
                if (!context.mounted) return;
                showPocketNotice(
                  context,
                  memberFacingError(
                    e,
                    'Could not start this workout. Try again.',
                  ),
                  error: true,
                );
              }
            },
          ),
          const SizedBox(height: 8),
          PocketGhostButton(
            label: 'Update my health info',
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
                  showPocketNotice(context, memberFacingError(e), error: true);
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
  var _skipping = false;
  var _swapping = false;
  var _completing = false;
  final _reps = <int, TextEditingController>{};
  final _kg = <int, TextEditingController>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(workoutSessionProvider.notifier).bootstrap();
    });
  }

  @override
  void dispose() {
    for (final c in _reps.values) {
      c.dispose();
    }
    for (final c in _kg.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _syncCopiedSets() {
    final session = ref.read(workoutSessionProvider).session;
    final id = session?.currentId;
    final sets = id == null ? null : session!.byExerciseId[id]?.sets;
    if (sets == null) return;
    for (var i = 0; i < sets.length; i++) {
      final set = sets[i];
      final reps = _reps[i];
      if (reps != null && reps.text != set.reps) reps.text = set.reps;
      final kg = _kg[i];
      if (kg == null) continue;
      final next = set.weightKg == null
          ? ''
          : set.weightKg! % 1 == 0
              ? set.weightKg!.toInt().toString()
              : '${set.weightKg}';
      if (kg.text != next) kg.text = next;
    }
  }

  Future<void> _skip() async {
    if (_skipping) return;
    setState(() => _skipping = true);
    try {
      await _skipInner();
    } finally {
      if (mounted) setState(() => _skipping = false);
    }
  }

  Future<void> _skipInner() async {
    final sure = await showWorkoutSkipConfirmSheet(context);
    if (sure != true || !mounted) return;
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
      if (finished) {
        context.pushReplacement('/app/workout-summary');
      } else {
        await openNextPendingOrSummary(context, ref);
      }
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
        if (finished) {
          context.pushReplacement('/app/workout-summary');
        } else {
          await openNextPendingOrSummary(context, ref);
        }
        return;
      }
      showPocketNotice(context, e.message, error: true);
    }
  }

  Future<void> _swap() async {
    if (_swapping) return;
    setState(() => _swapping = true);
    try {
      await _swapInner();
    } finally {
      if (mounted) setState(() => _swapping = false);
    }
  }

  Future<void> _swapInner() async {
    final exercise = _currentExercise(ref.read(workoutSessionProvider));
    if (_isFloorLocked(exercise)) {
      if (!mounted) return;
      showPocketNotice(context, 'Floor Work cannot be swapped.', error: true);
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
    if (!mounted) return;
    final currentId = ref.read(workoutSessionProvider).session?.currentId ?? '';
    final picked = await pickWorkoutSwapReplacement(ref, context, currentId);
    if (picked == null || !mounted) return;
    final err = await ref
        .read(workoutSessionProvider.notifier)
        .swapCurrent(currentId, reason: reason, replacementId: picked);
    if (!mounted) return;
    if (err != null) {
      showPocketNotice(context, err, error: true);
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
        backgroundColor: AppColors.canvasGrey,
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
    final hint = exercise['weight_hint'];
    final muscle = view.muscle ?? view.block ?? 'Muscles';
    final progress = _blockProgress(ui.session);
    final currentSet = sets.indexWhere((set) => set.status != SetStatus.done);

    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 0),
              child: Row(
                children: [
                  PocketSquareButton(
                    icon: Icons.chevron_left,
                    onTap: () => returnToWorkoutList(context),
                    semanticLabel: 'Back',
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          'Exercise ${_exerciseOrdinal(ui.session)}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.navy,
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          '≈ ${_sessionKcal(ui.session)} kcal so far',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.orange,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PocketSquareButton(
                    icon: Icons.pause,
                    onTap: () => returnToWorkoutList(context),
                    iconSize: 18,
                    semanticLabel: 'Pause',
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
                  PocketHeroCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Stack(
                          children: [
                            InkWell(
                              onTap: () {
                                final url = view.imageUrl;
                                if (url == null || url.isEmpty) return;
                                showCanvasSheet<void>(
                                  context: context,
                                  child: CanvasSheetBody(
                                    title: view.title,
                                    children: [
                                      PocketNetworkImage(url: url, size: 240),
                                      const SizedBox(height: 8),
                                      Text(
                                        '$muscle · tap to see the photo',
                                        style: const TextStyle(color: AppColors.muted),
                                      ),
                                    ],
                                  ),
                                );
                              },
                              child: ExerciseDemoPlayer(view: view, height: 160),
                            ),
                            if ((view.imageUrl ?? '').trim().isNotEmpty)
                              Positioned(
                                left: 8,
                                top: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xCC111827),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Text(
                                    'Tap for photo',
                                    style: TextStyle(
                                      color: AppColors.onNavy,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),
                            if ((view.imageUrl ?? '').trim().isNotEmpty)
                              Positioned(
                                right: 0,
                                top: 0,
                                child: FavouriteHeart(
                                  exercise: exercise,
                                  boxed: true,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          view.title,
                          style: const TextStyle(
                            color: AppColors.onNavy,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            PocketHeroPill(label: muscle),
                            PocketHeroPill(
                              muted: true,
                              label: view.detailsLine.contains('min')
                                  ? view.detailsLine
                                  : '${exercise['sets'] ?? sets.length} × ${exercise['reps'] ?? '10-12'} reps',
                            ),
                            const PocketHeroPill(muted: true, label: 'Rest 60s'),
                          ],
                        ),
                        const SizedBox(height: 10),
                        const Divider(color: Color(0x33FFFFFF), height: 1),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _lastTimeLine(last, hint) ??
                                    'Pick a weight for 10–12 clean reps.',
                                style: const TextStyle(
                                  color: AppColors.whiteMuted,
                                  height: 1.3,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () =>
                                  context.push('/app/workout-body', extra: exercise),
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.navy,
                                backgroundColor: AppColors.card,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(99),
                                ),
                              ),
                              child: const Text(
                                'How to ›',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  PocketSurfaceCard(
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Log Sets',
                                style: TextStyle(
                                  color: AppColors.navy,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                            Text(
                              '≈ ${_exerciseKcal(exercise)} kcal this move',
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Row(
                          children: [
                            SizedBox(
                              width: 36,
                              child: Text(
                                'SET',
                                style: TextStyle(
                                  color: AppColors.muted,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                'REPS',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.muted,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'WEIGHT (KG)',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.muted,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 52,
                              child: Text(
                                'DONE',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.muted,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                        for (var i = 0; i < sets.length; i++)
                          _setRow(i, sets[i], current: i == currentSet),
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
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'At least 1 set, no upper limit. Extra sets use your spare 10% time; fewer sets still count as done.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
                  ),
                ],
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              decoration: const BoxDecoration(
                color: AppColors.card,
                border: Border(top: BorderSide(color: AppColors.cardLine)),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _LogActionButton(
                          icon: Icons.swap_horiz,
                          label: 'Swap',
                          busy: _swapping,
                          onPressed: _isFloorLocked(exercise) ? null : _swap,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _LogActionButton(
                          icon: Icons.skip_next,
                          label: 'Skip',
                          busy: _skipping,
                          onPressed: _skip,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _NextExerciseButton(
                    title: _nextExerciseTitle(ui.session),
                    busy: _completing,
                    onPressed: () async {
                      if (_completing) return;
                      setState(() => _completing = true);
                      try {
                      await ref
                          .read(workoutSessionProvider.notifier)
                          .completeCurrentExercise();
                      if (!context.mounted) return;
                      await leaveFinishedExercise(context, ref);
                      } finally {
                        if (mounted) setState(() => _completing = false);
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  if (_showSafetyWarning(ref))
                    const Text(
                      'Stop if you feel chest pain, dizziness or severe breathlessness, and seek medical help.',
                      textAlign: TextAlign.center,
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

  Widget _setRow(int i, SetLog set, {required bool current}) {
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
    final accent = done
        ? AppColors.teal
        : current
            ? AppColors.orange
            : AppColors.border;
    final boxFill = done
        ? const Color(0xFFE7F6F1)
        : current
            ? AppColors.peach
            : AppColors.chipGrey;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              '${i + 1}',
              style: TextStyle(
                color: done
                    ? AppColors.teal
                    : current
                        ? AppColors.orange
                        : AppColors.muted,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Expanded(
            child: TextField(
              controller: _reps[i],
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                hintText: '',
                filled: true,
                fillColor: boxFill,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: accent),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: accent, width: 1.5),
                ),
              ),
              onChanged: (v) {
                ref.read(workoutSessionProvider.notifier).updateSetReps(i, v);
                _syncCopiedSets();
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _kg[i],
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                hintText: '',
                suffixText: 'kg',
                suffixStyle: const TextStyle(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
                filled: true,
                fillColor: boxFill,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: accent),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: accent, width: 1.5),
                ),
              ),
              onChanged: (v) {
                ref
                    .read(workoutSessionProvider.notifier)
                    .updateSetWeight(i, double.tryParse(v));
                _syncCopiedSets();
              },
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: done || _completing
                ? null
                : () async {
                    setState(() => _completing = true);
                    try {
                      final kind = await ref
                          .read(workoutSessionProvider.notifier)
                          .completeSet(i);
                      if (!mounted) return;
                      if (kind == RestKind.setRest) {
                        await showSetRestPopup(context, ref);
                      } else if (kind == RestKind.exerciseRest) {
                        await leaveFinishedExercise(context, ref);
                      }
                    } finally {
                      if (mounted) setState(() => _completing = false);
                    }
                  },
            customBorder: const CircleBorder(),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: done
                    ? AppColors.teal
                    : current
                        ? AppColors.peach
                        : AppColors.chipGrey,
                shape: BoxShape.circle,
                border: Border.all(
                  color: done
                      ? AppColors.teal
                      : current
                          ? AppColors.orange
                          : AppColors.border,
                ),
              ),
              child: Icon(
                Icons.check,
                size: 20,
                color: done
                    ? AppColors.onOrange
                    : current
                        ? AppColors.orange
                        : AppColors.muted,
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
  var _skipping = false;
  var _swapping = false;
  var _completing = false;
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
    if (_swapping) return;
    setState(() => _swapping = true);
    try {
      await _swapInner();
    } finally {
      if (mounted) setState(() => _swapping = false);
    }
  }

  Future<void> _swapInner() async {
    final exercise = _currentExercise(ref.read(workoutSessionProvider));
    if (_isFloorLocked(exercise)) {
      if (!mounted) return;
      showPocketNotice(context, 'Floor Work cannot be swapped.', error: true);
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
    if (!mounted) return;
    final currentId = ref.read(workoutSessionProvider).session?.currentId ?? '';
    final picked = await pickWorkoutSwapReplacement(ref, context, currentId);
    if (picked == null || !mounted) return;
    final err = await ref
        .read(workoutSessionProvider.notifier)
        .swapCurrent(currentId, reason: reason, replacementId: picked);
    if (!mounted) return;
    if (err != null) {
      showPocketNotice(context, err, error: true);
      return;
    }
    if (reason == 'pain') context.push('/app/health-safety');
  }

  Future<void> _skip() async {
    if (_skipping) return;
    setState(() => _skipping = true);
    try {
      await _skipInner();
    } finally {
      if (mounted) setState(() => _skipping = false);
    }
  }

  Future<void> _skipInner() async {
    final sure = await showWorkoutSkipConfirmSheet(context);
    if (sure != true || !mounted) return;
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
      if (finished) {
        context.pushReplacement('/app/workout-summary');
      } else {
        await openNextPendingOrSummary(context, ref);
      }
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
        if (finished) {
          context.pushReplacement('/app/workout-summary');
        } else {
          await openNextPendingOrSummary(context, ref);
        }
        return;
      }
      showPocketNotice(context, e.message, error: true);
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
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => returnToWorkoutList(context),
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
                      onTap: () => returnToWorkoutList(context),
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
                  if (_lastTimeLine(
                        exercise?['last'] ?? exercise?['last_time'],
                        exercise?['weight_hint'],
                      ) !=
                      null)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.peach,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        _lastTimeLine(
                          exercise?['last'] ?? exercise?['last_time'],
                          exercise?['weight_hint'],
                        )!,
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
                          busy: _swapping,
                          onPressed: _swap,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: PocketGhostButton(
                          label: 'Skip',
                          busy: _skipping,
                          onPressed: _skip,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  PocketPrimaryButton(
                    label: 'Next exercise',
                    busy: _completing,
                    onPressed: () async {
                      if (_completing) return;
                      setState(() => _completing = true);
                      try {
                      if (!_started) _start(target);
                      RestKind? kind;
                      if (sets.isNotEmpty) {
                        kind = await ref
                            .read(workoutSessionProvider.notifier)
                            .completeSet(_setIndex);
                      }
                      if (_setIndex + 1 < holds.length) {
                        if (kind == RestKind.setRest && context.mounted) {
                          await showSetRestPopup(context, ref);
                        }
                        if (!mounted) return;
                        setState(() {
                          _setIndex += 1;
                          _started = false;
                          _left = holds[_setIndex];
                        });
                        _start(holds[_setIndex]);
                        return;
                      }
                      await ref
                          .read(workoutSessionProvider.notifier)
                          .completeCurrentExercise();
                      if (context.mounted) {
                        await leaveFinishedExercise(context, ref);
                      }
                      } finally {
                        if (mounted) setState(() => _completing = false);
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
  List<Widget> _redoSkipped(BuildContext context, WidgetRef ref) {
    final session = ref.watch(workoutSessionProvider).session;
    if (session == null) return const [];
    final skipped = [
      for (final id in session.exerciseIds)
        if (session.outcomes[id] == ExerciseOutcome.skipped) id,
    ];
    if (skipped.isEmpty) return const [];
    return [
      const Text(
        'Skipped today',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: AppColors.navy,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 8),
      for (final id in skipped)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: PocketGhostButton(
            label:
                'Redo · ${ExerciseView.fromMap(session.exercisesById[id] ?? const {}).title}',
            onPressed: () async {
              final err = await ref
                  .read(workoutSessionProvider.notifier)
                  .redoSkipped(id);
              if (!context.mounted) return;
              if (err != null) {
                showPocketNotice(context, err, error: true);
                return;
              }
              context.pop();
            },
          ),
        ),
    ];
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await ref.read(workoutSessionProvider.notifier).pauseRemoteSession();
      } catch (e) {
        if (!mounted) return;
        showPocketNotice(
          context,
          memberFacingError(e, 'Could not pause this workout. Try again.'),
          error: true,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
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
              const SizedBox(height: 16),
              ..._redoSkipped(context, ref),
              const Spacer(),
              PocketPrimaryButton(
                label: 'Resume',
                onPressed: () => context.go('/app/workout'),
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
  String? _machineOverride;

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

  Future<void> _pickCardioMachine() async {
    final items = ref.read(catalogExercisesProvider).value ?? const [];
    final cardio = [
      for (final row in items)
        if ('${row['exercise_type'] ?? row['category'] ?? ''}'
            .toLowerCase()
            .contains('cardio'))
          row,
    ];
    final names = <String>{
      for (final row in cardio) '${row['name'] ?? ''}'.trim(),
      'Outdoor walk / run',
    }.where((s) => s.isNotEmpty).toList();
    if (names.isEmpty) return;
    final picked = await showPocketSelectSheet(
      context: context,
      title: 'Cardio machine',
      selected: _machineOverride ?? '',
      options: [
        for (final name in names) (value: name, label: name),
      ],
    );
    if (picked == null || !mounted) return;
    setState(() => _machineOverride = picked);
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
    ref.watch(catalogExercisesProvider);
    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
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
                      onBack: () => returnToWorkoutList(context),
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
                  Map<String, dynamic>? cardio = session?.currentExercise;
                  if (!_isCardio(cardio)) {
                    cardio = null;
                    for (final id in session?.exerciseIds ?? const <String>[]) {
                      final ex = session?.exercisesById[id];
                      if (_isCardio(ex)) {
                        cardio = ex;
                        break;
                      }
                    }
                  }
                  final view = ExerciseView.fromMap(cardio ?? const {'name': 'Cardio'});
                  final title = _machineOverride ?? view.title;
                  final level =
                      '${ref.watch(memberDashboardProvider).value?.profile['experience_level'] ?? ref.watch(memberDashboardProvider).value?.profile['experience'] ?? ''}'
                          .toLowerCase();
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
                              title,
                              style: const TextStyle(
                                color: AppColors.navy,
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Text(
                        'Brisk walk or easy jog, steady pace.',
                        style: TextStyle(color: AppColors.muted),
                      ),
                      if (level.contains('begin')) ...[
                        const SizedBox(height: 6),
                        const Text(
                          'Start at an easy pace you can keep for 15 minutes.',
                          style: TextStyle(color: AppColors.muted),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton(
                          onPressed: cardio == null
                              ? null
                              : () => context.push('/app/workout-body', extra: cardio),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.orange,
                            side: const BorderSide(color: AppColors.orange),
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                          child: const Text(
                            'How to ›',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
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
              InkWell(
                onTap: _pickCardioMachine,
                child: const Text(
                  'Used another machine or went outside? Change it before you log.',
                  style: TextStyle(
                    color: AppColors.orange,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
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
                  await ref
                      .read(workoutSessionProvider.notifier)
                      .completeCurrentExercise();
                  if (context.mounted) {
                    await leaveFinishedExercise(context, ref);
                  }
                },
              ),
              const SizedBox(height: 8),
              PocketGhostButton(
                label: 'Skip',
                onPressed: () async {
                  try {
                    final finished = await ref
                        .read(workoutSessionProvider.notifier)
                        .skipCurrent(confirmHalf: true);
                    if (!context.mounted) return;
                    if (finished) {
                      context.pushReplacement('/app/workout-summary');
                    } else {
                      await openNextPendingOrSummary(context, ref);
                    }
                  } on ApiFailure catch (e) {
                    if (!context.mounted) return;
                    showPocketNotice(context, e.message, error: true);
                  }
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncIndexFromSession();
    });
    _run();
  }

  void _syncIndexFromSession() {
    final session = ref.read(workoutSessionProvider).session;
    if (session == null) return;
    var seen = 0;
    for (final id in session.exerciseIds) {
      if (!_isPro(session.exercisesById[id])) continue;
      seen += 1;
      if (id == session.currentId) {
        setState(() => _index = seen);
        return;
      }
    }
  }

  String? _currentProId() {
    final session = ref.read(workoutSessionProvider).session;
    if (session == null) return null;
    var seen = 0;
    for (final id in session.exerciseIds) {
      if (!_isPro(session.exercisesById[id])) continue;
      seen += 1;
      if (seen == _index) return id;
    }
    return session.currentId;
  }

  Future<void> _focusProId(String id) async {
    final session = ref.read(workoutSessionProvider).session;
    if (session == null) return;
    final idx = session.exerciseIds.indexOf(id);
    if (idx >= 0) {
      ref.read(workoutSessionProvider.notifier).focusExercise(idx);
    }
  }

  String? _nextPendingProId() {
    final session = ref.read(workoutSessionProvider).session;
    if (session == null) return null;
    for (final id in session.exerciseIds) {
      if (!_isPro(session.exercisesById[id])) continue;
      if (session.outcomes[id] == ExerciseOutcome.pending) return id;
    }
    return null;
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
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PocketNavHeader(
                title: 'Pro Workout',
                onBack: () => returnToWorkoutList(context),
              ),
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
                  return Column(
                    children: [
                      ExerciseDemoPlayer(
                        view: ExerciseView.fromMap(
                          current ?? {'name': _stretchTitle()},
                        ),
                        height: 160,
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton(
                          onPressed: current == null
                              ? null
                              : () => context.push(
                                    '/app/workout-body',
                                    extra: current,
                                  ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.orange,
                            side: const BorderSide(color: AppColors.orange),
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                          child: const Text(
                            'How to ›',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ],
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
                onPressed: () async {
                  final currentId = _currentProId();
                  if (currentId != null) await _focusProId(currentId);
                  await ref
                      .read(workoutSessionProvider.notifier)
                      .completeCurrentExercise();
                  if (!context.mounted) return;
                  final nextId = _nextPendingProId();
                  if (nextId != null) {
                    await _focusProId(nextId);
                    if (!context.mounted) return;
                    setState(() {
                      _index += 1;
                      _phase = 'Left';
                      _left = 30;
                    });
                    _syncIndexFromSession();
                    _run();
                    return;
                  }
                  await leaveFinishedExercise(context, ref);
                },
              ),
              const SizedBox(height: 8),
              PocketGhostButton(
                label: 'Skip',
                onPressed: () async {
                  final currentId = _currentProId();
                  if (currentId != null) await _focusProId(currentId);
                  try {
                    final finished = await ref
                        .read(workoutSessionProvider.notifier)
                        .skipCurrent(confirmHalf: true);
                    if (!context.mounted) return;
                    if (finished) {
                      context.pushReplacement('/app/workout-summary');
                      return;
                    }
                    final nextId = _nextPendingProId();
                    if (nextId != null) {
                      await _focusProId(nextId);
                      if (!context.mounted) return;
                      setState(() {
                        _phase = 'Left';
                        _left = 30;
                      });
                      _syncIndexFromSession();
                      _run();
                      return;
                    }
                    await openNextPendingOrSummary(context, ref);
                  } on ApiFailure catch (e) {
                    if (!context.mounted) return;
                    showPocketNotice(context, e.message, error: true);
                  }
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
      backgroundColor: AppColors.canvasGrey,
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
            onTap: () async {
              try {
                final started = await ref
                    .read(workoutSessionProvider.notifier)
                    .startReturnWorkout(continuePlan: false);
                if (!context.mounted) return;
                if (started != null) {
                  context.go('/app/workout');
                  return;
                }
              } catch (_) {}
              if (context.mounted) context.go('/app/workout');
            },
          ),
          PocketChoiceCard(
            title: 'Continue my plan',
            subtitle: "Start today's workout as planned",
            selected: false,
            onTap: () async {
              try {
                final started = await ref
                    .read(workoutSessionProvider.notifier)
                    .startReturnWorkout(continuePlan: true);
                if (!context.mounted) return;
                if (started != null) {
                  context.go('/app/workout');
                  return;
                }
              } catch (_) {}
              if (context.mounted) context.go('/app/workout');
            },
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

class WorkoutBodyMapScreen extends ConsumerStatefulWidget {
  const WorkoutBodyMapScreen({super.key});

  @override
  ConsumerState<WorkoutBodyMapScreen> createState() =>
      _WorkoutBodyMapScreenState();
}

class _WorkoutBodyMapScreenState extends ConsumerState<WorkoutBodyMapScreen> {
  var _showBack = false;

  @override
  Widget build(BuildContext context) {
    final extra = GoRouterState.of(context).extra;
    final exercise = extra is Map ? Map<String, dynamic>.from(extra) : null;
    final title = exercise == null ? 'Exercise' : ExerciseView.fromMap(exercise).title;
    final view = exercise == null ? null : ExerciseView.fromMap(exercise);
    final muscle = view?.muscle ?? view?.block;
    final howTo = _exerciseHowTo(exercise);
    final chips = _guideChips(exercise, view, muscle);
    final mistakes = _mistakeRows(
      _exerciseText(exercise, const ['common_mistakes']),
    );
    final liveFigure =
        '${exercise?['figure_url'] ?? ''}'.trim().startsWith('http');
    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 0),
              child: Row(
                children: [
                  PocketSquareButton(
                    icon: Icons.chevron_left,
                    onTap: () => pocketBack(
                      context,
                      fallback: ref.read(workoutSessionProvider).session == null
                          ? '/app/workout'
                          : '/app/workout-log',
                    ),
                    semanticLabel: 'Back',
                  ),
                  const Expanded(
                    child: Column(
                      children: [
                        Text(
                          'Exercise Guide',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.navy,
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                          ),
                        ),
                        Text(
                          'How to do it & muscles worked',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 40,
                    child: FavouriteHeart(exercise: exercise, boxed: true),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                children: [
                  PocketHeroCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Stack(
                          children: [
                            if (exercise != null)
                              ExerciseDemoPlayer(
                                view: ExerciseView.fromMap(exercise),
                                height: 160,
                              )
                            else
                              const Text(
                                'Open an exercise to see its muscles and demo.',
                                style: TextStyle(color: AppColors.whiteMuted),
                              ),
                            Positioned(
                              left: 8,
                              top: 8,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xCC111827),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Text(
                                  'Demo preview',
                                  style: TextStyle(
                                    color: AppColors.onNavy,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          title,
                          style: const TextStyle(
                            color: AppColors.onNavy,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (chips.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (var i = 0; i < chips.length; i++)
                                i == 0
                                    ? PocketHeroPill(label: chips[i])
                                    : PocketHeroPill(muted: true, label: chips[i]),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  PocketSurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Muscles Worked',
                                style: TextStyle(
                                  color: AppColors.navy,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                            if (!liveFigure)
                              _GuideSideToggle(
                                showBack: _showBack,
                                onChanged: (back) =>
                                    setState(() => _showBack = back),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ..._muscleWorkedBars(exercise, muscle),
                        const SizedBox(height: 8),
                        _guideFigure(exercise),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  PocketSurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'How to do it',
                          style: TextStyle(
                            color: AppColors.navy,
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                          ),
                        ),
                        const SizedBox(height: 10),
                        for (var i = 0; i < _howToSteps(howTo).length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 22,
                                  height: 22,
                                  alignment: Alignment.center,
                                  decoration: const BoxDecoration(
                                    color: AppColors.peach,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Text(
                                    '${i + 1}',
                                    style: const TextStyle(
                                      color: AppColors.orange,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _howToSteps(howTo)[i],
                                    style: const TextStyle(
                                      color: AppColors.navy,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (_exerciseText(exercise, const ['breathing']) != null ||
                      _exerciseText(exercise, const ['safety']) != null) ...[
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_exerciseText(exercise, const ['breathing']) != null)
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEAF3FF),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFFB7D4F8)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Breathing',
                                    style: TextStyle(
                                      color: Color(0xFF3B82F6),
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    _exerciseText(exercise, const ['breathing'])!,
                                    style: const TextStyle(
                                      color: Color(0xFF3B82F6),
                                      height: 1.35,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (_exerciseText(exercise, const ['breathing']) != null &&
                            _exerciseText(exercise, const ['safety']) != null)
                          const SizedBox(width: 8),
                        if (_exerciseText(exercise, const ['safety']) != null)
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF6D8),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFFF0D48A)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Safety',
                                    style: TextStyle(
                                      color: AppColors.orange,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    _exerciseText(exercise, const ['safety'])!,
                                    style: const TextStyle(
                                      color: AppColors.orange,
                                      height: 1.35,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (mistakes.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFEEEE),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFF5C2C0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Avoid Common Mistakes',
                            style: TextStyle(
                              color: Color(0xFFB42318),
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (final row in mistakes)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    '×',
                                    style: TextStyle(
                                      color: Color(0xFFB42318),
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      row,
                                      style: const TextStyle(
                                        color: AppColors.navy,
                                        height: 1.4,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              decoration: const BoxDecoration(
                color: AppColors.card,
                border: Border(top: BorderSide(color: AppColors.cardLine)),
              ),
              child: PocketPrimaryButton(
                label: 'Back to exercise',
                onPressed: () =>
                    pocketBack(context, fallback: '/app/workout-log'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _guideFigure(Map<String, dynamic>? exercise) {
    final figure = '${exercise?['figure_url'] ?? ''}'.trim();
    if (figure.startsWith('http')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: PocketNetworkImage(
          url: figure,
          size: 220,
        ),
      );
    }
    return _figure(_showBack ? 'Back' : 'Front', back: _showBack);
  }

  List<String> _muscleNames(Map<String, dynamic>? exercise, String key) {
    final raw = exercise?[key];
    if (raw is! List) return const [];
    return [
      for (final row in raw) '$row'.trim().replaceAll('_', ' '),
    ].where((s) => s.isNotEmpty).toList();
  }

  List<Widget> _muscleWorkedBars(
    Map<String, dynamic>? exercise,
    String? fallback,
  ) {
    final rows = <(String, String, double, Color)>[
      for (final name in _muscleNames(exercise, 'primary_muscles'))
        (name, 'Primary', 0.60, const Color(0xFFF07167)),
      for (final name in _muscleNames(exercise, 'secondary_muscles'))
        (name, 'Secondary', 0.30, const Color(0xFF8B7CF6)),
      for (final name in _muscleNames(exercise, 'third_muscles'))
        (name, 'Support', 0.10, const Color(0xFF4BA3E3)),
    ];
    if (rows.isEmpty && fallback != null && fallback.trim().isNotEmpty) {
      rows.add((fallback.trim(), 'Primary', 0.60, const Color(0xFFF07167)));
    }
    if (rows.isEmpty) {
      return const [
        Text(
          'Muscle details appear when this exercise has them.',
          style: TextStyle(color: AppColors.muted, height: 1.35),
        ),
      ];
    }
    return [
      for (final row in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration:
                        BoxDecoration(color: row.$4, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: row.$1,
                            style: const TextStyle(
                              color: AppColors.navy,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          TextSpan(
                            text: ' ${row.$2}',
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Text(
                    '${(row.$3 * 100).round()}%',
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: row.$3,
                  minHeight: 8,
                  color: row.$4,
                  backgroundColor: AppColors.border,
                ),
              ),
            ],
          ),
        ),
    ];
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

List<String> _guideChips(
  Map<String, dynamic>? exercise,
  ExerciseView? view,
  String? muscle,
) {
  final chips = <String>[];
  void add(String? raw) {
    final label = (raw ?? '').trim().replaceAll('_', ' ');
    if (label.isEmpty) return;
    final pretty = label[0].toUpperCase() + label.substring(1);
    if (chips.any((chip) => chip.toLowerCase() == pretty.toLowerCase())) {
      return;
    }
    chips.add(pretty);
  }

  add(muscle);
  add(view?.block);
  add(_exerciseText(exercise, const [
    'equipment',
    'equipment_name',
    'equipment_needed',
  ]));
  add(_exerciseText(exercise, const ['difficulty', 'level', 'experience']));
  return chips;
}

List<String> _mistakeRows(String? raw) {
  final text = (raw ?? '').trim();
  if (text.isEmpty) return const [];
  final lines = text
      .split(RegExp(r'[\n\r•;]+'))
      .map((s) => s.replaceFirst(RegExp(r'^[\d\.\)\-\×xX]+\s*'), '').trim())
      .where((s) => s.isNotEmpty)
      .toList();
  if (lines.length > 1) return lines;
  final sentences = text
      .split(RegExp(r'(?<=[.!?])\s+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  return sentences.isEmpty ? [text] : sentences;
}

class _GuideSideToggle extends StatelessWidget {
  const _GuideSideToggle({
    required this.showBack,
    required this.onChanged,
  });

  final bool showBack;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.canvasGrey,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        children: [
          _GuideSideChip(
            label: 'Front',
            selected: !showBack,
            onTap: () => onChanged(false),
          ),
          _GuideSideChip(
            label: 'Back',
            selected: showBack,
            onTap: () => onChanged(true),
          ),
        ],
      ),
    );
  }
}

class _GuideSideChip extends StatelessWidget {
  const _GuideSideChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(99),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? AppColors.card : AppColors.transparent,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? AppColors.orange : AppColors.muted,
            fontWeight: FontWeight.w800,
            fontSize: 12,
          ),
        ),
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
