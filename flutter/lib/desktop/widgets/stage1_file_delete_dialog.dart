import 'package:flutter/material.dart';

class Stage1FileDeleteContent extends StatelessWidget {
  const Stage1FileDeleteContent({
    super.key,
    required this.path,
    required this.warningText,
    required this.applyToAllText,
    required this.applyToAll,
    required this.onApplyToAll,
    required this.showApplyToAll,
  });

  final String path;
  final String warningText;
  final String applyToAllText;
  final bool applyToAll;
  final ValueChanged<bool> onApplyToAll;
  final bool showApplyToAll;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SelectableText(path, maxLines: 4, style: const TextStyle(fontSize: 14)),
          const SizedBox(height: 16),
          Text(warningText,
              style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
          if (showApplyToAll)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(applyToAllText),
              value: applyToAll,
              onChanged: (value) {
                if (value != null) onApplyToAll(value);
              },
            ),
        ],
      );
}
