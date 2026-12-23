from pathlib import Path

ROOT = Path(r"d:\Rajesh Rajpoot\Projecs\Mobile Apps\GYM\flutter-pocket-app")


def patch_router():
    p = ROOT / "lib/app/router.dart"
    t = p.read_text(encoding="utf-8")
    if "week_plan_screen.dart" not in t:
        t = t.replace(
            "import '../features/home/presentation/muscle_focus_screen.dart';",
            "import '../features/home/presentation/muscle_focus_screen.dart';\n"
            "import '../features/home/presentation/week_plan_screen.dart';",
        )
    needle = """      GoRoute(
        path: '/app/calendar-focus',
        builder: (context, state) => const CalendarFocusScreen(),
      ),
      GoRoute(
        path: '/app/day-detail',"""
    insert = """      GoRoute(
        path: '/app/calendar-focus',
        builder: (context, state) => const CalendarFocusScreen(),
      ),
      GoRoute(
        path: '/app/week-plan',
        builder: (context, state) => const WeekPlanScreen(),
      ),
      GoRoute(
        path: '/app/day-detail',"""
    if "/app/week-plan" not in t:
        t = t.replace(needle, insert)
    old = """        builder: (context, state) {
          final extra = state.extra;
          final index = extra is int ? extra : int.tryParse('$extra') ?? 0;
          return DayDetailScreen(dayIndex: index);
        },"""
    new = """        builder: (context, state) {
          final extra = state.extra;
          if (extra is Map) {
            final map = Map<String, dynamic>.from(extra);
            final planList = map['planListIndex'];
            if (planList is int) {
              return DayDetailScreen(planListIndex: planList);
            }
          }
          final index = extra is int ? extra : int.tryParse('$extra') ?? 0;
          return DayDetailScreen(dayIndex: index);
        },"""
    if "planListIndex" not in t:
        t = t.replace(old, new)
    p.write_text(t, encoding="utf-8")
    print("router patched")


def patch_day_detail():
    p = ROOT / "lib/features/home/presentation/day_detail_screen.dart"
    t = p.read_text(encoding="utf-8")
    if "planListIndex" in t:
        print("day_detail already patched")
        return
    t = t.replace(
        """class DayDetailScreen extends ConsumerWidget {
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
    final weekday = DateTime(now.year, now.month, dayNumber).weekday;
    var planIdx = days.indexWhere(
      (d) => (d['day_index'] is num ? (d['day_index'] as num).toInt() : 0) == weekday,
    );
    if (planIdx < 0) {
      planIdx = days.isEmpty ? 0 : (weekday - 1).clamp(0, days.length - 1);
    }""",
        """class DayDetailScreen extends ConsumerWidget {
  const DayDetailScreen({
    super.key,
    this.dayIndex = 0,
    this.planListIndex,
  });

  final int dayIndex;
  final int? planListIndex;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final dashboard = ref.watch(memberDashboardProvider);
    final data = dashboard.value;
    final days = data?.planDays ?? const <Map<String, dynamic>>[];
    var planIdx = -1;
    if (planListIndex != null &&
        planListIndex! >= 0 &&
        planListIndex! < days.length) {
      planIdx = planListIndex!;
    }
    final dayNumber = planListIndex != null
        ? (days[planIdx]['day_index'] is num
            ? (days[planIdx]['day_index'] as num).toInt()
            : planIdx + 1)
        : (dayIndex <= 0 ? now.day : dayIndex);
    final title = planListIndex != null
        ? 'Day $dayNumber'
        : '$dayNumber ${_month(now.month)}';
    final weekday = DateTime(now.year, now.month, dayNumber).weekday;
    if (planIdx < 0) {
      planIdx = days.indexWhere(
        (d) =>
            (d['day_index'] is num ? (d['day_index'] as num).toInt() : 0) ==
            weekday,
      );
      if (planIdx < 0) {
        planIdx = days.isEmpty ? 0 : (weekday - 1).clamp(0, days.length - 1);
      }
    }""",
    )
    t = t.replace(
        "onBack: () => pocketBack(context, fallback: '/app/calendar-focus'),",
        "onBack: () => pocketBack(\n"
        "                    context,\n"
        "                    fallback: planListIndex != null\n"
        "                        ? '/app/week-plan'\n"
        "                        : '/app/calendar-focus',\n"
        "                  ),",
    )
    p.write_text(t, encoding="utf-8")
    print("day_detail patched")


def patch_home():
    p = ROOT / "lib/features/home/presentation/home_screen.dart"
    t = p.read_text(encoding="utf-8")
    if "View full week" in t:
        print("home already patched")
        return
    needle = """                      PocketPrimaryButton(
                        label: data?.today['medical_hold'] == true
                            ? 'Check with your doctor first'
                            : (strength.isEmpty ? 'Open workout' : 'Start workout'),
                        onPressed: data?.canStartWorkout == true ||
                                (data?.isRestDay == true &&
                                    data?.today['medical_hold'] != true)
                            ? _goWorkoutTab
                            : null,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),"""
    insert = """                      PocketPrimaryButton(
                        label: data?.today['medical_hold'] == true
                            ? 'Check with your doctor first'
                            : (strength.isEmpty ? 'Open workout' : 'Start workout'),
                        onPressed: data?.canStartWorkout == true ||
                                (data?.isRestDay == true &&
                                    data?.today['medical_hold'] != true)
                            ? _goWorkoutTab
                            : null,
                      ),
                      if (hasPlan) ...[
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: () => context.push('/app/week-plan'),
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.onNavy,
                              padding: EdgeInsets.zero,
                            ),
                            child: const Text(
                              'View full week ›',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),"""
    if needle not in t:
        raise SystemExit("home needle not found")
    p.write_text(t.replace(needle, insert), encoding="utf-8")
    print("home patched")


def patch_audit():
    p = ROOT / "scripts/screen-map-audit.cjs"
    t = p.read_text(encoding="utf-8")
    if "/app/week-plan" not in t:
        t = t.replace(
            "  '/app/calendar-focus',\n  '/app/day-detail',",
            "  '/app/calendar-focus',\n  '/app/week-plan',\n  '/app/day-detail',",
        )
        p.write_text(t, encoding="utf-8")
    print("audit patched")


def patch_plan_md():
    p = ROOT / "docs/PLAN.md"
    t = p.read_text(encoding="utf-8")
    if "H01b" not in t:
        t = t.replace(
            "| H01 | `/app/home` | `GET /sessions/today` + `/plans/active` + `/members/me/stats` | today `day_index` 1=Mon | `home.tip`, `rest.*`, `welcome.*` |\n| H02 |",
            "| H01 | `/app/home` | `GET /sessions/today` + `/plans/active` + `/members/me/stats` | today `day_index` 1=Mon | `home.tip`, `rest.*`, `welcome.*` |\n"
            "| H01b | `/app/week-plan` | `GET /plans/active` (via dashboard) | all `planDays` | CTA **View full week ›** on H01 |\n| H02 |",
        )
        p.write_text(t, encoding="utf-8")
    print("PLAN.md patched")


if __name__ == "__main__":
    patch_router()
    patch_day_detail()
    patch_home()
    patch_audit()
    patch_plan_md()