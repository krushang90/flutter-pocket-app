import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/navigation/pocket_back.dart';
import '../../../core/notifications/phone_notifications.dart';
import '../../../core/profile/member_profile.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/async_body.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_notice.dart';
import '../../plan_setup/data/final9_prefs_store.dart';
import '../../settings/domain/membership_pricing.dart';
import '../../settings/presentation/membership_access.dart';
import '../data/pocket_member_repository.dart';
import 'member_data_controller.dart';

final notificationsProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
  return ref.read(pocketMemberRepositoryProvider).fetchNotifications();
});

const _readNoticesKey = 'read_local_notices_v1';
const _phoneOffReadUntilKey = 'h07_notifications_banner_until';

/// What this phone knows: is Android blocking us, and which app-made notices
/// were read here. The backend does not store these.
class LocalNoticeState {
  const LocalNoticeState({
    this.phoneOff = false,
    this.phoneOffRead = false,
    this.readIds = const {},
  });

  final bool phoneOff;
  final bool phoneOffRead;
  final Set<String> readIds;
}

final localNoticeStateProvider =
    FutureProvider.autoDispose<LocalNoticeState>((ref) async {
  final enabled = await PhoneNotifications.areEnabled();
  final prefs = await SharedPreferences.getInstance();
  return LocalNoticeState(
    phoneOff: !enabled,
    phoneOffRead: (prefs.getInt(_phoneOffReadUntilKey) ?? 0) >
        DateTime.now().millisecondsSinceEpoch,
    readIds: {...?prefs.getStringList(_readNoticesKey)},
  );
});

/// The list on this screen. The Home bell counts from the same list.
final notificationItemsProvider =
    Provider.autoDispose<List<Map<String, dynamic>>>((ref) {
  final remote = ref.watch(notificationsProvider);
  // Wait for the backend rows, or a notice could show twice for a moment.
  if (!remote.hasValue && !remote.hasError) return const [];
  final payload = remote.value ?? const {};
  final raw = payload['items'] ?? payload['notifications'];
  return mergeNotices(
    dashboard: ref.watch(memberDashboardProvider).value,
    backend: [
      if (raw is List)
        for (final row in raw.whereType<Map>()) Map<String, dynamic>.from(row),
    ],
    remindersOn: ref.watch(final9PrefsProvider).prefs.reminderEnabled,
    local: ref.watch(localNoticeStateProvider).value ?? const LocalNoticeState(),
  );
});

final notificationUnreadProvider = Provider.autoDispose<int>(
  (ref) => ref.watch(notificationItemsProvider).where(_isUnread).length,
);

void refreshNotifications(WidgetRef ref) {
  ref.invalidate(notificationsProvider);
  ref.invalidate(localNoticeStateProvider);
}

bool _isUnread(Map<String, dynamic> item) =>
    item['read_at'] == null && item['read'] != true;

String _kind(Map<String, dynamic> item) => '${item['kind'] ?? ''}'.toLowerCase();

/// App-made notices first, then the backend rows.
List<Map<String, dynamic>> mergeNotices({
  required MemberDashboard? dashboard,
  required List<Map<String, dynamic>> backend,
  required bool remindersOn,
  required LocalNoticeState local,
}) {
  final expires = '${_membership(dashboard, 'membership_expires_at') ?? ''}';
  final autoRenew = _membership(dashboard, 'membership_auto_renew') == true &&
      !_ended(dashboard);
  return [
    ...localNotices(
      dashboard: dashboard,
      backend: backend,
      remindersOn: remindersOn,
      local: local,
    ),
    for (final row in backend)
      // The backend asks everyone to renew, even with auto-renew on.
      if (autoRenew && _isFor(row, 'renewal', expires))
        {...row, 'body': 'Your plan renews on $expires.', 'auto_renew': true}
      else
        row,
  ];
}

/// Notices the backend does not send, in the same shape as its rows.
List<Map<String, dynamic>> localNotices({
  required MemberDashboard? dashboard,
  required List<Map<String, dynamic>> backend,
  required bool remindersOn,
  required LocalNoticeState local,
}) {
  final membership = _membershipNotice(dashboard, backend);
  return [
    if (membership != null)
      {...membership, 'read': local.readIds.contains(membership['id'])},
    if (remindersOn && local.phoneOff)
      {
        'id': 'local-phone-off',
        'local': true,
        'kind': 'phone_off',
        'title': 'Phone notifications are off',
        'body': 'Turn them on so your phone can show Pocket notifications.',
        'read': local.phoneOffRead,
      },
  ];
}

Map<String, dynamic>? _membershipNotice(
  MemberDashboard? dashboard,
  List<Map<String, dynamic>> backend,
) {
  final rawDays = _membership(dashboard, 'membership_days_left');
  final days = rawDays is num ? rawDays.toInt() : int.tryParse('$rawDays');
  final ended = _ended(dashboard);
  if (!ended && (days == null || days < 0 || days > 7)) return null;
  final expires =
      '${_membership(dashboard, 'membership_expires_at') ?? ''}'.trim();
  final kind = ended ? 'plan_ended' : 'renewal';
  if (backend.any((row) => _isFor(row, kind, expires))) return null;

  final member = memberProfileMap(dashboard?.profile ?? const {})['id'] ?? '';
  // A new stage is a new id, so the notice is unread again at 3 days.
  final stage = ended ? 'ended' : (days! > 3 ? '7' : '3');
  final base = {
    'id': 'local-membership-$member-$expires-$stage',
    'local': true,
    'kind': kind,
  };
  if (ended) {
    // A failed payment ends the plan before its expiry date.
    final dated = expires.isNotEmpty && days != null && days < 0;
    return {
      ...base,
      'title': 'Your plan has ended',
      'body': dated
          ? "Your plan ended on $expires. Renew to start today's workout."
          : "Renew to start today's workout.",
    };
  }
  final date = expires.isEmpty ? 'the expiry date' : expires;
  final autoRenew = _membership(dashboard, 'membership_auto_renew') == true;
  final left = switch (days!) {
    0 => 'Today is the last day.',
    1 => '1 day left.',
    _ => '$days days left.',
  };
  return {
    ...base,
    'title': 'Plan renewal',
    'body': autoRenew
        ? 'Your plan renews on $date.'
        : 'Your plan ends on $date. $left',
    'auto_renew': autoRenew,
  };
}

bool _ended(MemberDashboard? dashboard) =>
    dashboard?.today['membership_ended'] == true ||
    dashboard?.profile['membership_ended'] == true;

Object? _membership(MemberDashboard? dashboard, String key) =>
    dashboard?.today[key] ?? dashboard?.profile[key];

/// Backend rows have no plan date field, only the date in the text. Last
/// month's row must not hide this month's notice.
bool _isFor(Map<String, dynamic> row, String kind, String expires) =>
    expires.isNotEmpty &&
    _kind(row) == kind &&
    '${row['body'] ?? ''}'.contains(expires);

/// The offer is not a plain page: the membership is checked before payment.
const _customOffer = 'custom-offer';

/// The button on a notice and the page it opens, if any.
({String? label, String? route}) _actionFor(
  Map<String, dynamic> item,
  MemberDashboard? dashboard, {
  required bool canRenew,
}) {
  switch (_kind(item)) {
    case 'phone_off':
      return (label: 'Turn on', route: null);
    case 'plan_ended':
      return (
        // An old notice stays in the list after the member has renewed.
        label: canRenew || _ended(dashboard) ? 'Renew' : null,
        route: item['local'] == true ? '/app/plan-ended' : '/app/membership',
      );
    case 'renewal':
      return (
        label: canRenew && item['auto_renew'] != true ? 'Renew' : null,
        route: '/app/membership',
      );
    case 'custom_plan':
      // The backend looks at the workout plan, so a member who already pays
      // for Custom can get this notice too.
      final hasCustom = !_ended(dashboard) &&
          _membership(dashboard, 'membership_kind') == 'custom';
      return hasCustom
          ? (label: 'Open Custom plans', route: '/app/custom-plans')
          : (label: 'View offer', route: _customOffer);
    default:
      return (label: null, route: null);
  }
}

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(notificationsProvider);
    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: 'Notifications',
              onBack: () => pocketBack(context, fallback: '/app/home'),
            ),
            Expanded(
              child: AsyncBody(
                loading: !async.hasValue && !async.hasError,
                error: async.hasError && async.value == null ? async.error : null,
                onRetry: () => ref.invalidate(notificationsProvider),
                child: _list(
                  context,
                  ref.watch(notificationItemsProvider),
                  ref.watch(memberDashboardProvider).value,
                  membershipCanRenew(ref.watch(membershipProvider).value),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _list(
    BuildContext context,
    List<Map<String, dynamic>> items,
    MemberDashboard? dashboard,
    bool canRenew,
  ) {
    if (items.isEmpty) {
      return const Center(
        child: Text(
          'No notifications yet.',
          style: TextStyle(color: AppColors.muted),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final item = items[index];
        final unread = _isUnread(item);
        final (label: action, :route) =
            _actionFor(item, dashboard, canRenew: canRenew);
        return Material(
          color: AppColors.card,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: AppColors.border),
          ),
          child: InkWell(
            onTap: () => _open(context, item, route),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${item['title'] ?? 'Notice'}',
                    style: TextStyle(
                      color: AppColors.navy,
                      fontWeight: unread ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${item['body'] ?? ''}',
                    style: const TextStyle(color: AppColors.muted, height: 1.35),
                  ),
                  if (action != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        action,
                        style: const TextStyle(
                          color: AppColors.orange,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _open(
    BuildContext context,
    Map<String, dynamic> item,
    String? route,
  ) async {
    final id = '${item['id'] ?? ''}';
    if (id.isEmpty) return;
    // The container outlives this screen, so the bell updates after a fast back.
    final container = ProviderScope.containerOf(context, listen: false);
    if (_kind(item) == 'phone_off') return _turnOnPhone(context, container);

    // Open first: a slow or failed read call must not block the page.
    if (route == _customOffer) {
      unawaited(openCustomOffer(context));
    } else if (route != null) {
      context.push(route);
    }
    if (item['local'] == true) {
      final prefs = await SharedPreferences.getInstance();
      final read = {...?prefs.getStringList(_readNoticesKey), id}.toList();
      await prefs.setStringList(
        _readNoticesKey,
        read.length > 20 ? read.sublist(read.length - 20) : read,
      );
      container.invalidate(localNoticeStateProvider);
    } else {
      try {
        await container
            .read(pocketMemberRepositoryProvider)
            .markNotificationRead(id);
      } catch (_) {
        return; // Stays unread, so the next tap tries again.
      }
      container.invalidate(notificationsProvider);
    }
  }

  Future<void> _turnOnPhone(
    BuildContext context,
    ProviderContainer container,
  ) async {
    if (!await PhoneNotifications.request()) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(
        _phoneOffReadUntilKey,
        DateTime.now().add(const Duration(days: 7)).millisecondsSinceEpoch,
      );
      await PhoneNotifications.openSettings();
      if (context.mounted) {
        showPocketNotice(context, 'Settings → Apps → Pocket → Notifications');
      }
    }
    container.invalidate(localNoticeStateProvider);
  }
}
