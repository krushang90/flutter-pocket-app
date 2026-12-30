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
  final _email = TextEditingController();
  String? _localError;
  var _emailTab = false;

  @override
  void dispose() {
    _phone.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _getOtp() async {
    if (_emailTab) {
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
      return;
    }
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
                'Welcome back',
                style: TextStyle(
                  color: AppColors.navy,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Sign in with your mobile number or verified email.',
                style: TextStyle(color: AppColors.muted, height: 1.4, fontSize: 15),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: PocketPill(
                      label: 'Mobile number',
                      selected: !_emailTab,
                      onTap: () => setState(() {
                        _emailTab = false;
                        _localError = null;
                      }),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: PocketPill(
                      label: 'Email',
                      selected: _emailTab,
                      onTap: () => setState(() {
                        _emailTab = true;
                        _localError = null;
                      }),
                    ),
                  ),
                ],
              ),
              const Spacer(flex: 2),
              PocketSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_emailTab) ...[
                      const PocketFieldLabel('Verified email'),
                      PocketTextField(
                        controller: _email,
                        hint: 'you@email.com',
                        keyboardType: TextInputType.emailAddress,
                        onChanged: (_) {
                          if (_localError != null) setState(() => _localError = null);
                        },
                      ),
                    ] else ...[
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
                    ],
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
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Already have an account? Sign in with your mobile or email',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              TextButton(
                onPressed: () => context.push('/help'),
                child: const Text("Can't use your mobile or email?"),
              ),
              TextButton(
                onPressed: () => context.go('/signup'),
                child: const Text('New to Pocket? Sign up'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
