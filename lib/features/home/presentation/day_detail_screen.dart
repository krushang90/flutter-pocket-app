import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/navigation/pocket_back.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';

class DayDetailScreen extends StatelessWidget {
  const DayDetailScreen({super.key, required this.dayIndex});

  final int dayIndex;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final dayNumber = dayIndex <= 0 ? now.day : dayIndex;
    final title = '$dayNumber ${_month(now.month)}';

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
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.peach,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'Workout done',
                      style: TextStyle(
                        color: AppColors.orange,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Day 2 · Chest + Triceps',
                    style: TextStyle(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w800,
                      fontSize: 20,
                    ),
                  ),
                  const Text(
                    '7 of 7 exercises · 58 min · ≈ 320 kcal',
                    style: TextStyle(color: AppColors.muted),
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
                        for (var i = 0; i < _rows.length; i++) ...[
                          if (i > 0) const Divider(height: 1, color: AppColors.border),
                          _row(context, _rows[i].$1, _rows[i].$2, null),
                        ],
                      ],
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

  static const _rows = [
    ('Bench Press', '3 x 10 · 40 kg'),
    ('Incline Dumbbell Press', '3 x 12 · 14 kg'),
    ('Cable Fly', '3 x 12 · 10 kg'),
    ('Triceps Pushdown', '3 x 12 · 20 kg'),
    ('Crunch', '3 x 15'),
    ('Elbow Plank', '45 s · 40 s · 60 s'),
    ('Treadmill', '15 min · ≈ 110 kcal'),
    ('Chest Stretch', '30 s'),
  ];

  Widget _row(
    BuildContext context,
    String title,
    String detail,
    Map<String, dynamic>? raw,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: InkWell(
        onTap: raw == null
            ? null
            : () => context.push('/app/workout-body', extra: raw),
        child: Row(
          children: [
            const Icon(Icons.check, color: AppColors.muted, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(color: AppColors.navy, fontWeight: FontWeight.w700),
              ),
            ),
            Text(detail, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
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
