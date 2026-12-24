import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/navigation/pocket_back.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception_mapper.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../catalog/data/catalog_providers.dart';
import '../../equipment/data/home_equipment_catalog.dart';
import '../../equipment/presentation/equipment_category_list.dart';
import '../../home/data/plan_generate_payload.dart';
import '../../home/data/pocket_member_repository.dart';
import '../../home/presentation/member_data_controller.dart';
import '../../workout/data/session_store.dart';
import '../data/custom_plan_draft_store.dart';
import '../data/final9_prefs_store.dart';
import '../data/home_profile_options.dart';
import '../data/medical_copy.dart';
import 'plan_setup_screen.dart';

CatalogCategory _equipmentCategoryOrEmpty(String id) {
  for (final cat in equipmentCatalogForUi) {
    if (cat.id == id) return cat;
  }
  return CatalogCategory(id: id, label: canvasGroupTitle(id), items: const []);
}

Widget _catalogUnavailableBody({String? detail}) {
  return Padding(
    padding: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          connectApiUrlMessage,
          style: const TextStyle(color: AppColors.muted, height: 1.4),
        ),
        if (detail != null && detail.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            detail,
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 12,
              height: 1.35,
            ),
          ),
        ],
      ],
    ),
  );
}

class MyEquipmentScreen extends ConsumerStatefulWidget {
  const MyEquipmentScreen({super.key});

  @override
  ConsumerState<MyEquipmentScreen> createState() => _MyEquipmentScreenState();
}

class _MyEquipmentScreenState extends ConsumerState<MyEquipmentScreen> {
  var _place = 'gym';
  var _originalPlace = 'gym';
  final _selected = <String>{};
  final _original = <String>{};
  final _expanded = <String>{};
  final _scroll = ScrollController();
  final _equipmentKey = GlobalKey();
  final _accessoriesKey = GlobalKey();
  final _cardioKey = GlobalKey();
  var _asked = false;
  var _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _askSaved());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Widget _tabRow(int selected) {
    return Row(
      children: [
        for (final tab in const ['Equipment', 'Accessories', 'Cardio'])
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: PocketPill(
                label: tab,
                selected:
                    selected ==
                    const ['Equipment', 'Accessories', 'Cardio'].indexOf(tab),
                onTap: () async {
                  final index = const [
                    'Equipment',
                    'Accessories',
                    'Cardio',
                  ].indexOf(tab);
                  final key = switch (index) {
                    1 => _accessoriesKey,
                    2 => _cardioKey,
                    _ => _equipmentKey,
                  };
                  await WidgetsBinding.instance.endOfFrame;
                  final target = key.currentContext;
                  if (target != null && target.mounted) {
                    await Scrollable.ensureVisible(
                      target,
                      alignment: 0.02,
                      duration: const Duration(milliseconds: 180),
                    );
                  }
                },
              ),
            ),
          ),
      ],
    );
  }

  List<Widget> _groupBlock(String title, List<CatalogItem> items) {
    return [
      const SizedBox(height: 12),
      if (title == 'MACHINES' && _place == 'gym') ...[
        Text(
          title,
          style: const TextStyle(
            color: AppColors.muted,
            fontWeight: FontWeight.w800,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          canvasMachineSummary(_selected).split('|').last,
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 12,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () async {
              final next = await context.push<List<String>>(
                '/app/add-equipment',
                extra: addEquipmentRouteExtra(
                  _selected.toList(),
                  expandMachineCategories: true,
                ),
              );
              if (next == null || !mounted) return;
              setState(() {
                _selected
                  ..clear()
                  ..addAll(next);
              });
            },
            child: const Text(
              'Choose leg, back & other machines',
              style: TextStyle(
                color: AppColors.orange,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ] else ...[
        EquipmentCategoryList(
          initiallyExpanded: true,
          sections: [EquipmentCategorySection(title: title, items: items)],
          selectedIds: _selected,
          isLocked: (_) => false,
          lockedLabel: (_) => '',
          onToggle: (id) => setState(() {
            if (_selected.contains(id)) {
              _selected.remove(id);
            } else {
              _selected.add(id);
            }
          }),
        ),
      ],
      if (_hiddenCount(title) > 0)
        TextButton(
          onPressed: () => setState(() => _expanded.add(title)),
          child: Text(
            '+ ${_hiddenCount(title)} more, unticked ›',
            style: const TextStyle(
              color: AppColors.orange,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
    ];
  }

  Widget _addMoreLine(String countLine) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton(
          onPressed: () async {
            final next = await context.push<List<String>>(
              '/app/add-equipment',
              extra: addEquipmentRouteExtra(
                _selected.toList(),
                expandMachineCategories: _place == 'gym',
              ),
            );
            if (next == null || !mounted) return;
            setState(() {
              _selected
                ..clear()
                ..addAll(next);
            });
          },
          child: const Text('+ Add more equipment ›'),
        ),
        Text(
          countLine,
          style: const TextStyle(color: AppColors.muted, fontSize: 12),
        ),
      ],
    );
  }

  Future<void> _askSaved() async {
    if (_asked) return;
    _asked = true;
    final profile = ref.read(memberDashboardProvider).value?.profile ?? {};
    final nested = profile['member'] is Map
        ? Map<String, dynamic>.from(profile['member'] as Map)
        : profile['profile'] is Map
        ? Map<String, dynamic>.from(profile['profile'] as Map)
        : profile;
    final place =
        '${nested['training_place'] ?? nested['train_place'] ?? nested['trainPlace'] ?? 'gym'}';
    if (mounted) {
      setState(() {
        _place = place == 'home' || place == 'none' ? place : 'gym';
        _originalPlace = _place;
      });
    }
    try {
      final live = await ref
          .read(pocketMemberRepositoryProvider)
          .fetchEquipment();
      final rows = live['equipment'];
      if (rows is List && rows.isNotEmpty) {
        final ids = [
          for (final row in rows.whereType<Map>())
            '${row['equipment_item_id'] ?? row['id'] ?? ''}',
        ].where((id) => id.isNotEmpty).toList();
        if (!mounted) return;
        setState(() {
          _selected
            ..clear()
            ..addAll(ids);
          _original
            ..clear()
            ..addAll(_selected);
        });
        return;
      }
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    final saved =
        prefs.getStringList('pocket_saved_equipment') ?? const <String>[];
    if (!mounted) return;
    if (saved.isEmpty) {
      setState(() {
        _selected..clear();
        _original
          ..clear()
          ..addAll(_selected);
      });
      return;
    }
    setState(() {
      _selected
        ..clear()
        ..addAll(saved);
      _original
        ..clear()
        ..addAll(_selected);
    });
  }

  Future<void> _askSavedForPlace(String place) async {
    if (place != 'gym' && place != 'home') return;
    final prefs = await SharedPreferences.getInstance();
    final saved =
        prefs.getStringList('pocket_saved_equipment') ?? const <String>[];
    if (!mounted || saved.isEmpty) return;
    final use = await showCanvasSheet<bool>(
      context: context,
      child: CanvasSheetBody(
        title: 'Use your saved ${_placeLabel(place)} list?',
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
            'Use saved list opens your saved ticks. Start fresh clears all ticks so you pick machines yourself. Nothing is saved until you tap Save changes.',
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
    if (!mounted) return;
    setState(() {
      _selected
        ..clear()
        ..addAll(use == true ? saved : const <String>[]);
    });
  }

  String _placeLabel(String place) {
    return switch (place) {
      'home' => 'Home with equipment',
      'none' => 'No equipment',
      _ => 'At a Gym',
    };
  }

  bool _isCardioId(String id) => id.startsWith('cardio__');

  bool _isAccessoryId(String id) =>
      id.startsWith('accessories__') || id.contains('accessories');

  bool _strengthNone(Set<String> ids) =>
      ids.where((id) => !_isCardioId(id) && !_isAccessoryId(id)).isEmpty;

  bool get _dirty =>
      _place != _originalPlace ||
      _selected.length != _original.length ||
      !_selected.containsAll(_original);

  Future<bool> _confirmLeave() async {
    if (!_dirty) return true;
    final discard = await showCanvasSheet<bool>(
      context: context,
      child: CanvasSheetBody(
        title: 'Discard your changes?',
        children: [
          const Text(
            "You changed your equipment but didn't save. Discard keeps your current plan and your saved lists exactly as they were.",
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
          const SizedBox(height: 8),
          const Text(
            'Your ticks stay until you save.',
            style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
          ),
        ],
      ),
    );
    return discard == true;
  }

  Future<void> _persistSelection() async {
    final rows = selectionToEquipmentRows(
      _selected,
      placeIsGym: _place == 'gym',
    );
    // Persist place first so Nest Rule 23 filters the correct list.
    await ref.read(pocketMemberRepositoryProvider).updateProfile({
      'training_place': _place,
    });
    await ref
        .read(equipmentListProvider.notifier)
        .replaceAll(rows.map((r) => r.toApiJson()).toList(), place: _place);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('pocket_saved_equipment', _selected.toList());
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _saveInner();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(memberFacingError(e))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveInner() async {
    final addedIds = _selected.difference(_original);
    final removedIds = _original.difference(_selected);
    final placeChanged = _place != _originalPlace;
    final strengthFlip = _strengthNone(_original) != _strengthNone(_selected);
    final cardioOnly =
        addedIds.every(_isCardioId) && removedIds.every(_isCardioId);
    final needsNewPlan = placeChanged || strengthFlip;

    if (needsNewPlan) {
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
              'Cancel keeps you on My Equipment with your changes. If a removed item leaves an exercise with no replacement, Pocket asks to build a new plan. A cardio-only change saves without this question and keeps your plan.',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 12,
                height: 1.3,
              ),
            ),
          ],
        ),
      );
      if (save != true || !mounted) return;
      await _persistSelection();
      if (mounted) context.push('/app/plan-ready-new');
      return;
    }

    if (removedIds.isNotEmpty && !cardioOnly) {
      await _persistSelection();
      if (mounted) {
        context.push(
          '/app/exercises-changed',
          extra: ref.read(pocketMemberRepositoryProvider).lastExercisesChanged,
        );
      }
      return;
    }

    if (addedIds.isNotEmpty && !cardioOnly) {
      final added = findCatalogItem(addedIds.first)?.name;
      final content =
          ref.read(memberDashboardProvider).value?.content ?? const {};
      final keepLabel = contentCopy(
        content,
        'equipment.save.keep',
        'Keep my plan',
      ).split('.').first.trim();
      final newLabel = contentCopy(
        content,
        'equipment.save.new',
        'New plan now',
      ).split('.').first.trim();
      final useNow = await showCanvasSheet<bool>(
        context: context,
        child: CanvasSheetBody(
          title: 'Use your new equipment now?',
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.canvasGrey,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Text('Added', style: TextStyle(color: AppColors.muted)),
                  const Spacer(),
                  Text(
                    added ?? 'Pec Deck',
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              equipmentSaveBlurb(content, added ?? 'Pec Deck'),
              style: const TextStyle(color: AppColors.muted, height: 1.35),
            ),
            const SizedBox(height: 14),
            PocketPrimaryButton(
              label: keepLabel.isEmpty ? 'Keep my plan' : keepLabel,
              onPressed: () => Navigator.pop(context, false),
            ),
            const SizedBox(height: 8),
            PocketGhostButton(
              label: newLabel.isEmpty ? 'New plan now' : newLabel,
              onPressed: () => Navigator.pop(context, true),
            ),
            const SizedBox(height: 8),
            const Text(
              'Removed items in the same save are handled first.',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 12,
                height: 1.3,
              ),
            ),
          ],
        ),
      );
      if (useNow == null || !mounted) return;
      await _persistSelection();
      if (!mounted) return;
      if (useNow == true) {
        context.push('/app/plan-ready-new');
      }
      return;
    }

    await _persistSelection();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(final9PrefsProvider).prefs;
    if (!EquipmentCatalogRegistry.usesLiveCatalog) {
      return Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          child: Column(
            children: [
              PocketNavHeader(
                title: 'My Equipment',
                onBack: () => pocketBack(context, fallback: '/app/plan-setup'),
              ),
              Expanded(child: _catalogUnavailableBody()),
            ],
          ),
        ),
      );
    }
    final catalogAsync = ref.watch(equipmentCatalogProvider);
    if (catalogAsync.isLoading && equipmentCatalogForUi.isEmpty) {
      return const Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(child: Center(child: CircularProgressIndicator())),
      );
    }
    if (equipmentCatalogForUi.isEmpty) {
      final detail = catalogAsync.hasError
          ? memberFacingError(catalogAsync.error)
          : 'No equipment yet. Try again.';
      return Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          child: Column(
            children: [
              PocketNavHeader(
                title: 'My Equipment',
                onBack: () => pocketBack(context, fallback: '/app/plan-setup'),
              ),
              Expanded(child: _catalogUnavailableBody(detail: detail)),
            ],
          ),
        ),
      );
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) {
          pocketBack(context, fallback: '/app/plan-setup');
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          child: Column(
            children: [
              PocketNavHeader(
                title: 'My Equipment',
                onBack: () async {
                  if (await _confirmLeave() && context.mounted) {
                    pocketBack(context, fallback: '/app/plan-setup');
                  }
                },
              ),
              Expanded(
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 72),
                  children: [
                    const Text(
                      'WHERE DO YOU TRAIN?',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (final place in const [
                          ('gym', 'At a Gym'),
                          ('home', 'Home with equipment'),
                          ('none', 'No equipment'),
                        ])
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: PocketPill(
                                label: place.$2,
                                selected: _place == place.$1,
                                maxLines: 2,
                                onTap: () async {
                                  final next = place.$1;
                                  if (next == _place) return;
                                  setState(() {
                                    _place = next;
                                    _selected
                                      ..clear()
                                      ..addAll(
                                        next == _originalPlace &&
                                                _original.isNotEmpty
                                            ? _original
                                            : const <String>[],
                                      );
                                  });
                                  await _askSavedForPlace(next);
                                },
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (_place == 'gym')
                      const Padding(
                        padding: EdgeInsets.only(bottom: 10),
                        child: Text.rich(
                          TextSpan(
                            style: TextStyle(
                              color: AppColors.muted,
                              height: 1.35,
                              fontSize: 13,
                            ),
                            children: [
                              TextSpan(
                                text: 'Each place keeps its own Equipment, Accessories and Cardio ticks; switch back and choose ',
                              ),
                              TextSpan(
                                text: 'your saved list or start fresh',
                                style: TextStyle(
                                  color: AppColors.orange,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              TextSpan(text: '. '),
                              TextSpan(
                                text: 'Home with equipment',
                                style: TextStyle(
                                  color: AppColors.orange,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              TextSpan(text: ' shows a short list first.'),
                            ],
                          ),
                        ),
                      ),
                    KeyedSubtree(key: _equipmentKey, child: _tabRow(0)),
                    if (_place == 'home')
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'Common home equipment. Tick only what you have.',
                          style: TextStyle(color: AppColors.muted),
                        ),
                      ),
                    if (_place != 'none') ...[
                      for (final group in _canvasGroups().where(
                        (group) =>
                            group.$1 != 'ACCESSORIES' && group.$1 != 'CARDIO',
                      ))
                        ..._groupBlock(group.$1, group.$2),
                      if (_place == 'home')
                        _addMoreLine(
                          '${_canvasGroups().where((group) => group.$1 != 'ACCESSORIES' && group.$1 != 'CARDIO').fold<int>(0, (n, g) => n + g.$2.length)} items on this list',
                        ),
                      const SizedBox(height: 12),
                      KeyedSubtree(key: _accessoriesKey, child: _tabRow(1)),
                      for (final group in _canvasGroups().where(
                        (group) => group.$1 == 'ACCESSORIES',
                      ))
                        ..._groupBlock(group.$1, group.$2),
                      if (_place == 'home')
                        _addMoreLine(
                          '${_canvasGroups().where((group) => group.$1 == 'ACCESSORIES').fold<int>(0, (n, g) => n + g.$2.length)} accessories on this list',
                        ),
                      const SizedBox(height: 12),
                      KeyedSubtree(key: _cardioKey, child: _tabRow(2)),
                      for (final group in _canvasGroups().where(
                        (group) => group.$1 == 'CARDIO',
                      ))
                        ..._groupBlock(group.$1, group.$2),
                    ],
                    if (_place == 'gym')
                      InkWell(
                        onTap: () => ref
                            .read(final9PrefsProvider.notifier)
                            .patch(
                              prefs.copyWith(
                                outdoorCardioEnabled:
                                    !prefs.outdoorCardioEnabled,
                              ),
                              markDirty: false,
                            ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Include outdoor walk / run',
                                      style: TextStyle(
                                        color: AppColors.navy,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      'Walk and interval run outside, in your cardio',
                                      style: TextStyle(
                                        color: AppColors.muted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: prefs.outdoorCardioEnabled
                                      ? AppColors.orange
                                      : AppColors.transparent,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: prefs.outdoorCardioEnabled
                                        ? AppColors.orange
                                        : AppColors.border,
                                  ),
                                ),
                                child: prefs.outdoorCardioEnabled
                                    ? const Icon(
                                        Icons.check,
                                        size: 16,
                                        color: AppColors.onOrange,
                                      )
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (_place == 'gym')
                      const Padding(
                        padding: EdgeInsets.only(top: 4, bottom: 8),
                        child: Text.rich(
                          TextSpan(
                            style: TextStyle(
                              color: AppColors.muted,
                              height: 1.35,
                              fontSize: 12,
                            ),
                            children: [
                              TextSpan(
                                text: "'A / B' items mean either one is enough. Nothing changes until you tap Save changes. Added items: you choose ",
                              ),
                              TextSpan(
                                text: 'Keep my plan or New plan now',
                                style: TextStyle(
                                  color: AppColors.orange,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              TextSpan(text: '; removed items: '),
                              TextSpan(
                                text: 'only those exercises change',
                                style: TextStyle(
                                  color: AppColors.orange,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              TextSpan(
                                text: '; a new place builds a new plan; cardio only keeps it. ',
                              ),
                              TextSpan(
                                text: 'Leaving without saving',
                                style: TextStyle(
                                  color: AppColors.orange,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              TextSpan(text: ' asks first.'),
                            ],
                          ),
                        ),
                      ),
                    if (_place == 'home')
                      const Padding(
                        padding: EdgeInsets.only(top: 8, bottom: 8),
                        child: Text.rich(
                          TextSpan(
                            style: TextStyle(
                              color: AppColors.muted,
                              height: 1.35,
                              fontSize: 12,
                            ),
                            children: [
                              TextSpan(text: 'A short '),
                              TextSpan(
                                text: 'Home list',
                                style: TextStyle(
                                  color: AppColors.orange,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              TextSpan(
                                text: ', nothing ticked. Items you tick under ',
                              ),
                              TextSpan(
                                text: 'Add more',
                                style: TextStyle(
                                  color: AppColors.orange,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              TextSpan(
                                text: ' show here too. Cardio: the whole list. Nothing changes until you tap ',
                              ),
                              TextSpan(
                                text: 'Save changes',
                                style: TextStyle(
                                  color: AppColors.orange,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              TextSpan(text: '; added items ask '),
                              TextSpan(
                                text: 'Keep my plan / New plan now',
                                style: TextStyle(
                                  color: AppColors.orange,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              TextSpan(text: '; removed items change '),
                              TextSpan(
                                text: 'only those exercises',
                                style: TextStyle(
                                  color: AppColors.orange,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              TextSpan(text: '.'),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: PocketPrimaryButton(
                  label: 'Save changes',
                  busy: _saving,
                  onPressed: _saving ? null : _save,
                ),
              ),
              const PocketMemberTabs(selected: 2),
            ],
          ),
        ),
      ),
    );
  }

  List<CatalogItem> _cardioItems() {
    return [
      for (final cat in equipmentCatalogForUi)
        if (cat.id == 'cardio') ...cat.items,
      const CatalogItem(
        id: 'cardio__exercise_bike',
        name: 'Exercise Bike Training',
        categoryId: 'cardio',
      ),
    ];
  }

  List<CatalogItem> _categoryItems(String categoryId) {
    return _equipmentCategoryOrEmpty(categoryId).items;
  }

  List<CatalogItem> _visibleGroup(
    String title,
    List<String> visibleIds,
    List<CatalogItem> all,
  ) {
    if (_place != 'gym' || _expanded.contains(title)) return all;
    return [
      ...catalogItemsByIds(visibleIds),
      for (final item in all)
        if (!visibleIds.contains(item.id) && _selected.contains(item.id)) item,
    ];
  }

  int _hiddenCount(String title) {
    if (_place != 'gym' || _expanded.contains(title) || title == 'MACHINES')
      return 0;
    if (title == 'CARDIO') {
      return _cardioItems().length - canvasGymCardioVisibleIds.length;
    }
    final all = switch (title) {
      'BENCHES, BARS, RACK' => _categoryItems('benches_bars_rack'),
      'CABLES' => _categoryItems('cables'),
      'ACCESSORIES' => _categoryItems('accessories'),
      _ => const <CatalogItem>[],
    };
    final visible = switch (title) {
      'BENCHES, BARS, RACK' => canvasGymBenchIds,
      'CABLES' => canvasGymCableIds,
      'ACCESSORIES' => canvasGymAccessoryIds,
      _ => const <String>[],
    };
    return all.where((item) => !visible.contains(item.id)).length;
  }

  List<(String, List<CatalogItem>)> _canvasGroups() {
    final accessoryAll = _categoryItems('accessories');
    final accessoryIds = _place == 'home'
        ? canvasHomeAccessoryIds
        : canvasGymAccessoryIds;
    final accessories = _place == 'gym'
        ? _visibleGroup('ACCESSORIES', accessoryIds, accessoryAll)
        : [
            ...catalogItemsByIds(accessoryIds),
            for (final item in accessoryAll)
              if (!accessoryIds.contains(item.id) &&
                  _selected.contains(item.id))
                item,
          ];
    final cardioAll = _cardioItems();
    final cardio = _place == 'gym'
        ? _visibleGroup('CARDIO', canvasGymCardioVisibleIds, cardioAll)
        : cardioAll;
    if (_place == 'home') {
      return [
        for (final category in const [
          'benches_bars_rack',
          'cables',
          'barbells_dumbbells',
          'legs',
        ])
          (
            canvasGroupTitle(category),
            catalogItemsByIds(canvasHomeEquipmentIds)
                .where((item) => item.categoryId == category)
                .toList(),
          ),
        ('ACCESSORIES', accessories),
        ('CARDIO', cardio),
      ];
    }
    return [
      (
        'BENCHES, BARS, RACK',
        _visibleGroup(
          'BENCHES, BARS, RACK',
          canvasGymBenchIds,
          _categoryItems('benches_bars_rack'),
        ),
      ),
      (
        'CABLES',
        _visibleGroup('CABLES', canvasGymCableIds, _categoryItems('cables')),
      ),
      ('BARBELLS AND DUMBBELLS', _categoryItems('barbells_dumbbells')),
      ('MACHINES', const <CatalogItem>[]),
      ('ACCESSORIES', accessories),
      ('CARDIO', cardio),
    ];
  }
}

/// Extra for `/app/add-equipment`: `List<String>` or `{ids, expandMachineCategories}`.
Map<String, dynamic> addEquipmentRouteExtra(
  List<String> ids, {
  bool expandMachineCategories = false,
}) {
  if (!expandMachineCategories) return {'ids': ids};
  return {'ids': ids, 'expandMachineCategories': true};
}

class AddEquipmentScreen extends ConsumerStatefulWidget {
  const AddEquipmentScreen({
    super.key,
    this.initialIds = const [],
    this.expandMachineCategories = false,
  });

  final List<String> initialIds;
  final bool expandMachineCategories;

  @override
  ConsumerState<AddEquipmentScreen> createState() => _AddEquipmentScreenState();
}

class _AddEquipmentScreenState extends ConsumerState<AddEquipmentScreen> {
  late final Set<String> _selected;
  final _query = TextEditingController();
  final _scroll = ScrollController();
  final _equipmentKey = GlobalKey();
  final _accessoriesKey = GlobalKey();
  final _cardioKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _selected = {...widget.initialIds};
  }

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _jump(GlobalKey key) async {
    await WidgetsBinding.instance.endOfFrame;
    final target = key.currentContext;
    if (target != null && target.mounted) {
      await Scrollable.ensureVisible(
        target,
        alignment: 0.02,
        duration: const Duration(milliseconds: 180),
      );
    }
  }

  Widget _tabRow(String selected) {
    return Row(
      children: [
        for (final tab in const ['Equipment', 'Accessories', 'Cardio'])
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: PocketPill(
                label: tab,
                selected: tab == selected,
                onTap: () => _jump(switch (tab) {
                  'Accessories' => _accessoriesKey,
                  'Cardio' => _cardioKey,
                  _ => _equipmentKey,
                }),
              ),
            ),
          ),
      ],
    );
  }

  Widget _itemRow(CatalogItem item) {
    final selected = _selected.contains(item.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? AppColors.peach : AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? AppColors.orange : AppColors.border,
          ),
        ),
        child: EquipmentListTile(
          item: item,
          selected: selected,
          onTap: () => setState(() {
            if (selected) {
              _selected.remove(item.id);
            } else {
              _selected.add(item.id);
            }
          }),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!EquipmentCatalogRegistry.usesLiveCatalog) {
      return Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          child: Column(
            children: [
              PocketNavHeader(
                title: 'Add more equipment',
                onBack: () => pocketBack(context, fallback: '/app/equipment'),
              ),
              Expanded(child: _catalogUnavailableBody()),
            ],
          ),
        ),
      );
    }
    ref.watch(equipmentCatalogProvider);
    if (equipmentCatalogForUi.isEmpty) {
      return Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          child: Column(
            children: [
              PocketNavHeader(
                title: 'Add more equipment',
                onBack: () => pocketBack(context, fallback: '/app/equipment'),
              ),
              const Expanded(child: Center(child: CircularProgressIndicator())),
            ],
          ),
        ),
      );
    }
    final q = _query.text.trim().toLowerCase();
    final shortIds = {
      ...canvasHomeEquipmentIds,
      ...canvasHomeAccessoryIds,
      for (final cat in equipmentCatalogForUi)
        if (cat.id == 'cardio')
          for (final machine in cat.items) machine.id,
      'cardio__exercise_bike',
    };
    const order = [
      'benches_bars_rack',
      'barbells_dumbbells',
      'cables',
      'chest',
      'shoulders',
      'back',
      'arms',
      'abs',
      'glutes',
      'legs',
      'accessories',
      'cardio',
    ];
    const summarized = {
      'cables',
      'chest',
      'shoulders',
      'back',
      'arms',
      'abs',
      'glutes',
      'legs',
    };
    final categories = [
      for (final id in order)
        CatalogCategory(
          id: id,
          label: switch (id) {
            'benches_bars_rack' => 'Benches, Bars, Rack',
            'barbells_dumbbells' => 'Barbells and Dumbbells',
            _ => _equipmentCategoryOrEmpty(id).label,
          },
          items: [
            for (final item in _equipmentCategoryOrEmpty(id).items)
              if (!shortIds.contains(item.id) &&
                  (q.isNotEmpty ||
                      widget.expandMachineCategories ||
                      !summarized.contains(id)))
                item,
          ],
        ),
    ].where((cat) => cat.items.isNotEmpty).toList();
    final visible = [
      for (final cat in categories)
        CatalogCategory(
          id: cat.id,
          label: cat.label,
          items: [
            for (final item in cat.items)
              if (q.isEmpty ||
                  canvasEquipmentLabel(item).toLowerCase().contains(q) ||
                  item.name.toLowerCase().contains(q))
                item,
          ],
        ),
    ].where((cat) => cat.items.isNotEmpty).toList();
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: 'Add more equipment',
              onBack: () => pocketBack(context, fallback: '/app/equipment'),
            ),
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                children: [
                  const Text(
                    'Search 77 items',
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 6),
                  PocketTextField(
                    controller: _query,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 10),
                  if (visible.isEmpty ||
                      visible.first.id != 'accessories' &&
                          visible.first.id != 'cardio') ...[
                    KeyedSubtree(
                      key: _equipmentKey,
                      child: _tabRow('Equipment'),
                    ),
                    const SizedBox(height: 12),
                  ],
                  for (final cat in visible) ...[
                    if (cat.id == 'accessories')
                      KeyedSubtree(
                        key: _accessoriesKey,
                        child: _tabRow('Accessories'),
                      ),
                    if (cat.id == 'cardio')
                      KeyedSubtree(key: _cardioKey, child: _tabRow('Cardio')),
                    if (cat.id == 'accessories' || cat.id == 'cardio')
                      const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            cat.label.toUpperCase(),
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        Text(
                          '${cat.items.length} items',
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    for (final item in cat.items) _itemRow(item),
                    if (cat.id == 'barbells_dumbbells' && q.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: Text(
                          'Also: Cables 2 · Chest 7 · Shoulders 4 · Back 4 · Arm 3 · Abs 3 · Glute 4 · Leg 15 machines.',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                            height: 1.3,
                          ),
                        ),
                      ),
                  ],
                  const SizedBox(height: 12),
                  KeyedSubtree(key: _cardioKey, child: _tabRow('Cardio')),
                  const SizedBox(height: 12),
                  const Text(
                    'Ticked items (here: Squat Rack) show on your Home list. Cardio machines are in the Cardio list.',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: PocketPrimaryButton(
                label: 'Done',
                onPressed: () => context.pop(_selected.toList()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CustomPlansScreen extends ConsumerStatefulWidget {
  const CustomPlansScreen({super.key});

  @override
  ConsumerState<CustomPlansScreen> createState() => _CustomPlansScreenState();
}

class _CustomPlansScreenState extends ConsumerState<CustomPlansScreen> {
  List<Map<String, dynamic>> _plans = const [];
  String? _busyKey;

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool _isDesigned(Map<String, dynamic> plan) => customPlanIsDesigned(plan);

  Future<void> _load() async {
    const stubs = [
      {'name': 'Full Body', 'designed': false, 'custom_area': 'full_body'},
      {'name': 'Upper Body', 'designed': false, 'custom_area': 'upper_body'},
      {'name': 'Lower Body', 'designed': false, 'custom_area': 'lower_body'},
    ];
    try {
      final res = await ref
          .read(pocketMemberRepositoryProvider)
          .memberApi
          .fetchCustomPlans();
      final items = res['items'] ?? res['plans'];
      if (items is List && items.isNotEmpty) {
        final loaded = [
          for (final item in items)
            if (item is Map) Map<String, dynamic>.from(item),
        ];
        final names = {for (final plan in loaded) '${plan['name']}'};
        if (!mounted) return;
        setState(() {
          _plans = [
            ...loaded,
            for (final stub in stubs)
              if (!names.contains(stub['name']))
                Map<String, dynamic>.from(stub),
          ];
        });
        return;
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(memberFacingError(e))));
      }
    }
    if (!mounted) return;
    setState(() => _plans = stubs.map(Map<String, dynamic>.from).toList());
  }

  String _customPlanArea(Map<String, dynamic> plan) {
    final area = '${plan['custom_area'] ?? plan['area'] ?? ''}'.trim();
    if (area.isNotEmpty) return area;
    final name = '${plan['name']}'.toLowerCase();
    if (name.contains('upper')) return 'upper_body';
    if (name.contains('lower')) return 'lower_body';
    return 'full_body';
  }

  Map<String, dynamic> _stubForPlan(Map<String, dynamic> plan) {
    return {
      'name': plan['name'],
      'designed': false,
      'custom_area': _customPlanArea(plan),
    };
  }

  bool _cardBusy(int index) =>
      _busyKey != null && _busyKey!.startsWith('$index:');

  Future<void> _deletePlan(int index) async {
    final busy = '$index:Delete';
    if (_busyKey != null) return;
    setState(() => _busyKey = busy);
    final plan = Map<String, dynamic>.from(_plans[index]);
    final name = '${plan['name']}';
    final area = _customPlanArea(plan);
    try {
      if (_isDesigned(plan)) {
        await ref
            .read(pocketMemberRepositoryProvider)
            .memberApi
            .deleteCustomPlan(area);
        await CustomPlanDraftStore().clear(area);
      }
      if (!mounted) return;
      setState(() {
        _plans = [..._plans];
        _plans[index] = _stubForPlan(plan);
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$name plan removed')));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _plans = [..._plans];
        _plans[index] = plan;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(memberFacingError(e))));
    } finally {
      if (mounted) setState(() => _busyKey = null);
    }
  }

  Future<void> _onPlanAction(int index, String action) async {
    if (_busyKey != null) return;
    final name = '${_plans[index]['name']}';
    if (action == 'Use') {
      setState(() => _busyKey = '$index:Use');
      try {
        await _markActive(index);
      } finally {
        if (mounted) setState(() => _busyKey = null);
      }
      return;
    }
    if (action == 'Delete') {
      await _deletePlan(index);
      return;
    }
    if (action == 'Edit') {
      context.push('/app/custom-setup?name=${Uri.encodeComponent(name)}');
      return;
    }
    if (action == 'New') {
      context.push(
        '/app/custom-setup?name=${Uri.encodeComponent(name)}&blank=1',
      );
    }
  }

  Future<void> _markActive(int index) async {
    try {
      final plan = normalizeCustomPlanMap(
        Map<String, dynamic>.from(_plans[index]),
      );
      if (!customPlanIsDesigned(plan)) return;

      final repo = ref.read(pocketMemberRepositoryProvider);
      final days = plan['custom_days'];
      if (days is! List || days.length < 3) return;
      final hasConsent =
          plan['custom_consent'] == true || plan['consent'] == true;
      final area = _customPlanArea(plan);

      await repo.memberApi.putCustomPlan({
        'area': area,
        'days_per_week': days.length,
        'name': '${plan['name'] ?? 'Full Body'}',
        'active': true,
        'consent': hasConsent,
        'custom_days': days,
      });

      await _load();

      final refreshed = normalizeCustomPlanMap(
        Map<String, dynamic>.from(
          _plans.firstWhere(
            (p) => _customPlanArea(Map<String, dynamic>.from(p)) == area,
            orElse: () => plan,
          ),
        ),
      );

      final dayCount = customPlanDayCount(refreshed);
      await ref
          .read(final9PrefsProvider.notifier)
          .patch(
            ref.read(final9PrefsProvider).prefs.copyWith(planType: 'custom'),
          );
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('pocket_days_per_week', dayCount);

      if (!mounted) return;
      if (!customPlanIsGenerateReady(refreshed)) {
        context.push('/app/replace-consent');
        return;
      }
      context.push('/app/plan-ready-new');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(memberFacingError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final usingCustom =
        ref.watch(final9PrefsProvider).prefs.planType == 'custom';
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: 'Your Custom plans',
              onBack: () => pocketBack(context, fallback: '/app/plan-setup'),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                children: [
                  const Text(
                    'One saved plan per area. Use starts it as it is; Edit opens it; New starts blank.',
                    style: TextStyle(color: AppColors.muted, height: 1.35),
                  ),
                  const SizedBox(height: 12),
                  for (var i = 0; i < _plans.length; i++)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: _plans[i]['active'] == true
                              ? AppColors.orange
                              : AppColors.border,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${_plans[i]['name']}',
                                  style: const TextStyle(
                                    color: AppColors.navy,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 18,
                                  ),
                                ),
                              ),
                              if (_plans[i]['active'] == true)
                                Container(
                                  margin: const EdgeInsets.only(left: 8),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.peach,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: const Text(
                                    'Active',
                                    style: TextStyle(
                                      color: AppColors.orange,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            !_isDesigned(_plans[i])
                                ? 'not designed yet'
                                : '${customPlanDayCount(_plans[i], fallback: 4)} days · saved ${'${_plans[i]['saved'] ?? '—'}'.split('T').first}',
                            style: TextStyle(
                              color: !_isDesigned(_plans[i])
                                  ? AppColors.muted
                                  : AppColors.orange,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (!_isDesigned(_plans[i]))
                            PocketGhostButton(
                              label: 'Design',
                              onPressed: _busyKey != null
                                  ? null
                                  : () => context.push(
                                      '/app/custom-setup?name=${Uri.encodeComponent('${_plans[i]['name']}')}&blank=1',
                                    ),
                            )
                          else
                            Row(
                              children: [
                                for (final action in const [
                                  'Use',
                                  'Edit',
                                  'New',
                                  'Delete',
                                ])
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: OutlinedButton(
                                        onPressed:
                                            _cardBusy(i) ||
                                                (action == 'Delete' &&
                                                    usingCustom &&
                                                    _plans[i]['active'] == true)
                                            ? null
                                            : () => _onPlanAction(i, action),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: action == 'Delete'
                                              ? AppColors.danger
                                              : AppColors.navy,
                                          side: const BorderSide(
                                            color: AppColors.border,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 14,
                                          ),
                                          minimumSize: const Size(0, 48),
                                        ),
                                        child: Text(
                                          action,
                                          style: TextStyle(
                                            color: action == 'Use'
                                                ? AppColors.orange
                                                : action == 'Delete'
                                                ? AppColors.danger
                                                : AppColors.navy,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  const Text(
                    "The plan you're using can't be deleted.",
                    style: TextStyle(color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const PocketMemberTabs(selected: 2),
          ],
        ),
      ),
    );
  }
}

class CustomSetupScreen extends ConsumerStatefulWidget {
  const CustomSetupScreen({
    super.key,
    this.planName,
    this.startBlank = false,
    this.initialDays,
  });

  final String? planName;
  final bool startBlank;
  final int? initialDays;

  @override
  ConsumerState<CustomSetupScreen> createState() => _CustomSetupScreenState();
}

class _CustomSetupScreenState extends ConsumerState<CustomSetupScreen> {
  late String _planName;
  int _days = 4;
  final _picks = <int, Set<String>>{};
  final _draftStore = CustomPlanDraftStore();
  var _loaded = false;
  var _saving = false;
  String _baselineSnapshot = '';

  @override
  void initState() {
    super.initState();
    final rawName = (widget.planName ?? '').trim();
    _planName = rawName.isEmpty ? 'Full Body' : rawName;
    _days = _clampDays(widget.initialDays ?? 4);
    _picks
      ..clear()
      ..addAll({for (var d = 1; d <= _days; d++) d: <String>{}});
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _applyStoredDayCount();
      await _hydrateFromStore();
    });
  }

  void _ensureDaySlots() {
    for (var d = 1; d <= _days; d++) {
      _picks.putIfAbsent(d, () => <String>{});
    }
    _picks.removeWhere((key, _) => key > _days);
  }

  void _applyPicksFromMap(Map<int, Set<String>> nextPicks) {
    _picks
      ..clear()
      ..addAll(nextPicks);
    _ensureDaySlots();
  }

  int _clampDays(int raw) => raw.clamp(3, 7);

  Future<void> _applyStoredDayCount() async {
    if (widget.initialDays != null) {
      final n = _clampDays(widget.initialDays!);
      if (!mounted) return;
      setState(() {
        _days = n;
        _ensureDaySlots();
      });
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getInt('pocket_days_per_week');
    if (stored == null || stored < 3 || stored > 7) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _days = stored;
      _ensureDaySlots();
    });
  }

  Map<int, Set<String>> _picksFromServerMap(Map<String, dynamic> match) {
    final days = match['custom_days'] as List? ?? const [];
    final nextPicks = <int, Set<String>>{};
    final storedPicks = match['picks'];
    if (storedPicks is Map) {
      for (final entry in storedPicks.entries) {
        final dayNo = int.tryParse('${entry.key}') ?? 0;
        final labels = entry.value;
        if (dayNo >= 1 && labels is List) {
          nextPicks[dayNo] = {for (final label in labels) '$label'};
        }
      }
    }
    if (nextPicks.isEmpty) {
      for (final day in days.whereType<Map>()) {
        final dayNo = (day['day_no'] as num?)?.toInt() ?? 0;
        final codes = day['muscle_codes'];
        if (dayNo < 1 || codes is! List) continue;
        nextPicks[dayNo] = {
          for (final code in codes) muscleCodeToLabel('$code'),
        };
      }
    }
    return nextPicks;
  }

  Future<void> _finishHydrate({int? days, Map<int, Set<String>>? picks}) async {
    if (!mounted) return;
    setState(() {
      if (days != null) _days = _clampDays(days);
      if (picks != null) {
        _applyPicksFromMap(picks);
      } else {
        _ensureDaySlots();
      }
      _loaded = true;
    });
    _captureBaseline();
  }

  Future<void> _hydrateFromStore() async {
    final area = CustomPlanDraftStore.areaFromPlanName(_planName);

    if (widget.startBlank) {
      final draft = await _draftStore.load(area);
      if (draft != null && '${draft['name']}' == _planName) {
        final picks = CustomPlanDraftStore.picksFromDraft(draft);
        final draftDays = (draft['days'] as num?)?.toInt() ?? picks.length;
        await _finishHydrate(days: draftDays, picks: picks);
      } else {
        await _finishHydrate();
      }
      return;
    }

    Map<String, dynamic>? match;
    try {
      final res = await ref
          .read(pocketMemberRepositoryProvider)
          .memberApi
          .fetchCustomPlans();
      final items = res['items'] ?? res['plans'];
      if (items is List) {
        for (final item in items.whereType<Map>()) {
          final map = Map<String, dynamic>.from(item);
          if ('${map['name']}' == _planName && customPlanIsDesigned(map)) {
            match = map;
            break;
          }
        }
      }
    } catch (_) {}

    if (match != null) {
      final nextPicks = _picksFromServerMap(match);
      final dayCount = customPlanDayCount(
        match,
        fallback: nextPicks.length.clamp(3, 7),
      );
      await _finishHydrate(days: dayCount, picks: nextPicks);
      return;
    }

    final draft = await _draftStore.load(area);
    if (draft != null && '${draft['name']}' == _planName) {
      final picks = CustomPlanDraftStore.picksFromDraft(draft);
      final draftDays = (draft['days'] as num?)?.toInt() ?? picks.length;
      await _finishHydrate(days: draftDays, picks: picks);
      return;
    }

    await _finishHydrate(
      picks: {for (var d = 1; d <= _days; d++) d: <String>{}},
    );
  }

  void _captureBaseline() {
    _baselineSnapshot = CustomPlanDraftStore.snapshot(
      days: _days,
      picks: _picks,
    );
  }

  bool get _isDirty =>
      CustomPlanDraftStore.snapshot(days: _days, picks: _picks) !=
      _baselineSnapshot;

  Future<void> _persistDraft() async {
    await _draftStore.save(
      area: CustomPlanDraftStore.areaFromPlanName(_planName),
      planName: _planName,
      days: _days,
      picks: _picks,
    );
  }

  Future<void> _onBackAttempt() async {
    if (!_isDirty) {
      if (!mounted) return;
      pocketBack(context, fallback: '/app/custom-plans');
      return;
    }
    final choice = await showCanvasSheet<String>(
      context: context,
      child: CanvasSheetBody(
        title: 'Save your Custom plan?',
        children: [
          const Text(
            'Muscle picks are saved on this phone until you tap Save plan. Save to the server, discard, or keep editing.',
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 14),
          PocketPrimaryButton(
            label: 'Save plan',
            onPressed: () => Navigator.pop(context, 'save'),
          ),
          const SizedBox(height: 8),
          PocketGhostButton(
            label: 'Discard changes',
            onPressed: () => Navigator.pop(context, 'discard'),
          ),
          const SizedBox(height: 8),
          PocketGhostButton(
            label: 'Keep editing',
            onPressed: () => Navigator.pop(context, 'keep'),
          ),
        ],
      ),
    );
    if (!mounted || choice == null || choice == 'keep') return;
    if (choice == 'save') {
      await _save();
      return;
    }
    if (choice == 'discard') {
      await _draftStore.clear(CustomPlanDraftStore.areaFromPlanName(_planName));
      if (!mounted) return;
      pocketBack(context, fallback: '/app/custom-plans');
    }
  }

  String _weekBarCopy() {
    final picked = <String>{
      for (final labels in _picks.values)
        for (final label in labels) label,
    };
    bool weekHas(String group) {
      if (picked.contains(group)) return true;
      const subs = {
        'Arms': ['Biceps', 'Triceps', 'Forearms'],
        'Back': ['Lats', 'Traps Neck', 'Lower Back'],
        'Legs': [
          'Quads',
          'Hamstrings',
          'Glutes',
          'Adductors',
          'Abductors',
          'Calves',
        ],
        'Abs': ['Obliques'],
      };
      return (subs[group] ?? const <String>[]).any(picked.contains);
    }

    final missing = [
      for (final label in const [
        'Shoulders',
        'Chest',
        'Arms',
        'Legs',
        'Abs',
        'Back',
      ])
        if (_areaHasMain(label) && !weekHas(label)) label,
    ];
    final parts = <String>[
      for (var day = 1; day <= _days; day++)
        'Day $day: ${(_picks[day] ?? const <String>{}).join(' + ')}',
    ];
    if (missing.isNotEmpty) {
      parts.add('Not trained this week: ${missing.join(', ')}.');
    }
    if (_days == 7) parts.add('Day 7 is next to Day 1.');
    return parts.join(' · ');
  }

  bool _labelInArea(String label) {
    return customMuscleLabelsForArea(_planName).contains(label);
  }

  bool _areaHasMain(String label) {
    final area = _planName.toLowerCase();
    if (area.contains('upper')) return label != 'Legs';
    if (area.contains('lower')) return label == 'Legs' || label == 'Abs';
    return true;
  }

  List<int> _neighbourDays(int day) {
    final neighbors = <int>{day - 1, day + 1};
    if (_days == 7) {
      if (day == 1) neighbors.add(_days);
      if (day == _days) neighbors.add(1);
    }
    return [
      for (final n in neighbors)
        if (n >= 1 && n <= _days) n,
    ];
  }

  List<({String label, int day, int other, String text})> _clashCards() {
    final cards = <({String label, int day, int other, String text})>[];
    for (var day = 1; day <= _days; day++) {
      for (final label in _picks[day] ?? const <String>{}) {
        final key = customAdjacentFamilyKey(muscleLabelToCode(label));
        for (final other in _neighbourDays(day)) {
          if (other <= day) continue;
          for (final otherLabel in _picks[other] ?? const <String>{}) {
            if (customAdjacentFamilyKey(muscleLabelToCode(otherLabel)) != key) {
              continue;
            }
            cards.add((
              label: label,
              day: day,
              other: other,
              text:
                  '$label is also on Day $other. The same muscle can’t be on two days in a row, because muscles need a day to recover.',
            ));
          }
        }
      }
    }
    return cards;
  }

  List<String> _skipHints() {
    final hints = <String>[];
    const groups = {
      'Legs': [
        'Quads',
        'Hamstrings',
        'Glutes',
        'Adductors',
        'Abductors',
        'Calves',
      ],
      'Arms': ['Biceps', 'Triceps', 'Forearms'],
      'Back': ['Lats', 'Traps Neck', 'Lower Back'],
    };
    for (var day = 1; day <= _days; day++) {
      for (final group in groups.keys) {
        if (!(_picks[day] ?? const <String>{}).contains(group)) continue;
        for (final other in _neighbourDays(day)) {
          for (final sub in groups[group]!) {
            if ((_picks[other] ?? const <String>{}).contains(sub)) {
              hints.add(
                'Day $day $group will skip $sub, because $sub is on Day $other.',
              );
            }
          }
        }
      }
    }
    return hints;
  }

  int? _dayWithFamily(int day, String family) {
    final neighbors = <int>{day - 1, day + 1};
    if (_days == 7) {
      if (day == 1) neighbors.add(_days);
      if (day == _days) neighbors.add(1);
    }
    for (final neighbor in neighbors) {
      for (final label in _picks[neighbor] ?? const <String>{}) {
        if (customAdjacentFamilyKey(muscleLabelToCode(label)) == family) {
          return neighbor;
        }
      }
    }
    return null;
  }

  Set<String> _adjacentFamilyKeys(int day) {
    final keys = <String>{};
    final neighbors = <int>{day - 1, day + 1};
    if (_days == 7) {
      if (day == 1) neighbors.add(_days);
      if (day == _days) neighbors.add(1);
    }
    for (final neighbor in neighbors) {
      for (final label in _picks[neighbor] ?? const <String>{}) {
        keys.add(customAdjacentFamilyKey(muscleLabelToCode(label)));
      }
    }
    return keys;
  }

  Future<void> _openMusclePicker(int day, int maxPicks) async {
    final current = _picks[day] ?? <String>{};
    if (current.length >= maxPicks) return;
    final blocked = _adjacentFamilyKeys(day);
    final currentCodes = {
      for (final label in current) muscleLabelToCode(label),
    };
    final choice = await showCanvasSheet<String>(
      context: context,
      child: CanvasSheetBody(
        title: 'Add muscle · Day $day',
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final label in customMuscleLabelsForArea(_planName))
                if (_labelInArea(label))
                  Builder(
                    builder: (context) {
                      final code = muscleLabelToCode(label);
                      final taken = current.contains(label);
                      final clash =
                          blocked.contains(customAdjacentFamilyKey(code)) &&
                          !taken;
                      final shouldersClash =
                          customPickConflictsShoulders(code, currentCodes) &&
                          !taken;
                      final disabled = taken || clash || shouldersClash;
                      var pill = label;
                      if (clash) {
                        final onDay = _dayWithFamily(
                          day,
                          customAdjacentFamilyKey(code),
                        );
                        pill = onDay == null ? label : '$label · On Day $onDay';
                      } else if (shouldersClash) {
                        pill = currentCodes.contains('shoulders')
                            ? '$label · Not with Shoulders'
                            : '$label · Not with $label';
                      }
                      return Opacity(
                        opacity: disabled ? 0.4 : 1,
                        child: PocketPill(
                          label: pill,
                          selected: taken,
                          onTap: disabled
                              ? () {}
                              : () => Navigator.pop(context, label),
                        ),
                      );
                    },
                  ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Greyed-out muscles clash with the day before or after.',
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    setState(() {
      _picks.putIfAbsent(day, () => <String>{}).add(choice);
    });
    await _persistDraft();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _saveInner();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveInner() async {
    final goalLabel = ref.read(final9PrefsProvider).prefs.goal;
    final customDays = <Map<String, dynamic>>[];
    for (var day = 1; day <= _days; day++) {
      final labels = _picks[day] ?? const <String>{};
      customDays.add({
        'day_no': day,
        'muscle_codes': [for (final label in labels) muscleLabelToCode(label)],
        'session_kind': 'core_equip',
      });
    }
    final area = _planName.toLowerCase().contains('upper')
        ? 'upper_body'
        : _planName.toLowerCase().contains('lower')
        ? 'lower_body'
        : 'full_body';
    final validation = validateCustomDaysBeforeSave(
      customDays: customDays,
      goalLabel: goalLabel,
      area: area,
    );
    if (validation != null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(validation)));
      return;
    }

    final repo = ref.read(pocketMemberRepositoryProvider);
    final hadDesigned = customPlanIsDesigned(await repo.loadActiveCustomPlan());
    try {
      await repo.memberApi.putCustomPlan({
        'area': area,
        'days_per_week': _days,
        'name': _planName,
        'active': true,
        'consent': false,
        'custom_days': customDays,
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(memberFacingError(e))));
      return;
    }
    await ref
        .read(final9PrefsProvider.notifier)
        .patch(
          ref.read(final9PrefsProvider).prefs.copyWith(planType: 'custom'),
        );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('pocket_days_per_week', _days);
    await _draftStore.clear(area);
    _captureBaseline();
    if (!mounted) return;
    context.push(
      hadDesigned ? '/app/replace-consent' : '/app/replace-consent?fresh=1',
    );
  }

  @override
  Widget build(BuildContext context) {
    final maxPicks =
        ref.watch(final9PrefsProvider).prefs.goal.toLowerCase().contains('fat')
        ? 2
        : 3;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _onBackAttempt();
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          child: Column(
            children: [
              PocketNavHeader(
                title: '$_planName · Custom',
                onBack: () => _onBackAttempt(),
              ),
              Expanded(
                child: !_loaded
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: AppColors.orange,
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                        children: [
                          const Text(
                            'DAYS A WEEK',
                            style: TextStyle(
                              color: AppColors.muted,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              for (final day in const [3, 4, 5, 6, 7])
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: PocketPill(
                                      label: '$day',
                                      selected: _days == day,
                                      onTap: () {
                                        setState(() {
                                          _days = day;
                                          for (var d = 1; d <= _days; d++) {
                                            _picks.putIfAbsent(
                                              d,
                                              () => <String>{},
                                            );
                                          }
                                          _picks.removeWhere(
                                            (key, _) => key > _days,
                                          );
                                        });
                                        _persistDraft();
                                      },
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          if (_days == 7) ...[
                            const SizedBox(height: 8),
                            const Text(
                              "No rest day: missed workouts can't be moved.",
                              style: TextStyle(
                                color: AppColors.orange,
                                fontWeight: FontWeight.w700,
                                height: 1.35,
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          for (var day = 1; day <= _days; day++) ...[
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'On Day $day',
                                        style: const TextStyle(
                                          color: AppColors.navy,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '${(_picks[day] ?? {}).length} of $maxPicks picks',
                                      style: const TextStyle(
                                        color: AppColors.muted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final muscle
                                        in _picks[day] ?? const <String>{})
                                      PocketPill(
                                        label: '$muscle ×',
                                        selected: true,
                                        onTap: () {
                                          setState(
                                            () => _picks[day]?.remove(muscle),
                                          );
                                          _persistDraft();
                                        },
                                      ),
                                    if ((_picks[day] ?? const <String>{})
                                            .length <
                                        maxPicks)
                                      PocketPill(
                                        label: '+ Add',
                                        selected: false,
                                        accent: true,
                                        onTap: () =>
                                            _openMusclePicker(day, maxPicks),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                              ],
                            ),
                          ],
                          for (final clash in _clashCards()) ...[
                            Container(
                              width: double.infinity,
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.card,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppColors.orange),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    clash.text,
                                    style: const TextStyle(
                                      color: AppColors.navy,
                                      height: 1.35,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      PocketPill(
                                        label: 'Remove from Day ${clash.other}',
                                        selected: false,
                                        onTap: () {
                                          setState(
                                            () => _picks[clash.other]?.remove(
                                              clash.label,
                                            ),
                                          );
                                          _persistDraft();
                                        },
                                      ),
                                      PocketPill(
                                        label: 'Remove from Day ${clash.day}',
                                        selected: false,
                                        onTap: () {
                                          setState(
                                            () => _picks[clash.day]?.remove(
                                              clash.label,
                                            ),
                                          );
                                          _persistDraft();
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                          for (final hint in _skipHints()) ...[
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(
                                hint,
                                style: const TextStyle(
                                  color: AppColors.muted,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.canvasGrey,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              _weekBarCopy(),
                              style: const TextStyle(
                                color: AppColors.muted,
                                height: 1.35,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Greyed-out muscles would clash with the day before or after. The app never picks for you.',
                            style: TextStyle(
                              color: AppColors.muted,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: PocketPrimaryButton(
                  label: 'Save plan',
                  busy: _saving,
                  onPressed: _saving ? null : _save,
                ),
              ),
              const PocketMemberTabs(selected: 2),
            ],
          ),
        ),
      ),
    );
  }
}

class ReplaceConsentScreen extends ConsumerStatefulWidget {
  const ReplaceConsentScreen({super.key, this.firstSave = false});

  final bool firstSave;

  @override
  ConsumerState<ReplaceConsentScreen> createState() =>
      _ReplaceConsentScreenState();
}

class _ReplaceConsentScreenState extends ConsumerState<ReplaceConsentScreen> {
  var _agree = false;
  var _busy = false;

  Future<void> _acceptAndGenerate() async {
    if (!_agree || _busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(final9PrefsProvider.notifier)
          .patch(
            ref.read(final9PrefsProvider).prefs.copyWith(planType: 'custom'),
          );
      final custom = await ref
          .read(pocketMemberRepositoryProvider)
          .loadActiveCustomPlan();
      if (custom != null) {
        await ref
            .read(pocketMemberRepositoryProvider)
            .saveCustomConsent(custom);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(memberFacingError(e))));
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    context.push('/app/plan-ready-new');
  }

  @override
  Widget build(BuildContext context) {
    final content = {
      ...?ref.watch(catalogContentProvider).value,
      ...?ref.watch(memberDashboardProvider).value?.content,
    };
    final consentBody = customConsentBody(content);
    final firstSave = widget.firstSave;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Stack(
        children: [
          const ColoredBox(color: AppColors.bg, child: SizedBox.expand()),
          const ColoredBox(color: AppColors.overlay, child: SizedBox.expand()),
          SafeArea(
            child: Column(
              children: [
                const Spacer(),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                  decoration: const BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                  ),
                  child: CanvasSheetBody(
                    title: firstSave
                        ? 'Build your Custom plan?'
                        : 'Replace your saved plan?',
                    children: [
                      Text(
                        firstSave
                            ? 'Tick below, then we build workouts from your muscle picks.'
                            : 'You already have a saved Custom plan. Replace it with this new one?',
                        style: const TextStyle(
                          color: AppColors.muted,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.canvasGrey,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          consentBody,
                          style: const TextStyle(
                            color: AppColors.muted,
                            height: 1.35,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      PocketCheckRow(
                        label: 'I agree',
                        value: _agree,
                        onChanged: (v) => setState(() => _agree = v),
                      ),
                      const SizedBox(height: 12),
                      PocketPrimaryButton(
                        label: firstSave ? 'Build my plan' : 'Replace',
                        busy: _busy,
                        onPressed: _agree && !_busy ? _acceptAndGenerate : null,
                      ),
                      const SizedBox(height: 8),
                      PocketGhostButton(
                        label: firstSave ? 'Back to edit' : 'Keep old',
                        onPressed: () => context.pop(),
                      ),
                    ],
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

class DaysPerWeekScreen extends StatelessWidget {
  const DaysPerWeekScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlanSetupScreen();
  }
}

class HealthSafetyScreen extends ConsumerStatefulWidget {
  const HealthSafetyScreen({super.key});

  @override
  ConsumerState<HealthSafetyScreen> createState() => _HealthSafetyScreenState();
}

class _HealthSafetyScreenState extends ConsumerState<HealthSafetyScreen> {
  var _saving = false;

  Future<void> _saveHealth() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _saveHealthInner();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(final9PrefsProvider).prefs;
    final catalogAsync = ref.watch(profileCatalogProvider);
    final profileCatalog = catalogAsync.value;
    final injuryOptions = profileCatalog?.injuries ?? const <String>[];
    final medicalOptions = profileCatalog?.medical ?? const <String>[];
    final injuriesNone =
        prefs.injuries.isEmpty || prefs.injuries.contains('None');
    final showCatalogHint =
        profileCatalog != null && !profileCatalog.apiConfigured;
    final loading =
        catalogAsync.isLoading &&
        injuryOptions.isEmpty &&
        medicalOptions.isEmpty;
    final failed =
        catalogAsync.hasError ||
        (profileCatalog != null &&
            profileCatalog.apiConfigured &&
            injuryOptions.isEmpty &&
            medicalOptions.isEmpty &&
            !catalogAsync.isLoading);
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: 'Health & Safety',
              onBack: () => pocketBack(context, fallback: '/app/plan-setup'),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                children: [
                  if (showCatalogHint)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        connectApiUrlMessage,
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ),
                  if (loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (failed) ...[
                    Text(
                      catalogAsync.hasError
                          ? memberFacingError(catalogAsync.error)
                          : 'No injury or health options yet. Try again.',
                      style: const TextStyle(
                        color: AppColors.muted,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 12),
                    PocketGhostButton(
                      label: 'Retry',
                      onPressed: () =>
                          ref.read(profileCatalogProvider.notifier).refresh(),
                    ),
                  ] else ...[
                    const Text(
                      'INJURIES',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final injury in injuryOptions)
                          PocketChip(
                            label: injury,
                            showCheck: false,
                            selected: prefs.injuries.contains(injury),
                            onTap: () {
                              final next = [...prefs.injuries]..remove('None');
                              if (next.contains(injury)) {
                                next.remove(injury);
                              } else {
                                next.add(injury);
                              }
                              ref
                                  .read(final9PrefsProvider.notifier)
                                  .patch(prefs.copyWith(injuries: next));
                            },
                          ),
                        PocketChip(
                          label: 'No injuries',
                          showCheck: false,
                          selected: injuriesNone,
                          onTap: () => ref
                              .read(final9PrefsProvider.notifier)
                              .patch(prefs.copyWith(injuries: const ['None'])),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'MEDICAL PROBLEMS',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final problem in medicalOptions)
                          PocketChip(
                            label: problem,
                            showCheck: false,
                            selected: prefs.medicalProblems.contains(problem),
                            onTap: () {
                              final next = [...prefs.medicalProblems];
                              if (next.contains(problem)) {
                                next.remove(problem);
                              } else {
                                next.add(problem);
                              }
                              ref
                                  .read(final9PrefsProvider.notifier)
                                  .patch(
                                    prefs.copyWith(
                                      medicalProblems: next,
                                      medicalConsent: next.isEmpty,
                                    ),
                                  );
                            },
                          ),
                        PocketChip(
                          label: 'None of these',
                          showCheck: false,
                          selected: prefs.medicalProblems.isEmpty,
                          onTap: () => ref
                              .read(final9PrefsProvider.notifier)
                              .patch(
                                prefs.copyWith(
                                  medicalProblems: const [],
                                  medicalConsent: true,
                                ),
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      "Muscles you injure are left out of your plan. A new medical problem puts the plan on hold until you tick your doctor's OK.",
                      style: TextStyle(color: AppColors.muted, height: 1.35),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: PocketPrimaryButton(
                label: 'Save',
                busy: _saving,
                onPressed: _saving ? null : _saveHealth,
              ),
            ),
            const PocketMemberTabs(selected: 2),
          ],
        ),
      ),
    );
  }

  Future<void> _saveHealthInner() async {
    final prefs = ref.read(final9PrefsProvider).prefs;
    if (medicalListHasOther(prefs.medicalProblems)) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text(kMedicalOtherStop)));
      return;
    }
    if (prefs.medicalProblems.isNotEmpty && !prefs.medicalConsent) {
      try {
        final repo = ref.read(pocketMemberRepositoryProvider);
        await repo.memberApi.replaceMembersInjuries(
          injuryIds: prefs.injuries
              .where((i) => i.trim().isNotEmpty && i != 'None')
              .toList(),
          labels: prefs.injuries
              .where((i) => i.trim().isNotEmpty && i != 'None')
              .toList(),
        );
        await repo.memberApi.replaceMembersMedical(
          medicalIds: prefs.medicalProblems,
          labels: prefs.medicalProblems,
          consent: false,
        );
        await ref.read(memberDashboardProvider.notifier).refresh();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(memberFacingError(e))));
        return;
      }
      if (!mounted) return;
      var agreed = false;
      final consentContent = {
        ...?ref.read(catalogContentProvider).value,
        ...?ref.read(memberDashboardProvider).value?.content,
      };
      final consentParts = medicalConsentParts(consentContent);
      final cleared = await showCanvasSheet<bool>(
        context: context,
        child: StatefulBuilder(
          builder: (context, setSheet) {
            return CanvasSheetBody(
              title: 'Check with your doctor',
              children: [
                Text(
                  consentParts.body,
                  style: const TextStyle(color: AppColors.muted, height: 1.35),
                ),
                const SizedBox(height: 14),
                PocketCheckRow(
                  label: consentParts.tickLabel,
                  value: agreed,
                  onChanged: (v) => setSheet(() => agreed = v),
                ),
                const SizedBox(height: 14),
                PocketPrimaryButton(
                  label: 'Continue',
                  onPressed: agreed ? () => Navigator.pop(context, true) : null,
                ),
                const SizedBox(height: 10),
                const Text(
                  "No tick: no plan until it's ticked.",
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ],
            );
          },
        ),
      );
      if (cleared != true) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Your plan is on medical hold until you tick your doctor\'s OK.',
            ),
          ),
        );
        return;
      }
      await ref
          .read(final9PrefsProvider.notifier)
          .patch(prefs.copyWith(medicalConsent: true));
      if (!mounted) return;
    }
    final latest = ref.read(final9PrefsProvider).prefs;
    final repo = ref.read(pocketMemberRepositoryProvider);
    List<String> beforeInjuries = const [];
    List<String> beforeMedical = const [];
    try {
      final inj = await repo.fetchInjuries();
      beforeInjuries = [
        for (final row
            in (inj['injuries'] is List ? inj['injuries'] as List : const []))
          if (row is Map) nestNameFromRow(row, 'injury_types'),
      ].where((s) => s.isNotEmpty).toList();
      final med = await repo.fetchMedical();
      beforeMedical = [
        for (final row
            in (med['medical'] is List ? med['medical'] as List : const []))
          if (row is Map) nestNameFromRow(row, 'medical_problems'),
      ].where((s) => s.isNotEmpty).toList();
      await repo.memberApi.replaceMembersInjuries(
        injuryIds: latest.injuries
            .where((i) => i.trim().isNotEmpty && i != 'None')
            .toList(),
        labels: latest.injuries
            .where((i) => i.trim().isNotEmpty && i != 'None')
            .toList(),
      );
      await repo.memberApi.replaceMembersMedical(
        medicalIds: latest.medicalProblems,
        labels: latest.medicalProblems,
        consent: latest.medicalConsent,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(memberFacingError(e))));
      return;
    }
    final afterInjuries = latest.injuries
        .where((i) => i.trim().isNotEmpty && i != 'None')
        .toList();
    final injuriesChanged =
        beforeInjuries.toSet().difference(afterInjuries.toSet()).isNotEmpty ||
        afterInjuries.toSet().difference(beforeInjuries.toSet()).isNotEmpty;
    var medicalMusclesChanged = false;
    try {
      final catalog = await repo.catalogApi.fetchMedical();
      final beforeRemoved = removedMusclesForMedical(beforeMedical, catalog);
      final afterRemoved = removedMusclesForMedical(
        latest.medicalProblems,
        catalog,
      );
      medicalMusclesChanged =
          beforeRemoved.difference(afterRemoved).isNotEmpty ||
          afterRemoved.difference(beforeRemoved).isNotEmpty;
    } catch (_) {
      medicalMusclesChanged =
          beforeMedical
              .toSet()
              .difference(latest.medicalProblems.toSet())
              .isNotEmpty ||
          latest.medicalProblems
              .toSet()
              .difference(beforeMedical.toSet())
              .isNotEmpty;
    }
    final shouldRegen = injuriesChanged || medicalMusclesChanged;
    if (shouldRegen) {
      try {
        final body = await repo.buildGeneratePayloadFromServer(prefs: latest);
        await repo.generateAndVerifyPlan(body);
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              memberFacingError(
                e,
                'Health saved. The current plan was kept because a new plan could not be built.',
              ),
            ),
          ),
        );
      }
    }
    if (!mounted) return;
    await ref.read(memberDashboardProvider.notifier).refresh();
    await ref.read(final9PrefsProvider.notifier).hydrateHealthFromNest();
    if (!mounted) return;
    context.pop();
  }
}

class NewPlanReadyScreen extends ConsumerStatefulWidget {
  const NewPlanReadyScreen({super.key});

  @override
  ConsumerState<NewPlanReadyScreen> createState() => _NewPlanReadyScreenState();
}

class _NewPlanReadyScreenState extends ConsumerState<NewPlanReadyScreen> {
  var _busy = false;
  var _ok = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _generate());
  }

  Future<void> _generate() async {
    setState(() {
      _busy = true;
      _error = null;
      _ok = false;
    });
    try {
      final prefs = ref.read(final9PrefsProvider).prefs;
      final repo = ref.read(pocketMemberRepositoryProvider);
      final dash = ref.read(memberDashboardProvider).value;
      var beforePlanId = '${dash?.activePlan['id'] ?? ''}'.trim();
      if (beforePlanId.isEmpty) {
        try {
          final prior = await repo.memberApi.fetchActivePlan();
          beforePlanId =
              '${extractPlanMap(prior)?['id'] ?? prior['plan_id'] ?? ''}'
                  .trim();
        } catch (_) {}
      }
      // Sync goal/duration/place/injuries/equipment before Nest generate.
      final saved = await SharedPreferences.getInstance();
      final equipmentIds =
          saved.getStringList('pocket_saved_equipment') ?? const <String>[];

      final cachedProfile = dash?.profile ?? const <String, dynamic>{};
      final place = cachedProfile.isNotEmpty
          ? _placeFromProfile(cachedProfile)
          : await _resolvePlaceForGate(repo);
      final profile = cachedProfile.isNotEmpty
          ? cachedProfile
          : await repo.fetchProfile();
      final nested = profile['member'] ?? profile['profile'] ?? profile;
      final experience = nested is Map
          ? '${nested['experience_level'] ?? nested['experience'] ?? 'intermediate'}'
          : 'intermediate';
      var liveIds = equipmentIds;
      final cachedEquipment = ref.read(equipmentListProvider).value;
      if (cachedEquipment != null && cachedEquipment.isNotEmpty) {
        liveIds = [
          for (final row in cachedEquipment)
            if (row['selected'] == true)
              '${row['equipment_item_id'] ?? row['id'] ?? ''}',
        ].where((id) => id.trim().isNotEmpty).toList();
      } else {
        try {
          final live = await repo.fetchEquipment();
          final rows = live['equipment'];
          if (rows is List) {
            final fetched = [
              for (final row in rows.whereType<Map>())
                if (row['selected'] == true)
                  '${row['equipment_item_id'] ?? row['id'] ?? ''}',
            ].where((id) => id.trim().isNotEmpty).toList();
            // Nest list is source of truth after a successful save.
            // Keep local ticks if Nest is still empty on first generate.
            if (fetched.isNotEmpty || equipmentIds.isEmpty) {
              liveIds = fetched;
            }
          }
        } catch (_) {}
      }
      final hasStrength = place != 'none' && equipmentListHasStrength(liveIds);
      Map<String, dynamic>? custom;
      if (prefs.planType == 'custom') {
        custom = await repo.loadActiveCustomPlan();
      }
      final minDuration = prefs.planType == 'custom'
          ? minCustomDurationMinutes(
              goal: prefs.goal,
              experience: experience,
              trainPlace: place,
              hasStrengthEquipment: hasStrength,
              dayMuscleCodes: customDayMuscleCodes(custom),
              minima:
                  ref.read(catalogOptionsProvider).value?.durationMinima ??
                  const {},
            )
          : sessionMinimumMinutes(
              goal: prefs.goal,
              experience: experience,
              trainPlace: place,
              hasStrengthEquipment: hasStrength,
              minima:
                  ref.read(catalogOptionsProvider).value?.durationMinima ??
                  const {},
            );
      var livePrefs = prefs;
      var sessionMinutes = livePrefs.sessionMinutes;
      if (sessionMinutes < minDuration) {
        final minima =
            ref.read(catalogOptionsProvider).value?.durationMinima ?? const {};
        final bumped = snapPlanSetupDuration(
          sessionMinutes,
          goal: livePrefs.goal,
          experience: experience,
          trainPlace: place,
          hasStrengthEquipment: hasStrength,
          minima: minima,
        );
        if (bumped < minDuration) {
          throw ApiFailure(
            'Session duration must be at least $minDuration minutes.',
            endpoint: '/plans/generate',
            statusCode: 400,
          );
        }
        sessionMinutes = bumped;
        livePrefs = livePrefs.copyWith(sessionMinutes: bumped);
        await ref.read(final9PrefsProvider.notifier).patch(livePrefs);
      }

      if (livePrefs.planType == 'custom') {
        if (!customPlanIsDesigned(custom)) {
          if (mounted) {
            setState(() {
              _busy = false;
              _error = 'Custom Plan needs 3–7 workout days with muscle picks. Open Custom Setup first.';
            });
            context.go('/app/custom-setup');
          }
          return;
        }
        if (!customPlanIsGenerateReady(custom)) {
          if (mounted) {
            setState(() => _busy = false);
            context.go('/app/replace-consent');
          }
          return;
        }
      }

      await repo.syncPlanPrefsToNest(
        prefs: livePrefs,
        equipmentItemIds: place == 'none' ? const <String>[] : liveIds,
      );
      final body = await repo.buildGeneratePayloadFromServer(
        prefs: livePrefs,
        profile: profile,
        runtime: dash?.runtime,
        customPlan: custom,
      );
      await repo
          .generateAndVerifyPlan(body)
          .timeout(
            const Duration(seconds: 75),
            onTimeout: () => throw ApiFailure(
              'Building your plan took too long. Try again.',
              endpoint: '/plans/generate',
            ),
          );
      await ref.read(memberDashboardProvider.notifier).refresh();
      final after = ref.read(memberDashboardProvider).value;
      // Rest days have an active plan with zero exercises — that is success.
      final hasPlan =
          after?.hasActivePlan == true || (after?.planDays.isNotEmpty ?? false);
      if (!hasPlan) {
        throw StateError(
          'Plan generate returned but no active plan was found. Check login (live JWT) and try again.',
        );
      }
      final afterPlanId = '${after?.activePlan['id'] ?? ''}'.trim();
      if (afterPlanId.isNotEmpty &&
          (beforePlanId.isEmpty || afterPlanId != beforePlanId)) {
        await ref.read(workoutSessionStoreProvider).clear();
      }
      if (mounted) setState(() => _ok = true);
    } catch (e) {
      final content = {
        ...?ref.read(catalogContentProvider).value,
        ...?ref.read(memberDashboardProvider).value?.content,
      };
      final msg = planGenerateMemberError(e, content);
      if (mounted) setState(() => _error = msg);
    }
    if (mounted) setState(() => _busy = false);
  }

  String _placeFromProfile(Map<String, dynamic> profile) {
    final nested = profile['member'] ?? profile['profile'] ?? profile;
    if (nested is Map) {
      final p = '${nested['training_place'] ?? nested['train_place'] ?? ''}'
          .trim();
      if (p == 'gym' || p == 'home' || p == 'none') return p;
    }
    return 'gym';
  }

  Future<String> _resolvePlaceForGate(PocketMemberRepository repo) async {
    try {
      return _placeFromProfile(await repo.fetchProfile());
    } catch (_) {}
    return 'gym';
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(final9PrefsProvider).prefs;
    final title = _error != null
        ? 'Plan not saved'
        : _ok
        ? 'Your new plan is ready'
        : _busy
        ? 'Building your plan…'
        : 'Your new plan is ready';
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Spacer(),
                    Center(
                      child: _busy
                          ? const CircularProgressIndicator(
                              color: AppColors.orange,
                            )
                          : Container(
                              width: 72,
                              height: 72,
                              decoration: BoxDecoration(
                                color: _error != null
                                    ? AppColors.canvasGrey
                                    : AppColors.peach,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                _error != null
                                    ? Icons.error_outline
                                    : Icons.check,
                                color: AppColors.orange,
                                size: 36,
                              ),
                            ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.navy,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _error ?? 'Built from your latest Plan Setup. At least 60% of exercises are new from your 2nd plan on.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.muted,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: FutureBuilder<Map<String, dynamic>?>(
                        future: prefs.planType == 'custom'
                            ? ref
                                  .read(pocketMemberRepositoryProvider)
                                  .loadActiveCustomPlan()
                            : Future<Map<String, dynamic>?>.value(null),
                        builder: (context, snap) {
                          final days = prefs.planType == 'custom'
                              ? customPlanDayCount(snap.data)
                              : 5;
                          final typeLabel = prefs.planType == 'upper_body'
                              ? 'Upper Body'
                              : prefs.planType == 'lower_body'
                              ? 'Lower Body'
                              : prefs.planType == 'custom'
                              ? 'Custom'
                              : 'Full Body';
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.peach,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '${goalLabelFromApi(prefs.goal)} · $typeLabel · $days days · ${prefs.sessionMinutes} min',
                              style: const TextStyle(
                                color: AppColors.orange,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const Spacer(),
                    if (_error != null) ...[
                      PocketPrimaryButton(
                        label: 'Try again',
                        onPressed: _busy ? null : _generate,
                      ),
                      const SizedBox(height: 8),
                      PocketGhostButton(
                        label: 'Back to Plan Setup',
                        onPressed: () => context.go('/app/plan-setup'),
                      ),
                    ] else ...[
                      PocketPrimaryButton(
                        label: 'Go to Home',
                        onPressed: _busy ? null : () => context.go('/app/home'),
                      ),
                      if (_busy) ...[
                        const SizedBox(height: 8),
                        PocketGhostButton(
                          label: 'Back to Plan Setup',
                          onPressed: () => context.go('/app/plan-setup'),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
            const PocketMemberTabs(selected: 2),
          ],
        ),
      ),
    );
  }
}

class ExercisesChangedScreen extends StatelessWidget {
  const ExercisesChangedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Stack(
        children: [
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PocketNavHeader(
                  title: 'My Equipment',
                  onBack: () => context.go('/app/plan-setup'),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'WHERE DO YOU TRAIN?',
                        style: TextStyle(
                          color: AppColors.muted,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          for (final place in const [
                            'At a Gym',
                            'Home with equipment',
                            'No equipment',
                          ])
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: PocketPill(
                                  label: place,
                                  selected: place == 'At a Gym',
                                  maxLines: 2,
                                  onTap: () {},
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          for (final tab in const [
                            'Equipment',
                            'Accessories',
                            'Cardio',
                          ])
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: PocketPill(
                                  label: tab,
                                  selected: tab == 'Equipment',
                                  onTap: () {},
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Positioned.fill(
            child: ColoredBox(color: AppColors.navy.withValues(alpha: 0.45)),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              decoration: const BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: CanvasSheetBody(
                title: 'Exercises updated',
                children: [
                  Text(
                    () {
                      final extra = GoRouterState.of(context).extra;
                      final n = extra is int ? extra : 0;
                      return '$n exercises changed. Removed equipment changed only the exercises that needed it. Everything else in your plan stays the same.';
                    }(),
                    style: const TextStyle(
                      color: AppColors.muted,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.canvasGrey,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'Open Workout to see the live exercises on your active plan.',
                      style: TextStyle(color: AppColors.navy, height: 1.35),
                    ),
                  ),
                  const SizedBox(height: 12),
                  PocketPrimaryButton(
                    label: 'OK',
                    onPressed: () => context.go('/app/plan-setup'),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    "Same muscle, your level, not in this or your last plan. These changes don't count as swaps. If an exercise can't be replaced, Pocket asks to build a new plan instead.",
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
