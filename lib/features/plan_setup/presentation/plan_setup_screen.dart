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
  var _saving = false;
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
    _refreshCustomSavedCount();
  }

  String _savedPlaceNow() {
    final profile = ref.read(memberDashboardProvider).value?.profile ?? {};
    final nested = memberProfileMap(profile);
    return normalizeTrainingPlace(
      '${nested['training_place'] ?? nested['train_place'] ?? nested['trainPlace'] ?? ''}',
    );
  }

  String _checkPlace() {
    return ref.read(equipmentDraftProvider).place ?? _savedPlaceNow();
  }

  List<String> _checkEquipmentIds() {
    final draft = ref.read(equipmentDraftProvider);
    if (draft.dirty || draft.useSavedList) {
      return [
        for (final id in draft.selectedIds)
          if (id.trim().isNotEmpty) id,
      ];
    }
    return [
      for (final row in ref.read(equipmentListProvider).value ?? const [])
        if (row['selected'] == true)
          '${row['equipment_item_id'] ?? row['id'] ?? ''}',
    ].where((id) => id.trim().isNotEmpty).toList();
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
      ref.read(equipmentListProvider.notifier).refresh();
      ref.read(memberDashboardProvider.notifier).refreshIfStale();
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
    final current = draft.place ?? _savedPlaceNow();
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
                '${saved.length} items · ${saved.where(isCardioEquipmentId).length} cardio machines',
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
    await ref.read(memberDashboardProvider.notifier).refresh();
    await ref.read(equipmentListProvider.notifier).refresh();
    return true;
  }

  @override
  void dispose() {
    _router?.routerDelegate.removeListener(_onRouteChanged);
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
    // Same count as My Equipment: hidden accessories are left out.
    final ticked = visibleEquipmentCount(
      withGymFixedIds(tickedIds, placeIsGym: tickedPlace == 'gym'),
    );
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
        if (!mounted) return;
        _refreshCustomSavedCount();
        ref.read(equipmentListProvider.notifier).refresh();
        ref.read(memberDashboardProvider.notifier).refreshIfStale();
      });
    }
    _tabPath = tabPath;

    final muscleChoices = _muscleChoices(goal: goal, place: place, draft: draft);
    final custom = prefs.planType == 'custom';
    String goalName() {
      for (final item in ref.watch(goalOptionsProvider).value ?? const []) {
        if (normalizeProfileGoal(item.value) == goal) return item.label;
      }
      return goalLabelFromApi(goal);
    }

    String muscleName() {
      if (custom) return 'Custom';
      for (final item in muscleChoices) {
        if (item.value == prefs.planType) return item.label;
      }
      return muscleChoices.isEmpty ? 'Full Body' : muscleChoices.first.label;
    }

    return PopScope(
      canPop: !draft.dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _confirmDiscardDraft();
      },
      child: Scaffold(
        backgroundColor: AppColors.canvasGrey,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Plan Setup',
                          style: TextStyle(
                            color: AppColors.navy,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            height: 1.15,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Changes build a fresh plan for you',
                          style: TextStyle(color: AppColors.muted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  PocketSquareButton(
                    icon: Icons.question_mark,
                    iconSize: 18,
                    size: 44,
                    semanticLabel: 'Help',
                    onTap: () => context.push('/app/help'),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _levelCard(level, nested),
              const SizedBox(height: 18),
              const PocketSectionLabel('YOUR PLAN', note: 'Tap any row to edit'),
              _RowsCard(
                children: [
                  _PlanRow(
                    icon: Icons.fitness_center,
                    tone: _RowTone.orange,
                    title: 'Equipment',
                    value: place == 'none'
                        ? trainingPlaceLabel(place)
                        : '${trainingPlaceLabel(place)} · ${_items(ticked)}',
                    onTap: () => _openEquipment(place, ticked),
                  ),
                  _PlanRow(
                    icon: Icons.flag_outlined,
                    tone: _RowTone.blue,
                    title: 'Goal',
                    value: goalName(),
                    onTap: () => _pickGoal(
                      ref.read(goalOptionsProvider).value ?? const [],
                      goal,
                    ),
                  ),
                  _PlanRow(
                    icon: Icons.accessibility_new,
                    tone: _RowTone.green,
                    title: 'Muscle focus',
                    value: muscleName(),
                    onTap: () => _pickPlanType(muscleChoices, prefs.planType),
                  ),
                  _PlanRow(
                    icon: Icons.list_alt,
                    tone: _RowTone.yellow,
                    title: 'Plan type',
                    value: custom ? 'Custom' : 'Guided',
                    style: _ValueStyle.pill,
                    onTap: () => _pickPlanKind(prefs.planType),
                  ),
                  _PlanRow(
                    icon: Icons.calendar_today_outlined,
                    tone: _RowTone.grey,
                    title: 'Days a week',
                    value: '$_days days',
                    style: _ValueStyle.strong,
                    onTap: () => _pickDaysSheet(prefs.planType),
                  ),
                  _PlanRow(
                    icon: Icons.schedule,
                    tone: _RowTone.orange,
                    title: 'Duration',
                    value: '${prefs.sessionMinutes} min',
                    onTap: () => _pickDuration(
                      goal: prefs.goal,
                      experience: experience,
                      trainPlace: place,
                    ),
                  ),
                  _PlanRow(
                    icon: Icons.shield_outlined,
                    tone: _RowTone.red,
                    title: 'Health & safety',
                    value: healthBits.isEmpty
                        ? 'None'
                        : '${healthBits.length} ticked',
                    onTap: () => context.push('/app/health-safety'),
                  ),
                ],
              ),
              if (goal == 'fat_loss')
                const Padding(
                  padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
                  child: Text(
                    'Fat Loss uses the Full Body plan.',
                    style: TextStyle(color: AppColors.muted, height: 1.35),
                  ),
                ),
              if (custom) ...[
                const SizedBox(height: 12),
                FutureBuilder<int>(
                  future: _customSavedFuture,
                  builder: (context, snap) {
                    final n = snap.data ?? _customSavedCount;
                    return _RowsCard(
                      children: [
                        _PlanRow(
                          icon: Icons.edit_calendar_outlined,
                          tone: _RowTone.orange,
                          title: 'Your Custom plans',
                          value: n == 0 ? 'Design' : '$n saved',
                          onTap: () async {
                            await context.push('/app/custom-plans');
                            if (mounted) _refreshCustomSavedCount();
                          },
                        ),
                      ],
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
              const SizedBox(height: 18),
              const PocketSectionLabel('SESSION ADD-ONS'),
              _RowsCard(
                children: [
                  _AddOnRow(
                    title: 'Add extra time for Cardio',
                    subtitle: '+ 15 min cardio finisher',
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
                  _AddOnRow(
                    title: 'Include Pro Workout',
                    subtitle: '+ cooldown stretches at the end',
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
              const SizedBox(height: 16),
              PocketPrimaryButton(
                label: 'Save changes',
                busy: _saving,
                onPressed: _saving ? null : () => _save(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _levelCard(String level, Map<String, dynamic> nested) {
    final root = ref.watch(memberDashboardProvider).value?.runtime ?? {};
    final runtime = root['runtime'] is Map
        ? Map<String, dynamic>.from(root['runtime'] as Map)
        : root;
    int whole(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
    final days =
        whole(runtime['workout_days_done'] ?? nested['workout_days_done']) +
            whole(nested['experience_start_days']);
    final options = ref.watch(catalogOptionsProvider).value;
    return switch (level) {
      'Beginner' => _LevelCard(
          level: level,
          days: days,
          next: 'Intermediate',
          nextAt: options?.levelIntermediateAt ?? 65,
        ),
      'Intermediate' => _LevelCard(
          level: level,
          days: days,
          next: 'Advanced',
          nextAt: options?.levelAdvancedAt ?? 391,
        ),
      _ => _LevelCard(level: level, days: days),
    };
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

  Future<void> _openEquipment(String place, int count) async {
    final picked = await showCanvasSheet<String>(
      context: context,
      child: _EquipmentSheet(place: place, count: count),
    );
    if (picked == null || !mounted) return;
    if (picked == _EquipmentSheet.editList) {
      await context.push('/app/equipment');
      return;
    }
    await _changeTrainingPlace(picked);
  }

  Future<void> _pickDaysSheet(String planType) async {
    final picked = await showPocketSelectSheet(
      context: context,
      title: 'Days a week',
      selected: '$_days',
      options: [
        for (final day in const [3, 4, 5, 6, 7])
          (value: '$day', label: '$day days'),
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
    final hasStrength = trainPlace != 'none' &&
        equipmentListHasStrength(_checkEquipmentIds());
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
        place: _checkPlace(),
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
    final trainPlace = _checkPlace();
    final liveIds = _checkEquipmentIds();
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
      setState(() => _days = day);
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
          setState(() => _days = 5);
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
        setState(() => _days = 5);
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
    final prefsUi = ref.read(final9PrefsProvider);
    if (prefsUi.loadFailed) {
      final loaded = await ref.read(final9PrefsProvider.notifier).retryLoad();
      if (!loaded) {
        if (context.mounted) {
          showPocketNotice(
            context,
            'Could not load your plan settings. Try again.',
            error: true,
          );
        }
        return;
      }
    }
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
    final nestPlace = _checkPlace();
    final liveIds = _checkEquipmentIds();

    final profile = ref.read(memberDashboardProvider).value?.profile ?? {};
    final nested = memberProfileMap(profile);
    final experience =
        '${nested['experience_level'] ?? nested['experience'] ?? 'intermediate'}';
    final hasStrength =
        nestPlace != 'none' && equipmentListHasStrength(liveIds);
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
    if (!await _persistPlaceDraft()) return;
    if (!context.mounted) return;
    final latestPrefs = ref.read(final9PrefsProvider).prefs.copyWith(
          sessionMinutes: sessionMinutes,
        );
    await ref.read(pocketMemberRepositoryProvider).syncPlanPrefsToNest(
          prefs: latestPrefs,
        );
    ref.read(final9PrefsProvider.notifier).clearDirty();
    if (context.mounted) context.push('/app/plan-ready-new');
  }
}

String _items(int n) => '$n ${n == 1 ? 'item' : 'items'}';

/// Navy card with the member's level and the way to the next one.
class _LevelCard extends StatelessWidget {
  const _LevelCard({
    required this.level,
    required this.days,
    this.next,
    this.nextAt,
  });

  final String level;
  final int days;

  /// Null at the last level.
  final String? next;
  final int? nextAt;

  @override
  Widget build(BuildContext context) {
    final goal = nextAt;
    final progress =
        goal == null || goal <= 0 ? 1.0 : (days / goal).clamp(0.0, 1.0);
    return PocketHeroCard(
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const PocketHeroPill(label: 'LEVEL PROGRESS'),
                    const SizedBox(height: 10),
                    Text(
                      level,
                      style: const TextStyle(
                        color: AppColors.onNavy,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text.rich(
                      TextSpan(
                        text: '$days workout ${days == 1 ? 'day' : 'days'}',
                        children: [
                          if (goal != null) ...[
                            TextSpan(text: ' · $next at '),
                            TextSpan(
                              text: '$goal',
                              style: const TextStyle(
                                color: AppColors.orangeLight,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ],
                      ),
                      style: const TextStyle(
                        color: AppColors.whiteMuted,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              SizedBox(
                width: 60,
                height: 60,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 5,
                        strokeCap: StrokeCap.round,
                        backgroundColor: const Color(0x33FFFFFF),
                        color: AppColors.orange,
                      ),
                    ),
                    SizedBox(
                      width: 40,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          children: [
                            Text(
                              '$days',
                              style: const TextStyle(
                                color: AppColors.onNavy,
                                fontWeight: FontWeight.w800,
                                fontSize: 17,
                                height: 1.1,
                              ),
                            ),
                            Text(
                              goal == null ? 'DAYS' : '/ $goal',
                              style: const TextStyle(
                                color: AppColors.whiteMuted,
                                fontWeight: FontWeight.w700,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 5,
              backgroundColor: const Color(0x26FFFFFF),
              color: AppColors.orange,
            ),
          ),
        ],
      ),
    );
  }
}

/// White card with a thin line between its rows.
class _RowsCard extends StatelessWidget {
  const _RowsCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: PocketDecor.cardShadow,
      ),
      child: Material(
        color: AppColors.card,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.border),
        ),
        child: Column(
          children: [
            for (final (i, row) in children.indexed) ...[
              if (i > 0)
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: AppColors.cardLine,
                ),
              row,
            ],
          ],
        ),
      ),
    );
  }
}

enum _RowTone {
  orange(AppColors.orangeDeep, AppColors.peach, AppColors.ringTrack),
  blue(Color(0xFF2563EB), Color(0xFFEFF6FF), Color(0xFFBFDBFE)),
  green(Color(0xFF16A34A), Color(0xFFECFDF3), Color(0xFFBBF7D0)),
  yellow(Color(0xFFB45309), Color(0xFFFEFCE8), Color(0xFFFDE68A)),
  grey(Color(0xFF475569), Color(0xFFF1F5F9), Color(0xFFE2E8F0)),
  red(Color(0xFFBE123C), Color(0xFFFFF1F2), Color(0xFFFECDD3));

  const _RowTone(this.icon, this.fill, this.line);

  final Color icon;
  final Color fill;
  final Color line;
}

class _IconTile extends StatelessWidget {
  const _IconTile({required this.icon, required this.tone});

  final IconData icon;
  final _RowTone tone;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: tone.fill,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tone.line),
      ),
      child: Icon(icon, size: 18, color: tone.icon),
    );
  }
}

enum _ValueStyle { plain, strong, pill }

class _PlanRow extends StatelessWidget {
  const _PlanRow({
    required this.icon,
    required this.tone,
    required this.title,
    required this.value,
    required this.onTap,
    this.style = _ValueStyle.plain,
  });

  final IconData icon;
  final _RowTone tone;
  final String title;
  final String value;
  final VoidCallback onTap;
  final _ValueStyle style;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
        child: Row(
          children: [
            _IconTile(icon: icon, tone: tone),
            const SizedBox(width: 12),
            // A long value moves below the title.
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 2,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  if (style == _ValueStyle.pill)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.peach,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.ringTrack),
                      ),
                      child: Text(
                        value,
                        style: const TextStyle(
                          color: AppColors.orangeDeep,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    )
                  else
                    Text(
                      value,
                      style: TextStyle(
                        color: style == _ValueStyle.strong
                            ? AppColors.navy
                            : AppColors.muted,
                        fontWeight: style == _ValueStyle.strong
                            ? FontWeight.w800
                            : FontWeight.w500,
                        fontSize: 13.5,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, size: 18, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}

class _AddOnRow extends StatelessWidget {
  const _AddOnRow({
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
    return Semantics(
      checked: value,
      child: InkWell(
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              PocketTick(value: value),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pops [editList], or the training place to use. Closing changes nothing.
class _EquipmentSheet extends StatefulWidget {
  const _EquipmentSheet({required this.place, required this.count});

  static const editList = 'list';

  final String place;
  final int count;

  @override
  State<_EquipmentSheet> createState() => _EquipmentSheetState();
}

class _EquipmentSheetState extends State<_EquipmentSheet> {
  late var _place = widget.place;

  static const _places = {
    'gym': 'Full machines, cables & free weights',
    'home': 'Benches, cables or dumbbells',
    'none': 'Bodyweight workouts only',
  };

  @override
  Widget build(BuildContext context) {
    return CanvasSheetBody(
      title: 'Equipment',
      trailing: PocketSquareButton(
        icon: Icons.close,
        iconSize: 18,
        size: 36,
        fill: AppColors.chipGrey,
        bordered: false,
        semanticLabel: 'Close',
        onTap: () => Navigator.pop(context),
      ),
      children: [
        if (widget.place != 'none') ...[
          Material(
            color: AppColors.peachSoft,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: AppColors.ringTrack),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.pop(context, _EquipmentSheet.editList),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                child: Row(
                  children: [
                    const _IconTile(
                      icon: Icons.fitness_center,
                      tone: _RowTone.orange,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Edit equipment list',
                            style: TextStyle(
                              color: AppColors.orangeDeep,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            '${_items(widget.count)} selected · ${trainingPlaceLabel(widget.place)}',
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: AppColors.orangeDeep,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, thickness: 1, color: AppColors.cardLine),
          const SizedBox(height: 14),
        ],
        const PocketSectionLabel('WHERE DO YOU TRAIN?'),
        for (final MapEntry(key: place, value: subtitle) in _places.entries)
          PocketChoiceCard(
            title: trainingPlaceLabel(place),
            subtitle: subtitle,
            selected: _place == place,
            onTap: () => setState(() => _place = place),
          ),
        const SizedBox(height: 4),
        PocketPrimaryButton(
          label: 'Apply selection',
          onPressed: () => Navigator.pop(context, _place),
        ),
      ],
    );
  }
}
