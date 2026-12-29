import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_exception_mapper.dart';
import '../../../core/storage/pocket_ui_store.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_notice.dart';
import '../../home/data/pocket_member_repository.dart';
import '../../home/presentation/member_data_controller.dart';
import '../../home/presentation/miss_day_prompt.dart';
import '../../plan_setup/data/final9_prefs_store.dart';
import '../../plan_setup/data/medical_copy.dart';
import 'workout_session_controller.dart';

var _startFlowBusy = false;

/// Shared Home + Workout start path. First tap shows busy on the caller.
Future<void> runMemberStartWorkout({
  required WidgetRef ref,
  required BuildContext context,
  required List<Map<String, dynamic>> exercises,
}) async {
  if (_startFlowBusy) return;
  _startFlowBusy = true;
  try {
    await _runMemberStartWorkoutInner(
      ref: ref,
      context: context,
      exercises: exercises,
    );
  } finally {
    _startFlowBusy = false;
  }
}

Future<void> _runMemberStartWorkoutInner({
  required WidgetRef ref,
  required BuildContext context,
  required List<Map<String, dynamic>> exercises,
}) async {
  if (!context.mounted) return;
  final existing = ref.read(workoutSessionProvider).session;
  if (existing != null) {
    context.push('/app/workout-log');
    return;
  }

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
      if (ok != true || !context.mounted) return;
      await ref.read(pocketUiProvider.notifier).patch(
            ui.copyWith(guardianConsent: true),
          );
    }
  }

  if (context.mounted) await promptMissedDayIfNeeded(ref, context);
  if (!context.mounted) return;
  if (dashboardCheckInDue(ref) && context.mounted) {
    await promptCheckInIfNeeded(ref, context);
  }
  if (!context.mounted) return;

  final days = ref.read(memberDashboardProvider).value?.daysAway ?? 0;
  var medicalShown = false;
  final today = ref.read(memberDashboardProvider).value?.today ?? {};
  final weeklyDue = today['weekly_medical_due'] == true;
  final startPrefs = ref.read(final9PrefsProvider).prefs;
  if (days >= 10 && context.mounted) {
    await context.push('/app/health-safety');
    if (!context.mounted) return;
    await ref.read(memberDashboardProvider.notifier).refresh();
  }
  if (!context.mounted) return;
  if ((weeklyDue || (days >= 10 && startPrefs.medicalProblems.isNotEmpty)) &&
      startPrefs.medicalProblems.isNotEmpty &&
      context.mounted) {
    final ready = await _medicalSheet(ref, context, startPrefs.medicalProblems);
    medicalShown = true;
    if (!context.mounted) return;
    if (ready == false) {
      await _stampMedicalReminder(ref);
      if (!context.mounted) return;
      await _recoverMedical(ref, context);
      return;
    }
    if (ready != true) return;
    await _stampMedicalReminder(ref);
  }
  if (days >= 10 && context.mounted) {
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
    if (choice == null || !context.mounted) return;
    if (days >= 30 && choice == 'return') {
      await _confirmReturnEquipmentAndWeight(ref, context);
    }
    var startLower = false;
    if (days >= 90 && context.mounted) {
      final experience =
          '${nested['experience'] ?? profile['experience'] ?? ''}'.toLowerCase();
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
    try {
      final returned = await ref
          .read(workoutSessionProvider.notifier)
          .startReturnWorkout(
            continuePlan: choice == 'continue',
            startLower: startLower,
          );
      if (returned != null) {
        if (!context.mounted) return;
        context.push('/app/workout-log');
        return;
      }
    } catch (_) {}
  }

  final holdPrefs = ref.read(final9PrefsProvider).prefs;
  final latestToday = ref.read(memberDashboardProvider).value?.today ?? today;
  if (latestToday['medical_hold'] == true ||
      (holdPrefs.medicalProblems.isNotEmpty && !holdPrefs.medicalConsent)) {
    if (!context.mounted) return;
    showPocketNotice(
      context,
      'Please check with your doctor before exercising.',
      error: true,
    );
    return;
  }

  if (!medicalShown &&
      holdPrefs.medicalProblems.isNotEmpty &&
      weeklyDue &&
      context.mounted) {
    final ready = await _medicalSheet(ref, context, holdPrefs.medicalProblems);
    if (!context.mounted) return;
    if (ready == false) {
      await _stampMedicalReminder(ref);
      if (!context.mounted) return;
      await _recoverMedical(ref, context);
      return;
    }
    if (ready != true) return;
    await _stampMedicalReminder(ref);
  }

  try {
    await ref.read(workoutSessionProvider.notifier).startWorkout(exercises);
  } catch (e) {
    if (!context.mounted) return;
    final message = memberFacingError(
      e,
      'Could not start this workout. Try again.',
    );
    showPocketNotice(context, message, error: true);
    if (message.toLowerCase().contains('medical') ||
        message.toLowerCase().contains('doctor')) {
      context.push('/app/health-safety');
    }
    return;
  }
  if (!context.mounted) return;
  context.push('/app/workout-log');
}

Future<void> _stampMedicalReminder(WidgetRef ref) async {
  final now = DateTime.now();
  final iso =
      '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  await ref.read(pocketMemberRepositoryProvider).updateRuntime({
    'last_medical_reminder_on': iso,
  });
}

Future<void> _recoverMedical(WidgetRef ref, BuildContext context) async {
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
    if (context.mounted) {
      showPocketNotice(context, memberFacingError(e), error: true);
    }
    return;
  }
  if (context.mounted) context.push('/app/health-safety');
}

Future<bool?> _medicalSheet(
  WidgetRef ref,
  BuildContext context,
  List<String> problems,
) {
  final content = ref.read(memberDashboardProvider).value?.content ?? const {};
  final title = contentCopy(content, 'medical.title', 'A quick health reminder');
  final body = contentCopy(
    content,
    'medical.body',
    medicalReminderLine(problems),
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

Future<void> _confirmReturnEquipmentAndWeight(
  WidgetRef ref,
  BuildContext context,
) async {
  if (!context.mounted) return;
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
  if (!context.mounted) return;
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
