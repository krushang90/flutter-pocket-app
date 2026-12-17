import 'package:material_ui/material_ui.dart';

import '../network/api_client.dart';
import '../network/api_exception_mapper.dart';
import '../theme/app_colors.dart';

class AsyncBody extends StatelessWidget {
  const AsyncBody({
    super.key,
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.child,
  });

  final bool loading;
  final Object? error;
  final VoidCallback onRetry;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.orange));
    }
    if (error != null) {
      final String msg;
      if (error is ApiFailure) {
        final f = error as ApiFailure;
        final ep = f.endpoint ?? '';
        msg = ep.isEmpty ? f.message : '$ep: ${f.message}';
      } else {
        msg = sanitizeApiMessage(error.toString());
      }
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                msg,
                textAlign: TextAlign.center,
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.danger, height: 1.35),
              ),
              const SizedBox(height: 8),
              const SizedBox(height: 16),
              FilledButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    return child;
  }
}
