import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_network_image.dart';
import '../data/equipment_image_resolve.dart';
import '../data/home_equipment_catalog.dart';

const _headerFill = Color(0xFFFAFBFC);
const _green = Color(0xFF16A34A);
const _greenSoft = Color(0xFFECFDF3);
const _greenLine = Color(0xFFBBF7D0);

/// One equipment group that opens and closes. Used by the signup equipment
/// step and Plan Setup > My Equipment.
class EquipmentGroupCard extends StatefulWidget {
  const EquipmentGroupCard({
    super.key,
    required this.group,
    required this.isPicked,
    required this.isLocked,
    required this.initiallyOpen,
    required this.onToggle,
    this.usualIds = const [],
    this.onSelectAll,
    this.onUnselectAll,
    this.onImageTap,
  });

  final CatalogCategory group;
  final bool Function(CatalogItem item) isPicked;
  final bool Function(CatalogItem item) isLocked;
  final bool initiallyOpen;
  final ValueChanged<String> onToggle;

  /// Shown first; the rest sit behind "+ N more".
  final List<String> usualIds;
  final VoidCallback? onSelectAll;
  final VoidCallback? onUnselectAll;
  final ValueChanged<CatalogItem>? onImageTap;

  @override
  State<EquipmentGroupCard> createState() => _EquipmentGroupCardState();
}

class _EquipmentGroupCardState extends State<EquipmentGroupCard> {
  late var _open = widget.initiallyOpen;
  // Never hide a ticked item behind "+ N more, unticked".
  late var _showAll = _others.length == widget.group.items.length ||
      _others.any(widget.isPicked);

  List<CatalogItem> get _others => [
        for (final item in widget.group.items)
          if (!widget.usualIds.contains(item.id)) item,
      ];

  @override
  Widget build(BuildContext context) {
    final items = widget.group.items;
    final others = _others;
    final visible = [
      for (final id in widget.usualIds)
        for (final item in items)
          if (item.id == id) item,
      if (_showAll) ...others,
    ];
    final selectAll = widget.onSelectAll;
    final unselectAll = widget.onUnselectAll;
    const line = Divider(height: 1, thickness: 1, color: AppColors.cardLine);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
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
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              color: _headerFill,
              child: InkWell(
                onTap: () => setState(() => _open = !_open),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              widget.group.label,
                              style: const TextStyle(
                                color: AppColors.navy,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                                letterSpacing: 0.3,
                              ),
                            ),
                            _CountPill(
                              picked: items.where(widget.isPicked).length,
                              total: items.length,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Icon(
                          _open
                              ? Icons.keyboard_arrow_up
                              : Icons.keyboard_arrow_down,
                          size: 18,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_open) ...[
              if (selectAll != null && unselectAll != null) ...[
                line,
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: _GroupButton(
                          label: 'Select all',
                          accent: true,
                          onTap: selectAll,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _GroupButton(
                          label: 'Unselect all',
                          onTap: unselectAll,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              for (final item in visible) ...[
                line,
                _ItemRow(
                  item: item,
                  selected: widget.isPicked(item),
                  locked: widget.isLocked(item),
                  onTap: () => widget.onToggle(item.id),
                  onImageTap: widget.onImageTap,
                ),
              ],
              if (!_showAll && others.isNotEmpty) ...[
                line,
                TextButton(
                  onPressed: () => setState(() => _showAll = true),
                  child: Text(
                    '+ ${others.length} more, unticked ›',
                    style: const TextStyle(
                      color: AppColors.orange,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _GroupButton extends StatelessWidget {
  const _GroupButton({
    required this.label,
    required this.onTap,
    this.accent = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: accent ? AppColors.peachSoft : _headerFill,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: accent ? AppColors.orangeLight : AppColors.border,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: accent ? AppColors.orangeDeep : AppColors.navy,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}

class _CountPill extends StatelessWidget {
  const _CountPill({required this.picked, required this.total});

  final int picked;
  final int total;

  @override
  Widget build(BuildContext context) {
    final (color, fill, line) = picked == 0
        ? (AppColors.muted, AppColors.chipGrey, AppColors.border)
        : picked == total
            ? (_green, _greenSoft, _greenLine)
            : (AppColors.orangeDeep, AppColors.peach, AppColors.ringTrack);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: line),
      ),
      child: Text(
        '$picked of $total',
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w800,
          fontSize: 11,
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.item,
    required this.selected,
    required this.locked,
    required this.onTap,
    required this.onImageTap,
  });

  final CatalogItem item;
  final bool selected;
  final bool locked;
  final VoidCallback onTap;
  final ValueChanged<CatalogItem>? onImageTap;

  @override
  Widget build(BuildContext context) {
    const placeholder = Icon(
      Icons.fitness_center,
      color: AppColors.muted,
      size: 22,
    );
    final url = resolveEquipmentImage(item).networkUrl?.trim() ?? '';
    final imageTap = onImageTap;
    final photo = Container(
      width: 66,
      height: 50,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected ? AppColors.ringTrack : AppColors.border,
        ),
      ),
      child: url.isEmpty || isPlaceholderExerciseImageUrl(url)
          ? placeholder
          : PocketNetworkImage(url: url, size: 44, placeholder: placeholder),
    );
    return Semantics(
      checked: selected,
      child: Material(
        color: selected ? AppColors.peachSoft : AppColors.card,
        child: InkWell(
          onTap: locked ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(
              children: [
                PocketTick(value: selected),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: const TextStyle(
                          color: AppColors.navy,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      if (selected)
                        Text(
                          locked ? 'Locked at a gym' : 'Selected',
                          style: TextStyle(
                            color:
                                locked ? AppColors.muted : AppColors.orangeDeep,
                            fontWeight: FontWeight.w700,
                            fontSize: 11,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (imageTap == null)
                  photo
                else
                  GestureDetector(
                    key: ValueKey('photo-${item.id}'),
                    onTap: () => imageTap(item),
                    child: photo,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
