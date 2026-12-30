import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/navigation/pocket_back.dart';
import '../../../core/storage/pocket_ui_store.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../catalog/data/catalog_providers.dart';
import 'home_screen.dart';
import 'member_data_controller.dart';

class MuscleFocusScreen extends ConsumerWidget {
  const MuscleFocusScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ui = ref.watch(pocketUiProvider);
    final stats = ref.watch(memberDashboardProvider).value?.stats ?? const {};
    final rows = muscleRowsFromStats(stats);
    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: 'Muscle focus',
              onBack: () => pocketBack(context, fallback: '/app/home'),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                children: [
                  Row(
                    children: [
                      for (final item in const [
                        ('last', 'Last workout'),
                        ('week', 'Week'),
                        ('month', 'Month'),
                        ('all', 'All time'),
                      ])
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: PocketPill(
                              label: item.$2,
                              selected: ui.statsRange == item.$1,
                              maxLines: 2,
                              onTap: () async {
                                await ref
                                    .read(pocketUiProvider.notifier)
                                    .patch(ui.copyWith(statsRange: item.$1));
                                await ref
                                    .read(memberDashboardProvider.notifier)
                                    .refresh();
                              },
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _box(
                          'Total burned',
                          ui.showCalories ? '≈ ${statsKcal(stats)} kcal' : '100%',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: _box('Workouts', '${statsWorkouts(stats)}')),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Builder(
                    builder: (context) {
                      final regions =
                          ref.watch(bodyMapCatalogProvider).value ?? const [];
                      if (regions.isEmpty) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Text(
                          regions
                              .map((row) => '${row['name'] ?? ''}'.trim())
                              .where((name) => name.isNotEmpty)
                              .join(' · '),
                          style: const TextStyle(
                            color: AppColors.muted,
                            height: 1.35,
                          ),
                        ),
                      );
                    },
                  ),
                  if (ui.showMuscleGroups)
                    if (rows.isEmpty)
                      const Text(
                        'Log a workout to see muscle focus.',
                        style: TextStyle(color: AppColors.muted),
                      )
                    else
                      for (final row in rows)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 88,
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
                                ui.showCalories
                                    ? '${(row.$2 * 100).round()}% · ≈ ${row.$3} kcal'
                                    : '${(row.$2 * 100).round()}%',
                                style: const TextStyle(color: AppColors.muted, fontSize: 12),
                              ),
                            ],
                          ),
                        )
                  else
                    const Text(
                      'Calories burned',
                      style: TextStyle(
                        color: AppColors.navy,
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                  const SizedBox(height: 8),
                  Text(statsCardioLine(stats), style: const TextStyle(color: AppColors.navy)),
                  const SizedBox(height: 4),
                  Text(
                    statsProLine(stats),
                    style: const TextStyle(color: AppColors.navy),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Estimates. Cardio and Pro Workout are not in the muscle %.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Show on this page and on Home',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                  _FocusCheck(
                    title: 'Show calories',
                    subtitle: 'Off: % only, no kcal (Muscle focus only)',
                    value: ui.showCalories,
                    onChanged: (v) => ref
                        .read(pocketUiProvider.notifier)
                        .patch(ui.copyWith(showCalories: v)),
                  ),
                  _FocusCheck(
                    title: 'Show muscle groups',
                    subtitle: 'Off: a Calories burned card instead',
                    value: ui.showMuscleGroups,
                    onChanged: (v) => ref
                        .read(pocketUiProvider.notifier)
                        .patch(ui.copyWith(showMuscleGroups: v)),
                  ),
                  const Text(
                    "Both off: Home shows 'Muscle focus is off · Turn on ›'",
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            PocketMemberTabs(selected: 0),
          ],
        ),
      ),
    );
  }

  Widget _box(String label, String value) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.peachSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
          Text(
            value,
            style: const TextStyle(
              color: AppColors.navy,
              fontWeight: FontWeight.w800,
              fontSize: 18,
            ),
          ),
        ],
      ),
    );
  }
}

class _FocusCheck extends StatelessWidget {
  const _FocusCheck({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                ],
              ),
            ),
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: value ? AppColors.orange : AppColors.transparent,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: value ? AppColors.orange : AppColors.border),
              ),
              child: value ? const Icon(Icons.check, size: 16, color: AppColors.onOrange) : null,
            ),
          ],
        ),
      ),
    );
  }
}
