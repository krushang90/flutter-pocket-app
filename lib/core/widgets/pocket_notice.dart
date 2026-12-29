import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

OverlayEntry? _activeNotice;

/// Drops a branded notice from the top of the screen.
void showPocketNotice(
  BuildContext context,
  String message, {
  bool error = false,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null || message.trim().isEmpty) return;

  _activeNotice?.remove();
  _activeNotice = null;

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) {
      return _PocketNoticeBanner(
        message: message,
        error: error,
        onDismissed: () {
          if (_activeNotice == entry) _activeNotice = null;
          entry.remove();
        },
      );
    },
  );
  _activeNotice = entry;
  overlay.insert(entry);
}

class _PocketNoticeBanner extends StatefulWidget {
  const _PocketNoticeBanner({
    required this.message,
    required this.onDismissed,
    this.error = false,
  });

  final String message;
  final VoidCallback onDismissed;
  final bool error;

  @override
  State<_PocketNoticeBanner> createState() => _PocketNoticeBannerState();
}

class _PocketNoticeBannerState extends State<_PocketNoticeBanner>
    with SingleTickerProviderStateMixin {
  static const _hold = Duration(milliseconds: 3400);

  late final AnimationController _motion;
  late final Animation<Offset> _slide;
  late final Animation<double> _fade;
  late final Animation<double> _scale;
  Timer? _timer;
  var _closing = false;

  @override
  void initState() {
    super.initState();
    _motion = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
      reverseDuration: const Duration(milliseconds: 260),
    );
    final curve = CurvedAnimation(
      parent: _motion,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, -0.42),
      end: Offset.zero,
    ).animate(curve);
    _fade = curve;
    _scale = Tween<double>(begin: 0.94, end: 1).animate(
      CurvedAnimation(parent: _motion, curve: Curves.easeOutBack),
    );
    HapticFeedback.lightImpact();
    _motion.forward();
    _timer = Timer(_hold, _dismiss);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _motion.dispose();
    super.dispose();
  }

  Future<void> _dismiss() async {
    if (_closing) return;
    _closing = true;
    _timer?.cancel();
    if (mounted) await _motion.reverse();
    widget.onDismissed();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Positioned(
      top: top + 10,
      left: 16,
      right: 16,
      child: SlideTransition(
        position: _slide,
        child: FadeTransition(
          opacity: _fade,
          child: ScaleTransition(
            scale: _scale,
            child: GestureDetector(
              onTap: _dismiss,
              onVerticalDragEnd: (details) {
                if ((details.primaryVelocity ?? 0) < -180) _dismiss();
              },
              child: Material(
                color: AppColors.transparent,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: widget.error
                          ? const Color(0xFFFECACA)
                          : const Color(0xFFFFE0D2),
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x1A212943),
                        blurRadius: 24,
                        offset: Offset(0, 10),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: widget.error
                                      ? const Color(0xFFFEE2E2)
                                      : AppColors.peach,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  widget.error
                                      ? Icons.error_outline
                                      : Icons.info_outline,
                                  color: widget.error
                                      ? AppColors.danger
                                      : AppColors.orange,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    widget.message,
                                    style: const TextStyle(
                                      color: AppColors.navy,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      height: 1.3,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        TweenAnimationBuilder<double>(
                          tween: Tween(begin: 1, end: 0),
                          duration: _hold,
                          curve: Curves.linear,
                          builder: (context, value, child) {
                            return Align(
                              alignment: Alignment.centerLeft,
                              child: FractionallySizedBox(
                                widthFactor: value.clamp(0, 1),
                                child: child,
                              ),
                            );
                          },
                          child: ColoredBox(
                            color: widget.error
                                ? AppColors.danger
                                : AppColors.orange,
                            child: const SizedBox(height: 3, width: double.infinity),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
