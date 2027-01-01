import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_exception_mapper.dart';
import '../../../core/notifications/phone_notifications.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_notice.dart';
import '../../auth/domain/auth_models.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../home/presentation/member_data_controller.dart';
import '../../plan_setup/data/final9_prefs_store.dart';
import '../../plan_setup/presentation/plan_ready_view.dart';

class PlanReadyScreen extends ConsumerStatefulWidget {
  const PlanReadyScreen({super.key});

  @override
  ConsumerState<PlanReadyScreen> createState() => _PlanReadyScreenState();
}

class _PlanReadyScreenState extends ConsumerState<PlanReadyScreen> {
  var _status = PlanReadyStatus.building;
  var _generated = false;
  var _leaving = false;
  String? _error;
  MemberDashboard? _dashboard;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _build());
  }

  void _fail(String? message) {
    if (!mounted) return;
    setState(() {
      _status = PlanReadyStatus.failed;
      _error = message;
    });
  }

  Future<void> _build() async {
    setState(() => _status = PlanReadyStatus.building);
    try {
      // A plan that is saved but did not load is only loaded again.
      if (!_generated) {
        final ok = await ref
            .read(authControllerProvider.notifier)
            .completePlanGeneration();
        if (!mounted) return;
        if (!ok) return _fail(ref.read(authControllerProvider).error);
        _generated = true;
      }
      await ref.read(memberDashboardProvider.notifier).refresh();
      if (!mounted) return;
      final loaded = ref.read(memberDashboardProvider);
      if (loaded.hasError) return _fail(memberFacingError(loaded.error));
      final data = loaded.value;
      if (data == null || !data.hasActivePlan) {
        return _fail('Your plan is saved but did not load. Try again.');
      }
      setState(() {
        _dashboard = data;
        _status = PlanReadyStatus.ready;
      });
    } catch (e) {
      _fail(memberFacingError(e));
    }
  }

  Future<void> _leave(String route) async {
    if (_leaving) return;
    _leaving = true;
    try {
      await _askReminder(route);
    } catch (e) {
      if (mounted) showPocketNotice(context, memberFacingError(e), error: true);
    } finally {
      _leaving = false;
    }
  }

  Future<void> _askReminder(String route) async {
    final router = GoRouter.of(context);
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
    // Closed without an answer: stay here.
    if (choice == null || !mounted) return;
    final saved = await ref.read(final9PrefsProvider.notifier).saveReminder(
          on: choice,
          hour: hour,
          minute: minute,
          base: prefs,
        );
    if (choice && saved) await PhoneNotifications.request();
    if (choice && !saved && mounted) {
      showPocketNotice(
        context,
        'Your reminder was not saved. Turn it on in Settings.',
        error: true,
      );
    }
    await ref.read(authControllerProvider.notifier).finishFirstPlanReminder();
    router.go(route);
  }

  @override
  Widget build(BuildContext context) {
    void edit() => _leave('/app/plan-setup');
    return PlanReadyView(
      status: _status,
      dashboard: _dashboard,
      fallbackMinutes: ref.watch(final9PrefsProvider).prefs.sessionMinutes,
      title: 'Your plan is ready!',
      error: _error,
      signupStep: true,
      primaryLabel: 'Start my plan',
      // Not awaited: the button would spin behind the reminder sheet.
      onPrimary: () {
        _leave(authStatusRoute(AuthStatus.authenticated));
      },
      onEdit: edit,
      onRetry: _build,
    );
  }
}
