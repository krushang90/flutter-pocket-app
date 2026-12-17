import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_logo.dart';
import '../../../core/widgets/pocket_notice.dart';
import 'auth_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _phone = TextEditingController();
  String? _localError;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _getOtp() async {
    final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 10) {
      setState(() => _localError = 'Enter a 10-digit mobile number.');
      showPocketNotice(context, 'Enter a 10-digit mobile number.');
      return;
    }
    setState(() => _localError = null);
    ScaffoldMessenger.of(context).clearSnackBars();
    final ok =
        await ref.read(authControllerProvider.notifier).requestOtp(digits);
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).clearSnackBars();
      context.go('/otp');
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);

    return Scaffold(
      backgroundColor: AppColors.bg,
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
                'Your workout plan, built for you',
                style: TextStyle(
                  color: AppColors.navy,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Plans by goal, level and equipment. Every exercise picked by the rules.',
                style: TextStyle(color: AppColors.muted, height: 1.4, fontSize: 15),
              ),
              const Spacer(flex: 3),
              const PocketFieldLabel('Mobile number'),
              PocketTextField(
                controller: _phone,
                hint: '98765 43210',
                keyboardType: TextInputType.phone,
                onChanged: (_) {
                  if (_localError != null) setState(() => _localError = null);
                },
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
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
              const Text(
                'Already have an account? Log in with the same number.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
