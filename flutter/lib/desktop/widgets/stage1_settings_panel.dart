import 'package:flutter/material.dart';

export 'package:stage1_settings_ui/stage1_settings_ui.dart'
    show Stage1SettingsPanel, Stage1SettingsCategories, Stage1SettingRow,
        Stage1SettingChoice;

class Stage1SettingSwitch extends StatelessWidget {
  const Stage1SettingSwitch(
      {super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    // M2 paints the thumb outside its track. Keep native dragging and semantics
    // but use the inset M3 thumb, with the same diameter in both positions.
    final theme = Theme.of(context);
    return Theme(
      data: ThemeData(
        useMaterial3: true,
        colorScheme: theme.colorScheme,
        switchTheme: theme.switchTheme,
        platform: theme.platform,
      ),
      child: Align(
        widthFactor: .70,
        heightFactor: 1,
        child: Transform.scale(
          scale: .70,
          child: Switch(
            value: value,
            onChanged: onChanged,
            thumbIcon: const WidgetStatePropertyAll(Icon(null)),
            trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
          ),
        ),
      ),
    );
  }
}

class Stage1SettingSwitchTile extends StatelessWidget {
  const Stage1SettingSwitchTile(
      {super.key,
      required this.label,
      required this.value,
      required this.onChanged,
      this.leading, this.labelSuffix});
  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget? leading, labelSuffix;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: ListTile(
          contentPadding: const EdgeInsets.only(left: 16),
          leading: leading,
          title: Row(children: [
            Flexible(child: Text(label,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600))),
            if (labelSuffix != null) ...[const SizedBox(width: 5), labelSuffix!],
          ]),
          enabled: onChanged != null,
          onTap: onChanged == null ? null : () => onChanged!(!value),
          trailing: ExcludeFocus(
            child: Stage1SettingSwitch(value: value, onChanged: onChanged),
          ),
        ),
      );
}

class Stage1PluginsPlaceholder extends StatelessWidget {
  const Stage1PluginsPlaceholder({super.key, required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.extension_outlined,
                size: 36, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
          ]),
        ),
      );
}
