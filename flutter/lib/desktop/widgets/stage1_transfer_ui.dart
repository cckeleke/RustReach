import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/file_model.dart';
import 'package:get/get.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'stage1_home_style.dart';
import 'stage1_nav_icon.dart';
import 'stage1_toolbar_style.dart';

class TransferStyle {
  static bool dark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
  static Color ink(BuildContext c) =>
      dark(c) ? const Color(0xfff2f4ff) : const Color(0xff191f35);
  static Color sub(BuildContext c) =>
      dark(c) ? const Color(0xffbdc6d7) : const Color(0xff626d83);
  static Color line(BuildContext c) =>
      dark(c) ? const Color(0xff373e50) : const Color(0xffe2e6ef);
  static Color wash(BuildContext c) =>
      dark(c) ? const Color(0xff333955) : const Color(0xffe6eaff);
  static BoxDecoration panel(BuildContext c) => BoxDecoration(
      color: Stage1HomeStyle.surface(c),
      borderRadius: BorderRadius.circular(13),
      border: Border.all(color: line(c)));
  static ShapeBorder menuShape(BuildContext c) => RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: BorderSide(color: line(c)));
  static Widget folder(BuildContext c) => SizedBox.square(
      dimension: 22, child: stage1NavIcon(Icons.folder_rounded, ink(c)));
  static Widget computer(BuildContext c) =>
      stage1NavIcon(Icons.desktop_windows_rounded, ink(c));
  static Widget tool(BuildContext c, IconData icon, {bool enabled = true}) =>
      SizedBox.square(
        dimension: 28,
        child: Center(
          child: enabled
              ? stage1NavIcon(icon, sub(c), size: 18)
              : Icon(icon, size: 18, color: sub(c).withOpacity(.45)),
        ),
      );
}

class Stage1FileRow extends StatelessWidget {
  const Stage1FileRow(
      {super.key,
      required this.entry,
      required this.size,
      required this.modified,
      required this.type,
      required this.selected,
      required this.targeted,
      required this.widths,
      required this.onTap,
      required this.onSecondaryTap,
      required this.onSecondaryTapDown});
  final Entry entry;
  final String size, modified, type;
  final bool selected, targeted;
  final List<double> widths;
  final VoidCallback onTap, onSecondaryTap;
  final GestureTapDownCallback onSecondaryTapDown;
  @override
  Widget build(BuildContext context) {
    final compact = widths.isEmpty;
    final small = TextStyle(
        fontSize: compact ? 12 : 13, color: TransferStyle.sub(context));
    Widget detail(String text, {bool right = false}) => Tooltip(
        message: text,
        child: Text(text,
            style: small,
            maxLines: 1,
            textAlign: right ? TextAlign.end : null,
            overflow: TextOverflow.ellipsis));
    final name = Tooltip(
        message: entry.name,
        child: Text(entry.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 14, color: TransferStyle.ink(context))));
    final glyph = entry.isDrive
        ? Icon(Icons.storage_rounded,
            size: 22, color: Stage1HomeStyle.accent(context))
        : entry.isFile
            ? SvgPicture.string(
                '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#6c93f3" d="M4 2h11l5 5v15H4z"/><path fill="#bbd8ff" d="M15 2v6h5"/><path stroke="#fff" stroke-width="1.5" d="M8 12h8m-8 4h6"/></svg>',
                width: 22,
                height: 22,
                excludeFromSemantics: true)
            : TransferStyle.folder(context);
    final radius = BorderRadius.circular(5);
    return Semantics(
        selected: selected,
        child: Material(
            color: selected ? TransferStyle.wash(context) : Colors.transparent,
            borderRadius: radius,
            child: InkWell(
                borderRadius: radius,
                onTap: onTap,
                onSecondaryTap: onSecondaryTap,
                onSecondaryTapDown: onSecondaryTapDown,
                child: Container(
                    foregroundDecoration: targeted
                        ? BoxDecoration(
                            border: Border.all(
                                color: Stage1HomeStyle.accent(context)),
                            borderRadius: radius)
                        : null,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(children: [
                      glyph,
                      const SizedBox(width: 8),
                      if (compact)
                        Expanded(
                            child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                              Row(
                                children: [
                                  Expanded(child: name),
                                  const SizedBox(width: 6),
                                  ConstrainedBox(
                                      constraints:
                                          const BoxConstraints(maxWidth: 85),
                                      child: detail(size, right: true))
                                ],
                              ),
                              if (!entry.isDrive)
                                Row(children: [
                                  Expanded(flex: 3, child: detail(modified)),
                                  Expanded(child: detail(type, right: true))
                                ]),
                            ]))
                      else ...[
                        SizedBox(width: widths[0] - 38, child: name),
                        const SizedBox(width: 3),
                        SizedBox(width: widths[1], child: detail(modified)),
                        const SizedBox(width: 3),
                        SizedBox(width: widths[2], child: detail(type)),
                        const SizedBox(width: 3),
                        Expanded(child: detail(size, right: true)),
                      ]
                    ])))));
  }
}

/// The two DropTargets stay with their original panes. The queue is never a
/// drop target and has its own vertical scroll position.
class Stage1TransferLayout extends StatelessWidget {
  const Stage1TransferLayout(
      {super.key,
      required this.local,
      required this.remote,
      required this.jobs});

  final Widget local;
  final Widget remote;
  final JobController jobs;

  @override
  Widget build(BuildContext context) => ColoredBox(
      color: Stage1HomeStyle.canvas(context),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: LayoutBuilder(builder: (context, constraints) {
          final height = math.max(446.0, constraints.maxHeight);
          final queueHeight = math.min(
              (height * .31).clamp(120.0, 260.0).toDouble(),
              math.max(120.0, height - 352));
          return SingleChildScrollView(
            primary: false,
            child: SizedBox(
                height: height,
                child: Column(children: [
                  Expanded(
                      child: SingleChildScrollView(
                    primary: false,
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                        width: math.max(612.0, constraints.maxWidth),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          textDirection: TextDirection.ltr,
                          children: [
                            Expanded(child: local),
                            const SizedBox(width: 15),
                            Expanded(child: remote)
                          ],
                        )),
                  )),
                  SizedBox(height: height > 600 ? 20 : 10),
                  SizedBox(height: queueHeight, child: _Queue(jobs)),
                ])),
          );
        }),
      ));
}

class Stage1TransferAction extends StatelessWidget {
  const Stage1TransferAction(
      {super.key, required this.controller, required this.onPressed});
  final FileController controller;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final local = controller.isLocal;
    final zh = translate('Connect') == '连接';
    final label = zh
        ? (local ? '发送到远端' : '下载到本机')
        : translate(local ? 'Send' : 'Download');
    return Obx(() {
      final items = controller.selectedItems.items;
      final accent = Stage1HomeStyle.accent(context);
      final foreground =
          TransferStyle.dark(context) ? const Color(0xff161c36) : Colors.white;
      return Padding(
          padding: const EdgeInsets.fromLTRB(7, 10, 7, 4),
          child: Row(children: [
            Expanded(
                child: Text('${translate('Selected')}  ${items.length}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: TransferStyle.sub(context), fontSize: 13))),
            ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 171),
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: foreground,
                      disabledBackgroundColor: accent.withOpacity(.55),
                      disabledForegroundColor: foreground,
                      minimumSize: const Size(0, 35),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: Theme.of(context)
                          .textTheme
                          .labelLarge
                          ?.copyWith(fontSize: 14, fontWeight: FontWeight.w500),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(7)),
                      elevation: 0),
                  onPressed: SelectedItems.valid(items) ? onPressed : null,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(
                        local
                            ? Icons.arrow_forward_rounded
                            : Icons.arrow_back_rounded,
                        size: 17,
                        textDirection: TextDirection.ltr),
                    const SizedBox(width: 6),
                    Flexible(
                        child: Text(label,
                            overflow: TextOverflow.ellipsis, maxLines: 1)),
                  ]),
                )),
          ]));
    });
  }
}

class _Queue extends StatelessWidget {
  const _Queue(this.jobs);
  final JobController jobs;

  @override
  Widget build(BuildContext context) {
    final zh = translate('Connect') == '连接';
    return Obx(() {
      final rows = jobs.jobTable;
      return Column(children: [
        Row(children: [
          Flexible(
              child: Text(
                  zh
                      ? '传输队列'
                      : '${translate('Transfer file')} · ${translate('List')}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: TransferStyle.ink(context),
                      fontSize: 17,
                      fontWeight: FontWeight.w600))),
          const SizedBox(width: 10),
          Text('${rows.length}',
              style: TextStyle(color: TransferStyle.sub(context))),
        ]),
        const SizedBox(height: 10),
        Expanded(
            child: Container(
                decoration: TransferStyle.panel(context),
                child: rows.isEmpty
                    ? Center(
                        child: Text(translate('No transfers in progress'),
                            style: TextStyle(color: TransferStyle.sub(context)),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis))
                    : ListView.separated(
                        primary: false,
                        itemCount: rows.length,
                        separatorBuilder: (_, __) => Divider(
                            height: 1, color: TransferStyle.line(context)),
                        itemBuilder: (_, index) {
                          final job = rows[index];
                          return _JobRow(
                            key: ValueKey(job.id),
                            job: job,
                            zh: zh,
                            onResume: () => jobs.resumeJob(job.id),
                            onClose: () {
                              // Retain native cleanup for completed and failed jobs too.
                              if (rows.remove(job)) jobs.cancelJob(job.id);
                            },
                          );
                        },
                      ))),
      ]);
    });
  }
}

class _JobRow extends StatelessWidget {
  const _JobRow(
      {super.key,
      required this.job,
      required this.zh,
      required this.onResume,
      required this.onClose});
  final JobProgress job;
  final bool zh;
  final VoidCallback onResume;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final transfer = job.type == JobType.transfer;
    final paused = job.state == JobState.paused;
    final terminal = job.state == JobState.done || job.state == JobState.error;
    final active = transfer && job.state == JobState.inProgress;
    final known = job.totalSize > 0;
    final progress = job.percent.clamp(0.0, 1.0).toDouble();
    final error = job.state == JobState.error ? job.err : '';
    final status = [
      if (paused)
        (zh ? '已暂停' : translate('Waiting'))
      else if (active && zh)
        '传输中'
      else
        job.display(),
      if (active && known) '${(progress * 100).floor()}%',
      if (active && job.recvJobRes) '${readableFileSize(job.speed)}/s',
      if (job.fileCount > 0)
        '${job.state == JobState.done && job.err.isEmpty ? job.fileCount : (job.fileNum + (job.recvJobRes ? 1 : 0)).clamp(0, job.fileCount)}/${job.fileCount} ${translate('files')}',
      if (known && active) readableFileSize(job.finishedSize.toDouble()),
    ].join(' · ');
    final direction = !transfer
        ? translate('Delete')
        : zh
            ? (job.isRemoteToLocal ? '远端 → 本机' : '本机 → 远端')
            : translate(job.isRemoteToLocal ? 'Download' : 'Send');
    final label = job.fileName.isEmpty ? job.jobName : job.fileName;
    final path = job.jobName;
    final subtitle = [direction, status, if (path != label) path].join(' · ');
    final completed = transfer && job.state == JobState.done && job.err.isEmpty;
    final bold = TextStyle(
        color: TransferStyle.ink(context),
        fontWeight: FontWeight.w600,
        fontSize: 14);
    Widget button(String tooltip, IconData icon, VoidCallback onPressed) =>
        Tooltip(
          message: tooltip,
          child: TextButton(
            onPressed: onPressed,
            style: Stage1ToolbarStyle.button(context).copyWith(
              fixedSize: const MaterialStatePropertyAll(Size(34, 32)),
            ),
            child: TransferStyle.tool(context, icon),
          ),
        );
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 18),
        child: Column(children: [
          Row(children: [
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Row(children: [
                    Flexible(
                        child: Tooltip(
                            message: path,
                            child: Text(label,
                                style: bold,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis))),
                    if (known) ...[
                      const SizedBox(width: 14),
                      Text(readableFileSize(job.totalSize.toDouble()),
                          style: bold)
                    ]
                  ]),
                  const SizedBox(height: 3),
                  Tooltip(
                      message: subtitle,
                      child: Text(subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 13,
                              color: job.state == JobState.error
                                  ? Theme.of(context).colorScheme.error
                                  : TransferStyle.sub(context)))),
                  if (error.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Tooltip(
                      message: error,
                      child: Text(
                        error,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                ])),
            if (paused)
              button(translate('Resume'), Icons.play_arrow_outlined, onResume),
            button(
                terminal
                    ? (zh ? '移除记录' : translate('Remove'))
                    : translate('Cancel'),
                Icons.close_rounded,
                onClose)
          ]),
          if (active || (paused && known) || completed) ...[
            const SizedBox(height: 9),
            ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: LinearProgressIndicator(
                    value: completed
                        ? 1.0
                        : known
                            ? progress
                            : null,
                    minHeight: 5,
                    color: Stage1HomeStyle.accent(context),
                    backgroundColor: TransferStyle.line(context),
                    semanticsLabel: label))
          ]
        ]));
  }
}
