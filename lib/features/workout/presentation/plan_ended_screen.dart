import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../home/presentation/member_data_controller.dart';

class PlanEndedScreen extends ConsumerWidget {
  const PlanEndedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dash = ref.watch(memberDashboardProvider).value;
    final expires =
        '${dash?.today['membership_expires_at'] ?? dash?.profile['membership_expires_at'] ?? ''}'
            .trim();
    final date = expires.isEmpty ? 'the expiry date' : expires;
    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            const PocketNavHeader(title: 'Plan ended'),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Your plan ended on $date. Renew to start today\'s workout.',
                      style: const TextStyle(
                        color: AppColors.navy,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Your plan, workouts and history are kept. After you pay, you continue from where you stopped.',
                      style: TextStyle(color: AppColors.muted, height: 1.35),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Settings, Help and My Voice still work.',
                      style: TextStyle(color: AppColors.muted, height: 1.35),
                    ),
                    const Spacer(),
                    PocketPrimaryButton(
                      label: 'Renew',
                      onPressed: () => context.push('/app/membership-change?intent=renew'),
                    ),
                  ],
                ),
              ),
            ),
            const PocketMemberTabs(selected: 1),
          ],
        ),
      ),
    );
  }
}
