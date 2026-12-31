import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_exception_mapper.dart';
import '../../../core/network/member_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_notice.dart';
import '../../home/presentation/member_data_controller.dart';
import '../domain/membership_pricing.dart';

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
  List<MembershipPlanOption> _plans = const [];
  String? _error;
  MembershipPlanOption? _selected;
  final _offer = TextEditingController();
  var _busy = true;
  var _applying = false;
  String? _offerNote;

  /// Set only after the server accepted the code for the selected plan.
  ({String code, num amount})? _applied;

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
      final plans = membershipPlans(data).map(MembershipPlanOption.fromMap).toList()
        ..sort((a, b) => b.days.compareTo(a.days));
      setState(() {
        _data = data;
        _plans = plans;
        _selected = firstPlanSelection(
          plans: plans,
          row: membershipRow(data),
          preferCustom: widget.preferCustom,
        );
        _error = plans.isEmpty ? 'No plans to show yet. Try again.' : null;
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

  void _retry() {
    setState(() {
      _busy = true;
      _error = null;
    });
    _load();
  }

  void _clearOffer() {
    _applied = null;
    _offerNote = null;
  }

  void _select(MembershipPlanOption plan) {
    if (plan.code == _selected?.code) return;
    setState(() {
      _selected = plan;
      _clearOffer();
    });
  }

  void _selectKind(String kind) {
    final current = _selected;
    if (current == null || current.kind == kind) return;
    final options = _plans.where((p) => p.kind == kind).toList();
    if (options.isEmpty) return;
    _select(
      options.firstWhere(
        (p) => p.months == current.months,
        orElse: () => options.first,
      ),
    );
  }

  Future<void> _applyOffer() async {
    final code = _offer.text.trim();
    final plan = _selected;
    if (code.isEmpty || plan == null || _applying) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final renewing = widget.intent == 'renew';
    if (!renewing && membershipIsPaidActive(membershipRow(_data))) {
      setState(() {
        _applied = null;
        _offerNote = 'Offer codes apply to new plans and renewals only.';
      });
      return;
    }
    setState(() {
      _applying = true;
      _clearOffer();
    });
    // The answer only counts for the plan and code it was asked for.
    bool stillWanted() =>
        _selected?.code == plan.code && _offer.text.trim() == code;
    try {
      final priced = await ref.read(memberApiProvider).applyMembershipOffer(
            code: code,
            planCode: plan.code,
            intent: renewing ? 'renew' : 'new',
          );
      if (!mounted) return;
      final amount = num.tryParse('${priced['amount_inr'] ?? ''}');
      setState(() {
        _applying = false;
        if (!stillWanted()) return;
        if (amount == null) {
          _offerNote = 'Could not apply this code. Try again.';
        } else {
          _applied = (code: code, amount: amount);
          _offerNote = 'Offer applied.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _applying = false;
        if (stillWanted()) _offerNote = memberFacingError(e);
      });
    }
  }

  void _continue(MembershipPlanOption plan) {
    final intent = widget.intent ?? '';
    final offer = _applied?.code ?? '';
    context.push(
      '/app/membership-pay?plan=${Uri.encodeComponent(plan.code)}'
      '${intent.isEmpty ? '' : '&intent=${Uri.encodeComponent(intent)}'}'
      '${offer.isEmpty ? '' : '&offer=${Uri.encodeComponent(offer)}'}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const PocketNavHeader(
              title: 'Upgrade or change plan',
              subtitle: 'All prices include GST',
            ),
            Expanded(
              child: _busy
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null || selected == null
                      ? ListView(
                          padding: const EdgeInsets.all(20),
                          children: [
                            Text(
                              _error ?? 'No plans to show yet. Try again.',
                              style: const TextStyle(
                                color: AppColors.muted,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 12),
                            PocketGhostButton(label: 'Retry', onPressed: _retry),
                          ],
                        )
                      : _body(selected),
            ),
            if (!_busy && _error == null && selected != null)
              _PayBar(
                name: selected.name,
                amount: _applied?.amount ?? selected.price,
                onContinue: () => _continue(selected),
              ),
          ],
        ),
      ),
    );
  }

  Widget _body(MembershipPlanOption selected) {
    final custom = selected.kind == 'custom';
    final options = _plans.where((p) => p.kind == selected.kind).toList();
    final best = options.fold<int>(0, (top, p) {
      final save = p.savePercent(_plans);
      return save > top ? save : top;
    });
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      children: [
        _PlanKindCard(custom: custom, onKind: _selectKind),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'CHOOSE DURATION',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              Text(
                custom ? 'Custom prices' : 'Guided prices',
                style: const TextStyle(
                  color: AppColors.orange,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        for (final plan in options) ...[
          _DurationCard(
            plan: plan,
            fullPrice: plan.fullPrice(_plans),
            savePercent: plan.savePercent(_plans),
            best: best > 0 && plan.savePercent(_plans) == best,
            selected: plan.code == selected.code,
            onTap: () => _select(plan),
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 4),
        _OfferRow(
          controller: _offer,
          busy: _applying,
          onChanged: (_) => setState(_clearOffer),
          onApply: _applyOffer,
        ),
        if (_offerNote != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
              _offerNote!,
              style: TextStyle(
                color: _applied == null ? AppColors.danger : AppColors.teal,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
      ],
    );
  }
}

/// Navy card with the Guided / Custom switch and what each one gives.
class _PlanKindCard extends StatelessWidget {
  const _PlanKindCard({required this.custom, required this.onKind});

  final bool custom;
  final ValueChanged<String> onKind;

  /// Text between stars is bold.
  static const _guided = [
    'Structured 5-day coach-guided workouts',
    'Smart exercise swap, cardio & stretch guide',
    'Switch to *Custom* anytime to pick muscles',
  ];
  static const _custom = [
    'Pick your own muscles for each day',
    'Train 3 to 7 days a week',
    'Switch back to *Guided* at renewal',
  ];

  Widget _tab(String label, String kind, bool on) {
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onKind(kind),
          child: Container(
            height: 42,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              gradient: on ? PocketDecor.orangeGradient : null,
              borderRadius: BorderRadius.circular(12),
              boxShadow: on ? PocketDecor.orangeShadow : null,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: TextStyle(
                  color: on ? AppColors.onOrange : AppColors.whiteMuted,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PocketHeroCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0x1FFFFFFF),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                _tab('Guided Plan', 'guided', !custom),
                _tab('Custom Plan', 'custom', custom),
              ],
            ),
          ),
          const SizedBox(height: 14),
          for (final line in custom ? _custom : _guided)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Container(
                    width: 18,
                    height: 18,
                    decoration: const BoxDecoration(
                      color: Color(0x40F26522),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check,
                      size: 12,
                      color: AppColors.orangeLight,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          for (final (i, part) in line.split('*').indexed)
                            TextSpan(
                              text: part,
                              style: i.isOdd
                                  ? const TextStyle(fontWeight: FontWeight.w800)
                                  : null,
                            ),
                        ],
                      ),
                      style: const TextStyle(
                        color: AppColors.onNavy,
                        fontWeight: FontWeight.w500,
                        fontSize: 13,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DurationCard extends StatelessWidget {
  const _DurationCard({
    required this.plan,
    required this.fullPrice,
    required this.savePercent,
    required this.best,
    required this.selected,
    required this.onTap,
  });

  final MembershipPlanOption plan;
  final num? fullPrice;
  final int savePercent;
  final bool best;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final perMonth = plan.perMonth;
    final radius = BorderRadius.circular(18);
    final card = Semantics(
      button: true,
      selected: selected,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: PocketDecor.cardShadow,
        ),
        child: Material(
          color: selected ? AppColors.peachSoft : AppColors.card,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(
              color: selected ? AppColors.orange : AppColors.border,
              width: selected ? 1.8 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              plan.durationName,
                              style: const TextStyle(
                                color: AppColors.navy,
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                            if (!best && savePercent > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0x1F209494),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  'Save $savePercent%',
                                  style: const TextStyle(
                                    color: AppColors.teal,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 10,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          perMonth == null
                              ? '${plan.days} days · Flexible'
                              : '${plan.days} days · ≈ ${formatInr(perMonth)}/month',
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontWeight: FontWeight.w500,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        formatInr(plan.price),
                        style: TextStyle(
                          color: selected ? AppColors.orange : AppColors.navy,
                          fontWeight: FontWeight.w800,
                          fontSize: selected ? 18 : 16,
                        ),
                      ),
                      if (best && fullPrice != null)
                        Text(
                          formatInr(fullPrice!),
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 11,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected ? AppColors.orange : AppColors.card,
                      border: Border.all(
                        color: selected ? AppColors.orange : AppColors.calendarRest,
                        width: 2,
                      ),
                    ),
                    child: selected
                        ? const Icon(Icons.check, size: 16, color: AppColors.onOrange)
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (!best) return card;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        card,
        Positioned(
          top: -10,
          left: 16,
          child: IgnorePointer(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                gradient: PocketDecor.orangeGradient,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                'BEST VALUE · SAVE $savePercent%',
                textScaler: TextScaler.noScaling,
                style: const TextStyle(
                  color: AppColors.onOrange,
                  fontWeight: FontWeight.w800,
                  fontSize: 10,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _OfferRow extends StatelessWidget {
  const _OfferRow({
    required this.controller,
    required this.busy,
    required this.onChanged,
    required this.onApply,
  });

  final TextEditingController controller;
  final bool busy;
  final ValueChanged<String> onChanged;
  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.sell, size: 16, color: AppColors.orangeLight),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              onSubmitted: (_) => onApply(),
              maxLength: 40,
              autocorrect: false,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.done,
              style: const TextStyle(
                color: AppColors.navy,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
              decoration: const InputDecoration(
                hintText: 'Enter offer code',
                hintStyle: TextStyle(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w500,
                  fontSize: 14,
                ),
                counterText: '',
                filled: false,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 10),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: AppColors.navy,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: busy ? null : onApply,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 10),
                child: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.onNavy,
                        ),
                      )
                    : const Text(
                        'Apply',
                        style: TextStyle(
                          color: AppColors.onNavy,
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Fixed bar with the chosen plan, what it costs, and the pay button.
class _PayBar extends StatelessWidget {
  const _PayBar({
    required this.name,
    required this.amount,
    required this.onContinue,
  });

  final String name;
  final num amount;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text: 'Selected: ',
                        children: [
                          TextSpan(
                            text: name,
                            style: const TextStyle(
                              color: AppColors.navy,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text.rich(
                    TextSpan(
                      text: formatInr(amount),
                      children: const [
                        TextSpan(
                          text: ' incl. GST',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontWeight: FontWeight.w500,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              PocketGradientButton(
                onPressed: onContinue,
                height: 52,
                child: const Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Continue to pay',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.onOrange,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    Icon(Icons.play_arrow, color: AppColors.onOrange),
                  ],
                ),
              ),
            ],
          ),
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
