import 'package:material_ui/material_ui.dart';

import '../../../core/profile/member_profile.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../home/data/pocket_member_repository.dart';
import '../../home/domain/plan_calendar.dart';
import '../../home/presentation/member_data_controller.dart';
import '../data/home_profile_options.dart';

const _green = Color(0xFF16A34A);
const _greenSoft = Color(0xFFECFDF3);
const _greenLine = Color(0xFFBBF7D0);
const _greenOnNavy = Color(0xFF86EFAC);
const _headerFill = Color(0xFFFAFBFC);
const _blue = Color(0xFF2563EB);
const _blueSoft = Color(0xFFEFF6FF);
const _blueLine = Color(0xFFBFDBFE);

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// One line of the schedule: a workout day, or rest days in a row.
class PlanReadyRow {
  const PlanReadyRow({
    required this.dayNumbers,
    required this.title,
    required this.rest,
  });

  /// `day_index` values: 1 is Monday, 7 is Sunday.
  final List<int> dayNumbers;
  final String title;
  final bool rest;
}

List<PlanReadyRow> planReadyRows(List<Map<String, dynamic>> days) {
  final byNumber = {
    for (var i = 0; i < days.length; i++)
      planDayNumber(days[i], fallbackIndex: i): days[i],
  };
  if (byNumber.isEmpty) return const [];
  final rows = <PlanReadyRow>[];
  var rest = <int>[];
  void closeRest() {
    if (rest.isEmpty) return;
    rows.add(PlanReadyRow(dayNumbers: rest, title: _restTitle(rest), rest: true));
    rest = [];
  }

  // A weekday the plan does not list is a rest day.
  for (var n = 1; n <= 7; n++) {
    final day = byNumber[n];
    if (day == null || planDayIsRest(day)) {
      rest.add(n);
      continue;
    }
    closeRest();
    rows.add(
      PlanReadyRow(dayNumbers: [n], title: planDayFocus(day), rest: false),
    );
  }
  closeRest();
  return rows;
}

String _restTitle(List<int> days) => switch (days.length) {
      1 => _weekdays[days.first - 1],
      2 => '${_weekdays[days.first - 1]} & ${_weekdays[days.last - 1]}',
      _ => '${_weekdays[days.first - 1]} – ${_weekdays[days.last - 1]}',
    };

List<int> _workoutNumbers(List<PlanReadyRow> rows) => [
      for (final row in rows)
        if (!row.rest) row.dayNumbers.single,
    ];

/// "Mon – Fri" when the workout days are in a row, else "4 days".
String planReadyRange(List<PlanReadyRow> rows) {
  final days = _workoutNumbers(rows);
  if (days.isEmpty) return '';
  String short(int n) => _weekdays[n - 1].substring(0, 3);
  if (days.length == 1) return short(days.single);
  return days.last - days.first == days.length - 1
      ? '${short(days.first)} – ${short(days.last)}'
      : '${days.length} days';
}

/// Today if it is a workout day, else the next one. Null without workouts.
int? planReadyFirstDay(List<PlanReadyRow> rows, int weekday) {
  final days = _workoutNumbers(rows);
  if (days.isEmpty) return null;
  return days.firstWhere((n) => n >= weekday, orElse: () => days.first);
}

/// The workouts of a Tuesday to Sunday start, until the first Sunday: real
/// weekday and plan day number. Null in a normal week.
List<({int weekday, int day})>? planReadyFirstWeek(MemberDashboard data) {
  final startsOn = data.startsOn;
  if (startsOn == null || !data.isFirstWeek) return null;
  final out = <({int weekday, int day})>[];
  for (var d = startsOn;
      !d.isAfter(planWeekSunday(startsOn));
      d = d.add(const Duration(days: 1))) {
    final slot = planSlotFor(d, days: data.planDays, startsOn: startsOn);
    final index = slot.dayIndex;
    if (!slot.isWorkout || index == null) continue;
    out.add((
      weekday: d.weekday,
      day: planDayNumber(data.planDays[index], fallbackIndex: index),
    ));
  }
  return out;
}

/// The values on the navy card, read from the saved plan.
class PlanReadySummary {
  const PlanReadySummary({
    required this.goal,
    required this.level,
    required this.split,
    required this.minutes,
    required this.tailored,
    required this.message,
  });

  factory PlanReadySummary.of(MemberDashboard dashboard, int fallbackMinutes) {
    final plan = dashboard.activePlan;
    final member = memberProfileMap(dashboard.profile);
    String text(Object? value) => '${value ?? ''}'.trim();
    final goal = normalizeProfileGoal(
      text(plan['goal']).isEmpty ? text(member['goal']) : text(plan['goal']),
    );
    final kind = text(plan['plan_kind']).toLowerCase();
    final place = text(member['training_place'] ?? member['train_place']);
    return PlanReadySummary(
      goal: switch (goal) {
        'fat_loss' => 'Fat Loss',
        'muscle_building' => 'Muscle Building',
        _ => 'Stay Fit',
      },
      level: memberLevelLabel(
        text(plan['level']).isEmpty
            ? dashboard.profile
            : {'experience_level': plan['level']},
      ),
      split: kind == 'custom'
          ? 'Custom'
          : switch (text(plan['area']).toLowerCase()) {
              'upper_body' => 'Upper Body',
              'lower_body' => 'Lower Body',
              _ => 'Full Body',
            },
      minutes: livePlanMinutes(plan, fallbackMinutes),
      // `section4` is the backend's plan without equipment.
      tailored: kind == 'section4' || place == 'none'
          ? 'Tailored to your goal and level. No equipment needed.'
          : place == 'gym'
              ? 'Tailored to your goal, level and gym equipment.'
              : place == 'home'
                  ? 'Tailored to your goal, level and home equipment.'
                  : 'Tailored to your goal and level.',
      message: text(plan['message']),
    );
  }

  final String goal;
  final String level;
  final String split;
  final int minutes;
  final String tailored;
  final String message;
}

enum PlanReadyStatus { building, failed, ready }

/// Shared by signup step 15 and the new plan from Plan Setup.
class PlanReadyView extends StatelessWidget {
  const PlanReadyView({
    super.key,
    required this.status,
    required this.dashboard,
    required this.fallbackMinutes,
    required this.title,
    required this.primaryLabel,
    required this.onPrimary,
    required this.onEdit,
    required this.onRetry,
    this.error,
    this.note,
    this.signupStep = false,
    this.onBackToSetup,
    this.tabs,
    this.weekday,
  });

  final PlanReadyStatus status;

  /// Needed for [PlanReadyStatus.ready] only.
  final MemberDashboard? dashboard;
  final int fallbackMinutes;
  final String title;
  final String primaryLabel;
  final VoidCallback onPrimary;

  /// "Edit preferences" and the back button.
  final VoidCallback onEdit;
  final VoidCallback onRetry;
  final String? error;
  final String? note;
  final bool signupStep;

  /// Way out while building or after a failure. Signup has none.
  final VoidCallback? onBackToSetup;
  final Widget? tabs;

  /// Today, 1 to 7. Set in tests.
  final int? weekday;

  @override
  Widget build(BuildContext context) {
    final data = dashboard;
    final ready = status == PlanReadyStatus.ready && data != null;
    final back = ready ? onEdit : onBackToSetup;
    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: ready ? 'Plan Ready' : 'Your plan',
              subtitle: signupStep
                  ? 'Step 15 of 15${ready ? ' · Complete' : ''}'
                  : null,
              showBack: back != null,
              onBack: back,
              trailing: ready
                  ? const _Pill(
                      label: '100%',
                      color: _green,
                      fill: _greenSoft,
                      line: _greenLine,
                    )
                  : null,
            ),
            if (signupStep)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: const LinearProgressIndicator(
                    minHeight: 6,
                    value: 1,
                    color: AppColors.orange,
                  ),
                ),
              ),
            Expanded(
              child: ready
                  ? _Ready(
                      data: data,
                      summary: PlanReadySummary.of(data, fallbackMinutes),
                      title: title,
                      note: note,
                      weekday: weekday ?? DateTime.now().weekday,
                    )
                  : _Waiting(
                      failed: status == PlanReadyStatus.failed,
                      error: error,
                    ),
            ),
            if (ready)
              _BottomBar(
                children: [
                  PocketGradientButton(
                    onPressed: onPrimary,
                    height: 52,
                    child: Row(
                      children: [
                        Expanded(child: Text(primaryLabel)),
                        const Icon(Icons.arrow_forward, size: 20),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: onEdit,
                    child: const Text(
                      'Edit preferences',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              )
            else if (status == PlanReadyStatus.failed || onBackToSetup != null)
              _BottomBar(
                children: [
                  if (status == PlanReadyStatus.failed)
                    PocketPrimaryButton(label: 'Try again', onPressed: onRetry),
                  if (status == PlanReadyStatus.failed && onBackToSetup != null)
                    const SizedBox(height: 8),
                  if (onBackToSetup != null)
                    PocketGhostButton(
                      label: 'Back to Plan Setup',
                      onPressed: onBackToSetup,
                    ),
                  const SizedBox(height: 12),
                ],
              ),
            ?tabs,
          ],
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      decoration: const BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Column(children: children),
    );
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting({required this.failed, required this.error});

  final bool failed;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            if (failed)
              const Icon(Icons.error_outline, color: AppColors.orange, size: 48)
            else
              const CircularProgressIndicator(color: AppColors.orange),
            const SizedBox(height: 18),
            Text(
              failed ? 'We could not finish your plan' : 'Building your plan…',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.navy,
                fontSize: 24,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              failed
                  ? (error ?? 'Something went wrong. Try again.')
                  : 'Picking exercises for your goal, level and equipment.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, height: 1.35),
            ),
          ],
        ),
      ),
    );
  }
}

class _Ready extends StatelessWidget {
  const _Ready({
    required this.data,
    required this.summary,
    required this.title,
    required this.note,
    required this.weekday,
  });

  final MemberDashboard data;
  final PlanReadySummary summary;
  final String title;
  final String? note;
  final int weekday;

  @override
  Widget build(BuildContext context) {
    final rows = planReadyRows(data.planDays);
    final workouts = _workoutNumbers(rows).length;
    final firstWeek = planReadyFirstWeek(data);
    final notes = [
      if (firstWeek != null)
        firstWeek.isEmpty
            ? 'Your first workout is on Monday.'
            : 'First week: ${[for (final w in firstWeek) shortWeekday(w.weekday)].join(', ')}. '
                'From Monday, your plan follows the days below.',
      if (summary.message.isNotEmpty) summary.message,
      ?note,
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
      children: [
        _Hero(summary: summary, title: title, workouts: workouts),
        for (final text in notes)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
            child: Text(
              text,
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ),
        if (rows.isNotEmpty) ...[
          const SizedBox(height: 14),
          _Schedule(
            rows: rows,
            workouts: workouts,
            minutes: summary.minutes,
            first: firstWeek == null
                ? planReadyFirstDay(rows, weekday)
                : firstWeek.isEmpty
                    ? planReadyFirstDay(rows, DateTime.monday)
                    : firstWeek.first.day,
            firstWeekday: firstWeek == null || firstWeek.isEmpty
                ? null
                : firstWeek.first.weekday,
          ),
        ],
        const SizedBox(height: 12),
        const IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _Tile(
                  icon: Icons.timer_outlined,
                  color: AppColors.orange,
                  fill: AppColors.peach,
                  line: AppColors.ringTrack,
                  title: 'Guided sets',
                  text: 'Set & rest timers',
                ),
              ),
              SizedBox(width: 8),
              Expanded(
                child: _Tile(
                  icon: Icons.swap_horiz,
                  color: _blue,
                  fill: _blueSoft,
                  line: _blueLine,
                  title: 'Flexible swap',
                  text: 'Swap an exercise',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.summary,
    required this.title,
    required this.workouts,
  });

  final PlanReadySummary summary;
  final String title;
  final int workouts;

  @override
  Widget build(BuildContext context) {
    final days = '$workouts ${workouts == 1 ? 'day' : 'days'}';
    return PocketHeroCard(
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _Pill(
                      label: 'PERSONALIZED PLAN',
                      icon: Icons.check,
                      color: _greenOnNavy,
                      fill: Color(0x2922C55E),
                      line: Color(0x6622C55E),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      title,
                      style: const TextStyle(
                        color: AppColors.onNavy,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      summary.tailored,
                      style: const TextStyle(
                        color: AppColors.whiteMuted,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Container(
                width: 60,
                height: 60,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.orange, width: 5),
                ),
                child: const FittedBox(
                  child: Column(
                    children: [
                      Icon(Icons.check, color: AppColors.onNavy, size: 20),
                      Text(
                        '100%',
                        style: TextStyle(
                          color: AppColors.orangeLight,
                          fontWeight: FontWeight.w800,
                          fontSize: 10,
                          height: 1,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _pair(_Fact('GOAL', summary.goal), _Fact('LEVEL', summary.level)),
          const SizedBox(height: 8),
          _pair(
            _Fact('SPLIT', summary.split),
            _Fact(
              'DURATION',
              workouts == 0
                  ? '${summary.minutes} min'
                  : '$days · ${summary.minutes} min',
              highlight: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _pair(Widget left, Widget right) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: left),
            const SizedBox(width: 8),
            Expanded(child: right),
          ],
        ),
      );
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value, {this.highlight = false});

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x24FFFFFF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: AppColors.whiteMuted,
              fontWeight: FontWeight.w700,
              fontSize: 10,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              color: highlight ? AppColors.orangeLight : AppColors.onNavy,
              fontWeight: FontWeight.w800,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}

class _Schedule extends StatelessWidget {
  const _Schedule({
    required this.rows,
    required this.workouts,
    required this.minutes,
    required this.first,
    this.firstWeekday,
  });

  final List<PlanReadyRow> rows;
  final int workouts;
  final int minutes;
  final int? first;

  /// Real weekday of the first workout when it is not the row's own.
  final int? firstWeekday;

  @override
  Widget build(BuildContext context) {
    final range = planReadyRange(rows);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: PocketDecor.cardShadow,
      ),
      child: Material(
        color: AppColors.card,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.border),
        ),
        child: Column(
          children: [
            Container(
              color: _headerFill,
              padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'YOUR $workouts-DAY SCHEDULE',
                      style: const TextStyle(
                        color: AppColors.navy,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                  if (range.isNotEmpty)
                    _Pill(
                      label: range,
                      color: AppColors.orangeDeep,
                      fill: AppColors.peach,
                      line: AppColors.ringTrack,
                    ),
                ],
              ),
            ),
            for (final row in rows) ...[
              const Divider(height: 1, thickness: 1, color: AppColors.cardLine),
              _DayRow(
                row: row,
                minutes: minutes,
                first: !row.rest && row.dayNumbers.single == first,
                firstWeekday: firstWeekday,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({
    required this.row,
    required this.minutes,
    required this.first,
    this.firstWeekday,
  });

  final PlanReadyRow row;
  final int minutes;
  final bool first;
  final int? firstWeekday;

  @override
  Widget build(BuildContext context) {
    final rest = row.rest;
    return Container(
      color: first
          ? AppColors.peachSoft
          : rest
              ? _headerFill
              : null,
      padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: rest ? AppColors.restFill : AppColors.chipGrey,
              gradient: first ? PocketDecor.orangeGradient : null,
              borderRadius: BorderRadius.circular(9),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                rest ? 'R' : 'D${row.dayNumbers.single}',
                style: TextStyle(
                  color: first
                      ? AppColors.onOrange
                      : rest
                          ? AppColors.muted
                          : AppColors.navy,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: rest ? AppColors.muted : AppColors.navy,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    height: 1.2,
                  ),
                ),
                if (!rest)
                  // Beside the weekday: live muscle names need the full line.
                  Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        _weekdays[((first ? firstWeekday : null) ??
                                row.dayNumbers.single) -
                            1],
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 11,
                        ),
                      ),
                      if (first)
                        const _Pill(
                          label: 'FIRST',
                          color: AppColors.orangeDeep,
                          fill: AppColors.peach,
                          line: AppColors.ringTrack,
                          small: true,
                        ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (rest)
            _Pill(
              label: row.dayNumbers.length == 1 ? 'Rest day' : 'Rest days',
              color: AppColors.muted,
              fill: AppColors.restFill,
              line: AppColors.restFill,
            )
          else
            Text(
              '$minutes min',
              style: TextStyle(
                color: first ? AppColors.orangeDeep : AppColors.muted,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.color,
    required this.fill,
    required this.line,
    required this.title,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final Color fill;
  final Color line;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: line),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.navy,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
                Text(
                  text,
                  style: const TextStyle(color: AppColors.muted, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.color,
    required this.fill,
    required this.line,
    this.icon,
    this.small = false,
  });

  final String label;
  final Color color;
  final Color fill;
  final Color line;
  final IconData? icon;
  final bool small;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: small ? 7 : 10,
        vertical: small ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w800,
                fontSize: small ? 9 : 11,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
