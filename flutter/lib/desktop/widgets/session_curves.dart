import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../models/model.dart';
import '../../consts.dart';

class SessionCurves extends StatefulWidget {
  const SessionCurves({super.key, required this.model, required this.zh});
  final QualityMonitorModel model;
  final bool zh;
  @override
  State<SessionCurves> createState() => _SessionCurvesState();
}

typedef CurvePoint = ({
  double? fps,
  double? delay,
  double? bitrate,
  double? decode
});

class _SessionCurvesState extends State<SessionCurves> {
  final _points = <CurvePoint>[];
  Map<String, dynamic>? _previous;
  int? _display;
  @override
  void initState() {
    super.initState();
    _listen();
  }

  void _listen() {
    _previous = widget.model.data.videoRates;
    widget.model.addListener(_sample);
  }

  @override
  void didUpdateWidget(SessionCurves old) {
    super.didUpdateWidget(old);
    if (old.model != widget.model) {
      old.model.removeListener(_sample);
      _points.clear();
      _listen();
    }
  }

  @override
  void dispose() {
    widget.model.removeListener(_sample);
    super.dispose();
  }

  void _sample() {
    final data = widget.model.data;
    if (identical(_previous, data.videoRates)) return;
    _previous = data.videoRates;
    final pi = widget.model.parent.target?.ffiModel.pi;
    if (pi == null) return;
    final display = pi.currentDisplay;
    if (_display != display) {
      _points.clear();
      _display = display;
    }
    double? number(Object? v) {
      final value = double.tryParse(v?.toString() ?? '');
      return value != null && value.isFinite && value >= 0 ? value : null;
    }

    final key = display.toString();
    final decode = number(data.decodeUs[key]);
    setState(() {
      _points.add((
        fps: number(data.videoRates[key]),
        delay: number(data.delay),
        bitrate: number(data.targetBitrate),
        decode: decode == null ? null : decode / 1000
      ));
      if (_points.length > 60) _points.removeAt(0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final zh = widget.zh;
    final theme = Theme.of(context);
    final all = widget.model.parent.target?.ffiModel.pi.currentDisplay ==
        kAllDisplayValue;
    Widget line(String label, String unit, Color color,
        double? Function(CurvePoint) get) {
      final values = _points.map(get).toList();
      final v = values.lastOrNull;
      return Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(children: [
            Row(children: [
              Expanded(child: Text(label)),
              Text(
                  v == null
                      ? '—'
                      : '${v.toStringAsFixed(unit == 'ms' ? 1 : 0)} $unit',
                  style: TextStyle(color: color, fontWeight: FontWeight.w600))
            ]),
            SizedBox(
                height: 32,
                width: double.infinity,
                child: CustomPaint(painter: _Spark(values, color)))
          ]));
    }

    final dark = theme.brightness == Brightness.dark;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(
          _points.isEmpty
              ? (zh ? '等待下一次画面统计…' : 'Waiting for video statistics…')
              : (zh
                  ? '最近 ${_points.length} 次采样 · 各自缩放'
                  : 'Last ${_points.length} samples · separate scales'),
          style: theme.textTheme.bodySmall),
      if (all)
        Text(zh
            ? '选择单屏可查看帧率和解码延迟。'
            : 'Select one display for FPS and decode latency.'),
      if (!all)
        line(zh ? '帧率' : 'Frame rate', 'FPS', theme.colorScheme.primary,
            (p) => p.fps),
      line(
          zh ? '网络延迟' : 'Network delay',
          'ms',
          dark ? const Color(0xff67dece) : const Color(0xff007b70),
          (p) => p.delay),
      line(
          zh ? '目标码率' : 'Target bitrate',
          'kbps',
          dark ? const Color(0xffffba71) : const Color(0xffa95208),
          (p) => p.bitrate),
      if (!all)
        line(
            zh ? '解码延迟' : 'Decode',
            'ms',
            dark ? const Color(0xffc2a3ff) : const Color(0xff8747bc),
            (p) => p.decode),
    ]);
  }
}

class _Spark extends CustomPainter {
  _Spark(this.values, this.color);
  final List<double?> values;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withOpacity(.18)
      ..strokeWidth = 1;
    canvas.drawLine(
        Offset(0, size.height - 3), Offset(size.width, size.height - 3), paint);
    final peak = values.whereType<double>().fold<double>(1, math.max);
    paint
      ..color = color
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    Offset? last;
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      if (v == null) {
        last = null;
        continue;
      }
      final point = Offset(2 + (size.width - 4) * (60 - values.length + i) / 59,
          size.height - 3 - (size.height - 6) * v / peak);
      if (last != null) canvas.drawLine(last, point, paint);
      if (last == null || i == values.length - 1) {
        canvas.drawCircle(point, 1.8, paint);
      }
      last = point;
    }
  }

  @override
  bool shouldRepaint(_Spark old) => old.color != color || old.values != values;
}
