import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/navigation/pocket_back.dart';
import '../../../core/storage/pocket_ui_store.dart';
import 'member_data_controller.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';

class CalendarFocusScreen extends ConsumerStatefulWidget {
  const CalendarFocusScreen({super.key});

  @override
  ConsumerState<CalendarFocusScreen> createState() => _CalendarFocusScreenState();
}

class _CalendarFocusScreenState extends ConsumerState<CalendarFocusScreen> {
  late DateTime _month;
  var _selected = 11;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    _selected = now.day;
  }

  @override
  Widget build(BuildContext context) {
    final ui = ref.watch(pocketUiProvider);
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final firstWeekday = DateTime(_month.year, _month.month, 1).weekday;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: 'Calendar',
              onBack: () => pocketBack(context, fallback: '/app/home'),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => setState(() {
                          _month = DateTime(_month.year, _month.month - 1);
                        }),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Expanded(
                        child: Text(
                          '${_monthName(_month.month)} ${_month.year}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.navy,
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => setState(() {
                          _month = DateTime(_month.year, _month.month + 1);
                        }),
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                  Text(
                    '1-${DateTime.now().day} ${_short(_month.month)} · ${DateTime.now().day} days so far',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.muted),
                  ),
                  const SizedBox(height: 12),
                  Builder(
                    builder: (context) {
                      final dash = ref.watch(memberDashboardProvider).value;
                      final rows = dash?.calendarDays ?? const <Map<String, dynamic>>[];
                      var workouts = 0, partly = 0, rest = 0, absent = 0;
                      for (final row in rows) {
                        final date = DateTime.tryParse('${row['date']}');
                        if (date == null ||
                            date.year != _month.year ||
                            date.month != _month.month) {
                          continue;
                        }
                        switch ('${row['status']}') {
                          case 'workout':
                            workouts++;
                          case 'partly':
                            partly++;
                          case 'absent':
                            absent++;
                          case 'rest':
                            rest++;
                        }
                      }
                      return Row(
                        children: [
                          Expanded(child: _Total(label: 'Workouts', value: '$workouts')),
                          const SizedBox(width: 6),
                          Expanded(child: _Total(label: 'Partly done', value: '$partly')),
                          const SizedBox(width: 6),
                          Expanded(child: _Total(label: 'Rest', value: '$rest')),
                          const SizedBox(width: 6),
                          Expanded(child: _Total(label: 'Absent', value: '$absent')),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  const CanvasWeekdayRow(),
                  const SizedBox(height: 6),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: firstWeekday - 1 + daysInMonth,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 7,
                      mainAxisSpacing: 6,
                      crossAxisSpacing: 6,
                    ),
                    itemBuilder: (context, index) {
                      if (index < firstWeekday - 1) return const SizedBox.shrink();
                      final day = index - (firstWeekday - 2);
                      final selected = day == _selected;
                      final now = DateTime.now();
                      final date = DateTime(_month.year, _month.month, day);
                      final dash = ref.watch(memberDashboardProvider).value;
                      final weekDays = (dash?.calendarDays.isNotEmpty == true)
                          ? dash!.calendarDays
                          : (dash?.weekDays ?? const <Map<String, dynamic>>[]);
                      final iso =
                          '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
                      Map<String, dynamic>? hit;
                      for (final row in weekDays) {
                        if ('${row['date']}' == iso) hit = row;
                      }
                      final status = hit == null
                          ? CanvasDayStatus.upcoming
                          : canvasDayStatusFromApi('${hit['status']}');
                      return GestureDetector(
                        onTap: () => setState(() => _selected = day),
                        child: CanvasDayCircle(
                          day: day,
                          status: status,
                          today: date.year == now.year &&
                              date.month == now.month &&
                              day == now.day,
                          selected: selected,
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  const CanvasCalendarLegend(),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.canvasGrey,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          () {
                            final dash = ref.watch(memberDashboardProvider).value;
                            final iso =
                                '${_month.year.toString().padLeft(4, '0')}-${_month.month.toString().padLeft(2, '0')}-${_selected.toString().padLeft(2, '0')}';
                            Map<String, dynamic>? hit;
                            for (final row in dash?.calendarDays ?? const <Map<String, dynamic>>[]) {
                              if ('${row['date']}' == iso) hit = row;
                            }
                            final status = '${hit?['status'] ?? ''}';
                            final label = switch (status) {
                              'workout' => 'Workout done',
                              'partly' => 'Partly done',
                              'rest' => 'Rest day',
                              'absent' => 'Absent',
                              _ => 'Plan day',
                            };
                            return '$_selected ${_monthName(_month.month)} · $label';
                          }(),
                          style: const TextStyle(
                            color: AppColors.navy,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          () {
                            final dash = ref.watch(memberDashboardProvider).value;
                            final days = dash?.planDays ?? const <Map<String, dynamic>>[];
                            if (days.isEmpty) return 'No plan day for this date yet.';
                            final weekday = DateTime(_month.year, _month.month, _selected).weekday;
                            var idx = days.indexWhere(
                              (d) =>
                                  (d['day_index'] is num
                                      ? (d['day_index'] as num).toInt()
                                      : 0) ==
                                  weekday,
                            );
                            if (idx < 0) {
                              idx = (weekday - 1).clamp(0, days.length - 1);
                            }
                            final day = days[idx];
                            final focus = planDayFocus(day, fallback: 'Plan day');
                            final ex = day['exercises'];
                            final count = ex is List ? ex.length : 0;
                            final iso =
                                '${_month.year.toString().padLeft(4, '0')}-${_month.month.toString().padLeft(2, '0')}-${_selected.toString().padLeft(2, '0')}';
                            Map<String, dynamic>? hit;
                            for (final row in dash?.calendarDays ?? const <Map<String, dynamic>>[]) {
                              if ('${row['date']}' == iso) hit = row;
                            }
                            final minutes = hit?['minutes'] ?? 0;
                            final kcal = hit?['kcal'] ?? 0;
                            return 'Day ${day['day_index'] ?? weekday} · $focus · $count exercises · $minutes min · ≈ $kcal kcal';
                          }(),
                          style: const TextStyle(color: AppColors.muted, height: 1.35),
                        ),
                        TextButton(
                          onPressed: () => context.push('/app/day-detail', extra: _selected),
                          child: const Text(
                            'See exercises ›',
                            style: TextStyle(
                              color: AppColors.orange,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'HOME',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      letterSpacing: 0.4,
                    ),
                  ),
                  InkWell(
                    onTap: () => ref
                        .read(pocketUiProvider.notifier)
                        .patch(ui.copyWith(calendarEnabled: !ui.calendarEnabled)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Show calendar on Home',
                                  style: TextStyle(
                                    color: AppColors.navy,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  "Off: Home shows 'Calendar is off · Turn on ›'",
                                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: ui.calendarEnabled ? AppColors.orange : AppColors.transparent,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: ui.calendarEnabled ? AppColors.orange : AppColors.border,
                              ),
                            ),
                            child: ui.calendarEnabled
                                ? const Icon(Icons.check, size: 16, color: AppColors.onOrange)
                                : null,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const PocketMemberTabs(selected: 0),
          ],
        ),
      ),
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.canvasGrey,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(color: AppColors.navy, fontWeight: FontWeight.w800),
          ),
          Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 11)),
        ],
      ),
    );
  }
}

String _monthName(int month) {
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

String _short(int month) {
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
