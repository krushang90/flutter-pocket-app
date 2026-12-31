import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_exception_mapper.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../catalog/data/catalog_providers.dart';
import '../../equipment/data/home_equipment_catalog.dart';
import '../../equipment/presentation/equipment_group_card.dart';
import '../domain/signup_draft.dart';
import 'signup_controller.dart';

bool _isGym(SignupDraft draft) => draft.trainPlace == 'gym';

bool _isLocked(SignupDraft draft, CatalogItem item) =>
    _isGym(draft) && item.gymFixed;

bool _isPicked(SignupDraft draft, CatalogItem item) =>
    _isLocked(draft, item) || draft.equipmentIds.contains(item.id);

/// Items ticked on the signup equipment step, with gym-locked ones.
int equipmentPickedCount(SignupDraft draft) => signupEquipmentGroups()
    .expand((group) => group.items)
    .where((item) => _isPicked(draft, item))
    .length;

class EquipmentStepHeader extends StatelessWidget {
  const EquipmentStepHeader({
    super.key,
    required this.draft,
    required this.step,
    required this.onBack,
  });

  final SignupDraft draft;
  final int step;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        PocketNavHeader(
          title: 'My Equipment',
          subtitle:
              'Step $step of 15 · ${_isGym(draft) ? 'Gym' : 'Home'} setup',
          onBack: onBack,
          trailing: PocketCountPill('${equipmentPickedCount(draft)} added'),
        ),
        const SizedBox(height: 4),
        PocketStepBar(step: step),
      ],
    );
  }
}

class EquipmentStepBody extends ConsumerWidget {
  const EquipmentStepBody({super.key, required this.draft});

  final SignupDraft draft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(equipmentCatalogProvider);
    if (EquipmentCatalogRegistry.usesLiveCatalog &&
        catalog.isLoading &&
        equipmentCatalogForUi.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (equipmentCatalogForUi.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            connectApiUrlMessage,
            style: TextStyle(color: AppColors.muted, height: 1.4),
          ),
          if (EquipmentCatalogRegistry.usesLiveCatalog) ...[
            const SizedBox(height: 12),
            Text(
              catalog.hasError
                  ? memberFacingError(catalog.error)
                  : 'No equipment yet. Try again.',
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ],
        ],
      );
    }

    final gym = _isGym(draft);
    final groups = signupEquipmentGroups();
    final total = groups.fold<int>(0, (sum, group) => sum + group.items.length);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Hero(gym: gym, picked: equipmentPickedCount(draft), total: total),
        const SizedBox(height: 18),
        PocketSectionLabel('ALL EQUIPMENT', note: '$total items'),
        for (final group in groups)
          EquipmentGroupCard(
            key: ValueKey('equipment-${group.id}'),
            group: group,
            isPicked: (item) => _isPicked(draft, item),
            isLocked: (item) => _isLocked(draft, item),
            usualIds: gym ? _gymUsualIds(group) : homeUsualIds(group),
            // Long groups start closed: machines at a gym, and groups without
            // usual home items at home.
            initiallyOpen: gym
                ? !canvasMachineCategoryIds.contains(group.id)
                : group.items.any((item) => item.homeList),
            onToggle: (id) => ref
                .read(signupControllerProvider.notifier)
                .toggleId((d) => d.equipmentIds, id),
          ),
      ],
    );
  }
}

/// Items shown first at a gym; the rest sit behind "+ N more".
List<String> _gymUsualIds(CatalogCategory group) => switch (group.id) {
      'benches_bars_rack' => canvasGymBenchIds,
      'cables' => canvasGymCableIds,
      'accessories' => [
          for (final item in group.items)
            if (item.atGym) item.id,
        ],
      _ => const [],
    };

class _Hero extends StatelessWidget {
  const _Hero({required this.gym, required this.picked, required this.total});

  final bool gym;
  final int picked;
  final int total;

  @override
  Widget build(BuildContext context) {
    return PocketHeroCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PocketHeroPill(
                  label: gym ? 'GYM EQUIPMENT' : 'HOME EQUIPMENT',
                ),
                const SizedBox(height: 10),
                Text(
                  gym ? 'Check your equipment' : 'Tick your equipment',
                  style: const TextStyle(
                    color: AppColors.onNavy,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  gym
                      ? 'Usual gym equipment is already ticked. Untick anything you will not use.'
                      : 'Pick the equipment you own at home to customize workouts.',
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
                    value: total == 0 ? 0 : picked / total,
                    strokeWidth: 5,
                    strokeCap: StrokeCap.round,
                    backgroundColor: const Color(0x33FFFFFF),
                    color: AppColors.orange,
                  ),
                ),
                SizedBox(
                  width: 42,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      children: [
                        Text(
                          '$picked/$total',
                          style: const TextStyle(
                            color: AppColors.onNavy,
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            height: 1.1,
                          ),
                        ),
                        const Text(
                          'PICKED',
                          style: TextStyle(
                            color: AppColors.orangeLight,
                            fontWeight: FontWeight.w800,
                            fontSize: 9,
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
    );
  }
}

class EquipmentStepFooter extends ConsumerWidget {
  const EquipmentStepFooter({
    super.key,
    required this.draft,
    required this.busy,
    required this.onNext,
  });

  final SignupDraft draft;
  final bool busy;
  final Future<void> Function() onNext;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final picked = equipmentPickedCount(draft);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      decoration: const BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: 'Selected: ',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                    children: [
                      TextSpan(
                        text:
                            '$picked equipment ${picked == 1 ? 'item' : 'items'}',
                        style: const TextStyle(
                          color: AppColors.navy,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: () =>
                    ref.read(signupControllerProvider.notifier).clearEquipment(),
                child: const Text(
                  'Clear all',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          PocketGradientButton(
            onPressed: onNext,
            busy: busy,
            height: 52,
            child: const Row(
              children: [
                Expanded(child: Text('Next')),
                Icon(Icons.arrow_forward, size: 20),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
