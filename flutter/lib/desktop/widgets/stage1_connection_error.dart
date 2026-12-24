import 'package:flutter/material.dart';

/// Ordinary Windows connection-error content; actions remain in msgBox.
class Stage1ConnectionErrorContent extends StatelessWidget {
  const Stage1ConnectionErrorContent({
    super.key,
    required this.title,
    required this.message,
  });

  final String title;
  final Widget message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 500),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.error_outline_rounded,
                color: theme.colorScheme.error, size: 30),
            const SizedBox(width: 12),
            Expanded(
              child: Text(title,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600)),
            ),
          ]),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withOpacity(.45),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: theme.dividerColor.withOpacity(.5)),
            ),
            child: DefaultTextStyle(
              style: theme.textTheme.bodyMedium!,
              child: SelectionArea(child: message),
            ),
          ),
        ],
      ),
    );
  }
}
