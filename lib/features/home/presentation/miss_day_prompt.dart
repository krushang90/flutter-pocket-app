import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_exception_mapper.dart';
import '../../../core/storage/pocket_ui_store.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_notice.dart';
import '../../plan_setup/data/final9_prefs_store.dart';
import '../../plan_setup/data/home_profile_options.dart';
import '../data/pocket_member_repository.dart';
import 'member_data_controller.dart';

bool dashboardCheckInDue(WidgetRef ref) {
  final checkIn = ref.read(memberDashboardProvider).value?.today['check_in'];
  return checkIn is Map && checkIn['show'] == true;
}

/// The missed day the backend wants an answer for. Never in the first week.
int? missedDayToAsk(Map<String, dynamic> today) {
  final missed = today['missed_day_index'];
  return missed is num &&
          today['can_shift'] == true &&
          today['first_week'] != true
      ? missed.toInt()
      : null;
}

/// Rule 9: ask to repeat a missed day. Closing the sheet counts as Yes.
Future<void> promptMissedDayIfNeeded(WidgetRef ref, BuildContext context) async {
  final today = ref.read(memberDashboardProvider).value?.today ?? const {};
  // Today did not load: nothing is known, so ask and clear nothing.
  if (today.isEmpty) return;
  final ui = ref.read(pocketUiProvider);
  final dayIndex = missedDayToAsk(today);
  if (dayIndex == null) {
    if (ui.pendingRepeatDay != null) {
      await ref
          .read(pocketUiProvider.notifier)
          .patch(ui.copyWith(clearPendingRepeat: true));
    }
    return;
  }
  final repeat = await showCanvasSheet<bool>(
    context: context,
    child: CanvasSheetBody(
      title: 'You missed Day $dayIndex. Do you want to do Day $dayIndex today?',
      children: [
        const Text(
          'Yes repeats that day. No goes to today\'s workout. Closing this counts as Yes.',
          style: TextStyle(color: AppColors.muted, height: 1.35),
        ),
        const SizedBox(height: 14),
        PocketPrimaryButton(
          label: 'Yes, do Day $dayIndex',
          onPressed: () => Navigator.pop(context, true),
        ),
        const SizedBox(height: 8),
        PocketGhostButton(
          label: 'No, go to today\'s workout',
          onPressed: () => Navigator.pop(context, false),
        ),
      ],
    ),
  );
  final shift = repeat != false;
  var shiftsUsed = ui.weekShiftsUsed;
  try {
    final miss = await ref.read(pocketMemberRepositoryProvider).resolveMissDay(
          dayIndex: dayIndex,
          shift: shift,
        );
    final apiShifts = miss['shifts_used'];
    if (apiShifts is num) {
      shiftsUsed = apiShifts.toInt();
    } else if (shift) {
      shiftsUsed = ui.weekShiftsUsed + 1;
    }
  } catch (e) {
    // Refused or not sent: no shift was used.
    if (context.mounted) {
      showPocketNotice(
        context,
        memberFacingError(e, 'Could not save your answer. Try again.'),
        error: true,
      );
    }
  }
  await ref.read(pocketUiProvider.notifier).patch(
        ui.copyWith(
          clearPendingRepeat: true,
          weekShiftsUsed: shiftsUsed,
        ),
      );
  await ref.read(memberDashboardProvider.notifier).refresh();
}

/// Rule 17: check-in at the start of the next session.
Future<void> promptCheckInIfNeeded(
  WidgetRef ref,
  BuildContext context, {
  bool force = false,
}) async {
  if ((!force && !dashboardCheckInDue(ref)) || !context.mounted) return;
  final checkIn = ref.read(memberDashboardProvider).value?.today['check_in'];
  final message = checkIn is Map
      ? '${checkIn['message'] ?? "That's okay! Want to adjust your plan?"}'
      : "That's okay! Want to adjust your plan?";
  final choice = await showCanvasSheet<String>(
    context: context,
    child: CanvasSheetBody(
      title: "We noticed your last few sessions weren't finished.",
      children: [
        Text(
          message,
          style: const TextStyle(color: AppColors.muted, height: 1.35),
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
  if (choice != null) {
    try {
      await ref.read(pocketMemberRepositoryProvider).recordCheckIn(choice);
    } catch (_) {}
  }
  await ref.read(memberDashboardProvider.notifier).refresh();
  if (!context.mounted || choice == null) return;
  if (choice == 'sessions too long' || choice == 'too tiring') {
    await _offerShorterSession(ref, context);
  } else if (choice == 'pain') {
    context.push('/app/health-safety');
  } else if (choice == 'machines busy') {
    showPocketNotice(
      context,
      'You can swap an exercise for today with Machine busy / not available today.',
    );
  }
}

Future<void> _offerShorterSession(WidgetRef ref, BuildContext context) async {
  final prefs = ref.read(final9PrefsProvider).prefs;
  final current = prefs.sessionMinutes;
  final shorter = kPlanSetupDurationMinutes
      .where((m) => m < current && m >= 45)
      .toList();
  if (shorter.isEmpty) {
    if (context.mounted) context.push('/app/plan-setup');
    return;
  }
  final picked = await showCanvasSheet<int>(
    context: context,
    child: CanvasSheetBody(
      title: 'Shorter session times',
      children: [
        const Text(
          'Pick a shorter time. Choosing one makes a new plan. Your level stays the same.',
          style: TextStyle(color: AppColors.muted, height: 1.35),
        ),
        const SizedBox(height: 12),
        for (final minutes in shorter)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: PocketGhostButton(
              label: '$minutes min',
              onPressed: () => Navigator.pop(context, minutes),
            ),
          ),
      ],
    ),
  );
  if (picked == null || !context.mounted) return;
  try {
    await ref.read(final9PrefsProvider.notifier).patch(
          prefs.copyWith(sessionMinutes: picked),
        );
    await ref.read(pocketMemberRepositoryProvider).updateProfile({
      'session_duration_min': picked,
    });
    await ref.read(pocketMemberRepositoryProvider).generatePlan();
    await ref.read(memberDashboardProvider.notifier).refresh();
    if (context.mounted) {
      showPocketNotice(context, 'New plan ready at $picked min.');
    }
  } catch (e) {
    if (context.mounted) {
      showPocketNotice(context, memberFacingError(e), error: true);
    }
  }
}
