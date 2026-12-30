import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_exception_mapper.dart';
import '../../../core/network/member_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_notice.dart';
import '../../home/presentation/member_data_controller.dart';

Map<String, dynamic>? membershipRow(Map<String, dynamic>? data) {
  final membership = data?['membership'];
  return membership is Map ? Map<String, dynamic>.from(membership) : null;
}

List<Map<String, dynamic>> membershipPlans(Map<String, dynamic>? data) {
  return data?['plans'] is List
      ? (data!['plans'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList()
      : const <Map<String, dynamic>>[];
}

String membershipPlanName(List<Map<String, dynamic>> plans, String? code) {
  for (final plan in plans) {
    if ('${plan['code']}' == '$code') return '${plan['name'] ?? code}';
  }
  return code ?? 'Plan';
}

bool membershipIsTrial(Map<String, dynamic>? row) {
  return row?['is_trial'] == true || '${row?['status'] ?? ''}' == 'trial';
}

bool membershipHasCustom(Map<String, dynamic>? data) {
  final row = membershipRow(data);
  if (row == null) return false;
  final status = '${row['status'] ?? ''}';
  return '${row['kind'] ?? ''}' == 'custom' &&
      (status == 'trial' || status == 'active');
}

class MembershipScreen extends ConsumerStatefulWidget {
  const MembershipScreen({super.key});

  @override
  ConsumerState<MembershipScreen> createState() => _MembershipScreenState();
}

class _MembershipScreenState extends ConsumerState<MembershipScreen> {
  Map<String, dynamic>? _data;
  String? _error;
  var _busy = true;
  var _trialOpened = false;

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
      if (!_trialOpened && membershipIsTrial(membershipRow(data)) && mounted) {
        _trialOpened = true;
        await context.push('/app/membership-trial');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = memberFacingError(e);
        _busy = false;
      });
    }
  }

  Future<void> _setAutoRenew(bool value) async {
    if (!value) {
      final off = await context.push<bool>('/app/membership-autorenew');
      if (off != true) return;
    }
    try {
      final next = await ref.read(memberApiProvider).setMembershipAutoRenew(value);
      if (!mounted) return;
      setState(() => _data = next);
    } catch (e) {
      if (!mounted) return;
      showPocketNotice(context, memberFacingError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final row = membershipRow(_data);
    final plans = membershipPlans(_data);
    final kind = '${row?['kind'] ?? 'guided'}' == 'custom' ? 'Custom' : 'Guided';
    final trial = membershipIsTrial(row);
    final expires = '${row?['expires_at'] ?? '—'}';
    final nextRenewal = row?['auto_renew'] == true ? expires : 'Off';
    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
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
                        if (row == null)
                          const Text(
                            'No membership is on this account yet.',
                            style: TextStyle(color: AppColors.muted, height: 1.35),
                          )
                        else ...[
                          Text(
                            '$kind · ${membershipPlanName(plans, '${row['plan_code'] ?? ''}')}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Start ${row['starts_at'] ?? '—'} · Expiry $expires',
                            style: const TextStyle(color: AppColors.muted),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Next renewal $nextRenewal',
                            style: const TextStyle(color: AppColors.muted),
                          ),
                          if (trial) ...[
                            const SizedBox(height: 12),
                            PocketGhostButton(
                              label: 'Free trial',
                              onPressed: () => context.push('/app/membership-trial'),
                            ),
                          ],
                          const SizedBox(height: 16),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Auto-renew'),
                            value: row['auto_renew'] == true,
                            onChanged: _setAutoRenew,
                          ),
                          const SizedBox(height: 12),
                          PocketPrimaryButton(
                            label: 'Change plan',
                            onPressed: () async {
                              await context.push('/app/membership-change');
                              if (mounted) _load();
                            },
                          ),
                          const SizedBox(height: 8),
                          PocketGhostButton(
                            label: 'Renew',
                            onPressed: () async {
                              await context.push('/app/membership-change?intent=renew');
                              if (mounted) _load();
                            },
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Payment history',
                            style: TextStyle(
                              color: AppColors.navy,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ..._invoiceRows(),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _invoiceRows() {
    final raw = _data?['invoices'];
    final items = raw is List
        ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : const <Map<String, dynamic>>[];
    if (items.isEmpty) {
      return const [
        Text(
          'No payments yet.',
          style: TextStyle(color: AppColors.muted),
        ),
      ];
    }
    return [
      for (final row in items)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            '${row['invoice_no'] ?? 'Invoice'} · ₹${row['amount_inr'] ?? '—'} · ${'${row['issued_at'] ?? ''}'.split('T').first}',
            style: const TextStyle(color: AppColors.muted, height: 1.35),
          ),
        ),
    ];
  }
}

class MembershipTrialScreen extends ConsumerStatefulWidget {
  const MembershipTrialScreen({super.key});

  @override
  ConsumerState<MembershipTrialScreen> createState() =>
      _MembershipTrialScreenState();
}

class _MembershipTrialScreenState extends ConsumerState<MembershipTrialScreen> {
  Map<String, dynamic>? _data;
  var _busy = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await ref.read(memberApiProvider).fetchMembership();
      if (!mounted) return;
      setState(() {
        _data = data;
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final row = membershipRow(_data);
    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            const PocketNavHeader(title: 'Membership free trial'),
            Expanded(
              child: _busy
                  ? const Center(child: CircularProgressIndicator())
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Your free trial ends on ${row?['expires_at'] ?? 'the trial date'}.',
                            style: const TextStyle(
                              color: AppColors.navy,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              height: 1.3,
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Guided is on during the trial. Custom Plan needs a Custom membership. Pay to keep your plan after the trial.',
                            style: TextStyle(color: AppColors.muted, height: 1.35),
                          ),
                          const Spacer(),
                          PocketPrimaryButton(
                            label: 'Choose a plan',
                            onPressed: () => context.push('/app/membership-change'),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class MembershipChangeScreen extends ConsumerStatefulWidget {
  const MembershipChangeScreen({super.key, this.intent, this.preferCustom = false});

  final String? intent;
  final bool preferCustom;

  @override
  ConsumerState<MembershipChangeScreen> createState() =>
      _MembershipChangeScreenState();
}

class _MembershipChangeScreenState extends ConsumerState<MembershipChangeScreen> {
  Map<String, dynamic>? _data;
  String? _error;
  String? _selected;
  final _offer = TextEditingController();
  var _busy = true;
  String? _offerNote;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _offer.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await ref.read(memberApiProvider).fetchMembership();
      if (!mounted) return;
      final plans = membershipPlans(data);
      String? selected;
      if (widget.preferCustom) {
        for (final plan in plans) {
          if ('${plan['kind']}' == 'custom' &&
              '${plan['code']}'.contains('monthly')) {
            selected = '${plan['code']}';
            break;
          }
        }
      }
      selected ??= membershipRow(data)?['plan_code']?.toString();
      setState(() {
        _data = data;
        _selected = selected;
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

  Future<void> _applyOffer() async {
    final code = _offer.text.trim();
    if (code.isEmpty || _selected == null) return;
    try {
      final intent = widget.intent == 'renew' ? 'renew' : 'new';
      final priced = await ref.read(memberApiProvider).applyMembershipOffer(
            code: code,
            planCode: _selected!,
            intent: intent,
          );
      if (!mounted) return;
      setState(() {
        _offerNote =
            'Offer applied. Pay ₹${priced['amount_inr']} including GST.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _offerNote = memberFacingError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final plans = membershipPlans(_data);
    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            const PocketNavHeader(title: 'Upgrade or change plan'),
            Expanded(
              child: _busy
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (_error != null)
                          Text(_error!, style: const TextStyle(color: AppColors.muted)),
                        const Text(
                          'Guided or Custom, then Monthly, Quarterly, Half-yearly or Yearly. Prices include GST.',
                          style: TextStyle(color: AppColors.muted, height: 1.35),
                        ),
                        const SizedBox(height: 12),
                        for (final plan in plans)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text('${plan['name'] ?? plan['code']}'),
                            subtitle: Text(
                              '₹${plan['price_inr'] ?? '—'} · ${plan['duration_days'] ?? ''} days',
                            ),
                            trailing: Icon(
                              _selected == '${plan['code']}'
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_off,
                              color: AppColors.navy,
                            ),
                            onTap: () =>
                                setState(() => _selected = '${plan['code']}'),
                          ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _offer,
                          decoration: const InputDecoration(
                            labelText: 'Offer code',
                            hintText: 'New plans and renewals only',
                          ),
                        ),
                        const SizedBox(height: 8),
                        PocketGhostButton(
                          label: 'Apply offer',
                          onPressed: _applyOffer,
                        ),
                        if (_offerNote != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _offerNote!,
                            style: const TextStyle(color: AppColors.muted),
                          ),
                        ],
                        const SizedBox(height: 16),
                        PocketPrimaryButton(
                          label: 'Continue to payment',
                          onPressed: _selected == null
                              ? null
                              : () {
                                  final offer = _offer.text.trim();
                                  final intent = widget.intent ?? '';
                                  context.push(
                                    '/app/membership-pay?plan=${Uri.encodeComponent(_selected!)}'
                                    '${intent.isEmpty ? '' : '&intent=${Uri.encodeComponent(intent)}'}'
                                    '${offer.isEmpty ? '' : '&offer=${Uri.encodeComponent(offer)}'}',
                                  );
                                },
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class MembershipPayScreen extends ConsumerStatefulWidget {
  const MembershipPayScreen({
    super.key,
    required this.planCode,
    this.intent,
    this.offerCode,
  });

  final String planCode;
  final String? intent;
  final String? offerCode;

  @override
  ConsumerState<MembershipPayScreen> createState() => _MembershipPayScreenState();
}

class _MembershipPayScreenState extends ConsumerState<MembershipPayScreen> {
  var _method = 'upi';
  var _busy = false;
  String? _error;
  Map<String, dynamic>? _checkout;

  Future<void> _startCheckout() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await ref.read(memberApiProvider).checkoutMembership(
            planCode: widget.planCode,
            method: _method,
            intent: widget.intent,
            offerCode: widget.offerCode,
          );
      if (!mounted) return;
      setState(() {
        _checkout = data;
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

  Future<void> _pay() async {
    final payment = _checkout?['payment'];
    final paymentId = payment is Map ? '${payment['id'] ?? ''}' : '';
    if (paymentId.isEmpty) {
      await _startCheckout();
      return;
    }
    setState(() => _busy = true);
    try {
      final sandbox = _checkout?['sandbox'] == true;
      final paid = await ref.read(memberApiProvider).payMembership(
            paymentId: paymentId,
            sandbox: sandbox,
          );
      if (!mounted) return;
      ref.invalidate(memberDashboardProvider);
      context.go(
        '/app/membership-done',
        extra: paid,
      );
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
    final payment = _checkout?['payment'];
    final amount = payment is Map ? payment['amount_inr'] : null;
    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            const PocketNavHeader(title: 'Payment'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    'Pay for ${widget.planCode.replaceAll('_', ' ')} with the store, UPI, or card.',
                    style: const TextStyle(color: AppColors.muted, height: 1.35),
                  ),
                  const SizedBox(height: 12),
                  for (final method in const [
                    ('store', 'Store'),
                    ('upi', 'UPI'),
                    ('card', 'Card'),
                  ])
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(method.$2),
                      trailing: Icon(
                        _method == method.$1
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off,
                        color: AppColors.navy,
                      ),
                      onTap: () => setState(() {
                        _method = method.$1;
                        _checkout = null;
                      }),
                    ),
                  if (amount != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Amount ₹$amount including GST.',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(_error!, style: const TextStyle(color: AppColors.muted)),
                  ],
                  const SizedBox(height: 16),
                  PocketPrimaryButton(
                    label: _checkout == null ? 'Continue' : 'Pay',
                    busy: _busy,
                    onPressed: _busy
                        ? null
                        : () {
                            if (_checkout == null) {
                              _startCheckout();
                            } else {
                              _pay();
                            }
                          },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class MembershipDoneScreen extends StatelessWidget {
  const MembershipDoneScreen({super.key, this.payload});

  final Map<String, dynamic>? payload;

  @override
  Widget build(BuildContext context) {
    final invoice = payload?['invoice'];
    final invoiceMap =
        invoice is Map ? Map<String, dynamic>.from(invoice) : const <String, dynamic>{};
    final membership = membershipRow(payload);
    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            const PocketNavHeader(title: 'Payment done'),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Payment done. Your membership is active.',
                      style: TextStyle(
                        color: AppColors.navy,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'GST invoice ${invoiceMap['invoice_no'] ?? '—'} · ₹${invoiceMap['amount_inr'] ?? '—'} (GST ₹${invoiceMap['gst_inr'] ?? '—'}).',
                      style: const TextStyle(color: AppColors.muted, height: 1.35),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Plan expiry ${membership?['expires_at'] ?? '—'}.',
                      style: const TextStyle(color: AppColors.muted, height: 1.35),
                    ),
                    const Spacer(),
                    PocketPrimaryButton(
                      label: 'Back to membership',
                      onPressed: () => context.go('/app/membership'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class MembershipAutoRenewScreen extends StatelessWidget {
  const MembershipAutoRenewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            const PocketNavHeader(title: 'Turn off auto-renew?'),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Turn off auto-renew?',
                      style: TextStyle(
                        color: AppColors.navy,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Your plan stays until the expiry date. After that you will need to renew to start workouts.',
                      style: TextStyle(color: AppColors.muted, height: 1.35),
                    ),
                    const Spacer(),
                    PocketPrimaryButton(
                      label: 'Turn off auto-renew',
                      onPressed: () => Navigator.pop(context, true),
                    ),
                    const SizedBox(height: 8),
                    PocketGhostButton(
                      label: 'Keep auto-renew',
                      onPressed: () => Navigator.pop(context, false),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
