import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception_mapper.dart';
import '../../../core/notifications/phone_notifications.dart';
import '../../../core/profile/member_profile.dart';
import '../../../core/storage/pocket_ui_store.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/async_body.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_logo.dart';
import '../../../core/widgets/pocket_notice.dart';
import '../data/pocket_member_repository.dart';
import '../../catalog/data/catalog_providers.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../plan_setup/data/final9_prefs_store.dart';
import '../../plan_setup/data/home_profile_options.dart';
import '../../workout/domain/exercise_view.dart';
import '../../workout/presentation/start_workout_flow.dart';
import '../../workout/presentation/workout_session_controller.dart';
import 'member_data_controller.dart';
import 'miss_day_prompt.dart';
import 'notifications_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  var _sheetsChecked = false;
  var _starting = false;
  var _h07Hidden = false;
  var _phoneNotificationsOff = false;

  static const _h07Key = 'h07_notifications_banner_until';

  void _goWorkoutTab() {
    final shell = StatefulNavigationShell.maybeOf(context);
    if (shell != null) {
      shell.goBranch(1);
    } else {
      context.go('/app/workout');
    }
  }

  Future<void> _startFromHome() async {
    if (_starting) return;
    final data = ref.read(memberDashboardProvider).value;
    if (data?.today['membership_ended'] == true ||
        data?.profile['membership_ended'] == true) {
      context.push('/app/plan-ended');
      return;
    }
    if (data?.canStartWorkout != true) {
      _goWorkoutTab();
      return;
    }
    setState(() => _starting = true);
    try {
      await runMemberStartWorkout(
        ref: ref,
        context: context,
        exercises: data?.exercises ?? const <Map<String, dynamic>>[],
      );
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowSheets());
    _loadH07Dismiss();
    _loadH07Permission();
  }

  Future<void> _loadH07Permission() async {
    final enabled = await PhoneNotifications.areEnabled();
    if (mounted) setState(() => _phoneNotificationsOff = !enabled);
  }

  Future<void> _loadH07Dismiss() async {
    final prefs = await SharedPreferences.getInstance();
    final until = prefs.getInt(_h07Key) ?? 0;
    if (!mounted) return;
    setState(() => _h07Hidden = until > DateTime.now().millisecondsSinceEpoch);
  }

  Future<void> _dismissH07() async {
    final prefs = await SharedPreferences.getInstance();
    final until = DateTime.now()
        .add(const Duration(days: 7))
        .millisecondsSinceEpoch;
    await prefs.setInt(_h07Key, until);
    if (mounted) setState(() => _h07Hidden = true);
  }

  Future<void> _maybeShowSheets() async {
    if (_sheetsChecked || !mounted) return;
    _sheetsChecked = true;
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
    if (!mounted) return;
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
        await ref
            .read(workoutSessionProvider.notifier)
            .finishWorkout(discarded: true);
      }
    }

    try {
      await ref.read(memberDashboardProvider.future);
    } catch (_) {}
    if (!mounted) return;
    final dash = ref.read(memberDashboardProvider).value;
    final days = dash?.daysAway ?? 0;
    final nested = memberProfileMap(dash?.profile ?? {});
    final content = dash?.content ?? const <String, String>{};
    final currentVersion = (content['legal.consent.version'] ?? '').trim();
    final storedVersion = '${nested['platform_consent_version'] ?? ''}'.trim();
    if (currentVersion.isNotEmpty && storedVersion != currentVersion) {
      final ok = await context.push<bool>('/app/new-consent');
      if (ok != true) {
        _sheetsChecked = false;
        return;
      }
    }
    if ('${nested['deletion_scheduled_at'] ?? ''}'.trim().isNotEmpty) {
      if (!mounted) return;
      final restore = await showCanvasSheet<bool>(
        context: context,
        child: CanvasSheetBody(
          title: 'Restore my account',
          children: [
            Text(
              'Your account is paused until ${nested['deletion_scheduled_at']}. Tap Restore my account to keep it, or Keep deletion to stay logged out.',
              style: const TextStyle(color: AppColors.muted, height: 1.35),
            ),
            const SizedBox(height: 14),
            PocketPrimaryButton(
              label: 'Restore my account',
              onPressed: () => Navigator.pop(context, true),
            ),
            const SizedBox(height: 8),
            PocketGhostButton(
              label: 'Keep deletion',
              onPressed: () => Navigator.pop(context, false),
            ),
          ],
        ),
      );
      if (restore == true) {
        try {
          await ref.read(pocketMemberRepositoryProvider).restoreAccount();
          await ref.read(memberDashboardProvider.notifier).refresh();
          if (!mounted) return;
          await showCanvasSheet<void>(
            context: context,
            child: CanvasSheetBody(
              title: 'Welcome back',
              children: [
                const Text(
                  'Your account is restored. Your plan and history are still here.',
                  style: TextStyle(color: AppColors.muted, height: 1.35),
                ),
                const SizedBox(height: 14),
                PocketPrimaryButton(
                  label: 'Continue',
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          );
        } catch (_) {}
      } else if (restore == false) {
        await ref.read(authControllerProvider.notifier).signOut();
        if (mounted) context.go('/login');
        return;
      }
    }

    if (!mounted) return;
    await promptMissedDayIfNeeded(ref, context);

    if (!mounted) return;
    if (days >= 10) {
      await context.push('/app/health-safety');
      if (!mounted) return;
      await ref.read(memberDashboardProvider.notifier).refresh();
      if (!mounted) return;
      await _returnFlow(days);
    }
    if (!mounted) return;
    if (dashboardCheckInDue(ref)) {
      await promptCheckInIfNeeded(ref, context);
    }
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
      var startLower = false;
      if (start == true) {
        await _confirmEquipmentAndWeight();
        if (days >= 90 && mounted) startLower = await _maybeDropLevel();
        try {
          await ref.read(pocketMemberRepositoryProvider).startReturnNestSession(
                continuePlan: false,
                startLower: startLower,
              );
        } catch (_) {}
      } else if (days >= 90 && mounted) {
        await _maybeDropLevel();
      }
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
        await ref
            .read(pocketMemberRepositoryProvider)
            .startReturnNestSession(continuePlan: choice == 'continue');
      } catch (_) {}
    }
  }

  Future<bool> _maybeDropLevel() async {
    final profile = ref.read(memberDashboardProvider).value?.profile ?? {};
    final nested = memberProfileMap(profile);
    final experience =
        '${nested['experience_level'] ?? nested['experience'] ?? ''}'
            .toLowerCase();
    if (experience.contains('begin')) return false;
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
    return drop == true;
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
            onPressed: () {
              final nav = Navigator.of(context);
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
            onPressed: () async {
              final nav = Navigator.of(context);
              final value = double.tryParse(weight.text.trim());
              if (value != null && value > 0) {
                try {
                  await ref.read(pocketMemberRepositoryProvider).updateProfile({
                    'weight_kg': value,
                  });
                  await ref.read(memberDashboardProvider.notifier).refresh();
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
    final dayNo = planDayNumber(day, fallbackIndex: todayIdx);
    final dayName = planDayFocus(
      day,
      fallback: data?.isRestDay == true ? 'Rest day' : 'Today',
    );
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
    final nestKind = '${data?.activePlan['plan_kind'] ?? ''}'
        .trim()
        .toLowerCase();
    final planLabel =
        nestKind == 'custom' || (nestKind.isEmpty && prefs.planType == 'custom')
        ? 'Custom'
        : 'Guided';

    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: AsyncBody(
          loading: dashboard.isLoading && data == null,
          error: dashboard.hasError && data == null ? dashboard.error : null,
          onRetry: () => ref.read(memberDashboardProvider.notifier).refresh(),
          child: RefreshIndicator(
            onRefresh: () =>
                ref.read(memberDashboardProvider.notifier).refresh(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const PocketLogo(height: 28),
                          const SizedBox(height: 4),
                          Text(
                            greetingForNow().toUpperCase(),
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _HomeBell(
                      unread: ref.watch(notificationUnreadProvider).value ?? 0,
                      onTap: () => context.push('/app/notifications'),
                    ),
                    const SizedBox(width: 8),
                    PocketSquareButton(
                      icon: Icons.help_outline,
                      onTap: () => context.push('/app/help'),
                      fill: AppColors.orange,
                      iconColor: AppColors.onOrange,
                      bordered: false,
                      semanticLabel: 'Help',
                    ),
                  ],
                ),
                const SizedBox(height: 2),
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.peach,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: const Color(0x66F26522)),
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
                  ],
                ),
                const SizedBox(height: 10),
                ..._membershipBanner(context, data),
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
                                  label: !hasPlan
                                      ? 'TODAY'
                                      : 'TODAY · DAY $dayNo OF ${_planWorkoutDays(data)}',
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  !hasPlan
                                      ? 'No active plan yet'
                                      : isRest
                                      ? 'Rest day'
                                      : dayName,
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
                                      : todayWorkoutSubtitle(
                                          minutes: livePlanMinutes(
                                            data?.activePlan,
                                            prefs.sessionMinutes,
                                          ),
                                          exercises: exercises,
                                          cardioEnabled: prefs.cardioEnabled,
                                          proWorkoutEnabled: prefs.proWorkoutEnabled,
                                          plan: data?.activePlan,
                                          profile: data?.profile,
                                        ),
                                  style: const TextStyle(
                                    color: AppColors.whiteMuted,
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (hasPlan && !isRest)
                            PocketMinutesRing(
                              minutes: livePlanMinutes(
                                data?.activePlan,
                                prefs.sessionMinutes,
                              ),
                            ),
                        ],
                      ),
                      if ('${data?.activePlan['message'] ?? ''}'
                          .trim()
                          .isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          '${data!.activePlan['message']}'.trim(),
                          style: const TextStyle(
                            color: AppColors.whiteMuted,
                            height: 1.3,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      PocketGradientButton(
                        height: 52,
                        busy: _starting,
                        onPressed: data?.today['membership_ended'] == true ||
                                data?.profile['membership_ended'] == true
                            ? () => context.push('/app/plan-ended')
                            : data?.canStartWorkout == true
                                ? _startFromHome
                                : (data?.isRestDay == true &&
                                        data?.today['medical_hold'] != true)
                                    ? _goWorkoutTab
                                    : null,
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                data?.today['membership_ended'] == true ||
                                        data?.profile['membership_ended'] == true
                                    ? 'Renew'
                                    : data?.today['medical_hold'] == true
                                    ? 'Check with your doctor first'
                                    : (strength.isEmpty
                                          ? 'Open workout'
                                          : 'Start workout'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            const Icon(Icons.play_arrow),
                          ],
                        ),
                      ),
                      if (hasPlan) ...[
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: () => context.push('/app/week-plan'),
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.onNavy,
                              padding: EdgeInsets.zero,
                            ),
                            child: const Text(
                              'View full week ›',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (!(ui.showMuscleGroups || ui.showCalories))
                  _OffCard(
                    text: 'Muscle focus is off · Turn on ›',
                    onTap: () => ref
                        .read(pocketUiProvider.notifier)
                        .patch(
                          ui.copyWith(
                            showMuscleGroups: true,
                            showCalories: true,
                          ),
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
                    dayNo: dayNo,
                    onRange: (range) async {
                      await ref
                          .read(pocketUiProvider.notifier)
                          .patch(ui.copyWith(statsRange: range));
                      await ref
                          .read(memberDashboardProvider.notifier)
                          .refresh();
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
                    weekDays: (data?.calendarDays.isNotEmpty == true)
                        ? data!.calendarDays
                        : (data?.weekDays ?? const []),
                    stats: data?.stats ?? const {},
                    onOpen: () => context.push('/app/calendar-focus'),
                    onDay: (day) => context.push('/app/day-detail', extra: day),
                  ),
                const SizedBox(height: 10),
                ..._h07Banner(),
                ..._customPlanTip(data, prefs.planType),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _h07Banner() {
    final remindersOn =
        ref.watch(final9PrefsProvider).prefs.reminderEnabled;
    if (!remindersOn || _h07Hidden || !_phoneNotificationsOff) return const [];
    return [
      Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        decoration: BoxDecoration(
          color: AppColors.peach,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: _turnOnH07,
                child: const Text(
                  'Phone notifications are off · Turn on',
                  style: TextStyle(
                    color: AppColors.navy,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            TextButton(
              onPressed: _dismissH07,
              child: const Text('Dismiss'),
            ),
          ],
        ),
      ),
    ];
  }

  Future<void> _turnOnH07() async {
    final granted = await PhoneNotifications.request();
    if (!mounted) return;
    if (granted) {
      setState(() => _phoneNotificationsOff = false);
      return;
    }
    await PhoneNotifications.openSettings();
    if (!mounted) return;
    showPocketNotice(
      context,
      'Settings → Apps → Pocket → Notifications',
    );
    await _loadH07Permission();
  }

  List<Widget> _customPlanTip(MemberDashboard? data, String planType) {
    final ui = ref.watch(pocketUiProvider);
    final guided = planType != 'custom' &&
        '${data?.activePlan['plan_kind'] ?? ''}'.toLowerCase() != 'custom';
    if (!guided || data?.hasActivePlan != true || ui.customPlanTipShown) {
      return const [];
    }
    return [
      Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        decoration: BoxDecoration(
          color: AppColors.peach,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            const Expanded(
              child: Text(
                'Tip Want to choose your own muscles for each day, or train 3, 4, 6 or 7 days a week? Try a Custom Plan in Plan Setup → Plan Type.',
                style: TextStyle(
                  color: AppColors.navy,
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                ),
              ),
            ),
            TextButton(
              onPressed: () {
                ref.read(pocketUiProvider.notifier).patch(
                      ui.copyWith(customPlanTipShown: true),
                    );
              },
              child: const Text('OK'),
            ),
          ],
        ),
      ),
    ];
  }
}

class _HomeBell extends StatelessWidget {
  const _HomeBell({required this.unread, required this.onTap});

  final int unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 40,
      height: 40,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          PocketSquareButton(
            icon: Icons.notifications_none,
            onTap: onTap,
            iconColor: AppColors.navy,
            semanticLabel: 'Notifications',
          ),
          if (unread > 0)
            Positioned(
              right: -2,
              top: -2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: const BoxDecoration(
                  color: AppColors.danger,
                  borderRadius: BorderRadius.all(Radius.circular(99)),
                ),
                child: Text(
                  unread > 9 ? '9+' : '$unread',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

List<Widget> _membershipBanner(BuildContext context, MemberDashboard? data) {
  final daysRaw =
      data?.today['membership_days_left'] ?? data?.profile['membership_days_left'];
  final days = daysRaw is num ? daysRaw.toInt() : int.tryParse('$daysRaw');
  final ended = data?.today['membership_ended'] == true ||
      data?.profile['membership_ended'] == true;
  if (!ended && days != 15 && days != 7 && days != 1) return const [];
  final expires =
      '${data?.today['membership_expires_at'] ?? data?.profile['membership_expires_at'] ?? ''}'
          .trim();
  final autoRenew = data?.today['membership_auto_renew'] == true ||
      data?.profile['membership_auto_renew'] == true;
  final date = expires.isEmpty ? 'the expiry date' : expires;
  final text = ended
      ? 'Your plan ended on $date.'
      : autoRenew
          ? 'Your plan renews on $date.'
          : days == null
              ? 'Your plan ends on $date.'
              : 'Plan ends $date · $days days left';
  return [
    Material(
      color: AppColors.peach,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0x66F26522)),
      ),
      child: InkWell(
        onTap: () => context.push(ended ? '/app/plan-ended' : '/app/membership'),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          child: Row(
            children: [
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: AppColors.orange,
                  shape: BoxShape.circle,
                ),
                child: const Text(
                  '!',
                  style: TextStyle(
                    color: AppColors.onOrange,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(
                    color: AppColors.navy,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                    fontSize: 13,
                  ),
                ),
              ),
              if (!ended && !autoRenew)
                FilledButton(
                  onPressed: () =>
                      context.push('/app/membership-change?intent=renew'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Renew'),
                ),
            ],
          ),
        ),
      ),
    ),
    const SizedBox(height: 10),
  ];
}

int _planWorkoutDays(MemberDashboard? data) {
  final days = data?.planDays ?? const <Map<String, dynamic>>[];
  var n = 0;
  for (final day in days) {
    if (!planDayIsRest(day)) n++;
  }
  return n == 0 ? (days.isEmpty ? 1 : days.length) : n;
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
        borderRadius: BorderRadius.circular(18),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            text,
            style: const TextStyle(
              color: AppColors.navy,
              fontWeight: FontWeight.w700,
            ),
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

class _RangeTab extends StatelessWidget {
  const _RangeTab({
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
      color: selected ? AppColors.card : AppColors.transparent,
      borderRadius: BorderRadius.circular(10),
      elevation: selected ? 1 : 0,
      shadowColor: const Color(0x14000000),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: selected ? AppColors.orange : AppColors.muted,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}

class _MuscleCard extends StatelessWidget {
  const _MuscleCard({
    required this.range,
    required this.showCalories,
    required this.showGroups,
    required this.stats,
    required this.dayNo,
    required this.onRange,
    required this.onOpen,
  });

  final String range;
  final bool showCalories;
  final bool showGroups;
  final Map<String, dynamic> stats;
  final int dayNo;
  final ValueChanged<String> onRange;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.cardLine),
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
                'Strength split by main muscle',
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: AppColors.track,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    for (final item in const [
                      ('last', 'Last'),
                      ('week', 'Week'),
                      ('month', 'Month'),
                      ('all', 'All'),
                    ])
                      Expanded(
                        child: _RangeTab(
                          label: item.$2,
                          selected: range == item.$1,
                          onTap: () => onRange(item.$1),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _StatBox(
                      label: 'Total burned',
                      value: showCalories
                          ? '≈ ${statsKcal(stats)} kcal'
                          : '100%',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _StatBox(
                      label: 'Workouts done',
                      value: '${statsWorkouts(stats)}',
                    ),
                  ),
                ],
              ),
              if (showGroups) ...[
                const SizedBox(height: 8),
                if (muscleRowsFromStats(stats).isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.peachSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text.rich(
                      TextSpan(
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 13,
                        ),
                        children: [
                          const TextSpan(text: 'Complete Day '),
                          TextSpan(
                            text: '$dayNo',
                            style: const TextStyle(
                              color: AppColors.navy,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const TextSpan(text: ' to unlock your first chart'),
                        ],
                      ),
                      textAlign: TextAlign.center,
                    ),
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
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
              ] else
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Calories burned',
                    style: TextStyle(
                      color: AppColors.navy,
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

class _CaloriesCard extends ConsumerWidget {
  const _CaloriesCard({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(memberDashboardProvider).value?.stats ?? const {};
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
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
    this.fill,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool valueFirst;
  final Color? fill;
  final Color? valueColor;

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
      style: TextStyle(
        color: valueColor ?? AppColors.navy,
        fontWeight: FontWeight.w800,
        fontSize: 18,
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: fill ?? AppColors.peachSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cardLine),
      ),
      child: Column(
        crossAxisAlignment: valueFirst
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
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
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.cardLine),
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
                  Expanded(
                    child: _StatBox(
                      label: 'Done',
                      value: '$workouts',
                      valueFirst: true,
                      fill: AppColors.peach,
                      valueColor: AppColors.orange,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _StatBox(
                      label: 'Partial',
                      value: '$partly',
                      valueFirst: true,
                      fill: const Color(0xFFFFF6D8),
                      valueColor: AppColors.calendarPartly,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _StatBox(
                      label: 'Rest',
                      value: '$rest',
                      valueFirst: true,
                      fill: const Color(0xFFEAF3FF),
                      valueColor: AppColors.navy,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _StatBox(
                      label: 'Missed',
                      value: '$absent',
                      valueFirst: true,
                      fill: const Color(0xFFFFEEEE),
                      valueColor: AppColors.danger,
                    ),
                  ),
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
                      ? (DateTime(
                              now.year,
                              now.month,
                              day,
                            ).isAfter(DateTime(now.year, now.month, now.day))
                            ? CanvasDayStatus.upcoming
                            : CanvasDayStatus.upcoming)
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
              const Center(child: CanvasCalendarLegend()),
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

class NewConsentScreen extends ConsumerStatefulWidget {
  const NewConsentScreen({super.key});

  @override
  ConsumerState<NewConsentScreen> createState() => _NewConsentScreenState();
}

class _NewConsentScreenState extends ConsumerState<NewConsentScreen> {
  var _agreed = false;
  var _busy = false;

  @override
  Widget build(BuildContext context) {
    final dash = ref.watch(memberDashboardProvider).value;
    final content = dash?.content ?? const <String, String>{};
    final version = (content['legal.consent.version'] ?? '').trim();
    final body = contentCopy(
      content,
      'legal.consent',
      'Before you start Pocket is a fitness platform that gives general workout plans. It is not medical advice. Please check with your doctor, physiotherapist or a qualified fitness professional before starting any workout or plan. Exercise within your limits and stop if you feel pain, dizziness or unwell. You use the workouts and plans at your own risk. Pocket is not responsible for any injury or health problem that results from using them. Your health answers (injuries and medical conditions) are used only to build a safe plan for you. Authorised Pocket staff can see them only to help you or fix a problem, and every view is recorded. Your app activity (log-ins, screens, workouts, payments, messages) is kept for 3 days so staff can help you or fix a problem, then deleted (your plan, workout history and payment records stay).',
    );
    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          children: [
            const Text(
              'Before you continue',
              style: TextStyle(
                color: AppColors.navy,
                fontSize: 26,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              body,
              style: const TextStyle(color: AppColors.muted, height: 1.4),
            ),
            const SizedBox(height: 16),
            PocketCheckRow(
              label: 'I have read and agree to the above.',
              value: _agreed,
              onChanged: (v) => setState(() => _agreed = v),
            ),
            const SizedBox(height: 16),
            PocketPrimaryButton(
              label: 'Continue',
              busy: _busy,
              onPressed: !_agreed || _busy
                  ? null
                  : () async {
                      setState(() => _busy = true);
                      try {
                        await ref
                            .read(pocketMemberRepositoryProvider)
                            .updateProfile({
                              'platform_consent_version': version,
                            });
                        await ref
                            .read(memberDashboardProvider.notifier)
                            .refresh();
                        if (context.mounted) context.pop(true);
                      } catch (_) {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
            ),
          ],
        ),
      ),
    );
  }
}

class DeletionRequestedScreen extends ConsumerWidget {
  const DeletionRequestedScreen({super.key, required this.deletionDate});

  final String deletionDate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final label = deletionDate.trim().isEmpty
        ? '30 days from today'
        : deletionDate;
    final content = ref.watch(catalogContentProvider).value ?? const {};
    final body = contentCopy(
      content,
      'delete.body',
      'Your account is paused until $label. Log in during that time and tap Restore my account to keep it.',
    );
    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Deletion requested',
                style: TextStyle(
                  color: AppColors.navy,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                body,
                style: const TextStyle(color: AppColors.muted, height: 1.4),
              ),
              const Spacer(),
              PocketPrimaryButton(
                label: 'Back to login',
                onPressed: () => context.go('/login'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
