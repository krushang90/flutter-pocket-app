/// One sellable plan from `GET /members/me/membership`.
class MembershipPlanOption {
  const MembershipPlanOption({
    required this.code,
    required this.name,
    required this.kind,
    required this.days,
    required this.price,
  });

  factory MembershipPlanOption.fromMap(Map<String, dynamic> map) {
    final code = '${map['code'] ?? ''}';
    return MembershipPlanOption(
      code: code,
      name: '${map['name'] ?? code}',
      kind: '${map['kind'] ?? 'guided'}' == 'custom' ? 'custom' : 'guided',
      days: num.tryParse('${map['duration_days'] ?? ''}')?.round() ?? 0,
      price: num.tryParse('${map['price_inr'] ?? ''}') ?? 0,
    );
  }

  final String code;
  final String name;
  final String kind;
  final int days;
  final num price;

  /// "Guided Half-yearly" -> "Half-yearly".
  String get durationName =>
      name.replaceFirst(RegExp(r'^(guided|custom)\s+', caseSensitive: false), '');

  int get months => days <= 0 ? 0 : (days / 30).round();

  int? get perMonth => months < 2 ? null : (price / months).round();

  /// What the same months cost on the monthly plan of the same kind.
  /// Null when there is no monthly plan or nothing is saved.
  num? fullPrice(Iterable<MembershipPlanOption> plans) {
    if (months < 2 || price <= 0) return null;
    for (final plan in plans) {
      if (plan.kind != kind || plan.months != 1) continue;
      final full = plan.price * months;
      return full > price ? full : null;
    }
    return null;
  }

  int savePercent(Iterable<MembershipPlanOption> plans) {
    final full = fullPrice(plans);
    return full == null ? 0 : ((full - price) * 100 / full).round();
  }
}

/// A paid plan that is still running, so not a trial and not ended.
bool membershipIsPaidActive(Map<String, dynamic>? row, {DateTime? now}) {
  if (row == null || row['is_trial'] == true) return false;
  if ('${row['status'] ?? ''}' != 'active') return false;
  final expires = DateTime.tryParse('${row['expires_at'] ?? ''}'.split('T').first);
  if (expires == null) return true;
  final today = now ?? DateTime.now();
  return !expires.isBefore(DateTime(today.year, today.month, today.day));
}

/// The longest plan, except for a running paid plan, which starts on itself.
MembershipPlanOption? firstPlanSelection({
  required List<MembershipPlanOption> plans,
  required Map<String, dynamic>? row,
  required bool preferCustom,
}) {
  if (!preferCustom && membershipIsPaidActive(row)) {
    for (final plan in plans) {
      if (plan.code == '${row?['plan_code']}') return plan;
    }
  }
  // Renewing members stay on the kind they had.
  final kind =
      preferCustom || '${row?['kind']}' == 'custom' ? 'custom' : 'guided';
  final matching = plans.where((p) => p.kind == kind).toList();
  final pool = matching.isEmpty ? plans : matching;
  if (pool.isEmpty) return null;
  return pool.reduce((a, b) => b.days > a.days ? b : a);
}

/// Rupees with Indian grouping: 2499 -> ₹2,499 and 2249.1 -> ₹2,249.10.
String formatInr(num value) {
  final whole = value == value.roundToDouble();
  final parts = value.toStringAsFixed(whole ? 0 : 2).split('.');
  final digits = parts.first;
  var grouped = digits;
  if (digits.length > 3) {
    final head = digits.substring(0, digits.length - 3).replaceAllMapped(
          RegExp(r'(\d)(?=(\d\d)+$)'),
          (m) => '${m[1]},',
        );
    grouped = '$head,${digits.substring(digits.length - 3)}';
  }
  return '₹$grouped${whole ? '' : '.${parts[1]}'}';
}
