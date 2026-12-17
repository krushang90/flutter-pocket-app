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
