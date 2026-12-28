import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_exception_mapper.dart';
import '../../../core/network/member_api.dart';
import '../../../core/storage/pocket_ui_store.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/async_body.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../home/data/pocket_member_repository.dart';
import '../../home/presentation/member_data_controller.dart';
import '../../home/presentation/miss_day_prompt.dart';
import '../../plan_setup/data/final9_prefs_store.dart';
import '../../plan_setup/data/medical_copy.dart';
import '../domain/exercise_view.dart';
import 'exercise_thumb.dart';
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
      ref.read(workoutSessionProvider.notifier).bootstrap();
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
      await _startInner(exercises);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _startInner(List<Map<String, dynamic>> exercises) async {
    if (!mounted) return;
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

    if (mounted) await promptMissedDayIfNeeded(ref, context);
    if (!mounted) return;
    if (dashboardCheckInDue(ref) && mounted) {
      await promptCheckInIfNeeded(ref, context);
    }
    if (!mounted) return;

    final days = ref.read(memberDashboardProvider).value?.daysAway ?? 0;
    var medicalShown = false;
    final today = ref.read(memberDashboardProvider).value?.today ?? {};
    final weeklyDue = today['weekly_medical_due'] == true;
    final startPrefs = ref.read(final9PrefsProvider).prefs;
    if (days >= 10 && mounted) {
      await context.push('/app/health-safety');
      if (!mounted) return;
      await ref.read(memberDashboardProvider.notifier).refresh();
    }
    if (!mounted) return;
    if ((weeklyDue || (days >= 10 && startPrefs.medicalProblems.isNotEmpty)) &&
        startPrefs.medicalProblems.isNotEmpty &&
        mounted) {
      final ready = await _medicalSheet(startPrefs.medicalProblems);
      medicalShown = true;
      if (!mounted) return;
      if (ready == false) {
        await _stampMedicalReminder();
        await _recoverMedical();
        return;
      }
      if (ready != true) return;
      await _stampMedicalReminder();
    }
    if (days >= 10 && mounted) {
      final content = ref.read(memberDashboardProvider).value?.content ?? const {};
      final welcomeTitle = contentCopy(content, 'welcome.title', 'Welcome back!');
      final welcomeBody = contentCopy(
        content,
        'welcome.body',
        "You've been away $days days. We'll check your health first, then you can ease back in.",
      );
      final choice = await showCanvasSheet<String>(
        context: context,
        child: CanvasSheetBody(
          title: welcomeTitle,
          children: [
            Text(
              welcomeBody.replaceAll('10 or more', '$days'),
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
      var startLower = false;
      if (days >= 90 && mounted) {
        final experience = '${nested['experience'] ?? profile['experience'] ?? ''}'.toLowerCase();
        if (!experience.contains('begin')) {
          startLower = await showCanvasSheet<bool>(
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
              ) ==
              true;
        }
      }
      // Rule 10: hit Nest /sessions/return/start before local start.
      try {
        final returned = await ref
            .read(workoutSessionProvider.notifier)
            .startReturnWorkout(
              continuePlan: choice == 'continue',
              startLower: startLower,
            );
        if (returned != null) {
          if (!mounted) return;
          context.push('/app/workout-log');
          return;
        }
      } catch (_) {}
    }

    final holdPrefs = ref.read(final9PrefsProvider).prefs;
    if (today['medical_hold'] == true ||
        (holdPrefs.medicalProblems.isNotEmpty && !holdPrefs.medicalConsent)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please check with your doctor before exercising.'),
        ),
      );
      return;
    }

    if (!medicalShown &&
        holdPrefs.medicalProblems.isNotEmpty &&
        weeklyDue &&
        mounted) {
      final ready = await _medicalSheet(holdPrefs.medicalProblems);
      if (!mounted) return;
      if (ready == false) {
        await _stampMedicalReminder();
        await _recoverMedical();
        return;
      }
      if (ready != true) return;
      await _stampMedicalReminder();
    }

    try {
      await ref.read(workoutSessionProvider.notifier).startWorkout(exercises);
    } catch (e) {
      if (!mounted) return;
      final message = memberFacingError(
        e,
        'Could not start this workout. Try again.',
      );
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      if (message.toLowerCase().contains('medical') ||
          message.toLowerCase().contains('doctor')) {
        context.push('/app/health-safety');
      }
      return;
    }
    if (!mounted) return;
    context.push('/app/workout-log');
  }

  Future<void> _stampMedicalReminder() async {
    final now = DateTime.now();
    final iso =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    await ref.read(pocketMemberRepositoryProvider).updateRuntime({
      'last_medical_reminder_on': iso,
    });
  }

  Future<void> _recoverMedical() async {
    final prefs = ref.read(final9PrefsProvider).prefs;
    try {
      await ref
          .read(pocketMemberRepositoryProvider)
          .recoverMedicalProblems(prefs.medicalProblems);
      await ref.read(final9PrefsProvider.notifier).patch(
            prefs.copyWith(medicalProblems: const [], medicalConsent: true),
          );
      await ref.read(memberDashboardProvider.notifier).refresh();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(memberFacingError(e))),
        );
      }
      return;
    }
    if (mounted) context.push('/app/health-safety');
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
                      'Day ${planDayNumber(day, fallbackIndex: todayIdx)}',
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
                    : () {
                        return todayWorkoutSubtitle(
                          minutes: livePlanMinutes(
                            dashboard?.activePlan,
                            prefs.sessionMinutes,
                          ),
                          exercises: visible,
                          cardioEnabled: prefs.cardioEnabled,
                          proWorkoutEnabled: prefs.proWorkoutEnabled,
                          plan: dashboard?.activePlan,
                          profile: dashboard?.profile,
                        );
                      }(),
                style: const TextStyle(color: AppColors.muted, height: 1.35),
              ),
              if (_gymClasses.isNotEmpty) ...[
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
              if ('${dashboard?.activePlan['message'] ?? ''}'.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  '${dashboard!.activePlan['message']}'.trim(),
                  style: const TextStyle(color: AppColors.muted, height: 1.35),
                ),
              ],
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
              else
                PocketPrimaryButton(
                  label: 'Start workout',
                  busy: _starting,
                  onPressed: empty || _starting ? null : () => _start(visible),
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
    final content = ref.read(memberDashboardProvider).value?.content ?? const {};
    final title = contentCopy(content, 'medical.title', 'A quick health reminder');
    final body = contentCopy(
      content,
      'medical.body',
      _medicalLine(problems),
    );
    return showCanvasSheet<bool>(
      context: context,
      child: CanvasSheetBody(
        title: title,
        children: [
          Text(
            body,
            style: const TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 14),
          PocketPrimaryButton(
            label: 'OK',
            onPressed: () => Navigator.pop(context, true),
          ),
          const SizedBox(height: 8),
          PocketGhostButton(
            label: "I've recovered, remove it",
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
            onPressed: () async {
              final nav = Navigator.of(context);
              try {
                final live = await ref
                    .read(pocketMemberRepositoryProvider)
                    .fetchEquipment();
                final rows = live['equipment'];
                if (rows is List) {
                  await ref.read(pocketMemberRepositoryProvider).replaceEquipment(
                    [
                      for (final row in rows.whereType<Map>())
                        Map<String, dynamic>.from(row),
                    ],
                  );
                }
              } catch (_) {}
              if (nav.canPop()) nav.pop();
            },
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
            onPressed: () async {
              final nav = Navigator.of(context);
              final value = double.tryParse(weight.text.trim());
              if (value != null && value > 0) {
                try {
                  await ref.read(pocketMemberRepositoryProvider).updateProfile({
                    'weight_kg': value,
                  });
                } catch (_) {}
              }
              if (nav.canPop()) nav.pop();
            },
          ),
        ],
      ),
    );
    weight.dispose();
  }
}

String _medicalLine(List<String> problems) => medicalReminderLine(problems);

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
