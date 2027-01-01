import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/navigation/pocket_back.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/async_body.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../data/pocket_member_repository.dart';
import 'member_data_controller.dart';

class WeekPlanScreen extends ConsumerWidget {
  const WeekPlanScreen({super.key});

  int _exerciseCount(Map<String, dynamic>? day) {
    if (day == null) return 0;
    final list = day['exercises'];
    if (list is List) return list.length;
    final nested = day['workout_plan_exercises'];
    if (nested is List) return nested.length;
    return 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboard = ref.watch(memberDashboardProvider);
    final data = dashboard.value;
    final days = data?.planDays ?? const <Map<String, dynamic>>[];
    // A rest day outside the plan's own rest rows marks no row.
    final slot = data?.slotFor(data.todayDate);
    final todayIdx = data == null || slot!.isBeforePlan
        ? -1
        : slot.isWorkout ||
                (data.todayDayIndex < days.length &&
                    planDayIsRest(days[data.todayDayIndex]))
            ? data.todayDayIndex
            : -1;

    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: "This week's plan",
              onBack: () => pocketBack(context, fallback: '/app/home'),
            ),
            Expanded(
              child: AsyncBody(
                loading: dashboard.isLoading && data == null,
                error: dashboard.hasError && data == null ? dashboard.error : null,
                onRetry: () =>
                    ref.read(memberDashboardProvider.notifier).refresh(),
                child: days.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          contentCopy(
                            data?.content ?? const {},
                            'no_plan.body',
                            'Generate a plan in Plan Setup to see your week here.',
                          ),
                          style: const TextStyle(color: AppColors.muted, height: 1.35),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                        itemCount: days.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, i) {
                          final day = days[i];
                          final rest = planDayIsRest(day);
                          final focus = planDayFocus(
                            day,
                            fallback: rest ? 'Rest day' : 'Workout',
                          );
                          final count = _exerciseCount(day);
                          final isToday = i == todayIdx;
                          final dayNo = planDayNumber(day, fallbackIndex: i);

                          return Material(
                            color: isToday ? AppColors.peach : AppColors.card,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(
                                color: isToday ? AppColors.orange : AppColors.border,
                                width: isToday ? 1.5 : 1,
                              ),
                            ),
                            child: InkWell(
                              onTap: () => context.push(
                                '/app/day-detail',
                                extra: <String, dynamic>{'planListIndex': i},
                              ),
                              borderRadius: BorderRadius.circular(14),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Day $dayNo',
                                            style: TextStyle(
                                              color: isToday
                                                  ? AppColors.orange
                                                  : AppColors.navy,
                                              fontWeight: FontWeight.w800,
                                              fontSize: 16,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            focus,
                                            style: const TextStyle(
                                              color: AppColors.navy,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            rest
                                                ? 'Rest day'
                                                : '$count exercises',
                                            style: const TextStyle(
                                              color: AppColors.muted,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (isToday)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.orange,
                                          borderRadius: BorderRadius.circular(99),
                                        ),
                                        child: const Text(
                                          'Today',
                                          style: TextStyle(
                                            color: AppColors.onOrange,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ),
                                    const SizedBox(width: 4),
                                    const Icon(
                                      Icons.chevron_right,
                                      color: AppColors.muted,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}