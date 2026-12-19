import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/profile/member_profile.dart';
import '../../../core/storage/pocket_ui_store.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/async_body.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_logo.dart';
import '../data/pocket_member_repository.dart';
import '../../plan_setup/data/final9_prefs_store.dart';
import '../../plan_setup/data/home_profile_options.dart';
import '../../workout/domain/exercise_view.dart';
import '../../workout/presentation/exercise_thumb.dart';
import '../../workout/presentation/workout_session_controller.dart';
import 'member_data_controller.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  var _sheetsChecked = false;

  void _goWorkoutTab() {
    final shell = StatefulNavigationShell.maybeOf(context);
    if (shell != null) {
      shell.goBranch(1);
    } else {
      context.go('/app/workout');
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowSheets());
  }

  Future<void> _maybeShowSheets() async {
    if (_sheetsChecked || !mounted) return;
    _sheetsChecked = true;
    final session = ref.read(workoutSessionProvider).session;
    if (session != null) {
      final resume = await showCanvasSheet<bool>(
        context: context,
        child: CanvasSheetBody(
          title: 'Workout paused',
          children: [
            const Text(
              'Come back today and you continue from the next unfinished exercise. At the end of the day the session closes, and unfinished exercises count as not done.',
              style: TextStyle(color: AppColors.muted, height: 1.35),
            ),
            const SizedBox(height: 14),
            PocketPrimaryButton(
              label: 'Resume',
              onPressed: () => Navigator.pop(context, true),
            ),
            const SizedBox(height: 8),
            PocketGhostButton(
              label: 'End workout now',
              onPressed: () => Navigator.pop(context, false),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (resume == true) {
        _goWorkoutTab();
        return;
      }
      if (resume == false) {
        await ref.read(workoutSessionProvider.notifier).finishWorkout(discarded: true);
      }
    }

    final prefs = await SharedPreferences.getInstance();
    final lastIso = prefs.getString('final9_last_workout_iso');
    final last = lastIso == null ? null : DateTime.tryParse(lastIso);
    final days = last == null ? 0 : DateTime.now().difference(last).inDays;
    if (!mounted) return;

    var ui = ref.read(pocketUiProvider);
    if (ui.pendingRepeatDay != null) {
      final dayIndex = ui.pendingRepeatDay!;
      final repeat = await showCanvasSheet<bool>(
        context: context,
        child: CanvasSheetBody(
          title: 'Do you want to do Day $dayIndex today?',
          children: [
            const Text(
              'Yes repeats that day. No marks it absent. Two shifts in a week already used means the day is absent with no question.',
              style: TextStyle(color: AppColors.muted, height: 1.35),
            ),
            const SizedBox(height: 14),
            PocketPrimaryButton(
              label: 'Yes',
              onPressed: () => Navigator.pop(context, true),
            ),
            const SizedBox(height: 8),
            PocketGhostButton(
              label: 'No',
              onPressed: () => Navigator.pop(context, false),
            ),
          ],
        ),
      );
      var shiftsUsed = ui.weekShiftsUsed;
      if (repeat != null) {
        try {
          final miss = await ref.read(pocketMemberRepositoryProvider).resolveMissDay(
                dayIndex: dayIndex,
                shift: repeat == true,
              );
          final apiShifts = miss['shifts_used'];
          if (apiShifts is num) shiftsUsed = apiShifts.toInt();
          else if (repeat == true) shiftsUsed = ui.weekShiftsUsed + 1;
        } catch (_) {
          if (repeat == true) shiftsUsed = ui.weekShiftsUsed + 1;
        }
      }
      await ref.read(pocketUiProvider.notifier).patch(
            ui.copyWith(
              clearPendingRepeat: true,
              weekShiftsUsed: shiftsUsed,
            ),
          );
      ui = ref.read(pocketUiProvider);
    }

    if (!mounted) return;
    if (days >= 10) await _returnFlow(days);
    if (!mounted) return;
    if (ui.unfinishedRecent >= 2) await _rule17();
  }

  Future<void> _returnFlow(int days) async {
    if (days >= 30) {
      final start = await showCanvasSheet<bool>(
        context: context,
        child: CanvasSheetBody(
          title: contentCopy(
            ref.read(memberDashboardProvider).value?.content ?? const {},
            'welcome.title',
            'Welcome back!',
          ),
          children: [
            Text(
              contentCopy(
                ref.read(memberDashboardProvider).value?.content ?? const {},
                'welcome.body',
                "You've been away $days days. We'll check your health first, then you can ease back in.",
              ),
              style: const TextStyle(color: AppColors.muted, height: 1.35),
            ),
            const SizedBox(height: 12),
            const Text(
              '30+ days away: return sessions are required, and we\'ll ask about your equipment and weight.',
              style: TextStyle(color: AppColors.muted, height: 1.35),
            ),
            const SizedBox(height: 14),
            PocketPrimaryButton(
              label: '2 Full Body return sessions (recommended)',
              onPressed: () => Navigator.pop(context, true),
            ),
          ],
        ),
      );
      if (start == true) {
        await _confirmEquipmentAndWeight();
        try {
          await ref
              .read(pocketMemberRepositoryProvider)
              .startReturnNestSession(continuePlan: false);
        } catch (_) {}
      }
      if (days >= 90 && mounted) await _maybeDropLevel();
    } else if (days >= 10) {
      final choice = await showCanvasSheet<String>(
        context: context,
        child: CanvasSheetBody(
          title: contentCopy(
            ref.read(memberDashboardProvider).value?.content ?? const {},
            'welcome.title',
            'Welcome back!',
          ),
          children: [
            Text(
              contentCopy(
                ref.read(memberDashboardProvider).value?.content ?? const {},
                'welcome.body',
                "You've been away $days days. We'll check your health first, then you can ease back in.",
              ),
              style: const TextStyle(color: AppColors.muted, height: 1.35),
            ),
            const SizedBox(height: 14),
            PocketPrimaryButton(
              label: '2 Full Body return sessions (recommended)',
              onPressed: () => Navigator.pop(context, 'return'),
            ),
            const SizedBox(height: 6),
            const Text(
              'Lighter sessions, then your plan',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
            const SizedBox(height: 8),
            PocketGhostButton(
              label: 'Continue my plan',
              onPressed: () => Navigator.pop(context, 'continue'),
            ),
            const Text(
              "Start today's workout as planned",
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ],
        ),
      );
      if (choice == null) return;
      try {
        await ref.read(pocketMemberRepositoryProvider).startReturnNestSession(
              continuePlan: choice == 'continue',
            );
      } catch (_) {}
    }
  }

  Future<void> _maybeDropLevel() async {
    final profile = ref.read(memberDashboardProvider).value?.profile ?? {};
    final nested = memberProfileMap(profile);
    final experience = '${nested['experience_level'] ?? nested['experience'] ?? ''}'.toLowerCase();
    if (experience.contains('begin')) return;
    final drop = await showCanvasSheet<bool>(
      context: context,
      child: CanvasSheetBody(
        title: 'Start one level lower for this plan?',
        children: [
          const Text(
            'You have been away 90 days or more. Starting one level lower eases the first plan back.',
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 14),
          PocketPrimaryButton(
            label: 'Yes',
            onPressed: () => Navigator.pop(context, true),
          ),
          const SizedBox(height: 8),
          PocketGhostButton(
            label: 'No',
            onPressed: () => Navigator.pop(context, false),
          ),
        ],
      ),
    );
    if (drop != true || !mounted) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('pocket_start_one_level_lower', true);
  }

  Future<void> _confirmEquipmentAndWeight() async {
    if (!mounted) return;
    await showCanvasSheet<void>(
      context: context,
      child: CanvasSheetBody(
        title: 'Equipment still the same?',
        children: [
          const Text(
            'Check the place list in Plan Setup if anything changed.',
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 14),
          PocketPrimaryButton(
            label: 'Same',
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
    if (!mounted) return;
    final weight = TextEditingController();
    await showCanvasSheet<void>(
      context: context,
      child: CanvasSheetBody(
        title: 'Quick weight check',
        children: [
          const PocketFieldLabel('Body weight (kg)'),
          PocketTextField(
            controller: weight,
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 14),
          PocketPrimaryButton(
            label: 'Update',
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
    weight.dispose();
  }

  Future<void> _rule17() async {
    if (!mounted) return;
    final choice = await showCanvasSheet<String>(
      context: context,
      child: CanvasSheetBody(
        title: "We noticed your last few sessions weren't finished.",
        children: [
          const Text(
            "That's okay! Want to adjust your plan?",
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 12),
          for (final answer in const [
            'sessions too long',
            'too tiring',
            'pain',
            'machines busy',
            "I'm fine, just busy",
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: PocketGhostButton(
                label: answer,
                onPressed: () => Navigator.pop(context, answer),
              ),
            ),
        ],
      ),
    );
    final ui = ref.read(pocketUiProvider);
    await ref.read(pocketUiProvider.notifier).patch(
          ui.copyWith(unfinishedRecent: choice == null ? ui.unfinishedRecent : 0),
        );
  }

  @override
  Widget build(BuildContext context) {
    final dashboard = ref.watch(memberDashboardProvider);
    final ui = ref.watch(pocketUiProvider);
    final prefs = ref.watch(final9PrefsProvider).prefs;
    final data = dashboard.value;
    final todayIdx = data?.todayDayIndex ?? DateTime.now().weekday - 1;
    final day = data != null && todayIdx >= 0 && todayIdx < data.planDays.length
        ? data.planDays[todayIdx]
        : null;
    final dayName = planDayFocus(day, fallback: data?.isRestDay == true ? 'Rest day' : 'Today');
    final exercises = data?.exercises ?? const <Map<String, dynamic>>[];
    final hasPlan = data?.hasActivePlan == true;
    final isRest = data?.isRestDay == true;
    final restLocked = isRest && data?.canStartWorkout != true;
    final strength = [
      if (!restLocked)
        for (final raw in exercises)
          if (!_extraBlock(raw)) raw,
    ];
    final name = memberFirstName(data?.profile);
    final level = memberLevelLabel(data?.profile);
    final planLabel = prefs.planType == 'custom' ? 'Custom' : 'Guided';

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: AsyncBody(
          loading: dashboard.isLoading && data == null,
          error: dashboard.hasError && data == null ? dashboard.error : null,
          onRetry: () => ref.read(memberDashboardProvider.notifier).refresh(),
          child: RefreshIndicator(
            onRefresh: () => ref.read(memberDashboardProvider.notifier).refresh(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              children: [
                Row(
                  children: [
                    const PocketLogo(height: 28),
                    const Spacer(),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  greetingForNow(),
                  style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        style: const TextStyle(
                          color: AppColors.navy,
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.peach,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '$level · $planLabel',
                        style: const TextStyle(
                          color: AppColors.orange,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.border),
                      ),
                      child: const Icon(
                        Icons.notifications_none,
                        color: AppColors.navy,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: () => context.push('/app/help'),
                      child: Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: AppColors.orange,
                          shape: BoxShape.circle,
                        ),
                        child: const Text(
                          '?',
                          style: TextStyle(
                            color: AppColors.onOrange,
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.navy,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'TODAY',
                        style: TextStyle(
                          color: AppColors.whiteMuted,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        !hasPlan
                            ? 'No active plan yet'
                            : isRest
                                ? 'Day ${todayIdx + 1} · Rest day'
                                : 'Day ${todayIdx + 1} · $dayName',
                        style: const TextStyle(
                          color: AppColors.onNavy,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        !hasPlan
                            ? contentCopy(
                                data?.content ?? const {},
                                'no_plan.body',
                                'Generate a plan to see today’s workout.',
                              )
                            : isRest
                                ? contentCopy(
                                    data?.content ?? const {},
                                    'rest.body',
                                    'Today is a rest day in your plan. Come back on a workout day.',
                                  )
                                : '${prefs.sessionMinutes} min · ${strength.length} exercises · + 15 min cardio · + Pro Workout',
                        style: const TextStyle(color: AppColors.whiteMuted, height: 1.3),
                      ),
                      if (strength.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            for (final raw in strength.take(4)) ...[
                              ExerciseThumb(
                                view: ExerciseView.fromMap(raw),
                                size: 40,
                              ),
                              const SizedBox(width: 6),
                            ],
                          ],
                        ),
                      ],
                      const SizedBox(height: 14),
                      PocketPrimaryButton(
                        label: strength.isEmpty ? 'Open workout' : 'Start workout',
                        onPressed: _goWorkoutTab,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (!(ui.showMuscleGroups || ui.showCalories))
                  _OffCard(
                    text: 'Muscle focus is off · Turn on ›',
                    onTap: () => ref.read(pocketUiProvider.notifier).patch(
                          ui.copyWith(showMuscleGroups: true, showCalories: true),
                        ),
                  )
                else if (!ui.showMuscleGroups && ui.showCalories)
                  _CaloriesCard(onOpen: () => context.push('/app/muscle-focus'))
                else
                  _MuscleCard(
                    range: ui.statsRange,
                    showCalories: ui.showCalories,
                    showGroups: ui.showMuscleGroups,
                    stats: data?.stats ?? const {},
                    onRange: (range) async {
                      await ref
                          .read(pocketUiProvider.notifier)
                          .patch(ui.copyWith(statsRange: range));
                      await ref.read(memberDashboardProvider.notifier).refresh();
                    },
                    onOpen: () => context.push('/app/muscle-focus'),
                  ),
                const SizedBox(height: 10),
                if (!ui.calendarEnabled)
                  _OffCard(
                    text: 'Calendar is off · Turn on ›',
                    onTap: () => ref
                        .read(pocketUiProvider.notifier)
                        .patch(ui.copyWith(calendarEnabled: true)),
                  )
                else
                  _CalendarCard(
                    weekDays: data?.weekDays ?? const [],
                    stats: data?.stats ?? const {},
                    onOpen: () => context.push('/app/calendar-focus'),
                    onDay: (day) => context.push('/app/day-detail', extra: day),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

bool _extraBlock(Map<String, dynamic> raw) {
  final cat = '${raw['category'] ?? raw['block'] ?? ''}'.toLowerCase();
  final title = ExerciseView.fromMap(raw).title.toLowerCase();
  return cat.contains('cardio') ||
      cat.contains('pro') ||
      cat.contains('mobility') ||
      title.contains('stretch') ||
      title.contains('treadmill');
}

class _OffCard extends StatelessWidget {
  const _OffCard({required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            text,
            style: const TextStyle(color: AppColors.navy, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }
}

List<(String, double, int)> muscleRowsFromStats(Map<String, dynamic> stats) {
  final nested = stats['stats'] is Map
      ? Map<String, dynamic>.from(stats['stats'] as Map)
      : stats;
  final raw = nested['muscle_focus'];
  if (raw is! List || raw.isEmpty) return const [];
  return [
    for (final item in raw)
      if (item is Map)
        (
          '${item['muscle'] ?? item['name'] ?? 'Muscle'}',
          (item['share'] is num) ? (item['share'] as num).toDouble() : 0,
          (item['kcal'] is num) ? (item['kcal'] as num).round() : 0,
        ),
  ];
}

int statsKcal(Map<String, dynamic> stats) {
  final nested = stats['stats'] is Map
      ? Map<String, dynamic>.from(stats['stats'] as Map)
      : stats;
  final v = nested['kcal_total'] ?? nested['calories'];
  if (v is num) return v.round();
  return int.tryParse('$v') ?? 0;
}

Map<String, dynamic> _statsMap(Map<String, dynamic> stats) {
  return stats['stats'] is Map
      ? Map<String, dynamic>.from(stats['stats'] as Map)
      : stats;
}

int _statsInt(Map<String, dynamic> stats, List<String> keys) {
  final nested = _statsMap(stats);
  for (final key in keys) {
    final v = nested[key];
    if (v is num) return v.round();
    final parsed = int.tryParse('$v');
    if (parsed != null) return parsed;
  }
  return 0;
}

String statsCardioLine(Map<String, dynamic> stats) {
  final mins = _statsInt(stats, const ['cardio_minutes']);
  final kcal = _statsInt(stats, const ['cardio_kcal']);
  if (mins <= 0 && kcal <= 0) return 'Cardio    no logged minutes';
  return 'Cardio    $mins min · ≈ $kcal kcal';
}

String statsProLine(Map<String, dynamic> stats) {
  final nested = _statsMap(stats);
  final raw = nested['pro_minutes'];
  final mins = raw is num ? raw.toDouble() : double.tryParse('$raw') ?? 0;
  final kcal = _statsInt(stats, const ['pro_kcal']);
  if (mins <= 0 && kcal <= 0) return 'Pro Workout    no logged stretches';
  final whole = mins.round();
  final label = (mins - whole).abs() < 0.05
      ? '$whole min'
      : '${mins.toStringAsFixed(1)} min';
  return 'Pro Workout    $label · ≈ $kcal kcal';
}

int statsWorkouts(Map<String, dynamic> stats) {
  final nested = stats['stats'] is Map
      ? Map<String, dynamic>.from(stats['stats'] as Map)
      : stats;
  final v = nested['workouts'] ?? nested['sessions'];
  if (v is num) return v.round();
  return int.tryParse('$v') ?? 0;
}

class _MuscleCard extends StatelessWidget {
  const _MuscleCard({
    required this.range,
    required this.showCalories,
    required this.showGroups,
    required this.stats,
    required this.onRange,
    required this.onOpen,
  });

  final String range;
  final bool showCalories;
  final bool showGroups;
  final Map<String, dynamic> stats;
  final ValueChanged<String> onRange;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Expanded(
                    child: Text(
                      'Muscle focus',
                      style: TextStyle(
                        color: AppColors.navy,
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right, color: AppColors.muted),
                ],
              ),
              const Text(
                'Share of your strength work by main muscle',
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final item in const [
                    ('last', 'Last workout'),
                    ('week', 'Week'),
                    ('month', 'Month'),
                    ('all', 'All time'),
                  ])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 4),
                          child: PocketPill(
                          label: item.$2,
                          selected: range == item.$1,
                          maxLines: 2,
                          onTap: () => onRange(item.$1),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _StatBox(
                      label: 'Total burned',
                      value: showCalories ? '≈ ${statsKcal(stats)} kcal' : '100%',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: _StatBox(label: 'Workouts', value: '${statsWorkouts(stats)}')),
                ],
              ),
              if (showGroups) ...[
                const SizedBox(height: 8),
                if (muscleRowsFromStats(stats).isEmpty)
                  const Text(
                    'Log a workout to see muscle focus.',
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  )
                else
                  for (final row in muscleRowsFromStats(stats))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 84,
                            child: Text(
                              row.$1,
                              style: const TextStyle(
                                color: AppColors.navy,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: row.$2.clamp(0, 1),
                                minHeight: 8,
                                color: AppColors.orange,
                                backgroundColor: AppColors.border,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            showCalories
                                ? '${(row.$2 * 100).round()}% · ≈ ${row.$3} kcal'
                                : '${(row.$2 * 100).round()}%',
                            style: const TextStyle(color: AppColors.muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
              ] else
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Calories burned',
                    style: TextStyle(color: AppColors.navy, fontWeight: FontWeight.w800),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CaloriesCard extends ConsumerWidget {
  const _CaloriesCard({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(memberDashboardProvider).value?.stats ?? const {};
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Calories burned',
                style: TextStyle(
                  color: AppColors.navy,
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '≈ ${statsKcal(stats)} kcal',
                style: const TextStyle(
                  color: AppColors.navy,
                  fontWeight: FontWeight.w800,
                  fontSize: 22,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  const _StatBox({
    required this.label,
    required this.value,
    this.valueFirst = false,
  });

  final String label;
  final String value;
  final bool valueFirst;

  @override
  Widget build(BuildContext context) {
    final labelText = Text(
      label,
      textAlign: valueFirst ? TextAlign.center : TextAlign.start,
      style: const TextStyle(color: AppColors.muted, fontSize: 12),
    );
    final valueText = Text(
      value,
      textAlign: valueFirst ? TextAlign.center : TextAlign.start,
      style: const TextStyle(
        color: AppColors.navy,
        fontWeight: FontWeight.w800,
        fontSize: 18,
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.peachSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment:
            valueFirst ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        children: valueFirst ? [valueText, labelText] : [labelText, valueText],
      ),
    );
  }
}

class _CalendarCard extends StatelessWidget {
  const _CalendarCard({
    required this.onOpen,
    required this.onDay,
    required this.weekDays,
    required this.stats,
  });

  final VoidCallback onOpen;
  final ValueChanged<int> onDay;
  final List<Map<String, dynamic>> weekDays;
  final Map<String, dynamic> stats;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final firstWeekday = DateTime(now.year, now.month, 1).weekday;
    var workouts = 0, partly = 0, rest = 0, absent = 0;
    for (final d in weekDays) {
      switch ('${d['status']}') {
        case 'workout':
          workouts++;
        case 'partly':
          partly++;
        case 'absent':
          absent++;
        default:
          rest++;
      }
    }
    if (weekDays.isEmpty) {
      workouts = statsWorkouts(stats);
    }
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Expanded(
                    child: Text(
                      'Calendar',
                      style: TextStyle(
                        color: AppColors.navy,
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right, color: AppColors.muted),
                ],
              ),
              Text(
                '1-${now.day} ${_month(now.month)} · ${now.day} days so far',
                style: const TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: _StatBox(label: 'Workouts', value: '$workouts', valueFirst: true)),
                  const SizedBox(width: 6),
                  Expanded(child: _StatBox(label: 'Partly done', value: '$partly', valueFirst: true)),
                  const SizedBox(width: 6),
                  Expanded(child: _StatBox(label: 'Rest', value: '$rest', valueFirst: true)),
                  const SizedBox(width: 6),
                  Expanded(child: _StatBox(label: 'Absent', value: '$absent', valueFirst: true)),
                ],
              ),
              const SizedBox(height: 8),
              const CanvasWeekdayRow(),
              const SizedBox(height: 6),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: firstWeekday - 1 + daysInMonth,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                  childAspectRatio: 1.15,
                ),
                itemBuilder: (context, index) {
                  if (index < firstWeekday - 1) return const SizedBox.shrink();
                  final day = index - (firstWeekday - 2);
                  final iso =
                      '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
                  Map<String, dynamic>? hit;
                  for (final row in weekDays) {
                    if ('${row['date']}' == iso) hit = row;
                  }
                  final status = hit == null
                      ? canvasDayStatus(DateTime(now.year, now.month, day), today: now)
                      : canvasDayStatusFromApi('${hit['status']}');
                  return GestureDetector(
                    onTap: () => onDay(day),
                    child: CanvasDayCircle(
                      day: day,
                      status: status,
                      today: day == now.day,
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
              const CanvasCalendarLegend(),
            ],
          ),
        ),
      ),
    );
  }
}

String _month(int month) {
  const names = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return names[(month - 1).clamp(0, 11)];
}

String goalChipLabel(String goal) => goalLabelFromApi(goal);
