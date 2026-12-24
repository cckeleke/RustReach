import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

import 'color_theme_extension.dart';
import 'stage1_home_style.dart';

/// Only the main window embeds settings. Keep the local palette and layout
/// scoped to this panel, including settings built asynchronously by the pages.
class Stage1SettingsPanel extends StatelessWidget {
  const Stage1SettingsPanel({
    super.key,
    required this.title,
    required this.categories,
    required this.body,
  });

  final String title;
  final Widget categories;
  final Widget body;

  static bool contains(BuildContext context) =>
      context.findAncestorWidgetOfExactType<Stage1SettingsPanel>() != null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final accent = Stage1HomeStyle.accent(context);
    final surface = Stage1HomeStyle.surface(context);
    final line = dark ? const Color(0xff373e50) : const Color(0xffdfe5f3);
    final ink = dark ? const Color(0xffedf0fa) : const Color(0xff18233f);
    final onAccent = dark ? const Color(0xff151b35) : Colors.white;
    return Theme(
      data: theme.copyWith(
        primaryColor: accent,
        colorScheme: theme.colorScheme.copyWith(
          primary: accent,
          secondary: accent,
          onPrimary: onAccent,
          onSecondary: onAccent,
          surface: surface,
          onSurface: ink,
        ),
        hoverColor: accent.withOpacity(.07),
        switchTheme: theme.switchTheme.copyWith(
          thumbColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.disabled) ? null : Colors.white),
          trackColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.disabled)
                  ? null
                  : states.contains(WidgetState.selected)
                      ? accent
                      : const Color(0xff99a4b5)),
        ),
        canvasColor: surface,
        cardColor: surface,
        dividerColor: line,
        extensions: [
          for (final extension in theme.extensions.values)
            if (extension is ColorThemeExtension)
              extension.copyWith(border2: line)
            else
              extension,
        ],
        inputDecorationTheme: theme.inputDecorationTheme.copyWith(
          fillColor: surface,
          enabledBorder: OutlineInputBorder(
            borderSide: BorderSide(color: line),
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            elevation: 0,
            minimumSize: const Size(64, 35),
            visualDensity: VisualDensity.standard,
            backgroundColor: accent,
            foregroundColor: onAccent,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
          ),
        ),
      ),
      child: Material(
        color: Stage1HomeStyle.canvas(context),
        child: LayoutBuilder(builder: (context, box) {
          final compact = box.maxWidth < 660 || box.maxHeight < 600;
          final inset = box.maxWidth < 440 ? 12.0 : (compact ? 20.0 : 32.0);
          return Padding(
            padding: EdgeInsets.fromLTRB(inset, compact ? 12 : 27, inset, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: compact ? 22 : 26,
                          fontWeight: FontWeight.w700,
                          color: ink)),
                ),
                const SizedBox(height: 6),
                categories,
                Divider(height: 1, color: line),
                Expanded(child: body),
              ],
            ),
          );
        }),
      ),
    );
  }
}

/// Mirror the page's selection (including switch2page) without replacing its
/// PageController or rebuilding the settings pages on category changes.
class Stage1SettingsCategories extends StatefulWidget {
  const Stage1SettingsCategories({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  State<Stage1SettingsCategories> createState() => _CategoriesState();
}

class _CategoriesState extends State<Stage1SettingsCategories> {
  final _selectedKey = GlobalKey();

  void _revealSelection() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final item = _selectedKey.currentContext;
      if (item != null) Scrollable.ensureVisible(item);
    });
  }

  @override
  void initState() {
    super.initState();
    _revealSelection();
  }

  @override
  void didUpdateWidget(Stage1SettingsCategories oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected ||
        oldWidget.labels.length != widget.labels.length) {
      _revealSelection();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final behavior = ScrollConfiguration.of(context);
    const shape = ContinuousRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(16)),
    );
    return ScrollConfiguration(
      behavior: behavior.copyWith(dragDevices: {
        ...behavior.dragDevices,
        PointerDeviceKind.mouse,
      }),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: FocusTraversalGroup(
          child: Row(
            children: [
              for (var i = 0; i < widget.labels.length; i++)
                Padding(
                  key: ValueKey(i),
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Semantics(
                    selected: i == widget.selected,
                    child: TextButton(
                      onPressed: () => widget.onSelected(i),
                      clipBehavior: Clip.antiAlias,
                      style: ButtonStyle(
                        shape: const WidgetStatePropertyAll(shape),
                        minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
                        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                        visualDensity: VisualDensity.standard,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        foregroundColor: WidgetStatePropertyAll(
                          i == widget.selected
                              ? colors.primary
                              : colors.onSurface.withOpacity(.78),
                        ),
                        backgroundColor: WidgetStatePropertyAll(
                          i == widget.selected
                              ? colors.primary.withOpacity(.10)
                              : Colors.transparent,
                        ),
                        overlayColor: WidgetStateProperty.resolveWith((states) {
                          if (states.contains(WidgetState.pressed)) {
                            return colors.primary.withOpacity(.16);
                          }
                          if (states.contains(WidgetState.focused)) {
                            return colors.primary.withOpacity(.13);
                          }
                          return states.contains(WidgetState.hovered)
                              ? colors.primary.withOpacity(.07)
                              : Colors.transparent;
                        }),
                        side: WidgetStateProperty.resolveWith((states) =>
                            states.contains(WidgetState.focused)
                                ? BorderSide(color: colors.primary)
                                : BorderSide.none),
                        textStyle: WidgetStatePropertyAll(
                          theme.textTheme.bodyMedium?.copyWith(fontSize: 14),
                        ),
                      ),
                      child: Stack(
                        key: i == widget.selected ? _selectedKey : null,
                        alignment: Alignment.center,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 40),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Opacity(
                                    opacity: 0,
                                    child: RichText(
                                      maxLines: 1,
                                      textScaler:
                                          MediaQuery.textScalerOf(context),
                                      text: TextSpan(
                                          text: widget.labels[i],
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600)),
                                    ),
                                  ),
                                  Text(widget.labels[i],
                                      maxLines: 1,
                                      style: TextStyle(
                                          fontWeight: i == widget.selected
                                              ? FontWeight.w600
                                              : FontWeight.w400)),
                                ],
                              ),
                            ),
                          ),
                          if (i == widget.selected)
                            Positioned(
                              bottom: 0,
                              child: SizedBox(
                                width: 18,
                                height: 3,
                                child: DecoratedBox(
                                    decoration: BoxDecoration(
                                  color: colors.primary,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(3),
                                  ),
                                )),
                              ),
                            ),
                        ],
                      ),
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

class Stage1SettingRow extends StatelessWidget {
  const Stage1SettingRow(
      {super.key, required this.label, required this.control});
  final String label;
  final Widget control;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 16),
        child: LayoutBuilder(builder: (context, box) {
          final text = Text(label,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w600));
          if (box.maxWidth < 340 ||
              MediaQuery.textScalerOf(context).scale(14) > 19) {
            return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [text, const SizedBox(height: 8), control]);
          }
          return Row(children: [
            Expanded(child: text),
            const SizedBox(width: 16),
            ConstrainedBox(
                constraints: BoxConstraints(
                    maxWidth: (box.maxWidth * .55).clamp(160, 300)),
                child: control)
          ]);
        }),
      );
}

class Stage1SettingChoice extends StatefulWidget {
  const Stage1SettingChoice(
      {super.key,
      required this.keys,
      required this.values,
      required this.initialKey,
      required this.onChanged,
      this.keepParentOpenFor,
      this.menuController,
      this.enabled = true});
  final List<String> keys, values;
  final String initialKey;
  final ValueChanged<String> onChanged;
  final bool enabled;
  final String? keepParentOpenFor;
  final MenuController? menuController;

  @override
  State<Stage1SettingChoice> createState() => _ChoiceState();
}

class _ChoiceState extends State<Stage1SettingChoice> {
  final _focus = FocusNode();
  late String _key = widget.initialKey;
  late final _menu = MenuController();

  @override
  void didUpdateWidget(Stage1SettingChoice oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialKey != oldWidget.initialKey ||
        !widget.keys.contains(_key)) {
      _key = widget.initialKey;
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final enabled = widget.enabled && widget.keys.isNotEmpty;
    final index = widget.keys.indexOf(_key);
    final selected = index < 0 ? 0 : index;
    return LayoutBuilder(builder: (context, box) {
      final width = box.maxWidth;
      return MenuAnchor(
        controller:
            widget.keepParentOpenFor == null ? widget.menuController : _menu,
        childFocusNode: _focus,
        crossAxisUnconstrained: false,
        alignmentOffset: const Offset(0, 5),
        onOpen: () => setState(() {}),
        style: MenuStyle(
          alignment: AlignmentDirectional.bottomStart,
          minimumSize: WidgetStatePropertyAll(Size(width, 0)),
          maximumSize: WidgetStatePropertyAll(Size(width, 320)),
          visualDensity: VisualDensity.standard,
          padding: const WidgetStatePropertyAll(EdgeInsets.all(5)),
          backgroundColor: WidgetStatePropertyAll(theme.cardColor),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shadowColor: const WidgetStatePropertyAll(Colors.black38),
          elevation: const WidgetStatePropertyAll(6),
          shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
          side: WidgetStatePropertyAll(BorderSide(color: theme.dividerColor)),
        ),
        builder: (context, menu, child) => OutlinedButton(
          focusNode: _focus,
          style: OutlinedButton.styleFrom(
            foregroundColor: colors.onSurface,
            backgroundColor: theme.cardColor,
            disabledBackgroundColor: colors.onSurface.withOpacity(.04),
            side: BorderSide(
                color: menu.isOpen ? colors.primary : theme.dividerColor),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            minimumSize: const Size(0, 38),
            visualDensity: VisualDensity.standard,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: theme.textTheme.bodyMedium,
          ),
          onPressed:
              enabled ? () => menu.isOpen ? menu.close() : menu.open() : null,
          child: Row(children: [
            Expanded(
                child: Text(widget.keys.isEmpty ? '' : widget.values[selected],
                    maxLines: 1, overflow: TextOverflow.ellipsis)),
            Icon(
                menu.isOpen
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                size: 18),
          ]),
        ),
        menuChildren: [
          for (var i = 0; i < widget.keys.length; i++)
            _item(i, i == selected, theme),
        ],
      );
    });
  }

  Widget _item(int i, bool selected, ThemeData theme) {
    final key = widget.keys[i];
    // Flutter invokes menu actions after dismissing the root menu, which
    // disposes a choice embedded in the toolbar before its callback runs.
    final afterDismiss = widget.keepParentOpenFor != null &&
            key != widget.keepParentOpenFor &&
            !selected
        ? widget.onChanged
        : null;
    final colors = theme.colorScheme;
    return Semantics(
      selected: selected,
      child: MenuItemButton(
        closeOnActivate: key != widget.keepParentOpenFor || selected,
        style: ButtonStyle(
          visualDensity: VisualDensity.standard,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 8, vertical: 7)),
          minimumSize: const WidgetStatePropertyAll(Size(0, 36)),
          shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
          foregroundColor: WidgetStatePropertyAll(
              selected ? colors.primary : colors.onSurface),
          backgroundColor: WidgetStatePropertyAll(
              selected ? colors.primary.withOpacity(.11) : Colors.transparent),
          textStyle: WidgetStatePropertyAll(theme.textTheme.bodyMedium),
        ),
        onPressed: !widget.enabled
            ? null
            : () {
                if (!mounted) {
                  afterDismiss?.call(key);
                  return;
                }
                if (!widget.enabled || selected || !widget.keys.contains(key))
                  return;
                if (key == widget.keepParentOpenFor) _menu.close();
                setState(() => _key = key);
                widget.onChanged(key);
              },
        trailingIcon:
            selected ? const Icon(Icons.check_rounded, size: 16) : null,
        child: Text(widget.values[i],
            maxLines: 2, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}
