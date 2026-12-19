import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/navigation/pocket_back.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/async_body.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../workout/domain/exercise_view.dart';
import '../../workout/presentation/exercise_thumb.dart';
import 'member_data_controller.dart';

class DayDetailScreen extends ConsumerWidget {
  const DayDetailScreen({super.key, required this.dayIndex});

  final int dayIndex;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final dayNumber = dayIndex <= 0 ? now.day : dayIndex;
    final title = '$dayNumber ${_month(now.month)}';
    final dashboard = ref.watch(memberDashboardProvider);
    final data = dashboard.value;
    final days = data?.planDays ?? const <Map<String, dynamic>>[];
    final planIdx = days.isEmpty
        ? 0
        : ((dayIndex <= 0 ? now.weekday - 1 : dayIndex - 1) % days.length);
    final day = days.isEmpty ? null : days[planIdx.clamp(0, days.length - 1)];
    final exercises = day == null
        ? const <Map<String, dynamic>>[]
        : [
            for (final raw in (day['exercises'] is List
                ? day['exercises'] as List
                : const []))
              if (raw is Map) Map<String, dynamic>.from(raw),
          ];
    final focus = planDayFocus(day, fallback: 'No plan day');

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: title,
              onBack: () => pocketBack(context, fallback: '/app/calendar-focus'),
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
                    if (exercises.isEmpty) ...[
                      const Text(
                        'No workout logged for this day yet.',
                        style: TextStyle(
                          color: AppColors.navy,
                          fontWeight: FontWeight.w800,
                          fontSize: 20,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'When you have an active plan, exercises for that day show here.',
                        style: TextStyle(color: AppColors.muted, height: 1.35),
                      ),
                    ] else ...[
                      Text(
                        'Day ${planIdx + 1} · $focus',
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
