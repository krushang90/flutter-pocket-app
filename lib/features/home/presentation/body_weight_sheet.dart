import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_exception_mapper.dart';
import '../../../core/validation/field_validators.dart';
import '../../../core/validation/input_formatters.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_notice.dart';

/// Asks for the body weight in kg. Stays open until [onSave] works or the
/// member closes it.
Future<void> showBodyWeightSheet(
  BuildContext context, {
  required String title,
  required String action,
  required Future<void> Function(double kg) onSave,
}) {
  return showCanvasSheet<void>(
    context: context,
    child: _BodyWeightSheet(title: title, action: action, onSave: onSave),
  );
}

class _BodyWeightSheet extends StatefulWidget {
  const _BodyWeightSheet({
    required this.title,
    required this.action,
    required this.onSave,
  });

  final String title;
  final String action;
  final Future<void> Function(double kg) onSave;

  @override
  State<_BodyWeightSheet> createState() => _BodyWeightSheetState();
}

class _BodyWeightSheetState extends State<_BodyWeightSheet> {
  final _weight = TextEditingController();
  var _showError = false;
  var _busy = false;

  @override
  void dispose() {
    _weight.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (weightTextError(_weight.text) != null) {
      setState(() => _showError = true);
      scrollToFirstError(context);
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.onSave(parseNumber(_weight.text)!);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showPocketNotice(
        context,
        memberFacingError(e, 'Could not save. Try again.'),
        error: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return CanvasSheetBody(
      title: widget.title,
      children: [
        const PocketFieldLabel('Body weight (kg)'),
        PocketTextField(
          controller: _weight,
          errorText: _showError ? weightTextError(_weight.text) : null,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: weightInputFormatters,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),
        PocketPrimaryButton(
          label: widget.action,
          busy: _busy,
          onPressed: _save,
        ),
      ],
    );
  }
}
