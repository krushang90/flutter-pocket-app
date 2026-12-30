import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../domain/auth_models.dart';
import 'auth_controller.dart';

/// Boot screen. Welcome and phone entry live on S00 Login.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(_boot);
  }

  Future<void> _boot() async {
    await ref.read(authControllerProvider.notifier).bootstrap();
    if (!mounted) return;
    final status = ref.read(authControllerProvider).status;
    if (status == AuthStatus.unauthenticated) {
      context.go('/login');
      return;
    }
    context.go(authStatusRoute(status));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: Center(
        child: Image.asset(
          'assets/images/pocket-logo.png',
          width: 180,
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}
