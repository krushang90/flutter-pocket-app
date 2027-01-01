import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Red text under a field that is not a text input. Draws nothing when
/// [message] is null.
class PocketFieldError extends StatelessWidget {
  const PocketFieldError(this.message, {super.key});

  static const style = TextStyle(
    color: AppColors.danger,
    fontSize: 12,
    fontWeight: FontWeight.w600,
  );

  final String? message;

  @override
  Widget build(BuildContext context) {
    final text = message;
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
      child: Semantics(liveRegion: true, child: Text(text, style: style)),
    );
  }
}

/// Scrolls to the topmost field error under [context], once it is drawn.
void scrollToFirstError(BuildContext context) {
  WidgetsBinding.instance
    ..addPostFrameCallback((_) {
      if (!context.mounted) return;
      Element? first;
      void visit(Element element) {
        if (first != null) return;
        final widget = element.widget;
        if ((widget is InputDecorator && widget.decoration.errorText != null) ||
            (widget is PocketFieldError && widget.message != null)) {
          first = element;
          return;
        }
        element.visitChildren(visit);
      }

      context.visitChildElements(visit);
      final target = first;
      if (target == null) return;
      Scrollable.ensureVisible(
        target,
        alignment: 0.2,
        duration: const Duration(milliseconds: 250),
      );
    })
    ..ensureVisualUpdate();
}
