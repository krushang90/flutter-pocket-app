import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_network_image.dart';
import '../data/equipment_image_resolve.dart';
import '../data/home_equipment_catalog.dart';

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
