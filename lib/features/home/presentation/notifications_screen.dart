import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/navigation/pocket_back.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/async_body.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../data/pocket_member_repository.dart';

final notificationsProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
  return ref.read(pocketMemberRepositoryProvider).fetchNotifications();
});

final notificationUnreadProvider = FutureProvider.autoDispose<int>((ref) async {
  try {
    final payload =
        await ref.read(pocketMemberRepositoryProvider).fetchNotifications();
    final unread = payload['unread'];
    if (unread is num) return unread.toInt();
    final raw = payload['items'] ?? payload['notifications'];
    if (raw is! List) return 0;
    return raw.whereType<Map>().where((row) {
      return row['read_at'] == null && row['read'] != true;
    }).length;
  } catch (_) {
    return 0;
  }
});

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
                loading: async.isLoading && async.value == null,
                error: async.hasError && async.value == null ? async.error : null,
                onRetry: () => ref.invalidate(notificationsProvider),
                child: _list(context, ref, async.value ?? const {}),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _list(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> payload,
  ) {
    final raw = payload['items'] ?? payload['notifications'];
    final items = raw is List
        ? raw
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList()
        : const <Map<String, dynamic>>[];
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
        final unread = item['read_at'] == null && item['read'] != true;
        return InkWell(
          onTap: () async {
            final id = '${item['id'] ?? ''}';
            if (id.isEmpty) return;
            await ref.read(pocketMemberRepositoryProvider).markNotificationRead(id);
            ref.invalidate(notificationsProvider);
            if (!context.mounted) return;
            final kind = '${item['kind'] ?? ''}'.toLowerCase();
            if (kind == 'plan_ended' || kind == 'renewal') {
              context.push('/app/membership');
            } else if (kind == 'custom_plan') {
              context.go('/app/plan-setup');
            }
          },
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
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
                if ('${item['kind'] ?? ''}'.toLowerCase() == 'plan_ended' ||
                    '${item['kind'] ?? ''}'.toLowerCase() == 'renewal')
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'Renew',
                      style: TextStyle(
                        color: AppColors.orange,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                if ('${item['kind'] ?? ''}'.toLowerCase() == 'custom_plan')
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'View offer',
                      style: TextStyle(
                        color: AppColors.orange,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
