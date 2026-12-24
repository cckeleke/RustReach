import 'package:flutter/material.dart';

import 'stage1_home_style.dart';
export 'package:stage1_settings_ui/stage1_settings_ui.dart' show Stage1SettingsCard, Stage1AppearanceGroup;

class Stage1SettingsItem extends StatelessWidget {
  const Stage1SettingsItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
  });

  final IconData icon;
  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = selected
        ? theme.colorScheme.primary
        : theme.textTheme.bodyMedium?.color;
    return AnimatedContainer(
      duration: MediaQuery.of(context).disableAnimations
          ? Duration.zero
          : Stage1HomeStyle.interaction,
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: selected ? theme.colorScheme.primary.withOpacity(.10) : null,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Tooltip(
              message: label,
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: color)),
            ),
          ),
        ],
      ),
    );
  }
}

class Stage1AccountAction extends StatelessWidget {
  const Stage1AccountAction(
      {super.key,
      required this.loggedIn,
      required this.label,
      required this.onPressed});

  final bool loggedIn;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 3, 0, 3),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: ElevatedButton.icon(
            onPressed: onPressed,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(104, 36),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              visualDensity: VisualDensity.standard,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: Icon(loggedIn ? Icons.logout_rounded : Icons.login_rounded,
                size: 17),
            label: Text(label,
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ),
      );
}
