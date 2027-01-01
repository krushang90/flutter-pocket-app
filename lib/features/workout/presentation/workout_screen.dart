import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception_mapper.dart';
import '../../../core/network/member_api.dart';
import '../../../core/profile/member_profile.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/async_body.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_notice.dart';
import '../../home/data/pocket_member_repository.dart';
import '../../home/domain/plan_calendar.dart';
import '../../home/presentation/member_data_controller.dart';
import '../../plan_setup/data/final9_prefs_store.dart';
import '../domain/active_session.dart';
import '../domain/exercise_timer.dart';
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
  String? _filterKey;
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
    final beforePlan = hasPlan && dashboard?.isBeforePlan == true;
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
    final session = dashboard?.todaySession;
    final sessionStatus = '${session?['status'] ?? ''}'.toLowerCase();
    final finishedToday = session != null &&
        sessionStatus == 'completed' &&
        dashboard?.canStartWorkout != true;
    final active = ref.watch(workoutSessionProvider).session;
    final inSession = active != null && !finishedToday;
    final sessionExercises = inSession
        ? [
            for (final id in active.exerciseIds)
              active.exercisesById[id] ?? const <String, dynamic>{},
          ]
        : const <Map<String, dynamic>>[];
    final listSource = finishedToday
        ? visible
        : inSession
            ? sessionExercises
            : visible;
    final listGroups = _groups(listSource, section4: section4);
    final filterKey = listGroups.any((group) => group.$1 == _filterKey)
        ? _filterKey
        : null;
    final shown = _filteredExercises(listGroups, filterKey);
    final doneCount = visible
        .where((raw) => '${raw['outcome'] ?? ''}'.toLowerCase() == 'done')
        .length;
    final sessionDay = int.tryParse(
          '${session?['plan_day_index'] ?? session?['day_index'] ?? ''}',
        ) ??
        planDayNumber(day, fallbackIndex: todayIdx);
    final nextDay = int.tryParse('${dashboard?.today['next_workout_day_index'] ?? ''}');
    final minutes = livePlanMinutes(
      dashboard?.activePlan,
      prefs.sessionMinutes,
    );
    final kcalTotal = _listedKcal(visible);
    final muscleLine = _muscleSubtitle(day, visible);
    final equipmentNames = _liveEquipmentNames(
      dashboard?.profile,
      dashboard?.today,
      dashboard?.activePlan,
    );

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
            : beforePlan
                ? 'Before your plan'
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
            : beforePlan
                ? planStartsLine(dashboard?.startsOn)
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
          child: Column(
            children: [
              Expanded(
                child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            children: [
              Text(
                _workoutDateLine(),
                style: const TextStyle(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 4),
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
                dashboard: dashboard,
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
                PocketHeroCard(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                PocketHeroPill(
                                  label: empty
                                      ? emptyTitle.toUpperCase()
                                      : 'DAY ${planDayNumber(day, fallbackIndex: todayIdx)} OF ${_workoutDayTotal(dashboard?.planDays ?? const [])} · ${memberLevelLabel(dashboard?.profile).toUpperCase()}',
                                ),
                                const SizedBox(height: 8),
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
                                      : (muscleLine.isNotEmpty
                                          ? muscleLine
                                          : todayWorkoutSubtitle(
                                              minutes: minutes,
                                              exercises: visible,
                                              cardioEnabled: prefs.cardioEnabled,
                                              proWorkoutEnabled: prefs.proWorkoutEnabled,
                                              plan: dashboard?.activePlan,
                                              profile: dashboard?.profile,
                                            )),
                                  style: const TextStyle(
                                    color: AppColors.whiteMuted,
                                    height: 1.35,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!empty)
                            PocketMinutesRing(minutes: minutes),
                        ],
                      ),
                      if (!empty) ...[
                        const SizedBox(height: 14),
                        const Divider(color: Color(0x33FFFFFF), height: 1),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            _HeroStat(label: 'Exercises', value: '${visible.length}'),
                            _HeroStat(label: 'Total Sets', value: '${_totalSets(visible)}'),
                            _HeroStat(
                              label: kcalTotal == null ? 'Minutes' : 'Est. kcal',
                              value: kcalTotal == null
                                  ? '$minutes'
                                  : '~$kcalTotal',
                              valueColor: kcalTotal == null
                                  ? AppColors.onNavy
                                  : AppColors.orange,
                            ),
                          ],
                        ),
                        if (equipmentNames.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final name in equipmentNames)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0x22FFFFFF),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    name,
                                    style: const TextStyle(
                                      color: AppColors.onNavy,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ],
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
              if (!empty && listGroups.isNotEmpty) ...[
                const SizedBox(height: 14),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (var i = 0; i < listGroups.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        _FilterChip(
                          label: _chipLabel(listGroups[i].$1, listGroups[i].$2),
                          selected: filterKey == listGroups[i].$1,
                          onTap: () {
                            setState(() {
                              _filterKey = filterKey == listGroups[i].$1
                                  ? null
                                  : listGroups[i].$1;
                            });
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              if (finishedToday)
                Column(
                  children: [
                    for (final raw in shown)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Material(
                          color: AppColors.card,
                          borderRadius: BorderRadius.circular(18),
                          child: InkWell(
                            onTap: () => context.push(
                              '/app/workout-body',
                              extra: raw,
                            ),
                            borderRadius: BorderRadius.circular(18),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              child: _FinishedExerciseRow(raw: raw),
                            ),
                          ),
                        ),
                      ),
                  ],
                )
              else if (inSession)
                _SessionExerciseList(
                  session: active,
                  exercises: shown,
                )
              else
                Column(
                  children: [
                    for (final raw in shown)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _WorkoutExerciseCard(
                          raw: raw,
                          onTap: () =>
                              context.push('/app/workout-body', extra: raw),
                        ),
                      ),
                  ],
                ),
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
              if (!finishedToday)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Column(
                    children: [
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
                        _StartWorkoutBar(
                          minutes: minutes,
                          busy: _starting,
                          onPressed: empty || _starting
                              ? null
                              : () => _start(visible),
                        ),
                      if (!empty) ...[
                        const SizedBox(height: 8),
                        Text(
                          inSession
                              ? 'Tap a remaining exercise to log it.'
                              : 'Tap an exercise to see how to do it.',
                          style: const TextStyle(
                            color: AppColors.muted,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ],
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

class _WorkoutExerciseCard extends StatelessWidget {
  const _WorkoutExerciseCard({
    required this.raw,
    required this.onTap,
    this.trailing,
  });

  final Map<String, dynamic> raw;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final view = ExerciseView.fromMap(raw);
    final muscle = _prettyMuscle((view.muscle ?? view.block ?? '').trim());
    final rest = restSecondsForExercise(raw);
    final details = view.detailsLine.contains('min')
        ? view.detailsLine
        : '${view.detailsLine.replaceAll(' x ', ' × ')} · ${rest}s';
    final tint = _muscleTint(muscle);
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.cardLine),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
          child: Row(
            children: [
              ExerciseThumb(view: view, size: 52, tint: tint.$2),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      view.title,
                      style: const TextStyle(
                        color: AppColors.navy,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (muscle.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: tint.$2,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              muscle,
                              style: TextStyle(
                                color: tint.$1,
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        Text(
                          details,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              FavouriteHeart(exercise: raw, boxed: true),
              if (trailing != null) ...[
                const SizedBox(width: 6),
                trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({
    required this.label,
    required this.value,
    this.valueColor = AppColors.onNavy,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              color: valueColor,
              fontWeight: FontWeight.w800,
              fontSize: 18,
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.whiteMuted,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.navy : AppColors.card,
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? AppColors.onNavy : AppColors.navy,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}

class _StartWorkoutBar extends StatelessWidget {
  const _StartWorkoutBar({
    required this.minutes,
    required this.busy,
    required this.onPressed,
  });

  final int minutes;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return PocketGradientButton(
      height: 64,
      radius: 18,
      busy: busy,
      onPressed: onPressed,
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Start workout',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                Text(
                  '~$minutes min',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0x33FFFFFF),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.play_arrow, color: AppColors.onOrange),
          ),
        ],
      ),
    );
  }
}

String _workoutDateLine() {
  const days = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
  const months = [
    'JAN',
    'FEB',
    'MAR',
    'APR',
    'MAY',
    'JUN',
    'JUL',
    'AUG',
    'SEP',
    'OCT',
    'NOV',
    'DEC',
  ];
  final now = DateTime.now();
  return '${days[now.weekday - 1]}, ${months[now.month - 1]} ${now.day}';
}

int _workoutDayTotal(List<Map<String, dynamic>> planDays) {
  var n = 0;
  for (final day in planDays) {
    if (!planDayIsRest(day)) n++;
  }
  return n == 0 ? (planDays.isEmpty ? 1 : planDays.length) : n;
}

int _totalSets(List<Map<String, dynamic>> exercises) {
  var n = 0;
  for (final raw in exercises) {
    final sets = raw['sets'] ?? raw['plan_sets'] ?? 3;
    n += sets is num ? sets.toInt() : int.tryParse('$sets') ?? 3;
  }
  return n;
}

int? _listedKcal(List<Map<String, dynamic>> exercises) {
  var total = 0;
  var found = false;
  for (final raw in exercises) {
    final n = raw['kcal'] ?? raw['calories'] ?? raw['cal'];
    final parsed = n is num ? n.round() : int.tryParse('$n');
    if (parsed == null || parsed <= 0) continue;
    found = true;
    total += parsed;
  }
  return found ? total : null;
}

String _muscleSubtitle(
  Map<String, dynamic>? day,
  List<Map<String, dynamic>> exercises,
) {
  final names = <String>[];
  void add(String raw) {
    final pretty = _prettyMuscle(raw);
    if (pretty.isEmpty || names.contains(pretty)) return;
    names.add(pretty);
  }

  final rawMuscles = day?['workout_plan_day_muscles'] ?? day?['muscles'];
  if (rawMuscles is List) {
    for (final row in rawMuscles) {
      if (row is Map) {
        add('${row['muscle_code'] ?? row['code'] ?? row['name'] ?? ''}');
      } else {
        add('$row');
      }
    }
  }
  if (names.isEmpty && day?['muscle_codes'] is List) {
    for (final row in day!['muscle_codes'] as List) {
      add('$row');
    }
  }
  if (names.isEmpty) {
    for (final raw in exercises) {
      add(ExerciseView.fromMap(raw).muscle ?? '');
    }
  }
  return names.join(' · ');
}

List<String> _liveEquipmentNames(
  Map<String, dynamic>? profile,
  Map<String, dynamic>? today,
  Map<String, dynamic>? plan,
) {
  final names = <String>[];
  void take(Object? raw) {
    if (raw is! List) return;
    for (final row in raw) {
      final name = row is Map
          ? '${row['name'] ?? row['label'] ?? row['title'] ?? ''}'.trim()
          : '$row'.trim();
      if (name.isEmpty || names.contains(name)) continue;
      names.add(name);
    }
  }

  final nested = profile?['member'] ?? profile?['profile'] ?? profile;
  if (nested is Map) {
    take(nested['equipment']);
    take(nested['equipment_items']);
  }
  take(profile?['equipment']);
  take(today?['equipment']);
  take(plan?['equipment']);
  return names;
}

(Color, Color) _muscleTint(String muscle) {
  final key = muscle.toLowerCase();
  if (key.contains('trap') ||
      key.contains('back') ||
      key.contains('lat') ||
      key.contains('glute')) {
    return (AppColors.teal, const Color(0xFFD8F3F1));
  }
  if (key.contains('chest') ||
      key.contains('bicep') ||
      key.contains('arm') ||
      key.contains('shoulder')) {
    return (const Color(0xFF3B82F6), const Color(0xFFE4EEFF));
  }
  if (key.contains('core') || key.contains('abs')) {
    return (const Color(0xFF7C6CF0), const Color(0xFFEDE9FE));
  }
  return (AppColors.orange, AppColors.peach);
}

String _prettyMuscle(String raw) {
  final cleaned = raw.trim().replaceAll('_', ' ');
  if (cleaned.isEmpty) return '';
  return cleaned
      .split(RegExp(r'\s+'))
      .map((part) => part.isEmpty
          ? part
          : '${part[0].toUpperCase()}${part.substring(1).toLowerCase()}')
      .join(' ');
}

String _chipLabel(String key, List<Map<String, dynamic>> rows) {
  switch (key) {
    case 'EQUIPMENT':
      return 'Strength · ${rows.length}';
    case 'CORE':
      return 'Core · ${rows.length}';
    case 'FLOOR WORK':
      return 'Floor · ${rows.length}';
    case 'CARDIO':
      return 'Cardio · ${_cardioMinutes(rows)}m';
    case 'PRO WORKOUT':
      return 'Stretch · ${rows.length}';
    default:
      return '$key · ${rows.length}';
  }
}

int _cardioMinutes(List<Map<String, dynamic>> rows) {
  var seconds = 0;
  for (final raw in rows) {
    final planned = raw['planned_seconds'] ?? raw['plan_planned_seconds'];
    final n = planned is num ? planned.round() : int.tryParse('$planned');
    if (n != null && n > 0) {
      seconds += n;
      continue;
    }
    seconds += 15 * 60;
  }
  if (seconds <= 0) return 0;
  return (seconds / 60).round().clamp(1, 999);
}

List<Map<String, dynamic>> _filteredExercises(
  List<(String, List<Map<String, dynamic>>)> groups,
  String? filterKey,
) {
  if (filterKey == null) {
    return [
      for (final group in groups) ...group.$2,
    ];
  }
  for (final group in groups) {
    if (group.$1 == filterKey) return group.$2;
  }
  return [
    for (final group in groups) ...group.$2,
  ];
}

class _WeekStrip extends StatelessWidget {
  const _WeekStrip({required this.dashboard});

  final MemberDashboard? dashboard;

  static const _labels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final data = dashboard;
    final weekDays = data?.weekDays ?? const <Map<String, dynamic>>[];
    final hasPlan = data?.hasActivePlan == true && data!.planDays.isNotEmpty;
    final today = data?.todayDate ?? planDate(DateTime.now());
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final before = [
      for (var i = 0; i < 7; i++)
        if (hasPlan && data.slotFor(monday.add(Duration(days: i))).isBeforePlan)
          i + 1,
    ];
    final strip = Row(
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Builder(
              builder: (context) {
                final date = monday.add(Duration(days: i));
                final iso = planDateIso(date);
                Map<String, dynamic>? hit;
                for (final row in weekDays) {
                  if ('${row['date']}'.startsWith(iso) ||
                      int.tryParse('${row['weekday'] ?? ''}') == i + 1) {
                    hit = row;
                    break;
                  }
                }
                final isToday = date == today;
                final status = '${hit?['status'] ?? ''}';
                final marked = status == 'workout' || status == 'partly';
                final slot = hasPlan ? data.slotFor(date) : null;
                final restDay = slot != null && !slot.isWorkout;
                final faded = restDay && !isToday;
                return Opacity(
                  opacity: faded ? 0.55 : 1,
                  child: InkWell(
                    onTap: () => context.push(
                      '/app/day-detail',
                      extra: <String, dynamic>{'date': iso},
                    ),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        gradient: isToday ? PocketDecor.orangeGradient : null,
                        color: isToday
                            ? null
                            : restDay
                                ? AppColors.restFill
                                : AppColors.card,
                        borderRadius: BorderRadius.circular(14),
                        border: isToday
                            ? null
                            : Border.all(color: AppColors.cardLine),
                        boxShadow: isToday ? PocketDecor.orangeShadow : null,
                      ),
                      child: Column(
                        children: [
                          Text(
                            _labels[i],
                            style: TextStyle(
                              color: isToday
                                  ? AppColors.onOrange
                                  : AppColors.muted,
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${date.day}',
                            style: TextStyle(
                              color: isToday
                                  ? AppColors.onOrange
                                  : AppColors.navy,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (marked)
                            Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: isToday
                                    ? AppColors.onOrange
                                    : AppColors.teal,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.check,
                                size: 10,
                                color: isToday
                                    ? AppColors.orange
                                    : AppColors.onOrange,
                              ),
                            )
                          else if (restDay)
                            Text(
                              slot.isBeforePlan ? 'BEFORE' : 'REST',
                              style: TextStyle(
                                color: isToday
                                    ? AppColors.onOrange
                                    : AppColors.muted,
                                fontWeight: FontWeight.w800,
                                fontSize: 8,
                                letterSpacing: 0.3,
                              ),
                            )
                          else
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: isToday
                                    ? AppColors.peach
                                    : AppColors.border,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
    if (before.isEmpty) return strip;
    final days = before.length == 1
        ? shortWeekday(before.first)
        : '${shortWeekday(before.first)} – ${shortWeekday(before.last)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        strip,
        const SizedBox(height: 6),
        Text(
          '$days · Before your plan',
          style: const TextStyle(color: AppColors.muted, fontSize: 12),
        ),
      ],
    );
  }
}

class _SessionExerciseList extends ConsumerWidget {
  const _SessionExerciseList({
    required this.session,
    required this.exercises,
  });

  final ActiveSession session;
  final List<Map<String, dynamic>> exercises;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      children: [
        for (var i = 0; i < session.exerciseIds.length; i++)
          Builder(
            builder: (context) {
              final id = session.exerciseIds[i];
              final raw = session.exercisesById[id] ?? const <String, dynamic>{};
              final visible = exercises.any((row) => identical(row, raw));
              if (!visible) return const SizedBox.shrink();
              final outcome = session.outcomes[id] ?? ExerciseOutcome.pending;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _WorkoutExerciseCard(
                  raw: raw,
                  onTap: () => openRemainingSessionExercise(
                    ref: ref,
                    context: context,
                    index: i,
                  ),
                  trailing: Text(
                    exerciseOutcomeLabel(outcome),
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                    ),
                  ),
                ),
              );
            },
          ),
      ],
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
