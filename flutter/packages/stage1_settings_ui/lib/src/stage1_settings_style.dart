import 'package:flutter/material.dart';

import 'stage1_home_style.dart';
import 'stage1_settings_panel.dart';

class Stage1SettingsCard extends StatelessWidget {
  const Stage1SettingsCard({
    super.key,
    required this.title,
    required this.children,
    this.titleSuffix,
    this.continuousCorners = false,
  });

  final bool continuousCorners;
  final String title;
  final List<Widget> children;
  final List<Widget>? titleSuffix;

  @override
  Widget build(BuildContext context) {
    if (Stage1SettingsPanel.contains(context)) {
      final theme = Theme.of(context);
      return Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                child: Text(title,
                    style: TextStyle(
                        color: theme.colorScheme.onSurface,
                        fontSize: 17,
                        fontWeight: FontWeight.w600)),
              ),
              ...?titleSuffix,
            ]),
            const SizedBox(height: 12),
            Material(
              color: Stage1HomeStyle.surface(context),
              clipBehavior: continuousCorners ? Clip.antiAlias : Clip.none,
              shape: continuousCorners
                  ? ContinuousRectangleBorder(
                      borderRadius: BorderRadius.circular(26),
                      side: BorderSide(color: theme.dividerColor),
                    )
                  : RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                      side: BorderSide(color: theme.dividerColor),
                    ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(2, 10, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final child in children)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: child,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }
    return _standalone(context);
  }

  Widget _standalone(BuildContext context) => Row(
        children: [
          Flexible(
            child: SizedBox(
              width: 540,
              child: Padding(
                padding: const EdgeInsets.only(left: 15, top: 15),
                child: Card(
                  elevation: 0,
                  color: Stage1HomeStyle.surface(context),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(Stage1HomeStyle.radius),
                    side: BorderSide(
                        color: Theme.of(context).dividerColor.withOpacity(.12)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(
                              left: 15, top: 10, bottom: 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(title,
                                    textAlign: TextAlign.start,
                                    style: const TextStyle(fontSize: 20)),
                              ),
                              ...?titleSuffix,
                            ],
                          ),
                        ),
                        ...children.map((child) => Padding(
                            padding: const EdgeInsets.only(top: 4, right: 15),
                            child: child)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
}

class Stage1AppearanceGroup extends StatelessWidget {
  const Stage1AppearanceGroup({
    super.key,
    required this.title,
    required this.themeLabel,
    required this.languageLabel,
    required this.themeControl,
    required this.languageControl,
  });

  final String title;
  final String themeLabel;
  final String languageLabel;
  final Widget themeControl;
  final Widget languageControl;

  @override
  Widget build(BuildContext context) => Stage1SettingsCard(
        title: title,
        continuousCorners: true,
        children: [
          Stage1SettingRow(label: themeLabel, control: themeControl),
          const Divider(height: 24, indent: 16),
          Stage1SettingRow(label: languageLabel, control: languageControl),
        ],
      );
}
