import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../data/mock_auth.dart';
import '../domain/auth_models.dart';
import 'auth_controller.dart';

class OtpScreen extends ConsumerStatefulWidget {
  const OtpScreen({super.key});

  @override
  ConsumerState<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends ConsumerState<OtpScreen> {
  String _code = '';
  var _seconds = 24;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).clearSnackBars();
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_seconds <= 0) {
        timer.cancel();
        return;
      }
      setState(() => _seconds -= 1);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_code.length < 6) return;
    final ok =
        await ref.read(authControllerProvider.notifier).verifyOtp(_code);
    if (!mounted) return;
    if (ok) {
      final status = ref.read(authControllerProvider).status;
      context.go(authStatusRoute(status));
    }
  }

  Future<void> _resend() async {
    if (_seconds > 0) return;
    final phone = ref.read(authControllerProvider).phone;
    if (phone == null) {
      context.go('/login');
      return;
    }
    final email = ref.read(authControllerProvider).email;
    if (email != null && email.contains('@')) {
      await ref.read(authControllerProvider.notifier).requestEmailOtp(email);
    } else {
      await ref.read(authControllerProvider.notifier).requestOtp(phone);
    }
    if (!mounted) return;
    setState(() => _seconds = 24);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_seconds <= 0) {
        timer.cancel();
        return;
      }
      setState(() => _seconds -= 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final sentTo = (auth.email != null && auth.email!.contains('@'))
        ? auth.email!
        : formatPhoneLabel(auth.phone);

    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PocketNavHeader(
              title: 'Verify',
              subtitle: 'Step 2 of 15',
              // Not null: that would let the phone's Back close the app.
              onBack: auth.busy
                  ? () {}
                  : () async {
                      await ref
                          .read(authControllerProvider.notifier)
                          .returnToLogin();
                      if (context.mounted) context.go('/login');
                    },
            ),
            const PocketStepBar(step: 2),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Enter the OTP',
                      style: TextStyle(
                        color: AppColors.navy,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      sentTo.isEmpty ? 'Sent to +91' : 'Sent to $sentTo',
                      style: const TextStyle(color: AppColors.muted, fontSize: 15),
                    ),
                    if (kDebugMode) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Development OTP: ${auth.debugOtp ?? MockAuth.otp}',
                        style: const TextStyle(
                          color: AppColors.navy,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    PocketOtpBoxes(
                      onChanged: (value) => setState(() => _code = value),
                    ),
                    const SizedBox(height: 14),
                    GestureDetector(
                      onTap: auth.busy ? null : _resend,
                      child: Text.rich(
                        TextSpan(
                          text: "Didn't get it? ",
                          style: const TextStyle(color: AppColors.muted),
                          children: [
                            TextSpan(
                              text: _seconds > 0
                                  ? 'Resend in ${formatClock(_seconds)}'
                                  : 'Resend',
                              style: const TextStyle(
                                color: AppColors.orange,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (auth.error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        auth.error!,
                        style: const TextStyle(color: AppColors.danger, height: 1.35),
                      ),
                    ],
                    const Spacer(),
                    PocketPrimaryButton(
                      label: 'Verify and sign in',
                      busy: auth.busy,
                      onPressed: _code.length == 6 ? _verify : null,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
