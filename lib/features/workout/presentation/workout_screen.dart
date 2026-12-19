import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/storage/pocket_ui_store.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/async_body.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../home/data/pocket_member_repository.dart';
import '../../home/presentation/member_data_controller.dart';
import '../../plan_setup/data/final9_prefs_store.dart';
import '../domain/exercise_view.dart';
import 'exercise_thumb.dart';
import 'workout_session_controller.dart';

class WorkoutScreen extends ConsumerStatefulWidget {
  const WorkoutScreen({super.key});

  @override
  ConsumerState<WorkoutScreen> createState() => _WorkoutScreenState();
}

class _WorkoutScreenState extends ConsumerState<WorkoutScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(workoutSessionProvider.notifier).bootstrap();
    });
  }

  Future<void> _start(List<Map<String, dynamic>> exercises) async {
    final profile = ref.read(memberDashboardProvider).value?.profile ?? {};
    final nested = profile['member'] is Map
        ? Map<String, dynamic>.from(profile['member'] as Map)
        : profile['profile'] is Map
            ? Map<String, dynamic>.from(profile['profile'] as Map)
            : profile;
    final dob = DateTime.tryParse('${nested['date_of_birth'] ?? nested['dob'] ?? ''}');
    final ui = ref.read(pocketUiProvider);
    if (dob != null) {
      final now = DateTime.now();
      var age = now.year - dob.year;
      if (now.month < dob.month || (now.month == dob.month && now.day < dob.day)) {
        age--;
      }
      if (age < 18 && !ui.guardianConsent) {
        final name = TextEditingController();
        var agreed = false;
        final ok = await showCanvasSheet<bool>(
          context: context,
          child: StatefulBuilder(
            builder: (context, setSheet) {
              return CanvasSheetBody(
                title: 'Parent / guardian consent',
                children: [
                  const Text(
                    'This member is under 18. A parent or guardian must agree before they can use Pocket.',
                    style: TextStyle(color: AppColors.muted, height: 1.35),
                  ),
                  const SizedBox(height: 14),
                  const PocketFieldLabel("Guardian's full name"),
                  PocketTextField(
                    controller: name,
                    hint: 'Anil Sharma',
                    onChanged: (_) => setSheet(() {}),
                  ),
                  const SizedBox(height: 12),
                  PocketCheckRow(
                    label:
                        'I am the parent / guardian and agree to the above for this member.',
                    value: agreed,
                    onChanged: (v) => setSheet(() => agreed = v),
                  ),
                  const SizedBox(height: 14),
                  PocketPrimaryButton(
                    label: 'Agree and continue',
                    onPressed: agreed && name.text.trim().length >= 2
                        ? () => Navigator.pop(context, true)
                        : null,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'No tick: sign-up stops (answers kept).',
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                ],
              );
            },
          ),
        );
        name.dispose();
        if (ok != true || !mounted) return;
        await ref.read(pocketUiProvider.notifier).patch(
              ui.copyWith(guardianConsent: true),
            );
      }
    }

    final prefsStore = await SharedPreferences.getInstance();
    final lastIso = prefsStore.getString('final9_last_workout_iso');
    final last = lastIso == null ? null : DateTime.tryParse(lastIso);
    final days = last == null ? 0 : DateTime.now().difference(last).inDays;
    var medicalShown = false;
    if (days >= 10 && mounted) {
      final returnPrefs = ref.read(final9PrefsProvider).prefs;
      if (returnPrefs.safetyWarningEnabled && returnPrefs.medicalProblems.isNotEmpty) {
        final ready = await _medicalSheet(returnPrefs.medicalProblems);
        medicalShown = true;
        await prefsStore.setString(
          'final9_last_medical_iso',
          DateTime.now().toIso8601String(),
        );
        if (!mounted) return;
        if (ready == false) {
          context.push('/app/health-safety');
          return;
        }
        if (ready != true) return;
      }
    }
    if (days >= 10 && mounted) {
      final choice = await showCanvasSheet<String>(
        context: context,
        child: CanvasSheetBody(
          title: 'Welcome back!',
          children: [
            Text(
              "You've been away $days days. We'll check your health first, then you can ease back in.",
              style: const TextStyle(color: AppColors.muted, height: 1.35),
            ),
            const SizedBox(height: 12),
            PocketChoiceCard(
              title: '2 Full Body return sessions (recommended)',
              subtitle: 'Lighter sessions, then your plan',
              selected: true,
              onTap: () => Navigator.pop(context, 'return'),
            ),
            if (days < 30)
              PocketChoiceCard(
                title: 'Continue my plan',
                subtitle: "Start today's workout as planned",
                selected: false,
                onTap: () => Navigator.pop(context, 'continue'),
              ),
            const SizedBox(height: 8),
            const Text(
              "30+ days away: return sessions are required, and we'll ask about your equipment and weight.",
              style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
            ),
          ],
        ),
      );
      if (choice == null || !mounted) return;
      if (days >= 30 && choice == 'return') {
        await _confirmReturnEquipmentAndWeight();
      }
      if (days >= 90 && mounted) {
        final experience = '${nested['experience'] ?? profile['experience'] ?? ''}'.toLowerCase();
        if (!experience.contains('begin')) {
          await showCanvasSheet<bool>(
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
        }
      }
      // Rule 10: hit Nest /sessions/return/start before local start.
      try {
        final returned = await ref
            .read(workoutSessionProvider.notifier)
            .startReturnWorkout(continuePlan: choice == 'continue');
        if (returned != null) {
          if (!mounted) return;
          context.push('/app/workout-log');
          return;
        }
      } catch (_) {}
    }

    final holdPrefs = ref.read(final9PrefsProvider).prefs;
    if (holdPrefs.medicalProblems.isNotEmpty && !holdPrefs.medicalConsent) {
      if (!mounted) return;
      context.push('/app/health-safety');
      return;
    }

    await ref.read(workoutSessionProvider.notifier).startWorkout(exercises);
    if (!mounted) return;
    final prefs = ref.read(final9PrefsProvider).prefs;
    final lastMed = prefsStore.getString('final9_last_medical_iso');
    final lastMedDate = lastMed == null ? null : DateTime.tryParse(lastMed);
    final weekStart =
        DateTime.now().subtract(Duration(days: DateTime.now().weekday - 1));
    final firstThisWeek = lastMedDate == null ||
        lastMedDate.isBefore(DateTime(weekStart.year, weekStart.month, weekStart.day));
    final needsMedical = prefs.safetyWarningEnabled &&
        firstThisWeek &&
        prefs.medicalProblems.isNotEmpty;
    if (needsMedical && !medicalShown && mounted) {
      final ready = await _medicalSheet(prefs.medicalProblems);
      await prefsStore.setString(
        'final9_last_medical_iso',
        DateTime.now().toIso8601String(),
      );
      if (!mounted) return;
      if (ready == false) {
        context.push('/app/health-safety');
        return;
      }
      if (ready != true) return;
    }
    if (!mounted) return;
    context.push('/app/workout-log');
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
    final empty = restLocked || exercises == null || visible.isEmpty;
    final strengthCount = visible.where((raw) {
          final cat = '${raw['category'] ?? raw['block'] ?? ''}'.toLowerCase();
          final title = ExerciseView.fromMap(raw).title.toLowerCase();
          return !(cat.contains('cardio') ||
              cat.contains('pro') ||
              cat.contains('mobility') ||
              cat.contains('floor') ||
              title.contains('stretch') ||
              title.contains('treadmill'));
        })
        .length;
    final profileRoot = dashboard?.profile ?? {};
    final nestedProfile = profileRoot['member'] ?? profileRoot['profile'] ?? profileRoot;
    final placeMap = nestedProfile is Map ? nestedProfile : profileRoot;
    final place =
        '${placeMap['training_place'] ?? placeMap['train_place'] ?? placeMap['trainPlace'] ?? 'gym'}';
    final groups = _groups(visible, place: place);

    final emptyTitle = !hasPlan
        ? 'No active plan'
        : isRest
            ? 'Rest day'
            : 'No exercises today';
    final emptySubtitle = !hasPlan
        ? 'Generate a plan in Plan Setup, then come back to start your workout.'
        : isRest
            ? contentCopy(
                dashboard?.content ?? const {},
                'rest.body',
                'Today is a rest day in your plan. Come back on a workout day.',
              )
            : 'Your plan has no exercises for this day. Open Plan Setup to regenerate.';

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: AsyncBody(
          loading: loading,
          error: error,
          onRetry: () => ref.read(memberDashboardProvider.notifier).refresh(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      "Today's workout",
                      style: TextStyle(
                        color: AppColors.navy,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppColors.peach,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      'Day ${todayIdx + 1}',
                      style: const TextStyle(
                        color: AppColors.orange,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                empty ? emptyTitle : planDayFocus(day),
                style: const TextStyle(
                  color: AppColors.navy,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                empty
                    ? emptySubtitle
                    : '${prefs.sessionMinutes} min · $strengthCount exercises · + 15 min cardio · + 4 stretches (3 min 10 s)',
                style: const TextStyle(color: AppColors.muted, height: 1.35),
              ),
              const SizedBox(height: 14),
              if (empty && !hasPlan)
                PocketPrimaryButton(
                  label: 'Generate plan',
                  onPressed: () => context.go('/app/plan-setup'),
                )
              else
                PocketPrimaryButton(
                  label: 'Start workout',
                  onPressed: empty ? null : () => _start(visible),
                ),
              const SizedBox(height: 18),
              for (final group in groups) ...[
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
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < group.$2.length; i++) ...[
                        if (i > 0) const Divider(height: 1, color: AppColors.border),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Builder(
                            builder: (context) {
                              final view = ExerciseView.fromMap(group.$2[i]);
                              return Row(
                                children: [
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
                                  const SizedBox(width: 8),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 120),
                                    child: Text(
                                      view.detailsLine,
                                      textAlign: TextAlign.right,
                                      style: const TextStyle(
                                        color: AppColors.muted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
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
    );
  }

  Future<bool?> _medicalSheet(List<String> problems) {
    return showCanvasSheet<bool>(
      context: context,
      child: CanvasSheetBody(
        title: 'A quick health reminder',
        children: [
          Text(
            _medicalLine(problems),
            style: const TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 14),
          PocketPrimaryButton(
            label: "I'm ready",
            onPressed: () => Navigator.pop(context, true),
          ),
          const SizedBox(height: 8),
          PocketGhostButton(
            label: 'Update my health info',
            onPressed: () => Navigator.pop(context, false),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmReturnEquipmentAndWeight() async {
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
        title: 'Confirm body weight',
        children: [
          const PocketFieldLabel('Body weight (kg)'),
          PocketTextField(
            controller: weight,
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 14),
          PocketPrimaryButton(
            label: 'Confirm',
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
    weight.dispose();
  }
}

String _medicalLine(List<String> problems) {
  if (problems.any((p) => p.toLowerCase().contains('asthma'))) {
    return 'You have Asthma on your profile. Keep your inhaler close, warm up well and stop if you feel breathless.';
  }
  final name = problems.isEmpty ? 'a medical problem' : problems.first;
  return 'You have $name on your profile. Warm up well and stop if you feel unwell.';
}

List<(String, List<Map<String, dynamic>>)> _groups(
  List<Map<String, dynamic>> exercises, {
  String place = 'gym',
}) {
  final equipment = <Map<String, dynamic>>[];
  final core = <Map<String, dynamic>>[];
  final floor = <Map<String, dynamic>>[];
  final cardio = <Map<String, dynamic>>[];
  final pro = <Map<String, dynamic>>[];
  final noEquipment = place == 'none';
  for (final raw in exercises) {
    final cat =
        '${raw['category'] ?? raw['block'] ?? raw['plan_block'] ?? raw['muscle'] ?? ''}'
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
    } else if (cat.contains('core') ||
        cat.contains('abs') ||
        title.contains('plank') ||
        title.contains('crunch') ||
        title.contains('back extension')) {
      core.add(raw);
    } else {
      equipment.add(raw);
    }
  }
  // Section 4 / no strength: Cardio → Core → Floor → Pro.
  if (noEquipment) {
    return [
      if (cardio.isNotEmpty) ('CARDIO', cardio),
      if (core.isNotEmpty) ('CORE', core),
      if (floor.isNotEmpty) ('FLOOR WORK', floor),
      if (pro.isNotEmpty) ('PRO WORKOUT', pro),
    ];
  }
  // Always surface Nest `block: floor` (not only place == none).
  return [
    if (equipment.isNotEmpty) ('EQUIPMENT', equipment),
    if (core.isNotEmpty) ('CORE', core),
    if (floor.isNotEmpty) ('FLOOR WORK', floor),
    if (cardio.isNotEmpty) ('CARDIO', cardio),
    if (pro.isNotEmpty) ('PRO WORKOUT', pro),
  ];
}
