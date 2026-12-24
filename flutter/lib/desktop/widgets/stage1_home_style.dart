import 'package:flutter/material.dart';
import 'package:stage1_settings_ui/stage1_settings_ui.dart'
    show Stage1HomeStyle;

export 'package:stage1_settings_ui/stage1_settings_ui.dart'
    show Stage1HomeStyle;

export 'package:stage1_settings_ui/src/stage1_home_surface.dart';

class Stage1HomeTab extends StatelessWidget {
  const Stage1HomeTab({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    this.hovered = false,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool hovered;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = selected
        ? Stage1HomeStyle.accent(context)
        : theme.colorScheme.onSurfaceVariant;
    return AnimatedContainer(
      duration: MediaQuery.of(context).disableAnimations
          ? Duration.zero
          : Stage1HomeStyle.interaction,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: selected
            ? color.withOpacity(.12)
            : (hovered ? theme.hoverColor : null),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: color),
          if (selected) ...[
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 110),
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: color)),
            ),
          ],
        ],
      ),
    );
  }
}
