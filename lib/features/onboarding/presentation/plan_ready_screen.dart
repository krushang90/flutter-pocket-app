import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/profile/member_profile.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../auth/domain/auth_models.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../home/presentation/member_data_controller.dart';
import '../../plan_setup/data/final9_prefs_store.dart';

class PlanReadyScreen extends ConsumerStatefulWidget {
  const PlanReadyScreen({super.key});

  @override
  ConsumerState<PlanReadyScreen> createState() => _PlanReadyScreenState();
}

class _PlanReadyScreenState extends ConsumerState<PlanReadyScreen> {
  var _started = false;
  var _asked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _build());
  }

  Future<void> _build() async {
    if (_started) return;
    _started = true;
    final ok =
        await ref.read(authControllerProvider.notifier).completePlanGeneration();
    if (!mounted || !ok) return;
    setState(() {});
    await _reminderSheet();
  }

  Future<void> _reminderSheet() async {
    if (_asked || !mounted) return;
    _asked = true;
    final prefs = await ref.read(final9PrefsStoreProvider).load();
    var hour = prefs.reminderHour;
    var minute = prefs.reminderMinute;
    if (hour == 7 && minute == 0) {
      hour = 6;
      minute = 30;
    }
    if (!mounted) return;
    final choice = await showCanvasSheet<bool>(
      context: context,
      child: StatefulBuilder(
        builder: (context, setSheet) {
          return CanvasSheetBody(
            title: 'Want a workout reminder?',
            children: [
              const Text(
                "We'll remind you on plan days only. You can change it any time in Settings → Off/On.",
                style: TextStyle(color: AppColors.muted, height: 1.35),
              ),
              const SizedBox(height: 14),
              const PocketFieldLabel('Usual time'),
              InkWell(
                onTap: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay(hour: hour, minute: minute),
                  );
                  if (picked == null) return;
                  setSheet(() {
                    hour = picked.hour;
                    minute = picked.minute;
                  });
                },
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    formatReminderTime(hour, minute),
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              PocketPrimaryButton(
                label: 'Yes, set time',
                onPressed: () => Navigator.pop(context, true),
              ),
              const SizedBox(height: 8),
              PocketGhostButton(
                label: 'Not now',
                onPressed: () => Navigator.pop(context, false),
              ),
            ],
          );
        },
      ),
    );
    if (!mounted) return;
    final enable = choice == true;
    await ref.read(final9PrefsProvider.notifier).patch(
          prefs.copyWith(
            reminderEnabled: enable,
            reminderHour: hour,
            reminderMinute: minute,
          ),
          markDirty: false,
        );
    await ref.read(authControllerProvider.notifier).finishFirstPlanReminder();
    if (!mounted) return;
    context.go(authStatusRoute(AuthStatus.authenticated));
  }

  String _summary(Final9Prefs prefs) {
    final goal = prefs.goal.toLowerCase().contains('fat')
        ? 'Fat Loss'
        : prefs.goal.toLowerCase().contains('muscle')
            ? 'Muscle Building'
            : 'Stay Fit';
    final area = switch (prefs.planType) {
      'upper_body' => 'Upper Body',
      'lower_body' => 'Lower Body',
      'custom' => 'Custom',
      _ => 'Full Body',
    };
    final profile = ref.read(memberDashboardProvider).value?.profile ?? {};
    final nested = memberProfileMap(profile);
    final experience =
        '${nested['experience_level'] ?? nested['experience'] ?? ''}'.toLowerCase();
    final level = experience.contains('begin')
        ? 'Beginner'
        : experience.contains('adv')
            ? 'Advanced'
            : 'Intermediate';
    final liveDays = ref.read(memberDashboardProvider).value?.planDays
            .where((d) => d['is_rest'] != true)
            .length ??
        0;
    final days = prefs.planType == 'custom'
        ? (liveDays > 0 ? '$liveDays days' : 'Custom days')
        : (liveDays > 0 ? '$liveDays days' : '5 days');
    return '$goal · $level · $area · $days · ${prefs.sessionMinutes} min';
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            const PocketStepBar(step: 15),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Your plan is ready!',
                      style: TextStyle(
                        color: AppColors.navy,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _summary(ref.watch(final9PrefsProvider).prefs),
                      style: const TextStyle(color: AppColors.muted, height: 1.35),
                    ),
                    if (auth.error != null) ...[
                      const SizedBox(height: 12),
                      Text(auth.error!, style: const TextStyle(color: AppColors.danger)),
                    ],
                    const Spacer(),
                    if (auth.busy)
                      const Center(
                        child: CircularProgressIndicator(color: AppColors.orange),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
