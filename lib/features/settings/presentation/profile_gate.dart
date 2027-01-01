import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/navigation/pocket_back.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/async_body.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../home/presentation/member_data_controller.dart';
import '../../plan_setup/data/final9_prefs_store.dart';

/// Opens [child] once the member's profile has loaded. The profile forms read
/// it only when they open, so an early start would leave them empty.
class ProfileGate extends ConsumerStatefulWidget {
  const ProfileGate({
    super.key,
    required this.title,
    required this.child,
    this.needsPrefs = false,
  });

  final String title;
  final Widget child;

  /// Also wait for the saved kg / lb choice.
  final bool needsPrefs;

  @override
  ConsumerState<ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends ConsumerState<ProfileGate> {
  /// Stays true, so a later refresh never throws away what was typed.
  var _opened = false;
  var _retrying = false;

  Future<void> _retry() async {
    setState(() => _retrying = true);
    await ref.read(memberDashboardProvider.notifier).refresh();
    if (mounted) setState(() => _retrying = false);
  }

  @override
  Widget build(BuildContext context) {
    final dashboard = ref.watch(memberDashboardProvider);
    final prefsReady =
        !widget.needsPrefs || ref.watch(final9PrefsProvider).ready;
    if (dashboard.value != null && prefsReady) _opened = true;
    if (_opened) return widget.child;

    final error = dashboard.value == null ? dashboard.error : null;
    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: widget.title,
              onBack: () => pocketBack(context, fallback: '/app/settings'),
            ),
            Expanded(
              child: AsyncBody(
                loading: _retrying || error == null,
                error: error,
                onRetry: _retry,
                child: const SizedBox.shrink(),
              ),
            ),
            const PocketMemberTabs(selected: 3),
          ],
        ),
      ),
    );
  }
}
