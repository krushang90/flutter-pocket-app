import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Pop if possible; otherwise go to [fallback] (or [fallback] builder).
void pocketBack(
  BuildContext context, {
  required String fallback,
}) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go(fallback);
  }
}

/// Makes the phone's Back (button or swipe) run the same [onBack] as the
/// back button on the screen.
class PocketBackScope extends StatelessWidget {
  const PocketBackScope({super.key, required this.onBack, required this.child});

  final VoidCallback onBack;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) onBack();
    },
    child: child,
  );
}
