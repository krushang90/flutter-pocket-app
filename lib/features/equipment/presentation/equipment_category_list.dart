import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_network_image.dart';
import '../data/equipment_image_resolve.dart';
import '../data/home_equipment_catalog.dart';

/// Expandable category sections + list rows with local/network thumbs.
class EquipmentCategoryList extends StatelessWidget {
  const EquipmentCategoryList({
    super.key,
    required this.sections,
    required this.selectedIds,
    required this.onToggle,
    this.isLocked,
    this.lockedLabel,
    this.initiallyExpanded = true,
  });

  final List<EquipmentCategorySection> sections;
  final Set<String> selectedIds;
  final void Function(String id) onToggle;
  final bool Function(String id)? isLocked;
  final String Function(String id)? lockedLabel;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final section in sections)
          if (section.items.isNotEmpty) ...[
            _CategoryBlock(
              section: section,
              selectedIds: selectedIds,
              onToggle: onToggle,
              isLocked: isLocked,
              lockedLabel: lockedLabel,
              initiallyExpanded: initiallyExpanded,
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

class EquipmentCategorySection {
  const EquipmentCategorySection({
    required this.title,
    required this.items,
  });

  final String title;
  final List<CatalogItem> items;
}

class _CategoryBlock extends StatefulWidget {
  const _CategoryBlock({
    required this.section,
    required this.selectedIds,
    required this.onToggle,
    this.isLocked,
    this.lockedLabel,
    this.initiallyExpanded = true,
  });

  final EquipmentCategorySection section;
  final Set<String> selectedIds;
  final void Function(String id) onToggle;
  final bool Function(String id)? isLocked;
  final String Function(String id)? lockedLabel;
  final bool initiallyExpanded;

  @override
  State<_CategoryBlock> createState() => _CategoryBlockState();
}

class _CategoryBlockState extends State<_CategoryBlock> {
  late var _open = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final selectedCount = widget.section.items
        .where((i) => widget.selectedIds.contains(i.id))
        .length;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${widget.section.title} ($selectedCount of ${widget.section.items.length})',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                  Icon(
                    _open ? Icons.expand_less : Icons.expand_more,
                    color: AppColors.muted,
                  ),
                ],
              ),
            ),
          ),
          if (_open) ...[
            const Divider(height: 1, color: AppColors.border),
            for (var i = 0; i < widget.section.items.length; i++) ...[
              if (i > 0) const Divider(height: 1, color: AppColors.border),
              EquipmentListTile(
                item: widget.section.items[i],
                selected:
                    widget.selectedIds.contains(widget.section.items[i].id),
                locked:
                    widget.isLocked?.call(widget.section.items[i].id) ?? false,
                lockedLabel:
                    widget.lockedLabel?.call(widget.section.items[i].id),
                onTap: () => widget.onToggle(widget.section.items[i].id),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class EquipmentListTile extends StatelessWidget {
  const EquipmentListTile({
    super.key,
    required this.item,
    required this.selected,
    required this.onTap,
    this.locked = false,
    this.lockedLabel,
    this.onImageTap,
  });

  final CatalogItem item;
  final bool selected;
  final VoidCallback onTap;
  final bool locked;
  final String? lockedLabel;
  final VoidCallback? onImageTap;

  @override
  Widget build(BuildContext context) {
    final resolved = resolveEquipmentImage(item);
    final thumb = _EquipmentThumb(networkUrl: resolved.networkUrl);
    return InkWell(
      onTap: locked ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: selected ? AppColors.orange : AppColors.transparent,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: selected ? AppColors.orange : AppColors.border,
                ),
              ),
              child: selected
                  ? const Icon(Icons.check, size: 14, color: AppColors.onOrange)
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    style: TextStyle(
                      color: selected ? AppColors.orangeDeep : AppColors.navy,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (locked && (lockedLabel ?? '').isNotEmpty)
                    Text(
                      lockedLabel!,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            if (onImageTap == null)
              thumb
            else
              GestureDetector(
                onTap: onImageTap,
                child: thumb,
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> showEquipmentImagePopup(
  BuildContext context,
  CatalogItem item,
) {
  final resolved = resolveEquipmentImage(item);
  final url = resolved.networkUrl;
  return showDialog<void>(
    context: context,
    builder: (ctx) {
      return Dialog(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close, color: AppColors.navy),
                ),
              ),
              SizedBox(
                width: 220,
                height: 220,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: ColoredBox(
                    color: AppColors.canvasGrey,
                    child: url != null && url.isNotEmpty
                        ? PocketNetworkImage(
                            url: url,
                            size: 220,
                            placeholder: const Center(
                              child: Icon(
                                Icons.fitness_center,
                                color: AppColors.muted,
                                size: 48,
                              ),
                            ),
                          )
                        : const Center(
                            child: Icon(
                              Icons.fitness_center,
                              color: AppColors.muted,
                              size: 48,
                            ),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  item.name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.navy,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Fixed 64×64 thumb from Nest `image_url`.
class _EquipmentThumb extends StatelessWidget {
  const _EquipmentThumb({this.networkUrl});

  final String? networkUrl;

  static const double _size = 64;

  @override
  Widget build(BuildContext context) {
    final url = networkUrl?.trim();
    return SizedBox(
      width: _size,
      height: _size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.hardEdge,
        child: ColoredBox(
          color: AppColors.canvasGrey,
          child: url != null &&
                  url.isNotEmpty &&
                  !isPlaceholderExerciseImageUrl(url)
              ? PocketNetworkImage(
                  url: url,
                  size: _size,
                  placeholder: _icon(),
                )
              : _icon(),
        ),
      ),
    );
  }

  Widget _icon() {
    return const Center(
      child: Icon(Icons.fitness_center, color: AppColors.muted, size: 24),
    );
  }
}

/// Cardio list row — same thumb pattern for signup cardio step.
class CardioEquipmentTile extends StatelessWidget {
  const CardioEquipmentTile({
    super.key,
    required this.id,
    required this.label,
    required this.selected,
    required this.onTap,
    this.imageUrl,
  });

  final String id;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final net = imageUrl?.trim();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: selected ? AppColors.peach : AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? AppColors.orange : AppColors.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: selected ? AppColors.orange : AppColors.transparent,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: selected ? AppColors.orange : AppColors.border,
                    ),
                  ),
                  child: selected
                      ? const Icon(
                          Icons.check,
                          size: 14,
                          color: AppColors.onOrange,
                        )
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: selected ? AppColors.orangeDeep : AppColors.navy,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                _EquipmentThumb(networkUrl: net),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
