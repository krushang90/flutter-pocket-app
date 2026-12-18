import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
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
  });

  final CatalogItem item;
  final bool selected;
  final VoidCallback onTap;
  final bool locked;
  final String? lockedLabel;

  @override
  Widget build(BuildContext context) {
    final resolved = resolveEquipmentImage(item);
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
            _EquipmentThumb(
              networkUrl: resolved.networkUrl,
              assetPath: resolved.assetPath,
            ),
          ],
        ),
      ),
    );
  }
}

/// Fixed 64×64 thumb: local asset first, then Nest URL, then icon.
class _EquipmentThumb extends StatelessWidget {
  const _EquipmentThumb({
    this.networkUrl,
    this.assetPath,
  });

  final String? networkUrl;
  final String? assetPath;

  static const double _size = 64;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _size,
      height: _size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.hardEdge,
        child: ColoredBox(
          color: AppColors.canvasGrey,
          child: _primaryImage(),
        ),
      ),
    );
  }

  Widget _primaryImage() {
    final path = assetPath?.trim();
    if (path != null && path.isNotEmpty) {
      return Image.asset(
        path,
        width: _size,
        height: _size,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        errorBuilder: (context, error, stackTrace) => _networkOrIcon(),
      );
    }
    return _networkOrIcon();
  }

  Widget _networkOrIcon() {
    final url = networkUrl?.trim();
    if (url != null && url.isNotEmpty) {
      return Image.network(
        url,
        width: _size,
        height: _size,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        errorBuilder: (context, error, stackTrace) => _icon(),
      );
    }
    return _icon();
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
    final asset = cardioAssetForId(id, imageUrl: imageUrl, name: label);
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
                _EquipmentThumb(networkUrl: net, assetPath: asset),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
