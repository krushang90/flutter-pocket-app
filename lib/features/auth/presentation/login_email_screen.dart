import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/navigation/pocket_back.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/validation/field_validators.dart';
import '../../../core/validation/input_formatters.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_logo.dart';
import 'auth_controller.dart';

class LoginEmailScreen extends ConsumerStatefulWidget {
  const LoginEmailScreen({super.key});

  @override
  ConsumerState<LoginEmailScreen> createState() => _LoginEmailScreenState();
}

class _LoginEmailScreenState extends ConsumerState<LoginEmailScreen> {
  final _email = TextEditingController();
  var _showError = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _getOtp() async {
    final email = _email.text.trim();
    if (emailError(email) != null) {
      setState(() => _showError = true);
      scrollToFirstError(context);
      return;
    }
    setState(() => _showError = false);
    final ok =
        await ref.read(authControllerProvider.notifier).requestEmailOtp(email);
    if (!mounted) return;
    if (ok) context.go('/otp');
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final fieldError = _showError ? emailError(_email.text) : null;

    return PocketBackScope(
      onBack: () => context.go('/login'),
      child: Scaffold(
        backgroundColor: AppColors.canvasGrey,
        body: SafeArea(
          child: PocketFillScroll(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
            children: [
              const SizedBox.shrink(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const PocketFieldLabel('Verified email'),
                  PocketTextField(
                    controller: _email,
                    hint: 'you@email.com',
                    errorText: fieldError,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    inputFormatters: emailInputFormatters,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    "We'll send a one-time password (OTP)",
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                  if (fieldError == null && auth.error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      auth.error!,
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
            ],
          ),
        ),
      ),
    );
  }
}
