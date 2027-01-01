import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/navigation/pocket_back.dart';
import '../../../core/network/api_exception_mapper.dart';
import '../../../core/network/catalog_api.dart';
import '../../../core/network/member_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_notice.dart';

class PartnerGymScreen extends ConsumerStatefulWidget {
  const PartnerGymScreen({super.key});

  @override
  ConsumerState<PartnerGymScreen> createState() => _PartnerGymScreenState();
}

class _PartnerGymScreenState extends ConsumerState<PartnerGymScreen> {
  List<Map<String, dynamic>> _gyms = const [];
  Map<String, dynamic>? _linked;
  String? _error;
  var _busy = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final gyms = await ref.read(catalogApiProvider).fetchPartnerGyms();
      final linked = await ref.read(memberApiProvider).fetchPartnerGym();
      if (!mounted) return;
      setState(() {
        _gyms = gyms;
        _linked = linked;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = memberFacingError(e);
        _busy = false;
      });
    }
  }

  Future<void> _link(String? gymId) async {
    try {
      final linked = await ref.read(memberApiProvider).linkPartnerGym(gymId);
      if (!mounted) return;
      setState(() => _linked = linked);
    } catch (e) {
      if (!context.mounted) return;
      showPocketNotice(context, memberFacingError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final gym = _linked?['gym'];
    final linkedId = gym is Map ? '${gym['id'] ?? ''}' : '';
    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: 'Select my gym',
              onBack: () => pocketBack(context, fallback: '/app/plan-setup'),
            ),
            Expanded(
              child: _busy
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (_error != null)
                          Text(_error!, style: const TextStyle(color: AppColors.muted)),
                        if (_gyms.isEmpty)
                          const Text(
                            'No partner gyms are listed yet.',
                            style: TextStyle(color: AppColors.muted, height: 1.35),
                          ),
                        for (final gymRow in _gyms)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text('${gymRow['name'] ?? ''}'),
                            subtitle: Text('${gymRow['city'] ?? ''}'),
                            trailing: linkedId == '${gymRow['id']}'
                                ? const Text('Linked')
                                : null,
                            onTap: () => _link('${gymRow['id']}'),
                          ),
                        if (linkedId.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          PocketGhostButton(
                            label: 'Use my own list',
                            onPressed: () => _link(null),
                          ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
