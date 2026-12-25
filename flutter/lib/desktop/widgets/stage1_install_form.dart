import 'package:flutter/material.dart';
import 'package:stage1_settings_ui/src/stage1_dialog_style.dart';
import 'package:stage1_settings_ui/stage1_settings_ui.dart';

class Stage1InstallForm extends StatelessWidget {
  const Stage1InstallForm({
    super.key,
    required this.translate,
    required this.path,
    required this.warning,
    required this.options,
    required this.busy,
    required this.onChoosePath,
    required this.onLicense,
    required this.onInstall,
    required this.onCancel,
    required this.onPortable,
    this.updating = false,
  });

  final String Function(String) translate;
  final String path;
  final Widget warning;
  final List<Widget> options;
  final bool busy, updating;
  final VoidCallback? onChoosePath, onInstall, onCancel;
  final VoidCallback onLicense;
  // A null callback keeps the action visible but disabled.
  final VoidCallback? onPortable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = '${translate(updating ? 'Update' : 'Install')} RustReach';
    return ColoredBox(
      color: Stage1HomeStyle.canvas(context),
      child: Stage1DialogStyle(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(heading,
                      style: theme.textTheme.headlineMedium),
                  const SizedBox(height: 12),
                  Text(translate('Installation Path'),
                      style: theme.textTheme.titleSmall),
                  const SizedBox(height: 6),
                  DecoratedBox(
                    decoration: Stage1HomeStyle.panel(context),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: SelectableText(path),
                    ),
                  ),
                  warning,
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton(
                      onPressed: onChoosePath,
                      child: Text(translate('Change Path')),
                    ),
                  ),
                  ...options,
                  const SizedBox(height: 8),
                  Text(translate('agreement_tip')),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: onLicense,
                      child: Text(translate('End-user license agreement')),
                    ),
                  ),
                  if (busy) const LinearProgressIndicator(),
                  const SizedBox(height: 10),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                          onPressed: onCancel,
                          child: Text(translate('Cancel'))),
                      OutlinedButton(
                          onPressed: onPortable,
                          child: Text(translate('Run without install'))),
                      ElevatedButton(
                          onPressed: onInstall,
                          child: Text(updating
                              ? heading
                              : translate('Accept and Install'))),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
