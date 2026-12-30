import 'dart:async';
import 'dart:typed_data' show Int64List;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../utils/display_enhance_stub.dart'
    if (dart.library.io) '../../utils/display_enhance.dart';

const _channel = MethodChannel('flutter_gpu_texture_renderer');

Future<Int64List?> _send(int id, int w, int h, {bool stats = false}) async {
  if (id < 0) return null;
  try {
    return await _channel.invokeMethod<Int64List>(
        stats ? 'displayFxStats' : 'displayFxView',
        Int64List.fromList([id, w, h]));
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}

class DisplayFxView extends StatefulWidget {
  final Texture image;
  const DisplayFxView({super.key, required this.image});
  @override
  State<DisplayFxView> createState() => _ViewState();
}

class _ViewState extends State<DisplayFxView> {
  final clock = Stopwatch()..start();
  int last = -100;
  (int, int, int)? sent;

  void _input(PointerEvent event) {
    if (clock.elapsedMilliseconds - last < 60) return;
    last = clock.elapsedMilliseconds;
    if (activeDisplayFx & 2 != 0) {
      unawaited(_send(widget.image.textureId, 0, 0));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(builder: (_, box) {
      if (box.biggest.isFinite) {
        final view = (
          widget.image.textureId,
          (box.maxWidth * ratio).round(),
          (box.maxHeight * ratio).round()
        );
        if (sent != view && view.$2 > 0 && view.$3 > 0) {
          sent = view;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && sent == view) {
              unawaited(_send(view.$1, view.$2, view.$3));
            }
          });
        }
      }
      return Listener(
        onPointerHover: _input,
        onPointerDown: _input,
        onPointerMove: _input,
        onPointerSignal: _input,
        child: widget.image,
      );
    });
  }
}

class DisplayFxReadout extends StatefulWidget {
  final int Function() texture;
  final bool zh;
  final Widget Function(String, String) row;
  const DisplayFxReadout(
      {super.key, required this.texture, required this.zh, required this.row});
  @override
  State<DisplayFxReadout> createState() => _ReadoutState();
}

class _ReadoutState extends State<DisplayFxReadout> {
  Timer? poll;
  Int64List? sample;

  @override
  void initState() {
    super.initState();
    _update();
  }

  Future<void> _update() async {
    final id = activeDisplayFx == 0 ? -1 : widget.texture();
    final data = await _send(id, 0, 0, stats: true);
    if (!mounted) return;
    if (sample != null || data != null) {
      setState(() => sample =
          activeDisplayFx != 0 && id == widget.texture() ? data : null);
    }
    poll = Timer(const Duration(seconds: 1), _update);
  }

  @override
  void dispose() {
    poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = sample;
    if (s == null || s.length != 3) return const SizedBox.shrink();
    return Tooltip(
      message: widget.zh
          ? '最近一秒的原画与补帧提交次数，非屏幕实测刷新率。等待为最近一次计划值。'
          : 'Real and generated submissions in the last second, not monitor refresh. Last scheduled delay.',
      child: Column(children: [
        widget.row(
            widget.zh ? '原画 + 补帧' : 'Real + extra', '${s[0]} + ${s[1]} /s'),
        widget.row(widget.zh ? '补帧等待' : 'FX delay',
            '${(s[2] / 1000).toStringAsFixed(1)} ms'),
      ]),
    );
  }
}
