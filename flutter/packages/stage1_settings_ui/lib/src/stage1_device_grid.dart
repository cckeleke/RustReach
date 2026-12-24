import 'package:flutter/material.dart';

import 'stage1_home_style.dart';

class Stage1EmptySearch extends StatelessWidget {
  const Stage1EmptySearch({super.key, required this.translate, required this.onClear});

  final String Function(String) translate;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final zh = translate('Connect') == '连接';
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(35),
      child: Center(
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(zh ? '没有找到设备。' : translate('Empty'),
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 13,
                    color: dark
                        ? const Color(0xffbdc6d7)
                        : const Color(0xff626d83))),
            TextButton(
                style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    textStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontSize: 13, letterSpacing: 0),
                    foregroundColor: Stage1HomeStyle.accent(context)),
                onPressed: onClear,
                child: Text(zh ? '清除搜索' : translate('Clear'))),
          ],
        ),
      ),
    );
  }
}

// Keep management controls in the tab page; only the filtered list knows
// how many records are actually visible after search and the result cap.
class Stage1RecentLayout extends InheritedWidget {
  const Stage1RecentLayout({super.key, required this.translate, required this.actions,
      required this.showTitle, required super.child});

  final String Function(String) translate;
  final Widget actions;
  final bool showTitle;

  @override
  bool updateShouldNotify(Stage1RecentLayout oldWidget) =>
      actions != oldWidget.actions || showTitle != oldWidget.showTitle;

  Widget wrap(int count, bool searching, Widget content) {
    final zh = translate('Connect') == '连接';
    return Column(children: [
      if (showTitle)
        Row(children: [
          Expanded(
            child: Row(children: [
              Flexible(
                child: Text(
                  searching
                      ? (zh ? '搜索结果' : translate('Search'))
                      : (zh ? '全部记录' : translate('Recent sessions')),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 9),
              Text('$count', style: const TextStyle(fontSize: 13)),
            ]),
          ),
          Expanded(flex: 2, child: actions),
        ])
      else
        actions,
      const SizedBox(height: 12),
      Expanded(child: content),
    ]);
  }
}

class Stage1DeviceGrid extends StatelessWidget {
  const Stage1DeviceGrid(
      {super.key, required this.translate,
      required this.count,
      required this.itemBuilder,
      this.favoriteCount = 0,
      this.searching = false,
      this.onManage,
      this.onRecent,
      this.list = false});
  final String Function(String) translate;
  final int count, favoriteCount;
  final bool searching, list;
  final VoidCallback? onManage, onRecent;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final wide = box.maxWidth >= 660;
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final zh = translate('Connect') == '连接';
        final dark = Theme.of(context).brightness == Brightness.dark;
        final line = dark ? const Color(0xff373e50) : const Color(0xffe2e6ef);
        final ink = dark ? const Color(0xfff2f4ff) : const Color(0xff191f35);
        final sub = dark ? const Color(0xffbdc6d7) : const Color(0xff626d83);
        final combined = onManage != null;
        final cards = !combined
            ? count
            : searching
                ? 0
                : favoriteCount;
        final rows = count - cards;
        Widget heading(String label, int number, {bool second = false}) {
          final action = second ? onRecent : onManage;
          return SliverToBoxAdapter(
              child: Padding(
            padding: EdgeInsets.only(top: second ? 23 : 0, bottom: 12),
            child: SizedBox(
                height: 28 * scale.clamp(1, 2),
                child: Row(children: [
                  Expanded(
                      child: Row(children: [
                    Flexible(
                        child: Text(label,
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                            style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0,
                                color: ink))),
                    const SizedBox(width: 9),
                    Text('$number', style: TextStyle(fontSize: 13, color: sub)),
                  ])),
                  if (action != null)
                    TextButton(
                        key: ValueKey(second
                            ? 'stage1-all-recent'
                            : 'stage1-manage-tabs'),
                        style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            minimumSize: Size.zero,
                            foregroundColor: sub),
                        onPressed: action,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          if (!second)
                            const Icon(Icons.edit_outlined, size: 15),
                          Text(
                              second
                                  ? (zh ? '查看全部' : translate('Show all'))
                                  : (zh ? '管理' : translate('Change view')),
                              style: const TextStyle(
                                  fontSize: 13, letterSpacing: 0)),
                          if (second) const Icon(Icons.chevron_right, size: 15),
                        ])),
                ])),
          ));
        }

        Widget group(int start, int length, bool asRows) {
          if (!asRows || !wide || scale > 1.3) {
            return SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: wide ? 2 : 1,
                    crossAxisSpacing: 17,
                    mainAxisSpacing: 16,
                    mainAxisExtent: box.maxWidth < 320
                        ? 140
                        : 209 + (scale - 1).clamp(0, 1) * 64),
                delegate: SliverChildBuilderDelegate(
                    (ctx, index) => itemBuilder(ctx, index + start),
                    childCount: length));
          }
          return SliverFixedExtentList(
              itemExtent: 74,
              delegate: SliverChildBuilderDelegate((ctx, index) {
                final last = index == length - 1;
                const radius = Radius.circular(13);
                final corners = BorderRadius.vertical(
                    top: index == 0 ? radius : Radius.zero,
                    bottom: last ? radius : Radius.zero);
                return ClipRRect(
                  borderRadius: corners,
                  child: ColoredBox(
                    color: line,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(1, 1, 1, last ? 1 : 0),
                      child: ClipRRect(
                          borderRadius: corners -
                              const BorderRadius.all(Radius.circular(1)),
                          child: itemBuilder(ctx, index + start)),
                    ),
                  ),
                );
              }, childCount: length));
        }

        return CustomScrollView(slivers: [
          if (combined)
            heading(
                searching
                    ? (zh ? '搜索结果' : translate('Search'))
                    : cards > 0
                        ? (zh ? '常用设备' : translate('Favorites'))
                        : (zh ? '最近连接' : translate('Recent sessions')),
                searching || cards == 0 ? count : cards),
          if (count == 0)
            SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                    child: Text(
                        translate(searching ? 'Empty' : 'empty_recent_tip'),
                        textAlign: TextAlign.center))),
          if (cards > 0) group(0, cards, list),
          if (rows > 0 && cards > 0)
            heading(zh ? '最近连接' : translate('Recent sessions'), rows,
                second: true),
          if (rows > 0) group(cards, rows, true),
        ]);
      });
}
