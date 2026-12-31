Map<String, dynamic>? membershipRow(Map<String, dynamic>? data) {
  final membership = data?['membership'];
  return membership is Map ? Map<String, dynamic>.from(membership) : null;
}

List<Map<String, dynamic>> membershipPlans(Map<String, dynamic>? data) {
  return data?['plans'] is List
      ? (data!['plans'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList()
      : const <Map<String, dynamic>>[];
}

bool membershipIsTrial(Map<String, dynamic>? row) {
  return row?['is_trial'] == true || '${row?['status'] ?? ''}' == 'trial';
}

/// Shown when a running plan has nothing longer to move to.
const membershipRenewLater = 'You can renew when 7 days or fewer remain.';

// These flags sit at the top level of the response, not inside `membership`.
bool membershipCanRenew(Map<String, dynamic>? data) =>
    data?['can_renew'] == true;

bool membershipNeedsCustomSetup(Map<String, dynamic>? data) =>
    data?['needs_custom_setup'] == true;

/// Custom is paid and still running. A trial does not count.
bool membershipCustomActive(Map<String, dynamic>? data) {
  final row = membershipRow(data);
  return '${row?['kind'] ?? ''}' == 'custom' && membershipIsPaidActive(row);
}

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
  if (row == null || membershipIsTrial(row)) return false;
  if ('${row['status'] ?? ''}' != 'active') return false;
  final expires = DateTime.tryParse('${row['expires_at'] ?? ''}'.split('T').first);
  if (expires == null) return true;
  final today = now ?? DateTime.now();
  return !expires.isBefore(DateTime(today.year, today.month, today.day));
}

/// The plans the backend accepts now. A running plan can only move from Guided
/// to Custom or to a longer plan of its kind, until it can be renewed.
List<MembershipPlanOption> membershipAllowedPlans(
  Map<String, dynamic>? data,
  List<MembershipPlanOption> plans,
) {
  final row = membershipRow(data);
  if (!membershipIsPaidActive(row) || membershipCanRenew(data)) return plans;
  final code = '${row!['plan_code'] ?? ''}';
  final kind = '${row['kind'] ?? ''}' == 'custom' ? 'custom' : 'guided';
  final days = _currentDays(row, plans);
  return [
    for (final plan in plans)
      if (plan.code != code &&
          (plan.kind == kind
              ? plan.days > days
              : plan.kind == 'custom' && data?['can_upgrade_to_custom'] == true))
        plan,
  ];
}

/// A plan that is no longer sold is not in the list, so use its dates.
int _currentDays(Map<String, dynamic> row, List<MembershipPlanOption> plans) {
  for (final plan in plans) {
    if (plan.code == '${row['plan_code']}') return plan.days;
  }
  final start = DateTime.tryParse('${row['starts_at'] ?? ''}'.split('T').first);
  final end = DateTime.tryParse('${row['expires_at'] ?? ''}'.split('T').first);
  return start == null || end == null ? 0 : end.difference(start).inDays;
}

/// What the offer call needs, or null when this purchase takes no offer code:
/// the backend allows codes on a new plan and on a renewal only.
String? membershipOfferIntent(Map<String, dynamic>? data, String planCode) {
  final row = membershipRow(data);
  if (row == null || membershipIsTrial(row)) return 'new';
  if (!membershipIsPaidActive(row)) return 'renew';
  return membershipCanRenew(data) && '${row['plan_code']}' == planCode
      ? 'renew'
      : null;
}

/// The longest allowed plan, except for a running plan that can be renewed,
/// which starts on itself.
MembershipPlanOption? firstPlanSelection({
  required List<MembershipPlanOption> plans,
  required Map<String, dynamic>? data,
  required bool preferCustom,
}) {
  final row = membershipRow(data);
  final allowed = membershipAllowedPlans(data, plans);
  if (!preferCustom && membershipIsPaidActive(row)) {
    for (final plan in allowed) {
      if (plan.code == '${row?['plan_code']}') return plan;
    }
  }
  // Renewing members stay on the kind they had.
  final kind =
      preferCustom || '${row?['kind']}' == 'custom' ? 'custom' : 'guided';
  final matching = allowed.where((p) => p.kind == kind).toList();
  final pool = matching.isEmpty ? allowed : matching;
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
