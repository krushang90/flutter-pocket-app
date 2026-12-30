import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_logo.dart';
import '../../../core/widgets/pocket_notice.dart';
import 'auth_controller.dart';

class LoginEmailScreen extends ConsumerStatefulWidget {
  const LoginEmailScreen({super.key});

  @override
  ConsumerState<LoginEmailScreen> createState() => _LoginEmailScreenState();
}

class _LoginEmailScreenState extends ConsumerState<LoginEmailScreen> {
  final _email = TextEditingController();
  String? _localError;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _getOtp() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _localError = 'Enter a verified email.');
      showPocketNotice(context, 'Enter a verified email.');
      return;
    }
    setState(() => _localError = null);
    final ok =
        await ref.read(authControllerProvider.notifier).requestEmailOtp(email);
    if (!mounted) return;
    if (ok) context.go('/otp');
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);

    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(flex: 2),
              const PocketLogo(height: 72),
              const SizedBox(height: 28),
              const Text(
                'Sign in with email',
                style: TextStyle(
                  color: AppColors.navy,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Use the email you already verified in Settings.',
                style: TextStyle(color: AppColors.muted, height: 1.4, fontSize: 15),
              ),
              const Spacer(flex: 3),
              const PocketFieldLabel('Verified email'),
              PocketTextField(
                controller: _email,
                hint: 'you@email.com',
                keyboardType: TextInputType.emailAddress,
                onChanged: (_) {
                  if (_localError != null) setState(() => _localError = null);
                },
              ),
              const SizedBox(height: 8),
              const Text(
                "We'll send a one-time password (OTP)",
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              if (_localError != null || auth.error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _localError ?? auth.error!,
                  style: const TextStyle(color: AppColors.danger),
                ),
              ],
              const SizedBox(height: 16),
              PocketPrimaryButton(
                label: 'Get OTP',
                busy: auth.busy,
                onPressed: _getOtp,
              ),
              const SizedBox(height: 14),
              TextButton(
                onPressed: () => context.go('/login'),
                child: const Text('Use mobile number instead'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
