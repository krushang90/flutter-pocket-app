import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../domain/exercise_view.dart';
import 'workout_session_controller.dart';

enum CustomiseAction { done, swap, skip }

/// The one button for set count, Swap and Skip. Hidden when Nest allows none.
class CustomiseExerciseButton extends ConsumerWidget {
  const CustomiseExerciseButton({
    super.key,
    required this.rowId,
    required this.onSwap,
    required this.onSkip,
    this.onSetsChanged,
    this.busy = false,
    this.padding = EdgeInsets.zero,
  });

  final String? rowId;
  final Future<void> Function() onSwap;
  final Future<void> Function() onSkip;
  final VoidCallback? onSetsChanged;
  final bool busy;
  final EdgeInsets padding;

  Future<void> _open(BuildContext context, String id) async {
    final action = await showCanvasSheet<CustomiseAction>(
      context: context,
      child: CustomiseExerciseSheet(rowId: id),
    );
    if (!context.mounted) return;
    switch (action) {
      case CustomiseAction.swap:
        await onSwap();
      case CustomiseAction.skip:
        await onSkip();
      case CustomiseAction.done:
        onSetsChanged?.call();
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(workoutSessionProvider);
    final id = rowId;
    final flags = ref.read(workoutSessionProvider.notifier).customiseFlags(id);
    if (id == null || !flags.any) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: OutlinedButton(
        onPressed: busy ? null : () => _open(context, id),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.orange,
          backgroundColor: AppColors.peach,
          side: const BorderSide(color: AppColors.orange),
          minimumSize: const Size.fromHeight(48),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        child: busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.tune, size: 18),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Customise exercise',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Set count is saved only on Done. Swap and Skip close the sheet and run
/// their own steps on the screen behind it.
class CustomiseExerciseSheet extends ConsumerStatefulWidget {
  const CustomiseExerciseSheet({super.key, required this.rowId});

  final String rowId;

  @override
  ConsumerState<CustomiseExerciseSheet> createState() =>
      _CustomiseExerciseSheetState();
}

class _CustomiseExerciseSheetState
    extends ConsumerState<CustomiseExerciseSheet> {
  late int _count = ref
          .read(workoutSessionProvider)
          .session
          ?.byExerciseId[widget.rowId]
          ?.sets
          .length ??
      1;
  String? _error;
  var _saving = false;

  void _close([CustomiseAction? action]) => Navigator.pop(context, action);

  Future<void> _done() async {
    if (_saving) return;
    final notifier = ref.read(workoutSessionProvider.notifier);
    if (!notifier.customiseFlags(widget.rowId).canAdjustSets) {
      _close(CustomiseAction.done);
      return;
    }
    setState(() => _saving = true);
    final error = await notifier.setSetCount(_count);
    if (!mounted) return;
    if (error == null) {
      _close(CustomiseAction.done);
      return;
    }
    setState(() {
      _saving = false;
      _error = error;
    });
  }

  void _step(int by) => setState(() {
        _count += by;
        _error = null;
      });

  Widget _headerButton(String label, VoidCallback? onTap, {Color? color}) =>
      TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: color ?? AppColors.orange,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          minimumSize: const Size(48, 44),
        ),
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
      );

  Widget _stepButton(IconData icon, String label, VoidCallback? onTap) =>
      IconButton.outlined(
        onPressed: onTap,
        tooltip: label,
        icon: Icon(icon),
        color: AppColors.orange,
        style: IconButton.styleFrom(
          fixedSize: const Size(44, 44),
          side: BorderSide(
            color: onTap == null ? AppColors.border : AppColors.orange,
          ),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(workoutSessionProvider).session;
    final notifier = ref.read(workoutSessionProvider.notifier);
    final flags = notifier.customiseFlags(widget.rowId);
    final exercise = session?.exercisesById[widget.rowId];
    final min = notifier.minSetCount(widget.rowId);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _headerButton('Discard', _close, color: AppColors.muted),
            const Expanded(
              child: Text(
                'Customise exercise',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.navy,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
            ),
            _headerButton('Done', _saving ? null : _done),
          ],
        ),
        const Divider(color: AppColors.border),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                ExerciseView.fromMap(exercise ?? const {}).title,
                style: const TextStyle(
                  color: AppColors.navy,
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                ),
              ),
            ),
            if (flags.canSwap) ...[
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => _close(CustomiseAction.swap),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.navy,
                  side: const BorderSide(color: AppColors.border),
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.swap_horiz, size: 18),
                label: const Text(
                  'Swap',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ],
        ),
        if (flags.canAdjustSets) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Sets',
                  style: TextStyle(
                    color: AppColors.navy,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
              _stepButton(
                Icons.remove,
                'Fewer sets',
                _count > min ? () => _step(-1) : null,
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 52),
                child: Text(
                  '$_count',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.navy,
                    fontWeight: FontWeight.w800,
                    fontSize: 22,
                  ),
                ),
              ),
              _stepButton(Icons.add, 'More sets', () => _step(1)),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppColors.danger, height: 1.3),
                ),
              ),
            ),
        ],
        if (flags.canSkip) ...[
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => _close(CustomiseAction.skip),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.navy,
              side: const BorderSide(color: AppColors.border),
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            icon: const Icon(Icons.skip_next, size: 18),
            label: const Text(
              'Skip',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ],
    );
  }
}
