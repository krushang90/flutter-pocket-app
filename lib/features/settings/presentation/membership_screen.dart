import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_exception_mapper.dart';
import '../../../core/network/member_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../home/presentation/member_data_controller.dart';

class MembershipScreen extends ConsumerStatefulWidget {
  const MembershipScreen({super.key});

  @override
  ConsumerState<MembershipScreen> createState() => _MembershipScreenState();
}

class _MembershipScreenState extends ConsumerState<MembershipScreen> {
  Map<String, dynamic>? _data;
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
      final data = await ref.read(memberApiProvider).fetchMembership();
      if (!mounted) return;
      setState(() {
        _data = data;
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

  @override
  Widget build(BuildContext context) {
    final membership = _data?['membership'];
    final row = membership is Map ? Map<String, dynamic>.from(membership) : null;
    final plans = _data?['plans'] is List
        ? (_data!['plans'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : const <Map<String, dynamic>>[];
    String planName(String? code) {
      for (final plan in plans) {
        if ('${plan['code']}' == '$code') return '${plan['name'] ?? code}';
      }
      return code ?? 'Plan';
    }
    final dash = ref.watch(memberDashboardProvider).value;
    final planKind =
        '${dash?.activePlan['plan_kind'] ?? ''}'.toLowerCase() == 'custom'
            ? 'Custom'
            : 'Guided';
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            const PocketNavHeader(title: 'Membership'),
            Expanded(
              child: _busy
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (_error != null)
                          Text(_error!, style: const TextStyle(color: AppColors.muted)),
                        if (plans.isNotEmpty) ...[
                          const Text(
                            'Plans',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 8),
                          for (final plan in plans)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Text(
                                '${plan['name'] ?? plan['code']} · ${plan['duration_days'] ?? ''} days',
                                style: const TextStyle(color: AppColors.muted),
                              ),
                            ),
                          const SizedBox(height: 16),
                        ],
                        if (row == null)
                          const Text(
                            'No membership is on this account yet.',
                            style: TextStyle(color: AppColors.muted, height: 1.35),
                          )
                        else ...[
                          Text(
                            '${planName('${row['plan_code'] ?? ''}')} · ${row['status'] ?? ''}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '$planKind · Start ${row['starts_at'] ?? '—'} · Expiry ${row['expires_at'] ?? '—'}',
                            style: const TextStyle(color: AppColors.muted),
                          ),
                          const SizedBox(height: 16),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Auto-renew'),
                            value: row['auto_renew'] == true,
                            onChanged: (v) async {
                              try {
                                final next = await ref
                                    .read(memberApiProvider)
                                    .setMembershipAutoRenew(v);
                                if (!mounted) return;
                                setState(() => _data = next);
                              } catch (e) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(memberFacingError(e))),
                                );
                              }
                            },
                          ),
                          const SizedBox(height: 12),
                          PocketPrimaryButton(
                            label: 'Renew',
                            onPressed: () async {
                              try {
                                await ref.read(memberApiProvider).renewMembership();
                              } catch (e) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(memberFacingError(e))),
                                );
                              }
                            },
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
