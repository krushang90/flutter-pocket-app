import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/navigation/pocket_back.dart';
import '../../../core/network/api_exception_mapper.dart';
import '../../../core/network/member_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_notice.dart';
import '../domain/membership_pricing.dart';

/// `GET /members/me/membership`, for the setup card and the Renew label.
/// Invalidate it after anything that can change the membership or a design.
final membershipProvider = FutureProvider.autoDispose<Map<String, dynamic>>(
  (ref) => ref.read(memberApiProvider).fetchMembership(),
);

/// The membership when Custom is active, else null. Asks the server first and
/// opens payment only when Custom is not active yet. [confirm] runs before
/// payment. Throws when the server cannot be asked.
Future<Map<String, dynamic>?> ensureCustomMembership(
  BuildContext context, {
  Future<bool> Function()? confirm,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final api = container.read(memberApiProvider);
  final before = await _blocking(context, api.fetchMembership);
  if (membershipCustomActive(before)) return before;
  if (!context.mounted) return null;
  if (confirm != null && !await confirm()) return null;
  if (!context.mounted) return null;

  final paid = await context.push<bool>(
    '/app/membership-change?custom=1&resume=1',
  );
  if (paid != true || !context.mounted) return null;
  final after = await _blocking(context, api.fetchMembership);
  container.invalidate(membershipProvider);
  if (membershipCustomActive(after)) return after;
  if (context.mounted) {
    showPocketNotice(
      context,
      'Custom is not active yet. Check Membership in Settings.',
      error: true,
    );
  }
  return null;
}

/// View offer: check, pay if needed, then the Custom pages.
Future<void> openCustomOffer(BuildContext context) async {
  try {
    final data = await ensureCustomMembership(context);
    if (data == null || !context.mounted) return;
    await openCustomSetup(context, data);
  } catch (e) {
    if (context.mounted) {
      showPocketNotice(context, memberFacingError(e), error: true);
    }
  }
}

/// Custom setup when nothing is designed yet, else Your Custom plans.
Future<void> openCustomSetup(
  BuildContext context,
  Map<String, dynamic>? data,
) => context.push<void>(
  membershipNeedsCustomSetup(data)
      ? '/app/custom-setup?blank=1&name=${Uri.encodeComponent('Full Body')}'
      : '/app/custom-plans',
);

/// Covers the app while [call] runs, so a second tap cannot start it again.
Future<T> _blocking<T>(BuildContext context, Future<T> Function() call) async {
  final cover = OverlayEntry(
    builder: (_) => const Stack(
      children: [
        ModalBarrier(dismissible: false, color: AppColors.overlay),
        Center(child: CircularProgressIndicator(color: AppColors.orange)),
      ],
    ),
  );
  Overlay.of(context, rootOverlay: true).insert(cover);
  try {
    return await call();
  } finally {
    cover.remove();
    cover.dispose();
  }
}

/// Header and system Back both leave the page, and go Home when nothing is
/// under it (after `context.go`).
class MembershipPage extends StatelessWidget {
  const MembershipPage({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.bottomSafe = true,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;
  final bool bottomSafe;

  @override
  Widget build(BuildContext context) {
    void back() => pocketBack(context, fallback: '/app/home');
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) back();
      },
      child: Scaffold(
        backgroundColor: AppColors.canvasGrey,
        body: SafeArea(
          bottom: bottomSafe,
          child: Column(
            children: [
              PocketNavHeader(title: title, subtitle: subtitle, onBack: back),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

class BackToHomeButton extends StatelessWidget {
  const BackToHomeButton({super.key});

  @override
  Widget build(BuildContext context) => PocketGhostButton(
    label: 'Back to Home',
    onPressed: () => context.go('/app/home'),
  );
}

/// Custom is paid but nothing is designed yet. Empty in every other case.
class CustomSetupCard extends ConsumerWidget {
  const CustomSetupCard({super.key, this.data, this.onReturn});

  /// Already loaded membership; null reads [membershipProvider].
  final Map<String, dynamic>? data;
  final VoidCallback? onReturn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = data ?? ref.watch(membershipProvider).value;
    if (!membershipNeedsCustomSetup(info)) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.peachSoft,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.ringTrack),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Your Custom membership is active',
            style: TextStyle(
              color: AppColors.navy,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Now pick your muscles for 3 to 7 days and save your plan.',
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 12),
          PocketPrimaryButton(
            label: 'Set up Custom Plan',
            onPressed: () async {
              final container = ProviderScope.containerOf(
                context,
                listen: false,
              );
              await openCustomSetup(context, info);
              container.invalidate(membershipProvider);
              if (context.mounted) onReturn?.call();
            },
          ),
        ],
      ),
    );
  }
}
