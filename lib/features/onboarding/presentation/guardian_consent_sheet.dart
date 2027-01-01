import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/validation/field_validators.dart';
import '../../../core/validation/input_formatters.dart';
import '../../../core/widgets/pocket_canvas.dart';

/// Asks a parent or guardian to agree. Returns their name, or null when the
/// sheet is closed without consent.
Future<String?> showGuardianConsentSheet(
  BuildContext context, {
  String name = '',
  bool agreed = false,
}) {
  return showCanvasSheet<String>(
    context: context,
    child: _GuardianConsentSheet(name: name, agreed: agreed),
  );
}

class _GuardianConsentSheet extends StatefulWidget {
  const _GuardianConsentSheet({required this.name, required this.agreed});

  final String name;
  final bool agreed;

  @override
  State<_GuardianConsentSheet> createState() => _GuardianConsentSheetState();
}

class _GuardianConsentSheetState extends State<_GuardianConsentSheet> {
  late final _name = TextEditingController(text: widget.name);
  late var _agreed = widget.agreed;
  var _showErrors = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String? get _nameError => nameError(_name.text, label: "the guardian's name");

  void _submit() {
    if (_nameError != null || !_agreed) {
      setState(() => _showErrors = true);
      scrollToFirstError(context);
      return;
    }
    Navigator.pop(context, _name.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return CanvasSheetBody(
      title: 'Parent / guardian consent',
      children: [
        const Text(
          'This member is under 18. A parent or guardian must agree before they can use Pocket.',
          style: TextStyle(color: AppColors.muted, height: 1.35),
        ),
        const SizedBox(height: 14),
        const PocketFieldLabel("Guardian's full name"),
        PocketTextField(
          controller: _name,
          hint: 'Anil Sharma',
          errorText: _showErrors ? _nameError : null,
          keyboardType: TextInputType.name,
          textCapitalization: TextCapitalization.words,
          inputFormatters: nameInputFormatters,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        PocketCheckRow(
          label:
              'I am the parent / guardian and agree to the above for this member.',
          value: _agreed,
          onChanged: (v) => setState(() => _agreed = v),
        ),
        PocketFieldError(
          _showErrors && !_agreed ? 'Tick the box to agree.' : null,
        ),
        const SizedBox(height: 14),
        PocketPrimaryButton(label: 'Agree and continue', onPressed: _submit),
        const SizedBox(height: 10),
        const Text(
          'No tick: sign-up stops (answers kept).',
          style: TextStyle(color: AppColors.muted, fontSize: 13),
        ),
      ],
    );
  }
}
