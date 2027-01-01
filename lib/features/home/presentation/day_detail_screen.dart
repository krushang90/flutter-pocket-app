import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/navigation/pocket_back.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/async_body.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../workout/domain/exercise_view.dart';
import '../../workout/presentation/exercise_thumb.dart';
import '../data/pocket_member_repository.dart';
import '../domain/plan_calendar.dart';
import 'member_data_controller.dart';

class DayDetailScreen extends ConsumerWidget {
  const DayDetailScreen({
    super.key,
    this.date,
    this.planListIndex,
  });

  /// Calendar date when opened from a calendar or the week strip.
  final DateTime? date;

  /// Index into active `planDays` when opened from week plan list.
  final int? planListIndex;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboard = ref.watch(memberDashboardProvider);
    final data = dashboard.value;
    final days = data?.planDays ?? const <Map<String, dynamic>>[];
    final fromList = planListIndex != null;
    final on = date ?? data?.todayDate ?? DateTime.now();
    final slot = fromList ? null : data?.slotFor(on);
    final planIdx = fromList ? planListIndex : slot?.dayIndex;
    final day = planIdx != null && planIdx >= 0 && planIdx < days.length
        ? days[planIdx]
        : null;
    final dayNumber = planDayNumber(day, fallbackIndex: planIdx ?? 0);
    final title = fromList ? 'Day $dayNumber' : '${on.day} ${_month(on.month)}';
    final beforePlan = data?.hasActivePlan == true && slot?.isBeforePlan == true;
    Map<String, dynamic>? hit;
    if (!fromList) {
      for (final row in data?.calendarDays ?? const <Map<String, dynamic>>[]) {
        if (parsePlanDate(row['date']) == planDate(on)) hit = row;
      }
    }
    final trained = hit?['status'] == 'workout' || hit?['status'] == 'partly';
    final exercises = day == null
        ? const <Map<String, dynamic>>[]
        : [
            for (final raw in (day['exercises'] is List
                ? day['exercises'] as List
                : const []))
              if (raw is Map) Map<String, dynamic>.from(raw),
          ];
    final isRest = fromList
        ? planDayIsRest(day)
        : data?.hasActivePlan == true && slot?.isRest == true;
    final focus = planDayFocus(day, fallback: isRest ? 'Rest day' : 'No plan day');
    final restBody = contentCopy(
      data?.content ?? const {},
      'rest.body',
      'Today is a rest day in your plan. Come back on a workout day, or shift a missed workout here (up to 2 a week).',
    );

    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: title,
              onBack: () => pocketBack(
                    context,
                    fallback: planListIndex != null
                        ? '/app/week-plan'
                        : '/app/calendar-focus',
                  ),
            ),
            Expanded(
              child: AsyncBody(
                loading: dashboard.isLoading && data == null,
                error: dashboard.hasError && data == null ? dashboard.error : null,
                onRetry: () =>
                    ref.read(memberDashboardProvider.notifier).refresh(),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  children: [
                    if (beforePlan) ...[
                      const Text(
                        'Before your plan',
                        style: TextStyle(
                          color: AppColors.navy,
                          fontWeight: FontWeight.w800,
                          fontSize: 20,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        trained
                            ? 'You trained on this day with an earlier plan.'
                            : '${planStartsLine(data?.startsOn)} This day does not count as missed.',
                        style: const TextStyle(color: AppColors.muted, height: 1.35),
                      ),
                      if (trained) _stats(hit),
                    ] else if (isRest) ...[
                      Text(
                        fromList ? 'Day $dayNumber · Rest day' : 'Rest day',
                        style: const TextStyle(
                          color: AppColors.navy,
                          fontWeight: FontWeight.w800,
                          fontSize: 20,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        restBody,
                        style: const TextStyle(color: AppColors.muted, height: 1.35),
                      ),
                    ] else if (exercises.isEmpty) ...[
                      const Text(
                        'No workout logged for this day yet.',
                        style: TextStyle(
                          color: AppColors.navy,
                          fontWeight: FontWeight.w800,
                          fontSize: 20,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        data?.hasActivePlan == true
                            ? 'Your plan has no exercises for this day. Open Plan Setup to regenerate.'
                            : 'When you have an active plan, exercises for that day show here.',
                        style: const TextStyle(color: AppColors.muted, height: 1.35),
                      ),
                    ] else ...[
                      Text(
                        'Day $dayNumber · $focus',
                        style: const TextStyle(
                          color: AppColors.navy,
                          fontWeight: FontWeight.w800,
                          fontSize: 20,
                        ),
                      ),
                      Text(
                        '${exercises.length} exercises',
                        style: const TextStyle(color: AppColors.muted),
                      ),
                      if (!fromList) _stats(hit),
                      const SizedBox(height: 12),
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          children: [
                            for (var i = 0; i < exercises.length; i++) ...[
                              if (i > 0)
                                const Divider(height: 1, color: AppColors.border),
                              _row(context, exercises[i]),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const PocketMemberTabs(selected: 0),
          ],
        ),
      ),
    );
  }

  Widget _stats(Map<String, dynamic>? hit) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          'Done ${hit?['done'] ?? 0} · Skipped ${hit?['skipped'] ?? 0} · ${hit?['minutes'] ?? 0} min · ≈ ${hit?['kcal'] ?? 0} kcal',
          style: const TextStyle(color: AppColors.muted),
        ),
      );

  Widget _row(BuildContext context, Map<String, dynamic> raw) {
    final view = ExerciseView.fromMap(raw);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: InkWell(
        onTap: () => context.push('/app/workout-body', extra: raw),
        child: Row(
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
            Text(
              view.detailsLine,
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

String _month(int month) {
  const names = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return names[(month - 1).clamp(0, 11)];
}
