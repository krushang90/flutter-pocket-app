import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception_mapper.dart';
import '../../../core/network/member_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/async_body.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_notice.dart';
import '../../home/data/pocket_member_repository.dart';
import '../../home/presentation/member_data_controller.dart';
import '../../plan_setup/data/final9_prefs_store.dart';
import '../domain/active_session.dart';
import '../domain/exercise_view.dart';
import 'exercise_thumb.dart';
import 'favourite_actions.dart';
import 'start_workout_flow.dart';
import 'workout_nav.dart';
import 'workout_session_controller.dart';

class WorkoutScreen extends ConsumerStatefulWidget {
  const WorkoutScreen({super.key});

  @override
  ConsumerState<WorkoutScreen> createState() => _WorkoutScreenState();
}

class _WorkoutScreenState extends ConsumerState<WorkoutScreen> {
  var _starting = false;
  List<Map<String, dynamic>> _gymClasses = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await ref.read(workoutSessionProvider.notifier).bootstrap();
      } on ApiFailure catch (e) {
        if (!mounted) return;
        showPocketNotice(
          context,
          memberFacingError(e, 'Could not load today\'s workout. Try again.'),
          error: true,
        );
      } catch (_) {}
      try {
        await ref.read(memberDashboardProvider.notifier).refreshIfStale();
      } catch (_) {}
      try {
        final linked = await ref.read(memberApiProvider).fetchPartnerGym();
        final activities = linked['activities'];
        final today = DateTime.now().weekday;
        if (!mounted) return;
        setState(() {
          _gymClasses = activities is List
              ? activities
                  .whereType<Map>()
                  .map((row) => Map<String, dynamic>.from(row))
                  .where((row) => int.tryParse('${row['weekday'] ?? ''}') == today)
                  .toList()
              : const [];
        });
      } catch (_) {}
    });
  }

  Future<void> _start(List<Map<String, dynamic>> exercises) async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      await runMemberStartWorkout(
        ref: ref,
        context: context,
        exercises: exercises,
      );
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final loading = ref.watch(
      memberDashboardProvider.select(
        (a) => a.isLoading && a.value?.exercises == null,
      ),
    );
    final error = ref.watch(
      memberDashboardProvider.select(
        (a) => a.hasError && a.value?.exercises == null ? a.error : null,
      ),
    );
    final dashboard = ref.watch(memberDashboardProvider).value;
    final exercises = dashboard?.exercises;
    final prefs = ref.watch(final9PrefsProvider).prefs;
    final todayIdx = dashboard?.todayDayIndex ?? DateTime.now().weekday - 1;
    final day = dashboard != null &&
            todayIdx >= 0 &&
            todayIdx < dashboard.planDays.length
        ? dashboard.planDays[todayIdx]
        : null;
    final visible = filterExercisesByBlockPrefs(
      exercises ?? const <Map<String, dynamic>>[],
      prefs,
    );
    final hasPlan = dashboard?.hasActivePlan == true;
    final isRest = dashboard?.isRestDay == true ||
        (hasPlan && planDayIsRest(day) && visible.isEmpty);
    final restLocked = isRest && dashboard?.canStartWorkout != true;
    final hold = dashboard?.today['medical_hold'] == true;
    final membershipEnded = dashboard?.today['membership_ended'] == true ||
        dashboard?.profile['membership_ended'] == true;
    final empty = restLocked ||
        hold ||
        membershipEnded ||
        exercises == null ||
        visible.isEmpty;
    final profileRoot = dashboard?.profile ?? {};
    final nestedProfile = profileRoot['member'] ?? profileRoot['profile'] ?? profileRoot;
    final placeMap = nestedProfile is Map ? nestedProfile : profileRoot;
    final place =
        '${placeMap['training_place'] ?? placeMap['train_place'] ?? placeMap['trainPlace'] ?? 'gym'}';
    final planKind = '${dashboard?.activePlan['plan_kind'] ?? ''}'.toLowerCase();
    final planArea = '${dashboard?.activePlan['area'] ?? ''}'.toLowerCase();
    final section4 = planKind == 'section4' ||
        planArea == 'without_equipment' ||
        prefs.planType == 'without_equipment' ||
        place == 'none';
    final groups = _groups(visible, section4: section4);
    final session = dashboard?.todaySession;
    final sessionStatus = '${session?['status'] ?? ''}'.toLowerCase();
    final finishedToday = session != null &&
        sessionStatus == 'completed' &&
        dashboard?.canStartWorkout != true;
    final active = ref.watch(workoutSessionProvider).session;
    final inSession = active != null && !finishedToday;
    final doneCount = visible
        .where((raw) => '${raw['outcome'] ?? ''}'.toLowerCase() == 'done')
        .length;
    final sessionDay = int.tryParse(
          '${session?['plan_day_index'] ?? session?['day_index'] ?? ''}',
        ) ??
        planDayNumber(day, fallbackIndex: todayIdx);
    final nextDay = int.tryParse('${dashboard?.today['next_workout_day_index'] ?? ''}');

    final contentMap = dashboard?.content ?? const {};
    final emptyTitle = membershipEnded
        ? 'Plan ended'
        : hold
        ? contentCopy(
            contentMap,
            'medical.title',
            'Check with your doctor first',
          )
        : !hasPlan
            ? contentCopy(contentMap, 'no_plan.title', 'No active plan')
            : isRest
                ? contentCopy(contentMap, 'rest.title', 'Rest day')
                : 'No exercises today';
    final expires =
        '${dashboard?.today['membership_expires_at'] ?? dashboard?.profile['membership_expires_at'] ?? ''}'
            .trim();
    final emptySubtitle = membershipEnded
        ? 'Your plan ended on ${expires.isEmpty ? 'the expiry date' : expires}. Renew to start today\'s workout.'
        : hold
        ? contentCopy(
            contentMap,
            'plan.error.heart_consent',
            contentCopy(
              contentMap,
              'medical.consent',
              'Please check with your doctor before exercising.',
            ),
          )
        : !hasPlan
            ? contentCopy(
                contentMap,
                'no_plan.body',
                'Generate a plan in Plan Setup, then come back to start your workout.',
              )
            : isRest
                ? contentCopy(
                    contentMap,
                    'rest.body',
                    'Today is a rest day in your plan. Come back on a workout day.',
                  )
                : 'Your plan has no exercises for this day. Open Plan Setup to regenerate.';

    return PopScope(
      canPop: !inSession,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || !inSession) return;
        showWorkoutExitSheet(context, ref);
      },
      child: Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: AsyncBody(
          loading: loading,
          error: error,
          onRetry: () => ref.read(memberDashboardProvider.notifier).refresh(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              const Text(
                "Today's workout",
                style: TextStyle(
                  color: AppColors.navy,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              _WeekStrip(
                weekDays: dashboard?.weekDays ?? const [],
                planDays: dashboard?.planDays ?? const [],
              ),
              if (finishedToday) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  decoration: BoxDecoration(
                    color: AppColors.peach,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Text(
                    nextDay == null
                        ? "Today's workout finished ✓ · Day $sessionDay · $doneCount of ${visible.length} exercises done."
                        : "Today's workout finished ✓ · Day $sessionDay · $doneCount of ${visible.length} exercises done. Your next workout is Day $nextDay.",
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                    ),
                  ),
                ),
              ] else ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                  decoration: BoxDecoration(
                    color: AppColors.navy,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        empty
                            ? emptyTitle
                            : 'DAY ${planDayNumber(day, fallbackIndex: todayIdx)}',
                        style: const TextStyle(
                          color: AppColors.orange,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        empty ? emptyTitle : planDayFocus(day),
                        style: const TextStyle(
                          color: AppColors.onNavy,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        empty
                            ? emptySubtitle
                            : todayWorkoutSubtitle(
                                minutes: livePlanMinutes(
                                  dashboard?.activePlan,
                                  prefs.sessionMinutes,
                                ),
                                exercises: visible,
                                cardioEnabled: prefs.cardioEnabled,
                                proWorkoutEnabled: prefs.proWorkoutEnabled,
                                plan: dashboard?.activePlan,
                                profile: dashboard?.profile,
                              ),
                        style: const TextStyle(
                          color: AppColors.whiteMuted,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (!finishedToday && _gymClasses.isNotEmpty) ...[
                const SizedBox(height: 12),
                for (final cls in _gymClasses)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '${cls['name'] ?? 'Class'} · ${cls['start_time'] ?? ''}',
                      style: const TextStyle(color: AppColors.muted, height: 1.35),
                    ),
                  ),
              ],
              if (!finishedToday &&
                  '${dashboard?.activePlan['message'] ?? ''}'.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  '${dashboard!.activePlan['message']}'.trim(),
                  style: const TextStyle(color: AppColors.muted, height: 1.35),
                ),
              ],
              if (!finishedToday) ...[
                const SizedBox(height: 14),
                if (membershipEnded)
                  PocketPrimaryButton(
                    label: 'Renew',
                    onPressed: () => context.push('/app/plan-ended'),
                  )
                else if (empty && !hasPlan)
                  PocketPrimaryButton(
                    label: 'Generate plan',
                    onPressed: () => context.go('/app/plan-setup'),
                  )
                else if (inSession)
                  PocketPrimaryButton(
                    label: 'Exit workout',
                    onPressed: () => showWorkoutExitSheet(context, ref),
                  )
                else
                  PocketPrimaryButton(
                    label: 'Start workout',
                    busy: _starting,
                    onPressed: empty || _starting ? null : () => _start(visible),
                  ),
                if (!empty) ...[
                  const SizedBox(height: 8),
                  Text(
                    inSession
                        ? 'Tap a remaining exercise to log it.'
                        : 'Tap an exercise to see how to do it.',
                    style: const TextStyle(color: AppColors.muted, height: 1.35),
                  ),
                ],
              ],
              const SizedBox(height: 18),
              if (finishedToday)
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < visible.length; i++) ...[
                        if (i > 0) const Divider(height: 1, color: AppColors.border),
                        InkWell(
                          onTap: () => context.push(
                            '/app/workout-body',
                            extra: visible[i],
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            child: _FinishedExerciseRow(raw: visible[i]),
                          ),
                        ),
                      ],
                    ],
                  ),
                )
              else if (inSession)
                _SessionExerciseList(session: active)
              else
                ..._exerciseGroups(context, groups),
              if (finishedToday) ...[
                const SizedBox(height: 12),
                const Text(
                  'Plan Setup changes made now start from your next workout day.',
                  style: TextStyle(color: AppColors.muted, height: 1.35),
                ),
              ],
              if (dashboard?.welcomeBack == true)
                GestureDetector(
                  onTap: () => context.push('/app/workout-welcome'),
                  child: const Text.rich(
                    TextSpan(
                      style: TextStyle(color: AppColors.muted, fontSize: 12),
                      children: [
                        TextSpan(text: 'Back after 10+ days? '),
                        TextSpan(
                          text: 'welcome back',
                          style: TextStyle(
                            color: AppColors.orange,
                            fontWeight: FontWeight.w700,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
    );
  }
}

List<Widget> _exerciseGroups(
  BuildContext context,
  List<(String, List<Map<String, dynamic>>)> groups,
) {
  var number = 0;
  final numbered = <(String, List<(int, Map<String, dynamic>)>)>[
    for (final group in groups)
      (
        group.$1,
        [
          for (final raw in group.$2) (++number, raw),
        ],
      ),
  ];
  return [
    for (final group in numbered) ...[
      Text(
        group.$1,
        style: const TextStyle(
          color: AppColors.muted,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
        ),
      ),
      const SizedBox(height: 8),
      Container(
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          children: [
            for (var i = 0; i < group.$2.length; i++) ...[
              if (i > 0) const Divider(height: 1, color: AppColors.border),
              Builder(
                builder: (context) {
                  final rowNumber = group.$2[i].$1;
                  final raw = group.$2[i].$2;
                  final view = ExerciseView.fromMap(raw);
                  return InkWell(
                    onTap: () => context.push('/app/workout-body', extra: raw),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 22,
                            child: Text(
                              '$rowNumber',
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          ExerciseThumb(view: view, size: 52),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              view.title,
                              style: const TextStyle(
                                color: AppColors.navy,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          FavouriteHeart(exercise: raw),
                          const SizedBox(width: 8),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 88),
                            child: Text(
                              view.detailsLine,
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right,
                            color: AppColors.muted,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
    ],
  ];
}

class _WeekStrip extends StatelessWidget {
  const _WeekStrip({required this.weekDays, required this.planDays});

  final List<Map<String, dynamic>> weekDays;
  final List<Map<String, dynamic>> planDays;

  static const _labels = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final monday = today.subtract(Duration(days: today.weekday - 1));
    return Row(
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Builder(
              builder: (context) {
                final date = monday.add(Duration(days: i));
                final iso =
                    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
                Map<String, dynamic>? hit;
                for (final row in weekDays) {
                  if ('${row['date']}'.startsWith(iso) ||
                      int.tryParse('${row['weekday'] ?? ''}') == i + 1) {
                    hit = row;
                    break;
                  }
                }
                final isToday = date.year == today.year &&
                    date.month == today.month &&
                    date.day == today.day;
                final status = '${hit?['status'] ?? ''}';
                final marked = status == 'workout' || status == 'partly';
                final weekday = i + 1;
                final planIdx = planDays.indexWhere((day) {
                  final idx = day['day_index'];
                  final n = idx is num ? idx.toInt() : int.tryParse('$idx');
                  return n == weekday;
                });
                return InkWell(
                  onTap: () {
                    if (planIdx >= 0) {
                      context.push(
                        '/app/day-detail',
                        extra: <String, dynamic>{'planListIndex': planIdx},
                      );
                      return;
                    }
                    context.push('/app/day-detail', extra: date.day);
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: isToday ? AppColors.orange : AppColors.card,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: [
                        Text(
                          _labels[i],
                          style: TextStyle(
                            color: isToday ? AppColors.onOrange : AppColors.muted,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${date.day}',
                          style: TextStyle(
                            color: isToday ? AppColors.onOrange : AppColors.navy,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: marked
                                ? (isToday ? AppColors.onOrange : AppColors.orange)
                                : (isToday ? AppColors.peach : AppColors.border),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _SessionExerciseList extends ConsumerWidget {
  const _SessionExerciseList({required this.session});

  final ActiveSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          for (var i = 0; i < session.exerciseIds.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.border),
            Builder(
              builder: (context) {
                final id = session.exerciseIds[i];
                final raw = session.exercisesById[id] ?? const <String, dynamic>{};
                final view = ExerciseView.fromMap(raw);
                final outcome =
                    session.outcomes[id] ?? ExerciseOutcome.pending;
                return InkWell(
                  onTap: () => openRemainingSessionExercise(
                    ref: ref,
                    context: context,
                    index: i,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 22,
                          child: Text(
                            '${i + 1}',
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        ExerciseThumb(view: view, size: 52),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            view.title,
                            style: const TextStyle(
                              color: AppColors.navy,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        FavouriteHeart(exercise: raw),
                        const SizedBox(width: 8),
                        Text(
                          exerciseOutcomeLabel(outcome),
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right,
                          color: AppColors.muted,
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _FinishedExerciseRow extends StatelessWidget {
  const _FinishedExerciseRow({required this.raw});

  final Map<String, dynamic> raw;

  @override
  Widget build(BuildContext context) {
    final view = ExerciseView.fromMap(raw);
    final outcome = '${raw['outcome'] ?? ''}'.toLowerCase();
    final skipped = outcome == 'skipped' || outcome == 'not_done_closed';
    return Row(
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: skipped ? AppColors.transparent : AppColors.orange,
            shape: BoxShape.circle,
            border: Border.all(
              color: skipped ? AppColors.border : AppColors.orange,
            ),
          ),
          child: Icon(
            skipped ? Icons.remove : Icons.check,
            size: 14,
            color: skipped ? AppColors.muted : AppColors.onOrange,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            view.title,
            style: const TextStyle(
              color: AppColors.navy,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        FavouriteHeart(exercise: raw),
        const SizedBox(width: 8),
        Text(
          skipped
              ? (outcome == 'not_done_closed' ? 'Not done' : 'Skipped')
              : 'Done',
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 12,
          ),
        ),
        const Icon(
          Icons.chevron_right,
          color: AppColors.muted,
          size: 20,
        ),
      ],
    );
  }
}

List<(String, List<Map<String, dynamic>>)> _groups(
  List<Map<String, dynamic>> exercises, {
  bool section4 = false,
}) {
  final equipment = <Map<String, dynamic>>[];
  final core = <Map<String, dynamic>>[];
  final floor = <Map<String, dynamic>>[];
  final cardio = <Map<String, dynamic>>[];
  final pro = <Map<String, dynamic>>[];
  for (final raw in exercises) {
    final cat =
        '${raw['block'] ?? raw['plan_block'] ?? raw['category'] ?? ''}'
            .toLowerCase();
    final title = ExerciseView.fromMap(raw).title.toLowerCase();
    if (cat.contains('cardio') || title.contains('treadmill')) {
      cardio.add(raw);
    } else if (cat.contains('pro') ||
        cat.contains('mobility') ||
        title.contains('stretch')) {
      pro.add(raw);
    } else if (cat.contains('floor') ||
        title.contains('skater') ||
        title.contains('mountain climber') ||
        title.contains('jumping jack')) {
      floor.add(raw);
    } else if (cat.contains('equipment')) {
      equipment.add(raw);
    } else if (cat.contains('core') ||
        cat.contains('abs') ||
        title.contains('plank') ||
        title.contains('crunch') ||
        title.contains('back extension')) {
      core.add(raw);
    } else if (section4) {
      core.add(raw);
    } else {
      equipment.add(raw);
    }
  }
  // Section 4 / no strength: Cardio → Core → Floor → Pro.
  if (section4) {
    return [
      if (cardio.isNotEmpty) ('CARDIO', cardio),
      if (core.isNotEmpty) ('CORE', core),
      if (floor.isNotEmpty) ('FLOOR WORK', floor),
      if (pro.isNotEmpty) ('PRO WORKOUT', pro),
    ];
  }
  // Equipped: Equipment → Core → Cardio → Pro. Floor only if Nest sent it.
  return [
    if (equipment.isNotEmpty) ('EQUIPMENT', equipment),
    if (core.isNotEmpty) ('CORE', core),
    if (floor.isNotEmpty) ('FLOOR WORK', floor),
    if (cardio.isNotEmpty) ('CARDIO', cardio),
    if (pro.isNotEmpty) ('PRO WORKOUT', pro),
  ];
}
