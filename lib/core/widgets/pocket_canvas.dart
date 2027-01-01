import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/plan_setup/data/home_profile_options.dart';
import '../navigation/pocket_back.dart';
import '../theme/app_colors.dart';
import '../validation/field_validators.dart';
import 'field_error.dart';

export 'field_error.dart';

int signupPercent(int step) => ((step / 15) * 100).round();

int sessionMinimumMinutes({
  required String goal,
  required String experience,
  required String trainPlace,
  bool? hasStrengthEquipment,
  Map<String, int> minima = const {},
}) {
  final level = experience.toLowerCase();
  final beginner = level.contains('begin');
  final advanced = level.contains('adv');
  final levelKey = beginner
      ? 'beginner'
      : advanced
          ? 'advanced'
          : 'intermediate';
  final noStrength =
      trainPlace == 'none' || hasStrengthEquipment == false;
  int pick(String key, int fallback) => minima[key] ?? fallback;
  if (noStrength) {
    return pick(
      'no_strength_$levelKey',
      advanced ? 50 : 40,
    );
  }
  final goalKey = goal.toLowerCase();
  if (goalKey.contains('fat')) {
    return pick('fat_loss_$levelKey', beginner || advanced ? 20 : 15);
  }
  if (goalKey.contains('muscle')) {
    return pick('muscle_building_$levelKey', advanced ? 40 : 30);
  }
  return pick(
    'stay_fit_$levelKey',
    beginner
        ? 40
        : advanced
            ? 45
            : 35,
  );
}

/// PDF 6.4 Custom minimum from the member's own day muscle counts.
int minCustomDurationMinutes({
  required String goal,
  required String experience,
  required String trainPlace,
  bool? hasStrengthEquipment,
  required List<List<String>> dayMuscleCodes,
  Map<String, int> minima = const {},
}) {
  final floor = sessionMinimumMinutes(
    goal: goal,
    experience: experience,
    trainPlace: trainPlace,
    hasStrengthEquipment: hasStrengthEquipment,
    minima: minima,
  );
  if (dayMuscleCodes.isEmpty) return floor;
  final level = experience.toLowerCase();
  final beginner = level.contains('begin');
  final advanced = level.contains('adv');
  final eqSec = beginner
      ? 384
      : advanced
          ? 468
          : 366;
  final coreSec = beginner
      ? 420
      : advanced
          ? 500
          : 390;
  final noStrength = trainPlace == 'none' || hasStrengthEquipment == false;
  final goalKey = goal.toLowerCase();
  final eqShare = goalKey.contains('fat')
      ? 0.25
      : goalKey.contains('muscle')
          ? 0.75
          : 0.6;
  var needed = floor;
  for (final codes in dayMuscleCodes) {
    final groups = codes.isEmpty ? 1 : codes.length;
    if (noStrength) {
      final coreMin = ((groups * coreSec) / 0.9 / 60).ceil();
      if (coreMin > needed) needed = coreMin;
      continue;
    }
    var fitted = false;
    for (var minutes = floor; minutes <= 120; minutes += 5) {
      final planned = minutes * 60 * 0.9;
      final eqBudget = planned * eqShare;
      final eqCount = eqBudget ~/ eqSec;
      final leftover = planned - eqCount * eqSec;
      if (eqCount >= groups && leftover >= coreSec) {
        if (minutes > needed) needed = minutes;
        fitted = true;
        break;
      }
    }
    if (!fitted) needed = 120;
  }
  return needed;
}

List<List<String>> customDayMuscleCodes(Map<String, dynamic>? custom) {
  final days = custom?['custom_days'];
  if (days is! List) return const [];
  return [
    for (final raw in days)
      if (raw is Map)
        [
          for (final code in (raw['muscle_codes'] is List
              ? raw['muscle_codes'] as List
              : const []))
            '$code',
        ],
  ];
}

/// Filters API [presets] by goal/experience minimum. Empty presets → empty chips.
List<int> sessionChipsFor({
  required String goal,
  required String experience,
  required String trainPlace,
  List<int> presets = const [],
  bool? hasStrengthEquipment,
  Map<String, int> minima = const {},
}) {
  if (presets.isEmpty) return const [];
  final min = sessionMinimumMinutes(
    goal: goal,
    experience: experience,
    trainPlace: trainPlace,
    hasStrengthEquipment: hasStrengthEquipment,
    minima: minima,
  );
  return [for (final minutes in presets) if (minutes >= min) minutes];
}

/// Plan Setup chips from catalog session minutes, at or above the plan minimum.
List<int> planSetupDurationChips({
  List<int> presets = const [],
  String goal = 'Stay Fit',
  String experience = 'beginner',
  String trainPlace = 'gym',
  bool? hasStrengthEquipment,
  Map<String, int> minima = const {},
}) {
  final source = [
    for (final minutes in (presets.isEmpty ? kPlanSetupDurationMinutes : presets))
      if (minutes >= 30) minutes,
  ];
  return sessionChipsFor(
    goal: goal,
    experience: experience,
    trainPlace: trainPlace,
    presets: source.isEmpty ? kPlanSetupDurationMinutes : source,
    hasStrengthEquipment: hasStrengthEquipment,
    minima: minima,
  );
}

/// Snap into Plan Setup chips: smallest value ≥ max([current], PDF minimum).
int snapPlanSetupDuration(
  int current, {
  required String goal,
  required String experience,
  required String trainPlace,
  bool? hasStrengthEquipment,
  Map<String, int> minima = const {},
  List<int> presets = const [],
}) {
  final chips = planSetupDurationChips(
    presets: presets,
    goal: goal,
    experience: experience,
    trainPlace: trainPlace,
    hasStrengthEquipment: hasStrengthEquipment,
    minima: minima,
  );
  final min = sessionMinimumMinutes(
    goal: goal,
    experience: experience,
    trainPlace: trainPlace,
    hasStrengthEquipment: hasStrengthEquipment,
    minima: minima,
  );
  final target = current < min ? min : current;
  for (final minutes in chips) {
    if (minutes >= target) return minutes;
  }
  if (chips.isNotEmpty) return chips.last;
  return 120;
}

int sessionDefaultMinutes({
  required String goal,
  required String experience,
}) {
  final fat = goal.toLowerCase().contains('fat');
  final beginner = experience.toLowerCase().contains('begin');
  return fat && beginner ? 45 : 60;
}

String formatPhoneLabel(String? phone) {
  final digits = (phone ?? '').replaceAll(RegExp(r'\D'), '');
  final local = digits.length > 10 ? digits.substring(digits.length - 10) : digits;
  if (local.length != 10) return phone ?? '';
  return '+91 ${local.substring(0, 5)} ${local.substring(5)}';
}

String formatDobDisplay(String iso) {
  final parsed = DateTime.tryParse(iso);
  if (parsed == null) return iso;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(parsed.day)} / ${two(parsed.month)} / ${parsed.year}';
}

String formatDobRow(String iso) {
  final parsed = DateTime.tryParse(iso);
  if (parsed == null) return iso;
  const months = [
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
  return '${parsed.day} ${months[parsed.month - 1]} ${parsed.year}';
}

class DobSlashFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final clipped = digits.length > 8 ? digits.substring(0, 8) : digits;
    final buffer = StringBuffer();
    for (var i = 0; i < clipped.length; i++) {
      if (i == 2 || i == 4) buffer.write(' / ');
      buffer.write(clipped[i]);
    }
    final text = buffer.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

String? parseDobInput(String raw) {
  final trimmed = raw.trim();
  final iso = DateTime.tryParse(trimmed);
  if (iso != null) {
    return isoFromDate(iso);
  }
  final match = RegExp(r'^(\d{1,2})\s*/\s*(\d{1,2})\s*/\s*(\d{4})$').firstMatch(trimmed);
  if (match == null) return null;
  final day = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final year = int.parse(match.group(3)!);
  final date = DateTime(year, month, day);
  if (date.year != year || date.month != month || date.day != day) return null;
  return isoFromDate(date);
}

String isoFromDate(DateTime date) {
  return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}

Future<DateTime?> pickDateOfBirth(
  BuildContext context, {
  DateTime? initial,
}) {
  final now = DateTime.now();
  final last = latestBirthDate(now);
  var start = initial ?? DateTime(now.year - 25, now.month, now.day);
  if (start.isAfter(last)) start = last;
  final first = DateTime(now.year - 100);
  if (start.isBefore(first)) start = first;
  return showDatePicker(
    context: context,
    initialDate: start,
    firstDate: first,
    lastDate: last,
    helpText: 'Date of birth',
    builder: (context, child) {
      return Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
                primary: AppColors.orange,
                onPrimary: AppColors.onOrange,
                surface: AppColors.card,
                onSurface: AppColors.navy,
              ),
        ),
        child: child ?? const SizedBox.shrink(),
      );
    },
  );
}

class PocketDobField extends StatelessWidget {
  const PocketDobField({
    super.key,
    required this.iso,
    required this.onPicked,
    this.hint = 'Select date of birth',
    this.errorText,
  });

  final String iso;
  final ValueChanged<String> onPicked;
  final String hint;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final label = iso.trim().isEmpty ? hint : formatDobDisplay(iso);
    final empty = iso.trim().isEmpty;
    return InkWell(
      onTap: () async {
        // Otherwise closing the picker gives focus back to the last text field.
        FocusManager.instance.primaryFocus?.unfocus();
        final picked = await pickDateOfBirth(
          context,
          initial: DateTime.tryParse(iso),
        );
        FocusManager.instance.primaryFocus?.unfocus();
        if (picked == null) return;
        onPicked(isoFromDate(picked));
      },
      borderRadius: BorderRadius.circular(14),
      child: InputDecorator(
        decoration: InputDecoration(
          hintText: hint,
          errorText: errorText,
          suffixIcon: const Icon(Icons.calendar_today_outlined, color: AppColors.navy),
        ),
        child: Text(
          empty ? hint : label,
          style: TextStyle(
            color: empty ? AppColors.muted : AppColors.navy,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

String formatClock(int totalSeconds) {
  final safe = totalSeconds < 0 ? 0 : totalSeconds;
  final m = safe ~/ 60;
  final s = safe % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

String formatReminderTime(int hour, int minute) {
  final h12 = hour % 12 == 0 ? 12 : hour % 12;
  final suffix = hour >= 12 ? 'PM' : 'AM';
  return '$h12:${minute.toString().padLeft(2, '0')} $suffix';
}

String greetingForNow([DateTime? now]) {
  final hour = (now ?? DateTime.now()).hour;
  if (hour < 12) return 'Good morning';
  if (hour < 17) return 'Good afternoon';
  return 'Good evening';
}

class PocketNavHeader extends StatelessWidget {
  const PocketNavHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.showBack = true,
    this.trailing,
  });

  final String title;
  final String? subtitle;

  /// Also runs on the phone's Back while [showBack] is true, so a screen with
  /// this header needs no [PopScope] of its own.
  final VoidCallback? onBack;
  final bool showBack;

  /// Shrinks to fit 76 px, so it cannot run into the title.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final back = onBack;
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 16, 0),
      child: SizedBox(
        height: 48,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (showBack)
              Align(
                alignment: Alignment.centerLeft,
                child: PocketSquareButton(
                  icon: Icons.chevron_left,
                  onTap: onBack ?? () => Navigator.maybePop(context),
                ),
              ),
            if (trailing != null)
              Align(
                alignment: Alignment.centerRight,
                child: SizedBox(
                  width: 76,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: trailing,
                  ),
                ),
              ),
            if (subtitle == null)
              Text(title, style: _titleStyle)
            else
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: trailing == null ? 48 : 82,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title, style: _titleStyle),
                      Text(
                        subtitle!,
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (!showBack || back == null) return header;
    return PocketBackScope(onBack: back, child: header);
  }

  static const _titleStyle = TextStyle(
    color: AppColors.navy,
    fontWeight: FontWeight.w800,
    fontSize: 18,
  );
}

/// Rounded-square header button used for back, pause, bell and help.
class PocketSquareButton extends StatelessWidget {
  const PocketSquareButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.fill = AppColors.card,
    this.iconColor = AppColors.navy,
    this.bordered = true,
    this.size = 40,
    this.iconSize = 22,
    this.semanticLabel,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final Color fill;
  final Color iconColor;
  final bool bordered;
  final double size;
  final double iconSize;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: Material(
        color: fill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: bordered
              ? const BorderSide(color: AppColors.cardLine)
              : BorderSide.none,
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(icon, color: iconColor, size: iconSize),
          ),
        ),
      ),
    );
  }
}

/// Navy gradient hero card with a soft shadow.
class PocketHeroCard extends StatelessWidget {
  const PocketHeroCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.radius = 24,
  });

  final Widget child;
  final EdgeInsets padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        gradient: PocketDecor.heroGradient,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: PocketDecor.heroShadow,
      ),
      child: child,
    );
  }
}

/// Small pill on navy heroes: orange outline, or muted grey.
class PocketHeroPill extends StatelessWidget {
  const PocketHeroPill({
    super.key,
    required this.label,
    this.muted = false,
  });

  final String label;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: muted ? const Color(0x1FFFFFFF) : const Color(0x29F26522),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(
          color: muted ? const Color(0x1FFFFFFF) : const Color(0x66F26522),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: muted ? AppColors.onNavy : AppColors.orange,
          fontWeight: FontWeight.w800,
          fontSize: 12,
        ),
      ),
    );
  }
}

/// Orange gradient button with a soft shadow. Keeps the busy lock.
class PocketGradientButton extends StatefulWidget {
  const PocketGradientButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.busy = false,
    this.height = 56,
    this.radius = 16,
    this.padding = const EdgeInsets.symmetric(horizontal: 18),
  });

  final FutureOr<void> Function()? onPressed;
  final Widget child;
  final bool busy;
  final double height;
  final double radius;
  final EdgeInsets padding;

  @override
  State<PocketGradientButton> createState() => _PocketGradientButtonState();
}

class _PocketGradientButtonState extends State<PocketGradientButton> {
  var _locked = false;

  Future<void> _handleTap() async {
    final action = widget.onPressed;
    if (action == null || widget.busy || _locked) return;
    setState(() => _locked = true);
    HapticFeedback.selectionClick();
    try {
      final result = action();
      if (result is Future) {
        await result;
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 180));
      }
    } finally {
      if (mounted) setState(() => _locked = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = widget.busy || _locked;
    final enabled = widget.onPressed != null;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Container(
        height: widget.height,
        decoration: BoxDecoration(
          gradient: PocketDecor.orangeGradient,
          borderRadius: BorderRadius.circular(widget.radius),
          boxShadow: enabled ? PocketDecor.orangeShadow : null,
        ),
        child: Material(
          color: AppColors.transparent,
          child: InkWell(
            onTap: busy || !enabled ? null : _handleTap,
            borderRadius: BorderRadius.circular(widget.radius),
            child: Padding(
              padding: widget.padding,
              child: Center(
                child: busy
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.onOrange,
                        ),
                      )
                    : DefaultTextStyle.merge(
                        style: const TextStyle(
                          color: AppColors.onOrange,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                        child: IconTheme.merge(
                          data: const IconThemeData(color: AppColors.onOrange),
                          child: widget.child,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PocketStepBar extends StatelessWidget {
  const PocketStepBar({super.key, required this.step, this.total = 15});

  final int step;
  final int total;

  @override
  Widget build(BuildContext context) {
    final percent = ((step / total) * 100).round();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'ONBOARDING PROGRESS',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              Text(
                '$percent%',
                style: const TextStyle(
                  color: AppColors.orangeDeep,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              minHeight: 6,
              value: (step / total).clamp(0, 1),
              backgroundColor: AppColors.border,
              color: AppColors.orange,
            ),
          ),
        ],
      ),
    );
  }
}

class PocketPrimaryButton extends StatelessWidget {
  const PocketPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.trailing,
  });

  final String label;
  final FutureOr<void> Function()? onPressed;
  final bool busy;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return PocketGradientButton(
      onPressed: onPressed,
      busy: busy,
      height: 52,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            trailing!,
          ],
        ],
      ),
    );
  }
}

class PocketGhostButton extends StatefulWidget {
  const PocketGhostButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
  });

  final String label;
  final FutureOr<void> Function()? onPressed;
  final bool busy;

  @override
  State<PocketGhostButton> createState() => _PocketGhostButtonState();
}

class _PocketGhostButtonState extends State<PocketGhostButton> {
  var _locked = false;

  Future<void> _handleTap() async {
    final action = widget.onPressed;
    if (action == null || widget.busy || _locked) return;
    setState(() => _locked = true);
    HapticFeedback.selectionClick();
    try {
      final result = action();
      if (result is Future) {
        await result;
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 180));
      }
    } finally {
      if (mounted) setState(() => _locked = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = widget.busy || _locked;
    return OutlinedButton(
      onPressed: busy || widget.onPressed == null ? null : _handleTap,
      child: busy
          ? const SizedBox(
              height: 22,
              width: 22,
              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.navy),
            )
          : Text(widget.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
    );
  }
}

class PocketMinutesRing extends StatelessWidget {
  const PocketMinutesRing({super.key, required this.minutes, this.size = 64});

  final int minutes;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: 0.78,
              strokeWidth: 5,
              strokeCap: StrokeCap.round,
              backgroundColor: const Color(0x33FFFFFF),
              color: AppColors.orange,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$minutes',
                style: const TextStyle(
                  color: AppColors.onNavy,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  height: 1,
                ),
              ),
              const Text(
                'MIN',
                style: TextStyle(
                  color: AppColors.whiteMuted,
                  fontWeight: FontWeight.w700,
                  fontSize: 9,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class PocketSurfaceCard extends StatelessWidget {
  const PocketSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color = AppColors.card,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(PocketSpacing.radius),
        border: Border.all(color: AppColors.cardLine),
        boxShadow: PocketDecor.cardShadow,
      ),
      child: child,
    );
  }
}

class PocketFieldLabel extends StatelessWidget {
  const PocketFieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, top: 4),
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.navy,
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
      ),
    );
  }
}

/// Spreads [children] over the screen height, and scrolls when the keyboard,
/// an error or large text leaves too little room.
class PocketFillScroll extends StatelessWidget {
  const PocketFillScroll({
    super.key,
    required this.padding,
    required this.children,
  });

  final EdgeInsets padding;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: padding,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: math.max(0, constraints.maxHeight - padding.vertical),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

class PocketTextField extends StatelessWidget {
  const PocketTextField({
    super.key,
    required this.controller,
    this.hint,
    this.keyboardType,
    this.inputFormatters,
    this.onChanged,
    this.maxLines = 1,
    this.maxLength,
    this.errorText,
    this.focusNode,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.autofillHints,
  });

  final TextEditingController controller;
  final String? hint;
  final String? errorText;
  final FocusNode? focusNode;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final Iterable<String>? autofillHints;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final int maxLines;
  final int? maxLength;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      maxLines: maxLines,
      maxLength: maxLength,
      focusNode: focusNode,
      textInputAction: textInputAction,
      textCapitalization: textCapitalization,
      autofillHints: autofillHints,
      style: const TextStyle(color: AppColors.navy, fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        hintText: hint,
        errorText: errorText,
        hintStyle: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w500),
        counterText: '',
      ),
    );
  }
}

/// Orange tick: square for many choices, round for one.
class PocketTick extends StatelessWidget {
  const PocketTick({super.key, required this.value, this.round = false});

  final bool value;
  final bool round;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: value ? null : AppColors.card,
        gradient: value ? PocketDecor.orangeGradient : null,
        borderRadius: BorderRadius.circular(round ? 13 : 8),
        border: value
            ? null
            : Border.all(color: AppColors.calendarRest, width: 2),
      ),
      child: value
          ? const Icon(Icons.check, size: 17, color: AppColors.onOrange)
          : null,
    );
  }
}

/// White card that turns orange when selected. Shared by option and tick rows.
class _SelectableCard extends StatelessWidget {
  const _SelectableCard({
    required this.selected,
    required this.onTap,
    required this.tick,
    required this.child,
  });

  final bool selected;
  final VoidCallback onTap;
  final Widget tick;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.peachSoft : AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? AppColors.orange : AppColors.border,
          width: selected ? 1.6 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(child: child),
              const SizedBox(width: 12),
              tick,
            ],
          ),
        ),
      ),
    );
  }
}

class PocketChoiceCard extends StatelessWidget {
  const PocketChoiceCard({
    super.key,
    required this.title,
    this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        selected: selected,
        child: _SelectableCard(
          selected: selected,
          onTap: onTap,
          tick: PocketTick(value: selected, round: true),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: AppColors.navy,
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: TextStyle(
                    color: selected ? AppColors.orangeDeep : AppColors.muted,
                    fontSize: 13,
                    height: 1.3,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class PocketCheckRow extends StatelessWidget {
  const PocketCheckRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: value,
      child: _SelectableCard(
        selected: value,
        onTap: () => onChanged(!value),
        tick: PocketTick(value: value),
        child: Text(
          label,
          style: const TextStyle(
            color: AppColors.navy,
            fontWeight: FontWeight.w700,
            fontSize: 14,
            height: 1.3,
          ),
        ),
      ),
    );
  }
}

/// "YOUR PLAN" style heading, with an optional note on the right.
class PocketSectionLabel extends StatelessWidget {
  const PocketSectionLabel(this.text, {super.key, this.note});

  final String text;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: AppColors.muted,
                fontWeight: FontWeight.w800,
                fontSize: 12,
                letterSpacing: 0.6,
              ),
            ),
          ),
          if (note != null)
            Expanded(
              child: Text(
                note!,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: AppColors.orangeDeep,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Small orange or red count, such as "20 / 42" or "1 picked".
class PocketCountPill extends StatelessWidget {
  const PocketCountPill(this.label, {super.key, this.red = false});

  final String label;
  final bool red;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: red ? const Color(0xFFFFF1F2) : AppColors.peach,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(
          color: red ? const Color(0xFFFECDD3) : AppColors.ringTrack,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: red ? const Color(0xFFBE123C) : AppColors.orangeDeep,
          fontWeight: FontWeight.w800,
          fontSize: 12,
        ),
      ),
    );
  }
}

/// White bar fixed below a scrolling page.
class PocketBottomBar extends StatelessWidget {
  const PocketBottomBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      decoration: const BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: child,
    );
  }
}

class PocketPill extends StatelessWidget {
  const PocketPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.maxLines = 1,
    this.accent = false,
    this.solid = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int maxLines;
  final bool accent;
  final bool solid;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final stretched =
            constraints.maxWidth.isFinite && constraints.minWidth == constraints.maxWidth;
        final text = Text(
          label,
          maxLines: maxLines,
          overflow: maxLines == 1 ? TextOverflow.ellipsis : TextOverflow.visible,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: selected && solid
                ? AppColors.onOrange
                : selected || accent
                    ? AppColors.orange
                    : AppColors.navy,
            fontWeight: FontWeight.w800,
            fontSize: stretched ? 12 : 14,
          ),
        );
        return Material(
          color: selected && solid
              ? AppColors.orange
              : selected
                  ? AppColors.peach
                  : AppColors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(99),
            side: BorderSide(
              color: selected || accent ? AppColors.orange : AppColors.border,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(99),
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: stretched ? 6 : 14,
                vertical: 10,
              ),
              child: stretched ? Center(child: text) : text,
            ),
          ),
        );
      },
    );
  }
}

class PocketSelectField extends StatelessWidget {
  const PocketSelectField({
    super.key,
    required this.value,
    required this.onTap,
    this.placeholder = false,
    this.errorText,
  });

  final String value;
  final String? errorText;

  /// Null disables the field.
  final VoidCallback? onTap;

  /// True when [value] is help text, not a chosen value.
  final bool placeholder;

  @override
  Widget build(BuildContext context) {
    final muted = placeholder || onTap == null;
    final field = Material(
      color: onTap == null ? AppColors.canvasGrey : AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: errorText == null ? AppColors.border : AppColors.danger,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: muted ? AppColors.muted : AppColors.navy,
                    fontWeight: muted ? FontWeight.w600 : FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              Icon(
                Icons.keyboard_arrow_down,
                color: onTap == null ? AppColors.muted : AppColors.navy,
              ),
            ],
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [field, PocketFieldError(errorText)],
    );
  }
}

Future<String?> showPocketSelectSheet({
  required BuildContext context,
  required String title,
  required List<({String value, String label})> options,
  required String selected,
}) {
  return showCanvasSheet<String>(
    context: context,
    child: CanvasSheetBody(
      title: title,
      children: [
        for (final option in options)
          PocketChoiceCard(
            title: option.label,
            selected: option.value == selected,
            onTap: () => Navigator.pop(context, option.value),
          ),
      ],
    ),
  );
}

/// Tick any number of [options]. Returns the ticked values, empty for none,
/// or null when closed without Done.
Future<List<String>?> showPocketMultiSelectSheet({
  required BuildContext context,
  required String title,
  required List<({String value, String label})> options,
  required List<String> selected,
  String? subtitle,
  String? info,
}) {
  return showCanvasSheet<List<String>>(
    context: context,
    child: _PocketMultiSelectSheet(
      title: title,
      options: options,
      selected: selected,
      subtitle: subtitle,
      info: info,
    ),
  );
}

class _PocketMultiSelectSheet extends StatefulWidget {
  const _PocketMultiSelectSheet({
    required this.title,
    required this.options,
    required this.selected,
    required this.subtitle,
    required this.info,
  });

  final String title;
  final List<({String value, String label})> options;
  final List<String> selected;
  final String? subtitle;
  final String? info;

  @override
  State<_PocketMultiSelectSheet> createState() => _PocketMultiSelectSheetState();
}

class _PocketMultiSelectSheetState extends State<_PocketMultiSelectSheet> {
  late final Set<String> _selected = {...widget.selected};

  @override
  Widget build(BuildContext context) {
    final count = _selected.length;
    return CanvasSheetBody(
      title: widget.title,
      subtitle: widget.subtitle,
      trailing: count == 0 ? null : PocketCountPill('$count picked', red: true),
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.5,
          ),
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: widget.options.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final option = widget.options[index];
              return PocketCheckRow(
                label: option.label,
                value: _selected.contains(option.value),
                onChanged: (on) => setState(() {
                  on
                      ? _selected.add(option.value)
                      : _selected.remove(option.value);
                }),
              );
            },
          ),
        ),
        if (widget.info != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: Text(
              widget.info!,
              style: const TextStyle(
                color: Color(0xFF1D4ED8),
                fontWeight: FontWeight.w600,
                fontSize: 12,
                height: 1.3,
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: PocketGhostButton(
                label: 'Clear',
                onPressed: count == 0 ? null : () => setState(_selected.clear),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: PocketPrimaryButton(
                label: count == 0 ? 'Done' : 'Done ($count)',
                onPressed: () => Navigator.pop(context, _selected.toList()),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class PocketOtpBoxes extends StatefulWidget {
  const PocketOtpBoxes({
    super.key,
    required this.onChanged,
    this.initial = '',
    this.errorText,
  });

  final ValueChanged<String> onChanged;
  final String initial;
  final String? errorText;

  @override
  State<PocketOtpBoxes> createState() => _PocketOtpBoxesState();
}

class _PocketOtpBoxesState extends State<PocketOtpBoxes> {
  late final TextEditingController _controller;
  late final FocusNode _focus;

  @override
  void initState() {
    super.initState();
    final digits = widget.initial.replaceAll(RegExp(r'\D'), '');
    _controller = TextEditingController(
      text: digits.length > 6 ? digits.substring(0, 6) : digits,
    );
    _focus = FocusNode()..addListener(_onFocus);
    _controller.addListener(_onCode);
  }

  void _onFocus() {
    if (mounted) setState(() {});
  }

  void _onCode() {
    widget.onChanged(_controller.text);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onCode);
    _controller.dispose();
    _focus.removeListener(_onFocus);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final code = _controller.text;
    final boxes = GestureDetector(
      onTap: () => _focus.requestFocus(),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Row(
            children: [
              for (var i = 0; i < 6; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: widget.errorText != null
                            ? AppColors.danger
                            : (_focus.hasFocus && i == code.length) ||
                                    i < code.length
                                ? AppColors.orange
                                : AppColors.border,
                        width: _focus.hasFocus && i == code.length ? 1.6 : 1.4,
                      ),
                    ),
                    child: Text(
                      i < code.length ? code[i] : '',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          Positioned.fill(
            child: TextField(
              controller: _controller,
              focusNode: _focus,
              autofocus: true,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              enableInteractiveSelection: true,
              showCursor: false,
              style: const TextStyle(color: Colors.transparent, fontSize: 1),
              cursorColor: Colors.transparent,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              decoration: const InputDecoration(
                counterText: '',
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
              ),
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [boxes, PocketFieldError(widget.errorText)],
    );
  }
}

class PocketMemberTabs extends StatelessWidget {
  const PocketMemberTabs({super.key, required this.selected});

  final int selected;

  static const labels = ['Home', 'Workout', 'Plan', 'Settings'];
  static const paths = [
    '/app/home',
    '/app/workout',
    '/app/plan-setup',
    '/app/settings',
  ];
  static const icons = [
    Icons.home_outlined,
    Icons.fitness_center,
    Icons.tune,
    Icons.wb_sunny_outlined,
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.canvasGrey,
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(28),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 16,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: InkWell(
                  onTap: () => context.go(paths[i]),
                  borderRadius: BorderRadius.circular(22),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: i == selected ? AppColors.peach : AppColors.transparent,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          icons[i],
                          color: i == selected ? AppColors.orange : AppColors.navy,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          labels[i],
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: i == selected ? FontWeight.w800 : FontWeight.w600,
                            color: i == selected ? AppColors.orange : AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

Future<T?> showCanvasSheet<T>({
  required BuildContext context,
  required Widget child,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.transparent,
    builder: (ctx) {
      return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.only(top: 10),
          decoration: const BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.calendarRest,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                  child: SizedBox(width: double.infinity, child: child),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

enum CanvasDayStatus {
  workout,
  partly,
  rest,
  absent,
  beforePlan,
  returnDay,
  upcoming,
  today,
}

CanvasDayStatus canvasDayStatusFromApi(String status) {
  switch (status) {
    case 'workout':
      return CanvasDayStatus.workout;
    case 'partly':
      return CanvasDayStatus.partly;
    case 'absent':
      return CanvasDayStatus.absent;
    case 'rest':
      return CanvasDayStatus.rest;
    case 'before_plan':
      return CanvasDayStatus.beforePlan;
    default:
      return CanvasDayStatus.upcoming;
  }
}

CanvasDayStatus canvasDayStatus(DateTime date, {DateTime? today}) {
  final now = today ?? DateTime.now();
  final day = DateTime(date.year, date.month, date.day);
  final current = DateTime(now.year, now.month, now.day);
  if (day.isAfter(current)) return CanvasDayStatus.upcoming;
  if (day == current) return CanvasDayStatus.today;
  if (date.weekday >= DateTime.saturday) return CanvasDayStatus.rest;
  return CanvasDayStatus.workout;
}

Color canvasDayFill(CanvasDayStatus status) {
  return switch (status) {
    CanvasDayStatus.workout => const Color(0xFFFFE4D6),
    CanvasDayStatus.partly => const Color(0xFFFFF3C4),
    CanvasDayStatus.rest => AppColors.restFill,
    CanvasDayStatus.absent => const Color(0xFFFFD6D6),
    CanvasDayStatus.beforePlan => AppColors.chipGrey,
    CanvasDayStatus.returnDay => const Color(0xFFE8E4FF),
    CanvasDayStatus.today || CanvasDayStatus.upcoming => AppColors.card,
  };
}

Color canvasDayInk(CanvasDayStatus status) {
  return switch (status) {
    CanvasDayStatus.workout => AppColors.orange,
    CanvasDayStatus.partly => const Color(0xFFB8860B),
    CanvasDayStatus.returnDay => AppColors.calendarReturn,
    CanvasDayStatus.absent => AppColors.danger,
    CanvasDayStatus.rest || CanvasDayStatus.beforePlan => AppColors.muted,
    CanvasDayStatus.today || CanvasDayStatus.upcoming => AppColors.navy,
  };
}

class CanvasDayCircle extends StatelessWidget {
  const CanvasDayCircle({
    super.key,
    required this.day,
    required this.status,
    this.today = false,
    this.selected = false,
  });

  final int day;
  final CanvasDayStatus status;
  final bool today;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final fill = today && !selected ? AppColors.navy : canvasDayFill(status);
    final ink = today && !selected ? AppColors.onNavy : canvasDayInk(status);
    final faded = !today &&
        (status == CanvasDayStatus.upcoming ||
            status == CanvasDayStatus.beforePlan);
    return Opacity(
      opacity: faded ? 0.45 : 1,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(10),
          border: selected
              ? Border.all(color: AppColors.navy, width: 2.4)
              : Border.all(color: AppColors.cardLine),
        ),
        child: Text(
          '$day',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: ink,
          ),
        ),
      ),
    );
  }
}

class CanvasWeekdayRow extends StatelessWidget {
  const CanvasWeekdayRow({super.key});

  @override
  Widget build(BuildContext context) {
    const labels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return Row(
      children: [
        for (final label in labels)
          Expanded(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.muted,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
      ],
    );
  }
}

class CanvasCalendarLegend extends StatelessWidget {
  const CanvasCalendarLegend({super.key});

  @override
  Widget build(BuildContext context) {
    const items = [
      (AppColors.orange, 'Done'),
      (AppColors.calendarPartly, 'Partial'),
      (AppColors.calendarRest, 'Rest'),
      (AppColors.danger, 'Missed'),
      (AppColors.calendarReturn, 'Return'),
      (AppColors.border, 'Before your plan'),
    ];
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 10,
      runSpacing: 6,
      children: [
        for (final item in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: item.$1, shape: BoxShape.circle),
              ),
              const SizedBox(width: 4),
              Text(
                item.$2,
                style: const TextStyle(color: AppColors.muted, fontSize: 11),
              ),
            ],
          ),
      ],
    );
  }
}

class CanvasSheetBody extends StatelessWidget {
  const CanvasSheetBody({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    required this.children,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: AppColors.navy,
                  fontWeight: FontWeight.w800,
                  fontSize: 22,
                ),
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ],
        ),
        if (subtitle != null)
          Text(
            subtitle!,
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 13,
              height: 1.35,
            ),
          ),
        const SizedBox(height: 10),
        ...children,
      ],
    );
  }
}
