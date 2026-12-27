import 'package:flutter/material.dart';

import '../user-profile/profile_section_card.dart';

/// Small tonal pill used to show a status or a count (e.g. "12 Present").
///
/// The [color] is the accent; the background is a soft tint of it so the chip
/// reads well on both light and dark surfaces.
class StatChip extends StatelessWidget {
  final String label;
  final Color color;

  /// Optional leading icon.
  final IconData? icon;

  /// Optional spoken label; defaults to [label].
  final String? semanticLabel;

  /// Compact variant for dense rows (e.g. sticky date headers).
  final bool dense;

  const StatChip({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.semanticLabel,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hPad = dense ? 8.0 : 12.0;
    final vPad = dense ? 3.0 : 6.0;
    final fontSize = dense ? 11.0 : 13.0;

    return Semantics(
      label: semanticLabel ?? label,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withValues(alpha: isDark ? 0.22 : 0.12),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: color.withValues(alpha: isDark ? 0.35 : 0.20),
          ),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: fontSize + 2, color: color),
                SizedBox(width: dense ? 3 : 5),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ProfileUi.caption(context).copyWith(
                    color: color,
                    fontSize: fontSize,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
