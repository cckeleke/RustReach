import 'package:flutter/material.dart';
import '../../consts.dart';

class QualityChoices extends StatelessWidget {
  const QualityChoices(
      {super.key,
      required this.selected,
      required this.labels,
      required this.onSelected,
      required this.chinese});
  final String selected;
  final Map<String, Widget> labels;
  final ValueChanged<String> onSelected;
  final bool chinese;
  static const names = {
    kRemoteImageQualityLow: '流畅',
    kRemoteImageQualityBalanced: '均衡',
    kRemoteImageQualityBest: '高清',
    kRemoteImageQualityCustom: '自定义',
  };

  @override
  Widget build(BuildContext context) => SizedBox(
      width: 440,
      child: LayoutBuilder(builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final width = constraints.maxWidth;
        final columns = chinese && width >= 288 * scale
            ? 4
            : width >= (chinese ? 144 : 248) * scale
                ? 2
                : 1;
        final colors = Theme.of(context).colorScheme;
        return Wrap(spacing: 6, runSpacing: 6, children: [
          for (final key in names.keys)
            if (labels.containsKey(key))
              SizedBox(
                  width: (width + 6) / columns - 6,
                  child: Semantics(
                      selected: selected == key,
                      child: TextButton(
                          style: TextButton.styleFrom(
                              minimumSize: const Size(0, 48),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 8),
                              backgroundColor: selected == key
                                  ? colors.primary
                                  : colors.surfaceContainerHighest,
                              foregroundColor: selected == key
                                  ? colors.onPrimary
                                  : colors.onSurface,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10))),
                          onPressed: () => onSelected(key),
                          child: chinese ? Text(names[key]!) : labels[key]!))),
        ]);
      }));
}
