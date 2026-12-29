import 'dart:async';
import 'dart:io';

import '../common.dart';
import '../common/widgets/dialog.dart';
import '../consts.dart';
import '../utils/explorer_drop.dart';
import 'file_model.dart';
import 'model.dart';
import 'platform_model.dart';

/// A normal, separately authorized file connection owned by one drag gesture.
/// Its events never navigate the remote desktop or load previous transfer jobs.
class InlineDropTransfer {
  final FFI desktop;
  final bool? forceRelay;
  final bool Function() valid;
  final void Function(String) status;
  final _file = FFI(null);
  bool _cancelled = false;
  bool _ready = false;
  bool _waitingForConflict = false;
  String? _failure;
  String? _round;
  Future<void> _conflicts = Future.value();

  InlineDropTransfer(this.desktop, this.forceRelay, this.valid, this.status,
      OverlayKeyState overlay) {
    _file.dialogManager.setOverlayState(overlay);
  }

  void cancel() {
    _cancelled = true;
    _file.dialogManager.dismissAll();
  }

  String? get _currentRound => bind.sessionGetCommonSync(
      sessionId: _file.sessionId, key: 'explorer-round', param: '');

  void _check() {
    if (_cancelled) throw const DropFailure('已取消拖放');
    if (_failure != null) throw DropFailure(_failure!);
    if (!valid() ||
        _file.closed ||
        (_round != null && _round != _currentRound)) {
      throw const DropFailure('连接或权限已变化，请重新拖放');
    }
  }

  Future<void> _event(Map<String, dynamic> event) async {
    if (_cancelled || _file.closed) return;
    final model = _file.fileModel;
    final jobs = model.jobController;
    switch (event['name']) {
      case 'peer_info':
        if (event['platform'] != kPeerPlatformWindows || _ready) {
          _failure = '文件连接已变化，请重新拖放';
          return;
        }
        _file.ffiModel.pi.platform = event['platform'];
        _file.ffiModel.pi.version = event['version'];
        _file.dialogManager.dismissAll();
        _ready = true;
        break;
      case 'permission':
        if (event['file'] == 'false') _failure = '对方未允许文件传输';
        break;
      case 'close_connection':
        _failure = '文件连接已关闭';
        break;
      case 'msgbox':
        final type = event['type'];
        if (type == 'wait-remote-accept-nook') {
          status('等待对方同意传输');
        } else if (type == 'input-password' ||
            type == 're-input-password' ||
            type == 'input-2fa') {
          final session = _file.sessionId;
          final dialogs = _file.dialogManager;
          if (type == 'input-2fa') {
            enter2FaDialog(session, dialogs, onAbort: cancel);
          } else if (type == 're-input-password') {
            wrongPasswordDialog(
                session, dialogs, type, event['title'], event['text'],
                onAbort: cancel);
          } else {
            enterPasswordDialog(session, dialogs, onAbort: cancel);
          }
        } else if (type.toString().contains('error') ||
            event['title'] == 'Connection Error') {
          _failure = '文件传输未获批准或连接失败';
        }
        break;
      case 'update_folder_files':
        jobs.updateFolderFiles(event);
        break;
      case 'job_progress':
        jobs.tryUpdateJobProgress(event);
        break;
      case 'job_done':
        await jobs.jobDone(event);
        break;
      case 'job_error':
        model.handleJobError(event);
        break;
      case 'override_file_confirm':
        _conflicts = _conflicts.then((_) async {
          if (_cancelled || _file.closed || !valid()) return;
          final id = int.tryParse(event['id'].toString());
          if (id == null || !jobs.hasTransferConflictJob(id)) return;
          final batch = jobs.transferConflictBatchId(id);
          final remember = jobs.isTransferConflictRememberBatch(batch);
          final overwrite = remember
              ? jobs.transferConflictRememberOverrideConfirm(batch)
              : null;
          _waitingForConflict = true;
          try {
            await model.overrideFileConfirm(event,
                overrideConfirm: overwrite,
                skip: remember && overwrite == null);
          } finally {
            _waitingForConflict = false;
          }
        }).catchError((Object _) {
          _failure = '未能确认重名文件';
        });
        break;
    }
  }

  Future<List<String>> copy(ExplorerDropPlan plan) async {
    final id = desktop.id;
    if (bind.peerGetSessionsCount(
            id: id, connType: ConnType.fileTransfer.index) !=
        0) {
      throw const DropFailure('这台设备已有文件连接，请先结束该文件会话');
    }
    final model = _file.fileModel;
    final jobs = model.jobController;
    status('正在连接文件服务');
    try {
      _file.start(id,
          isFileTransfer: true,
          forceRelay: forceRelay,
          connToken: bind.sessionGetConnToken(sessionId: desktop.sessionId),
          loginMethod: bind.sessionGetCommonSync(
                  sessionId: desktop.sessionId,
                  key: 'login_method',
                  param: '') ??
              '',
          inlineFileEvents: _event);
      final timer = Stopwatch()..start();
      while (!_ready) {
        _check();
        if (timer.elapsed.inSeconds >= 60) throw const DropFailure('文件连接超时');
        await Future.delayed(const Duration(milliseconds: 120));
      }
      _round = _currentRound;
      if ((_round ?? '').isEmpty || !await plan.localFilesValid()) {
        throw const DropFailure('文件或连接已变化，请重新拖放');
      }
      _check();
      final items = SelectedItems(isLocal: plan.upload);
      for (final path in plan.files) {
        final entry = Entry()
          ..path = path
          ..name = ExplorerDropPlan.windows.basename(path);
        if (plan.upload) entry.size = await File(path).length();
        items.add(entry);
      }
      _check();
      final source =
          plan.upload ? model.localController : model.remoteController;
      await source.sendFiles(
          items,
          DirectoryData(FileDirectory()..path = plan.directory,
              DirectoryOptions(isWindows: true)));
      final idle = Stopwatch()..start();
      var previous = (-1, -1);
      while (true) {
        _check();
        final all = jobs.jobTable;
        final names = completedDropNames(all, plan.files.length);
        if (names != null) return names;
        final done = all
            .where((j) => j.state == JobState.done || j.state == JobState.error)
            .length;
        final bytes = all.fold<int>(0, (sum, j) => sum + j.finishedSize);
        if (_waitingForConflict || previous != (done, bytes)) {
          idle.reset();
          previous = (done, bytes);
        } else if (idle.elapsed >= const Duration(minutes: 2)) {
          throw const DropFailure('传输长时间没有进展，请检查连接后重新拖放');
        }
        final size = all.fold<int>(0, (sum, j) => sum + j.totalSize);
        final percent = all.every((j) => j.totalSize > 0)
            ? '  ${(100 * bytes / size).floor().clamp(0, 99)}%'
            : '';
        status(_waitingForConflict
            ? '等待确认重名文件'
            : '正在复制  $done/${all.length}$percent');
        await Future.delayed(const Duration(milliseconds: 150));
      }
    } finally {
      _cancelled = true;
      _file.dialogManager.dismissAll();
      try {
        for (final job in jobs.jobTable.toList()) {
          if (job.state == JobState.inProgress) await jobs.cancelJob(job.id);
        }
      } finally {
        await _file.close();
      }
    }
  }
}

class DropFailure implements Exception {
  final String message;
  const DropFailure(this.message);
}

/// Only finished, non-skipped files can be positioned or sent to another app.
List<String>? completedDropNames(List<JobProgress> jobs, int expected) {
  if (expected < 1 || jobs.length != expected) {
    throw const DropFailure('未能创建传输任务');
  }
  if (jobs.any((j) => j.err == 'cancel')) {
    throw const DropFailure('已取消拖放');
  }
  if (jobs.any((j) => j.state != JobState.done && j.state != JobState.error)) {
    return null;
  }
  if (jobs.any((j) =>
      j.state == JobState.error || (j.err.isNotEmpty && j.err != 'skipped'))) {
    throw const DropFailure('部分文件未能传输，请检查目标目录');
  }
  return [
    for (final job in jobs)
      if (job.err.isEmpty) ExplorerDropPlan.windows.basename(job.jobName)
  ];
}
