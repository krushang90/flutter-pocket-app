import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_exception_mapper.dart';
import '../../../core/network/member_api.dart';
import '../../../core/profile/member_profile.dart';
import '../../../core/theme/app_colors.dart';
import '../../../app/tab_activation.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_notice.dart';
import '../../home/data/plan_generate_payload.dart';
import '../../home/data/pocket_member_repository.dart';
import '../../home/presentation/member_data_controller.dart';
import '../../catalog/data/catalog_providers.dart';
import '../../equipment/data/home_equipment_catalog.dart';
import '../data/equipment_draft_store.dart';
import '../data/final9_prefs_store.dart';
import '../data/home_profile_options.dart';
import '../data/medical_copy.dart';

class PlanSetupScreen extends ConsumerStatefulWidget {
  const PlanSetupScreen({super.key});

  @override
  ConsumerState<PlanSetupScreen> createState() => _PlanSetupScreenState();
}

class _PlanSetupScreenState extends ConsumerState<PlanSetupScreen> {
  int _days = 5;
  String _lastGuidedType = 'full_body';
  var _daysPad = false;
  var _daysSheet = false;
  final _scroll = ScrollController();
  final _daysKey = GlobalKey();
  var _saving = false;
  String _savedPlace = 'gym';
  String? _tabPath;
  var _handlingTabLeave = false;
  Future<int>? _customSavedFuture;
  var _customSavedCount = 0;
  GoRouter? _router;
  String? _routePath;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (EquipmentCatalogRegistry.usesLiveCatalog &&
          ref.read(equipmentCatalogProvider).value == null) {
        ref.read(equipmentCatalogProvider.notifier).refresh();
      }
      if (ref.read(profileCatalogProvider).value == null) {
        ref.read(profileCatalogProvider.notifier).refresh();
      }
      if (ref.read(catalogOptionsProvider).value == null) {
        ref.read(catalogOptionsProvider.notifier).refresh();
      }
      ref.read(memberDashboardProvider.notifier).refreshIfStale();
      if (ref.read(equipmentListProvider).value == null) {
        ref.read(equipmentListProvider.notifier).refresh();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      var days = 5;
      final planType = ref.read(final9PrefsProvider).prefs.planType;
      if (planType != 'custom') _lastGuidedType = planType;
      try {
        if (planType == 'custom') {
          final custom = await ref
              .read(pocketMemberRepositoryProvider)
              .loadActiveCustomPlan();
          if (custom != null) {
            days = customPlanDayCount(custom, fallback: days);
          }
        } else {
          final dash = ref.read(memberDashboardProvider).value;
          final workoutDays = dash?.planDays
                  .where((d) => d['is_rest'] != true)
                  .length ??
              0;
          if (workoutDays >= 3 && workoutDays <= 7) days = workoutDays;
        }
      } catch (_) {}
      if (!mounted) return;
      setState(() => _days = days);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final profile = ref.read(memberDashboardProvider).value?.profile ?? {};
      final nested = memberProfileMap(profile);
      setState(() {
        _savedPlace = normalizeTrainingPlace(
          '${nested['training_place'] ?? nested['train_place'] ?? nested['trainPlace'] ?? 'gym'}',
        );
      });
    });
    _refreshCustomSavedCount();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final router = GoRouter.of(context);
    if (!identical(_router, router)) {
      _router?.routerDelegate.removeListener(_onRouteChanged);
      _router = router;
      _router!.routerDelegate.addListener(_onRouteChanged);
      _routePath = router.state.uri.path;
    }
  }

  void _onRouteChanged() {
    if (!mounted) return;
    final path = _router?.state.uri.path;
    if (path == '/app/plan-setup' && _routePath != '/app/plan-setup') {
      _refreshCustomSavedCount();
    }
    _routePath = path;
  }

  Future<int> _countDesignedCustomPlans() async {
    try {
      final res = await ref
          .read(pocketMemberRepositoryProvider)
          .memberApi
          .fetchCustomPlans();
      final items = res['items'] ?? res['plans'];
      if (items is! List) return 0;
      var n = 0;
      for (final item in items.whereType<Map>()) {
        if (customPlanIsDesigned(normalizeCustomPlanMap(item))) n++;
      }
      return n;
    } catch (_) {
      return 0;
    }
  }

  void _refreshCustomSavedCount() {
    final future = _countDesignedCustomPlans();
    _customSavedFuture = future;
    future.then((n) {
      if (!mounted) return;
      setState(() => _customSavedCount = n);
    });
  }

  Future<List<String>> _savedIdsForPlace(String place) async {
    try {
      final live = await ref
          .read(pocketMemberRepositoryProvider)
          .fetchEquipment(place: place);
      final rows = live['equipment'];
      if (rows is! List) return const [];
      return [
        for (final row in rows.whereType<Map>())
          if (row['selected'] != false)
            '${row['equipment_item_id'] ?? row['id'] ?? ''}',
      ].where((id) => id.isNotEmpty).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _changeTrainingPlace(String next) async {
    final draft = ref.read(equipmentDraftProvider);
    final current = draft.place ?? _savedPlace;
    if (next == current) return;
    var saved = const <String>[];
    var useSaved = false;
    if (next == 'gym' || next == 'home') {
      saved = await _savedIdsForPlace(next);
      if (!mounted) return;
      if (saved.isNotEmpty) {
        final use = await showCanvasSheet<bool>(
          context: context,
          child: CanvasSheetBody(
            title: 'Use your saved ${trainingPlaceLabel(next)} list?',
            children: [
              const Text(
                'Saved list from your account',
                style: TextStyle(color: AppColors.muted),
              ),
              Text(
                '${saved.length} items · ${saved.where((id) => id.startsWith('cardio__')).length} cardio machines',
                style: const TextStyle(
                  color: AppColors.navy,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Use saved list opens your saved ticks. Start fresh clears all ticks so you pick machines yourself. Nothing is saved until you save.',
                style: TextStyle(color: AppColors.muted, height: 1.35),
              ),
              const SizedBox(height: 14),
              PocketPrimaryButton(
                label: 'Use saved list',
                onPressed: () => Navigator.pop(context, true),
              ),
              const SizedBox(height: 8),
              PocketGhostButton(
                label: 'Start fresh',
                onPressed: () => Navigator.pop(context, false),
              ),
              const SizedBox(height: 8),
              const Text(
                'Saving builds a new plan from the list you keep.',
                style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
              ),
            ],
          ),
        );
        if (use == null || !mounted) return;
        useSaved = use == true;
      }
    }
    final startFreshIds = next == 'gym'
        ? gymUsualEquipmentIds()
        : const <String>[];
    ref.read(equipmentDraftProvider.notifier).setDraft(
          place: next,
          selectedIds: useSaved
              ? withGymFixedIds(saved, placeIsGym: next == 'gym')
              : startFreshIds,
          useSavedList: useSaved,
        );
  }

  Future<bool> _confirmDiscardDraft() async {
    final draft = ref.read(equipmentDraftProvider);
    if (!draft.dirty) return true;
    final discard = await showCanvasSheet<bool>(
      context: context,
      child: CanvasSheetBody(
        title: 'Discard your changes?',
        children: [
          const Text(
            "You changed where you train or your equipment but didn't save. Discard keeps your current plan and your saved lists exactly as they were.",
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 14),
          PocketPrimaryButton(
            label: 'Discard',
            onPressed: () => Navigator.pop(context, true),
          ),
          const SizedBox(height: 8),
          PocketGhostButton(
            label: 'Keep editing',
            onPressed: () => Navigator.pop(context, false),
          ),
        ],
      ),
    );
    if (discard == true) {
      ref.read(equipmentDraftProvider.notifier).clear();
      return true;
    }
    return false;
  }

  Future<bool> _persistPlaceDraft() async {
    final draft = ref.read(equipmentDraftProvider);
    if (!draft.dirty || draft.place == null) return true;
    final place = draft.place!;
    if (place != _savedPlace) {
      final save = await showCanvasSheet<bool>(
        context: context,
        child: CanvasSheetBody(
          title: 'Saving builds a new plan.',
          children: [
            const Text(
              'You changed where you train (or went from no strength equipment to some, or back), so Pocket builds a new plan from your new list. Your level and workout days stay the same; at least 60% of exercises are new.',
              style: TextStyle(color: AppColors.muted, height: 1.35),
            ),
            const SizedBox(height: 14),
            PocketPrimaryButton(
              label: 'Save',
              onPressed: () => Navigator.pop(context, true),
            ),
            const SizedBox(height: 8),
            PocketGhostButton(
              label: 'Cancel',
              onPressed: () => Navigator.pop(context, false),
            ),
            const SizedBox(height: 8),
            const Text(
              'Cancel keeps you on Plan Setup with your changes. If a removed item leaves an exercise with no replacement, Pocket asks to build a new plan. A cardio-only change saves without this question and keeps your plan.',
              style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
            ),
          ],
        ),
      );
      if (save != true) return false;
    }
    final selectedIds = place == 'none'
        ? const <String>[]
        : withGymFixedIds(
            draft.selectedIds,
            placeIsGym: place == 'gym',
          );
    final rows = selectionToEquipmentRows(
      selectedIds,
      placeIsGym: place == 'gym',
    );
    await ref.read(pocketMemberRepositoryProvider).updateProfile({
      'training_place': place,
    });
    await ref.read(equipmentListProvider.notifier).replaceAll(
          rows.map((r) => r.toApiJson()).toList(),
          place: place,
        );
    final prefs = ref.read(final9PrefsProvider).prefs;
    if (prefs.planType != 'custom') {
      final hasStrength =
          place != 'none' && equipmentListHasStrength(selectedIds);
      final nextType = !hasStrength
          ? 'without_equipment'
          : (prefs.planType == 'without_equipment' ? 'full_body' : prefs.planType);
      if (nextType != prefs.planType) {
        await ref.read(final9PrefsProvider.notifier).patch(
              prefs.copyWith(planType: nextType),
            );
      }
    }
    ref.read(equipmentDraftProvider.notifier).clear();
    _savedPlace = place;
    await ref.read(memberDashboardProvider.notifier).refresh();
    return true;
  }

  @override
  void dispose() {
    _router?.routerDelegate.removeListener(_onRouteChanged);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(final9PrefsProvider).prefs;
    final profile = ref.watch(memberDashboardProvider).value?.profile ?? {};
    final nested = memberProfileMap(profile);
    final experience = '${nested['experience_level'] ?? nested['experience'] ?? 'intermediate'}';
    final level = experience.toLowerCase().contains('begin')
        ? 'Beginner'
        : experience.toLowerCase().contains('adv')
            ? 'Advanced'
            : 'Intermediate';
    final goal = normalizeProfileGoal(prefs.goal);
    final healthBits = [
      ...prefs.injuries.where((i) => i != 'None' && i.trim().isNotEmpty),
      ...prefs.medicalProblems.where((m) => m.trim().isNotEmpty),
    ];
    final draft = ref.watch(equipmentDraftProvider);
    final liveSelectedIds = [
      for (final row in ref.watch(equipmentListProvider).value ?? const [])
        if (row['selected'] == true)
          '${row['equipment_item_id'] ?? row['id'] ?? ''}',
    ].where((id) => id.trim().isNotEmpty).toList();
    final tickedIds = draft.useSavedList || draft.dirty
        ? draft.selectedIds
        : liveSelectedIds;
    final tickedPlace = draft.place ??
        normalizeTrainingPlace(
          '${nested['training_place'] ?? nested['train_place'] ?? nested['trainPlace'] ?? 'gym'}',
        );
    final ticked = withGymFixedIds(
      tickedIds,
      placeIsGym: tickedPlace == 'gym',
    ).length;
    final place = draft.place ??
        normalizeTrainingPlace(
          '${nested['training_place'] ?? nested['train_place'] ?? nested['trainPlace'] ?? 'gym'}',
        );
    final tabPath = TabShellScope.of(context)?.currentPath;
    if (_tabPath == '/app/plan-setup' &&
        tabPath != null &&
        tabPath != '/app/plan-setup' &&
        draft.dirty &&
        !_handlingTabLeave) {
      _handlingTabLeave = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final leave = await _confirmDiscardDraft();
        if (!context.mounted) {
          _handlingTabLeave = false;
          return;
        }
        if (!leave) context.go('/app/plan-setup');
        _handlingTabLeave = false;
      });
    }
    if (_tabPath != '/app/plan-setup' && tabPath == '/app/plan-setup') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _refreshCustomSavedCount();
      });
    }
    _tabPath = tabPath;

    return PopScope(
      canPop: !draft.dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _confirmDiscardDraft();
      },
      child: Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Plan Setup',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.navy,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (!_daysSheet) ...[
                    const SizedBox(height: 10),
                    const Text(
                      'Changes here build you a new plan (small equipment fixes can keep yours).',
                      style: TextStyle(color: AppColors.muted, height: 1.35),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: ListView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            if (_daysSheet)
              Row(
                key: _daysKey,
                children: [
                  for (final day in const [3, 4, 5, 6, 7])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: PocketPill(
                          label: '$day',
                          selected: _days == day,
                          onTap: () {},
                        ),
                      ),
                    ),
                ],
              )
            else ...[
            Builder(
              builder: (context) {
                final runtimeRoot =
                    ref.watch(memberDashboardProvider).value?.runtime ?? {};
                final runtime = runtimeRoot['runtime'] is Map
                    ? Map<String, dynamic>.from(runtimeRoot['runtime'] as Map)
                    : runtimeRoot;
                final done = runtime['workout_days_done'] ??
                    nested['workout_days_done'] ??
                    0;
                final start = nested['experience_start_days'] ?? 0;
                final total = (done is num ? done.toInt() : int.tryParse('$done') ?? 0) +
                    (start is num ? start.toInt() : int.tryParse('$start') ?? 0);
                final options = ref.watch(catalogOptionsProvider).value;
                final next = level == 'Beginner'
                    ? 'Intermediate at ${options?.levelIntermediateAt ?? 65}'
                    : level == 'Intermediate'
                        ? 'Advanced at ${options?.levelAdvancedAt ?? 391}'
                        : 'Advanced';
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: AppColors.peach,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: level,
                          style: const TextStyle(
                            color: AppColors.navy,
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                        TextSpan(
                          text: ' $total workout days · $next',
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            Builder(
              builder: (context) {
                final goals = ref.watch(goalOptionsProvider).value ?? const [];
                final muscleChoices = _muscleChoices(
                  goal: goal,
                  place: place,
                  draft: draft,
                );
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _PlanChip(
                        icon: Icons.fitness_center,
                        label: 'Equipment',
                        onTap: () => _openEquipment(place),
                      ),
                      _PlanChip(
                        icon: Icons.flag_outlined,
                        label: 'Goal',
                        onTap: () => _pickGoal(goals, goal),
                      ),
                      _PlanChip(
                        icon: Icons.accessibility_new,
                        label: 'Muscle',
                        onTap: () => _pickPlanType(muscleChoices, prefs.planType),
                      ),
                      _PlanChip(
                        icon: Icons.view_list_outlined,
                        label: 'Plan type',
                        onTap: () => _pickPlanKind(prefs.planType),
                      ),
                      _PlanChip(
                        icon: Icons.calendar_today_outlined,
                        label: 'Days a week',
                        onTap: () => _pickDaysSheet(prefs.planType),
                      ),
                      _PlanChip(
                        icon: Icons.schedule,
                        label: 'Duration',
                        onTap: () => _pickDuration(
                          goal: prefs.goal,
                          experience: experience,
                          trainPlace: place,
                        ),
                      ),
                      _PlanChip(
                        icon: Icons.health_and_safety_outlined,
                        label: 'Health',
                        onTap: () => context.push('/app/health-safety'),
                      ),
                    ],
                  ),
                );
              },
            ),
            if (goal == 'fat_loss') ...[
              const SizedBox(height: 8),
              const Text(
                'Fat Loss uses the Full Body plan.',
                style: TextStyle(color: AppColors.muted, height: 1.35),
              ),
            ],
            const SizedBox(height: 16),
            const _Section('YOUR PLAN'),
            Container(
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  _YourPlanRow(
                    title: 'Equipment',
                    value: '${trainingPlaceLabel(place)} · $ticked items ›',
                    onTap: () => _openEquipment(place),
                  ),
                  const Divider(height: 1, color: AppColors.border),
                  _YourPlanRow(
                    title: 'Goal',
                    value: () {
                      final goals = ref.watch(goalOptionsProvider).value ?? const [];
                      for (final item in goals) {
                        if (normalizeProfileGoal(item.value) == goal) {
                          return item.label;
                        }
                      }
                      return goalLabelFromApi(goal);
                    }(),
                    onTap: () => _pickGoal(
                      ref.read(goalOptionsProvider).value ?? const [],
                      goal,
                    ),
                  ),
                  const Divider(height: 1, color: AppColors.border),
                  _YourPlanRow(
                    title: 'Muscle',
                    value: () {
                      if (prefs.planType == 'custom') return 'Custom';
                      final choices = _muscleChoices(
                        goal: goal,
                        place: place,
                        draft: draft,
                      );
                      for (final item in choices) {
                        if (item.value == prefs.planType) return item.label;
                      }
                      return choices.isEmpty ? 'Full Body' : choices.first.label;
                    }(),
                    onTap: () => _pickPlanType(
                      _muscleChoices(goal: goal, place: place, draft: draft),
                      prefs.planType,
                    ),
                  ),
                  const Divider(height: 1, color: AppColors.border),
                  _YourPlanRow(
                    title: 'Plan type',
                    value: prefs.planType == 'custom' ? 'Custom Plan ›' : 'Guided Plan ›',
                    onTap: () => _pickPlanKind(prefs.planType),
                  ),
                  const Divider(height: 1, color: AppColors.border),
                  _YourPlanRow(
                    title: 'Days a week',
                    value: '$_days ›',
                    onTap: () => _pickDaysSheet(prefs.planType),
                  ),
                  const Divider(height: 1, color: AppColors.border),
                  _YourPlanRow(
                    title: 'Duration',
                    value: '${prefs.sessionMinutes} min',
                    onTap: () => _pickDuration(
                      goal: prefs.goal,
                      experience: experience,
                      trainPlace: place,
                    ),
                  ),
                  const Divider(height: 1, color: AppColors.border),
                  _YourPlanRow(
                    title: 'Health',
                    value: healthBits.isEmpty
                        ? 'None'
                        : '${healthBits.length} ticked',
                    onTap: () => context.push('/app/health-safety'),
                  ),
                ],
              ),
            ),
            if (prefs.planType == 'custom') ...[
              const SizedBox(height: 8),
              FutureBuilder<int>(
                future: _customSavedFuture,
                builder: (context, snap) {
                  final n = snap.data ?? _customSavedCount;
                  return _LinkRow(
                    title: 'Your Custom plans',
                    value: n == 0 ? 'Design ›' : '$n saved ›',
                    onTap: () async {
                      await context.push('/app/custom-plans');
                      if (mounted) _refreshCustomSavedCount();
                    },
                  );
                },
              ),
            ],
            Builder(
              builder: (context) {
                final options = ref.watch(catalogOptionsProvider).value;
                final trainPlace =
                    '${nested['training_place'] ?? nested['train_place'] ?? nested['trainPlace'] ?? 'gym'}';
                final hasStrength = equipmentListHasStrength([
                  for (final row
                      in ref.watch(equipmentListProvider).value ?? const [])
                    if (row['selected'] == true)
                      '${row['equipment_item_id'] ?? row['id'] ?? ''}',
                ]);
                final minima = options?.durationMinima ?? const {};
                final snapped = snapPlanSetupDuration(
                  prefs.sessionMinutes,
                  goal: prefs.goal,
                  experience: experience,
                  trainPlace: trainPlace,
                  hasStrengthEquipment: hasStrength,
                  minima: minima,
                  presets: options?.sessionMinutes ?? const [],
                );
                if (snapped != prefs.sessionMinutes) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    ref.read(final9PrefsProvider.notifier).patch(
                          prefs.copyWith(sessionMinutes: snapped),
                          markDirty: false,
                        );
                  });
                }
                return const SizedBox.shrink();
              },
            ),
            const SizedBox(height: 16),
            const _Section('DURATION'),
            Container(
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(
                children: [
                  _CheckToggle(
                    title: 'Add extra time for Cardio',
                    subtitle: '+ 15 min cardio',
                    value: prefs.cardioEnabled,
                    onChanged: (v) {
                      ref.read(final9PrefsProvider.notifier).patch(
                            prefs.copyWith(cardioEnabled: v),
                          );
                      if (!v && goal == 'fat_loss' && context.mounted) {
                        showPocketNotice(
                          context,
                          'Cardio helps fat loss. You can turn it back on at any time.',
                        );
                      }
                    },
                  ),
                  const Divider(height: 1, color: AppColors.border),
                  _CheckToggle(
                    title: 'Include Pro Workout',
                    subtitle: '+ stretches at the end',
                    value: prefs.proWorkoutEnabled,
                    onChanged: (v) {
                      ref.read(final9PrefsProvider.notifier).patch(
                            prefs.copyWith(proWorkoutEnabled: v),
                          );
                      if (!v && context.mounted) {
                        showPocketNotice(
                          context,
                          'Pro Workout helps recovery and flexibility.',
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            PocketPrimaryButton(
              label: 'Save changes',
              busy: _saving,
              onPressed: _saving ? null : () => _save(context),
            ),
            if (_daysPad) const SizedBox(height: 640),
            ],
          ],
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }

  bool _isUpperLower(String planType) =>
      planType == 'upper_body' || planType == 'lower_body';

  Future<bool> _offerFatLossFullBody() async {
    if (!mounted) return false;
    final choice = await showCanvasSheet<bool>(
      context: context,
      child: CanvasSheetBody(
        title: 'Fat Loss uses Full Body only',
        children: [
          const Text(
            'Fat Loss does not use Upper Body or Lower Body. Switch to Full Body?',
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 14),
          PocketPrimaryButton(
            label: 'Switch to Full Body',
            onPressed: () => Navigator.pop(context, true),
          ),
          const SizedBox(height: 8),
          PocketGhostButton(
            label: 'Keep current plan',
            onPressed: () => Navigator.pop(context, false),
          ),
        ],
      ),
    );
    return choice == true;
  }

  List<({String value, String label})> _muscleChoices({
    required String goal,
    required String place,
    required EquipmentDraft draft,
  }) {
    final liveIds = [
      for (final row in ref.read(equipmentListProvider).value ?? const [])
        if (row['selected'] == true)
          '${row['equipment_item_id'] ?? row['id'] ?? ''}',
    ];
    final noStrength = place == 'none' ||
        !equipmentListHasStrength(
          draft.dirty ? draft.selectedIds : liveIds,
        );
    return (ref.read(catalogOptionsProvider).value?.planTypes ?? const [])
        .where((p) {
          if (p.value == 'without_equipment' || p.value == 'custom') {
            return false;
          }
          if (goal == 'fat_loss' || noStrength) {
            return p.value == 'full_body';
          }
          return true;
        })
        .toList();
  }

  Future<void> _openEquipment(String place) async {
    final picked = await showPocketSelectSheet(
      context: context,
      title: 'Equipment',
      selected: 'list',
      options: [
        (value: 'place', label: 'Where do you train? · ${trainingPlaceLabel(place)}'),
        (value: 'list', label: 'Edit equipment list'),
      ],
    );
    if (picked == null || !mounted) return;
    if (picked == 'place') {
      await _pickTrainingPlace(place);
      return;
    }
    await context.push('/app/equipment');
  }

  Future<void> _pickDaysSheet(String planType) async {
    final picked = await showPocketSelectSheet(
      context: context,
      title: 'Days a week',
      selected: '$_days',
      options: [
        for (final day in const [3, 4, 5, 6, 7])
          (value: '$day', label: '$day'),
      ],
    );
    if (picked == null || !mounted) return;
    final day = int.tryParse(picked);
    if (day == null) return;
    await _pickDays(day, planType);
  }

  Future<void> _pickDuration({
    required String goal,
    required String experience,
    required String trainPlace,
  }) async {
    final options = ref.read(catalogOptionsProvider).value;
    final hasStrength = equipmentListHasStrength([
      for (final row in ref.read(equipmentListProvider).value ?? const [])
        if (row['selected'] == true)
          '${row['equipment_item_id'] ?? row['id'] ?? ''}',
    ]);
    final chips = planSetupDurationChips(
      presets: options?.sessionMinutes ?? const [],
      goal: goal,
      experience: experience,
      trainPlace: trainPlace,
      hasStrengthEquipment: hasStrength,
      minima: options?.durationMinima ?? const {},
    );
    final prefs = ref.read(final9PrefsProvider).prefs;
    final picked = await showPocketSelectSheet(
      context: context,
      title: 'Duration',
      selected: '${prefs.sessionMinutes}',
      options: [
        for (final minutes in chips) (value: '$minutes', label: '$minutes min'),
      ],
    );
    if (picked == null || !mounted) return;
    final minutes = int.tryParse(picked);
    if (minutes == null) return;
    await ref.read(final9PrefsProvider.notifier).patch(
          prefs.copyWith(sessionMinutes: minutes),
        );
  }

  Future<void> _pickTrainingPlace(String current) async {
    final picked = await showPocketSelectSheet(
      context: context,
      title: 'Where do you train?',
      selected: current,
      options: const [
        (value: 'gym', label: 'At a Gym'),
        (value: 'home', label: 'Home with equipment'),
        (value: 'none', label: 'No equipment'),
      ],
    );
    if (picked == null || !mounted) return;
    await _changeTrainingPlace(picked);
  }

  Future<void> _pickGoal(
    List<({String value, String label})> goals,
    String current,
  ) async {
    var options = goals;
    if (options.isEmpty) {
      await ref.read(goalOptionsProvider.notifier).refresh();
      if (!mounted) return;
      options = ref.read(goalOptionsProvider).value ?? const [];
    }
    if (options.isEmpty) {
      showPocketNotice(context, 'No goals yet. Try again.', error: true);
      return;
    }
    final picked = await showPocketSelectSheet(
      context: context,
      title: 'Goal',
      selected: current,
      options: [
        for (final item in options)
          (value: normalizeProfileGoal(item.value), label: item.label),
      ],
    );
    if (picked == null || picked == current || !mounted) return;
    await _setGoal(picked);
  }

  Future<void> _pickPlanKind(String planType) async {
    final current = planType == 'custom' ? 'custom' : 'guided';
    final picked = await showPocketSelectSheet(
      context: context,
      title: 'Plan type',
      selected: current,
      options: const [
        (value: 'guided', label: 'Guided Plan'),
        (value: 'custom', label: 'Custom Plan'),
      ],
    );
    if (picked == null || picked == current || !mounted) return;
    if (picked == 'guided') {
      await _switchToGuided(planType);
      return;
    }
    final upgrade = await showCanvasSheet<bool>(
      context: context,
      child: CanvasSheetBody(
        title: 'Upgrade to Custom?',
        children: [
          const Text(
            'Custom Plan lets you pick muscles for 3–7 days. Guided stays a 5-day plan.',
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 14),
          PocketPrimaryButton(
            label: 'Upgrade to Custom',
            onPressed: () => Navigator.pop(context, true),
          ),
          const SizedBox(height: 8),
          PocketGhostButton(
            label: 'Cancel',
            onPressed: () => Navigator.pop(context, false),
          ),
        ],
      ),
    );
    if (upgrade != true || !mounted) return;
    await context.push('/app/membership-change?custom=1');
    if (!mounted) return;
    final membership = await ref.read(memberApiProvider).fetchMembership();
    if (!mounted) return;
    final row = membership['membership'];
    final kind = row is Map ? '${row['kind'] ?? ''}' : '';
    final status = row is Map ? '${row['status'] ?? ''}' : '';
    final customOk =
        kind == 'custom' && (status == 'trial' || status == 'active');
    if (!customOk) return;
    if (planType != 'custom') {
      _lastGuidedType = planType;
    }
    await ref.read(final9PrefsProvider.notifier).patch(
          ref.read(final9PrefsProvider).prefs.copyWith(planType: 'custom'),
        );
    if (!mounted) return;
    final designed = await _countDesignedCustomPlans();
    if (!mounted) return;
    if (designed > 0) {
      await context.push('/app/custom-plans');
    } else {
      await context.push(
        '/app/custom-setup?blank=1&name=${Uri.encodeComponent('Full Body')}',
      );
    }
    if (mounted) _refreshCustomSavedCount();
  }

  Future<void> _pickPlanType(
    List<({String value, String label})> planTypes,
    String current,
  ) async {
    var choices = planTypes;
    if (choices.isEmpty) {
      await ref.read(catalogOptionsProvider.notifier).refresh();
      if (!mounted) return;
      choices = _muscleChoices(
        goal: normalizeProfileGoal(ref.read(final9PrefsProvider).prefs.goal),
        place: _savedPlace,
        draft: ref.read(equipmentDraftProvider),
      );
    }
    if (choices.isEmpty) {
      showPocketNotice(context, 'No plan types yet. Try again.', error: true);
      return;
    }
    final picked = await showPocketSelectSheet(
      context: context,
      title: 'Muscle area',
      selected: current,
      options: [
        for (final item in choices) (value: item.value, label: item.label),
      ],
    );
    if (picked == null || picked == current || !mounted) return;
    await _setPlanType(picked);
  }

  Future<void> _setGoal(String code) async {
    final prefs = ref.read(final9PrefsProvider).prefs;
    final normalized = normalizeProfileGoal(code);
    var planType = prefs.planType;
    if (normalized == 'fat_loss' && _isUpperLower(planType)) {
      final switchFull = await _offerFatLossFullBody();
      if (!switchFull) return;
      planType = 'full_body';
    }
    final profile = ref.read(memberDashboardProvider).value?.profile ?? {};
    final nested = memberProfileMap(profile);
    final experience =
        '${nested['experience_level'] ?? nested['experience'] ?? 'intermediate'}';
    final trainPlace =
        '${nested['training_place'] ?? nested['train_place'] ?? nested['trainPlace'] ?? 'gym'}';
    final liveIds = [
      for (final row in ref.read(equipmentListProvider).value ?? const [])
        if (row['selected'] == true)
          '${row['equipment_item_id'] ?? row['id'] ?? ''}',
    ];
    final hasStrength = trainPlace != 'none' && equipmentListHasStrength(liveIds);
    final minima =
        ref.read(catalogOptionsProvider).value?.durationMinima ?? const {};
    final nextGoal = goalLabelFromApi(normalized);
    final nextMinutes = snapPlanSetupDuration(
      prefs.sessionMinutes,
      goal: nextGoal,
      experience: experience,
      trainPlace: trainPlace,
      hasStrengthEquipment: hasStrength,
      minima: minima,
    );
    await ref.read(final9PrefsProvider.notifier).patch(
          prefs.copyWith(
            goal: nextGoal,
            planType: planType,
            sessionMinutes: nextMinutes,
          ),
        );
  }

  Future<void> _setPlanType(String planType) async {
    final prefs = ref.read(final9PrefsProvider).prefs;
    var next = planType;
    if (normalizeProfileGoal(prefs.goal) == 'fat_loss' &&
        _isUpperLower(planType)) {
      final switchFull = await _offerFatLossFullBody();
      if (!switchFull) return;
      next = 'full_body';
    }
    await ref.read(final9PrefsProvider.notifier).patch(
          prefs.copyWith(planType: next),
        );
  }

  Future<void> _switchToGuided(String planType) async {
    if (planType != 'custom') return;
    final guided = _lastGuidedType;
    final label = guided == 'upper_body'
        ? 'Upper Body'
        : guided == 'lower_body'
            ? 'Lower Body'
            : 'Full Body';
    if (!mounted) return;
    final choice = await showCanvasSheet<String>(
      context: context,
      child: CanvasSheetBody(
        title: 'Go back to your $label plan?',
        children: [
          const Text(
            'Your Custom Plan stays saved. Guided brings back the 5-day plan.',
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 14),
          PocketPrimaryButton(
            label: 'Yes',
            onPressed: () => Navigator.pop(context, 'yes'),
          ),
          const SizedBox(height: 8),
          PocketGhostButton(
            label: 'Choose another area',
            onPressed: () => Navigator.pop(context, 'other'),
          ),
        ],
      ),
    );
    if (choice == 'yes') {
      await ref.read(final9PrefsProvider.notifier).patch(
            ref.read(final9PrefsProvider).prefs.copyWith(planType: guided),
          );
      return;
    }
    if (choice != 'other' || !mounted) return;

    final prefs = ref.read(final9PrefsProvider).prefs;
    final profile = ref.read(memberDashboardProvider).value?.profile ?? {};
    final nested = memberProfileMap(profile);
    final place =
        '${nested['training_place'] ?? nested['train_place'] ?? nested['trainPlace'] ?? 'gym'}'
            .trim();
    final liveIds = [
      for (final row in ref.read(equipmentListProvider).value ?? const [])
        if (row['selected'] == true)
          '${row['equipment_item_id'] ?? row['id'] ?? ''}',
    ];
    final hasStrength = place != 'none' && equipmentListHasStrength(liveIds);
    if (!hasStrength) {
      await ref.read(final9PrefsProvider.notifier).patch(
            prefs.copyWith(planType: 'without_equipment'),
          );
      return;
    }
    if (normalizeProfileGoal(prefs.goal) == 'fat_loss') {
      await ref.read(final9PrefsProvider.notifier).patch(
            prefs.copyWith(planType: 'full_body'),
          );
      return;
    }

    final options = ref.read(catalogOptionsProvider).value?.planTypes ?? const [];
    final guidedTypes = [
      for (final item in options)
        if (item.value != 'without_equipment' && item.value != 'custom') item,
    ];
    final choices = guidedTypes.isNotEmpty
        ? guidedTypes
        : const [
            (value: 'full_body', label: 'Full Body'),
            (value: 'upper_body', label: 'Upper Body'),
            (value: 'lower_body', label: 'Lower Body'),
          ];
    final picked = await showCanvasSheet<String>(
      context: context,
      child: CanvasSheetBody(
        title: 'Muscle area',
        children: [
          for (final item in choices) ...[
            PocketPrimaryButton(
              label: item.label,
              onPressed: () => Navigator.pop(context, item.value),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
    if (picked == null || picked.isEmpty) return;
    await _setPlanType(picked);
  }

  Future<void> _pickDays(int day, String planType) async {
    if (planType != 'custom' && day != 5) {
      setState(() {
        _days = day;
        _daysPad = true;
        _daysSheet = true;
      });
      await WidgetsBinding.instance.endOfFrame;
      final daysContext = _daysKey.currentContext;
      final target = daysContext?.findRenderObject();
      if (target is RenderBox && _scroll.hasClients) {
        final offset = RenderAbstractViewport.of(target)
            .getOffsetToReveal(target, 0)
            .offset
            .clamp(0.0, _scroll.position.maxScrollExtent);
        await _scroll.animateTo(
          offset,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
      if (!mounted) return;
      final custom = await showCanvasSheet<bool>(
        context: context,
        child: CanvasSheetBody(
          title: 'Switch to a Custom Plan?',
          children: [
            Text(
              'Guided Plans are always 5 days a week. For $day days, design your own Custom Plan.',
              style: const TextStyle(color: AppColors.muted, height: 1.35),
            ),
            const SizedBox(height: 14),
            PocketPrimaryButton(
              label: 'Create my Custom Plan',
              onPressed: () => Navigator.pop(context, true),
            ),
            const SizedBox(height: 8),
            PocketGhostButton(
              label: 'Keep 5-day',
              onPressed: () => Navigator.pop(context, false),
            ),
          ],
        ),
      );
      if (mounted) setState(() => _daysSheet = false);
      if (custom == true) {
        if (!mounted) return;
        await context.push('/app/membership-change?custom=1');
        if (!mounted) return;
        final membership = await ref.read(memberApiProvider).fetchMembership();
        if (!mounted) return;
        final row = membership['membership'];
        final kind = row is Map ? '${row['kind'] ?? ''}' : '';
        final status = row is Map ? '${row['status'] ?? ''}' : '';
        final customOk =
            kind == 'custom' && (status == 'trial' || status == 'active');
        if (!customOk) {
          setState(() {
            _days = 5;
            _daysPad = false;
            _daysSheet = false;
          });
          return;
        }
        await ref.read(final9PrefsProvider.notifier).patch(
              ref.read(final9PrefsProvider).prefs.copyWith(planType: 'custom'),
            );
        if (mounted) {
          context.push(
            '/app/custom-setup?days=$day&name=${Uri.encodeComponent('Full Body')}',
          );
        }
      } else if (mounted) {
        setState(() {
          _days = 5;
          _daysPad = false;
          _daysSheet = false;
        });
        if (_scroll.hasClients) {
          await _scroll.animateTo(
            0,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
          );
        }
      }
      if (custom == true && mounted) {
        setState(() => _daysPad = false);
      }
      return;
    }
    setState(() => _days = day);
  }

  Future<void> _save(BuildContext context) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _saveInner(context);
    } catch (e) {
      if (context.mounted) {
        showPocketNotice(context, memberFacingError(e), error: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveInner(BuildContext context) async {
    if (!await _persistPlaceDraft()) return;
    if (!context.mounted) return;
    final prefs = ref.read(final9PrefsProvider).prefs;
    if (medicalListHasOther(prefs.medicalProblems)) {
      if (!context.mounted) return;
      showPocketNotice(context, kMedicalOtherStop, error: true);
      return;
    }
    if (prefs.medicalProblems.isNotEmpty && !prefs.medicalConsent) {
      if (!context.mounted) return;
      final content = {
        ...?ref.read(catalogContentProvider).value,
        ...?ref.read(memberDashboardProvider).value?.content,
      };
      showPocketNotice(context, medicalConsentParts(content).body, error: true);
      context.push('/app/health-safety');
      return;
    }
    if (normalizeProfileGoal(prefs.goal) == 'fat_loss' &&
        _isUpperLower(prefs.planType)) {
      if (!context.mounted) return;
      final switchFull = await _offerFatLossFullBody();
      if (!switchFull || !context.mounted) return;
      await ref.read(final9PrefsProvider.notifier).patch(
            prefs.copyWith(planType: 'full_body'),
          );
      if (!context.mounted) return;
    }
    final liveEquipment = ref.read(equipmentListProvider).value ?? const [];
    final liveIds = [
      for (final row in liveEquipment)
        if (row['selected'] == true)
          '${row['equipment_item_id'] ?? row['id'] ?? ''}',
    ];

    final profile = ref.read(memberDashboardProvider).value?.profile ?? {};
    final nested = memberProfileMap(profile);
    final nestPlace = normalizeTrainingPlace(
      '${nested['training_place'] ?? nested['train_place'] ?? nested['trainPlace'] ?? 'gym'}',
    );
    final experience =
        '${nested['experience_level'] ?? nested['experience'] ?? 'intermediate'}';
    final strengthIds = liveIds;
    final hasStrength =
        nestPlace != 'none' && equipmentListHasStrength(strengthIds);
    Map<String, dynamic>? customPlan;
    if (prefs.planType == 'custom') {
      customPlan =
          await ref.read(pocketMemberRepositoryProvider).loadActiveCustomPlan();
    }
    final minDuration = prefs.planType == 'custom'
        ? minCustomDurationMinutes(
            goal: prefs.goal,
            experience: experience,
            trainPlace: nestPlace,
            hasStrengthEquipment: hasStrength,
            dayMuscleCodes: customDayMuscleCodes(customPlan),
            minima:
                ref.read(catalogOptionsProvider).value?.durationMinima ?? const {},
          )
        : sessionMinimumMinutes(
            goal: prefs.goal,
            experience: experience,
            trainPlace: nestPlace,
            hasStrengthEquipment: hasStrength,
            minima:
                ref.read(catalogOptionsProvider).value?.durationMinima ?? const {},
          );
    var sessionMinutes = prefs.sessionMinutes;
    if (sessionMinutes < minDuration) {
      final bumped = snapPlanSetupDuration(
        sessionMinutes,
        goal: prefs.goal,
        experience: experience,
        trainPlace: nestPlace,
        hasStrengthEquipment: hasStrength,
        minima:
            ref.read(catalogOptionsProvider).value?.durationMinima ?? const {},
      );
      if (bumped < minDuration) {
        if (!context.mounted) return;
        showPocketNotice(
          context,
          'Session duration must be at least $minDuration minutes. Pick $minDuration or longer.',
          error: true,
        );
        return;
      }
      sessionMinutes = bumped;
      await ref.read(final9PrefsProvider.notifier).patch(
            prefs.copyWith(sessionMinutes: bumped),
          );
      if (!context.mounted) return;
      showPocketNotice(context, 'Duration set to $bumped min for your goal.');
    }

    if (prefs.planType == 'custom') {
      final custom = customPlan;
      if (!customPlanIsDesigned(custom) || custom?['active'] != true) {
        if (context.mounted) context.push('/app/custom-plans');
        return;
      }
      if (!customPlanIsGenerateReady(custom)) {
        if (context.mounted) context.push('/app/replace-consent');
        return;
      }
    }

    if (!context.mounted) return;
    final save = await showCanvasSheet<bool>(
      context: context,
      child: CanvasSheetBody(
        title: 'Saving builds a new plan.',
        children: [
          const Text(
            'Pocket builds a new plan from your Plan Setup. Your level and workout days stay the same; at least 60% of exercises are new from the 2nd plan on.',
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 14),
          PocketPrimaryButton(
            label: 'Generate plan',
            onPressed: () => Navigator.pop(context, true),
          ),
          const SizedBox(height: 8),
          PocketGhostButton(
            label: 'Cancel',
            onPressed: () => Navigator.pop(context, false),
          ),
        ],
      ),
    );
    if (save != true || !context.mounted) return;
    final latestPrefs = ref.read(final9PrefsProvider).prefs.copyWith(
          sessionMinutes: sessionMinutes,
        );
    await ref.read(pocketMemberRepositoryProvider).syncPlanPrefsToNest(
          prefs: latestPrefs,
          equipmentItemIds:
              nestPlace == 'none' ? const <String>[] : liveIds,
          trainingPlace: nestPlace,
        );
    ref.read(final9PrefsProvider.notifier).clearDirty();
    if (context.mounted) context.push('/app/plan-ready-new');
  }
}

class _Section extends StatelessWidget {
  const _Section(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.muted,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _CheckToggle extends StatelessWidget {
  const _CheckToggle({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(subtitle, style: const TextStyle(color: AppColors.muted)),
                ],
              ),
            ),
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: value ? AppColors.orange : AppColors.transparent,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: value ? AppColors.orange : AppColors.border),
              ),
              child: value ? const Icon(Icons.check, size: 16, color: AppColors.onOrange) : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanChip extends StatelessWidget {
  const _PlanChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(99),
          side: const BorderSide(color: AppColors.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Icon(icon, size: 16, color: AppColors.orange),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: const TextStyle(
                    color: AppColors.navy,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Icon(Icons.keyboard_arrow_down, size: 18, color: AppColors.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _YourPlanRow extends StatelessWidget {
  const _YourPlanRow({
    required this.title,
    required this.value,
    required this.onTap,
  });

  final String title;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: AppColors.navy,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: Text(
                value,
                textAlign: TextAlign.right,
                maxLines: 2,
                style: const TextStyle(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.title,
    required this.value,
    required this.onTap,
  });

  final String title;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        title,
        style: const TextStyle(color: AppColors.navy, fontWeight: FontWeight.w700),
      ),
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 148),
        child: Text(
          value,
          textAlign: TextAlign.right,
          maxLines: 2,
          style: const TextStyle(color: AppColors.orange, fontWeight: FontWeight.w700),
        ),
      ),
      onTap: onTap,
    );
  }
}
