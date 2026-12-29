import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/dialog.dart';
import 'package:flutter_hbb/common/widgets/toolbar.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/model.dart';

import 'stage1_home_style.dart';
import 'stage1_toolbar_style.dart';

class Stage1QualityOptions extends StatefulWidget {
  const Stage1QualityOptions({
    super.key,
    required this.id,
    required this.ffi,
    required this.onDismiss,
  });

  final String id;
  final FFI ffi;
  final VoidCallback onDismiss;

  @override
  State<Stage1QualityOptions> createState() => _Stage1QualityOptionsState();
}

class _Stage1QualityOptionsState extends State<Stage1QualityOptions> {
  static const _labels = {
    kRemoteImageQualityLow: '流畅',
    kRemoteImageQualityBalanced: '均衡',
    kRemoteImageQualityBest: '高清',
    kRemoteImageQualityCustom: '自定义',
  };
  late final _items =
      toolbarImageQuality(context, widget.id, widget.ffi, inlineCustom: true);
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final zh = translate('Connect') == '连接';
    final large = MediaQuery.textScalerOf(context).scale(13) > 16;
    final columns = zh && !large ? 4 : 2;
    const width = 276.0;
    const gap = 5.0;
    return FutureBuilder<List<TRadioMenu<String>>>(
      future: _items,
      builder: (context, snapshot) {
        final items = snapshot.data;
        if (items == null || items.isEmpty) return const SizedBox.shrink();
        final current = _selected ?? items.first.groupValue;
        // A preset closes the menu before its deferred callback runs.
        final dismiss = widget.onDismiss;
        Widget choice(TRadioMenu<String> item) {
          final custom = item.value == kRemoteImageQualityCustom;
          final selected = item.value == current;
          final base = Stage1ToolbarStyle.button(context, active: selected);
          return SizedBox(
            width: (width + gap) / columns - gap,
            child: MenuItemButton(
              closeOnActivate: !custom,
              style: base.copyWith(
                alignment: Alignment.center,
                visualDensity: VisualDensity.standard,
                minimumSize: const WidgetStatePropertyAll(Size(0, 34)),
                padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 4)),
                backgroundColor: WidgetStateProperty.resolveWith((states) {
                  final color = base.backgroundColor?.resolve(states);
                  return color == Colors.transparent
                      ? Stage1HomeStyle.canvas(context)
                      : color;
                }),
              ),
              onPressed: item.onChanged == null
                  ? null
                  : () {
                      if (!custom) {
                        dismiss();
                        item.onChanged!(item.value);
                        return;
                      }
                      if (!mounted || selected) return;
                      item.onChanged!(item.value);
                      setState(() => _selected = item.value);
                    },
              child: Semantics(
                selected: selected,
                child: SizedBox(
                  width: (width + gap) / columns - gap - 8,
                  child: Center(
                      child: zh ? Text(_labels[item.value]!) : item.child),
                ),
              ),
            ),
          );
        }

        return SizedBox(
          width: width,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Wrap(spacing: gap, runSpacing: gap, children: [
                for (final value in _labels.keys)
                  for (final item in items)
                    if (item.value == value) choice(item),
              ]),
            ),
            Stage1CustomQuality(
              key: ValueKey(current),
              ffi: widget.ffi,
              id: widget.id,
              showBitrate: current == kRemoteImageQualityCustom,
              applyOnLoad: _selected == kRemoteImageQualityCustom,
            ),
          ]),
        );
      },
    );
  }
}

class Stage1CustomQuality extends StatefulWidget {
  const Stage1CustomQuality(
      {super.key,
      required this.id,
      required this.ffi,
      required this.applyOnLoad,
      this.showBitrate = true});
  final bool showBitrate;
  final String id;
  final FFI ffi;
  final bool applyOnLoad;

  @override
  State<Stage1CustomQuality> createState() => _CustomQualityState();
}

class _CustomQualityState extends State<Stage1CustomQuality> {
  SessionImageQuality? _options;
  late double _quality, _fps;
  late bool _more;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final ffi = widget.ffi;
    final options =
        await loadSessionImageQuality(ffi.sessionId, widget.id, ffi);
    if (!mounted || ffi.closed) return;
    if (widget.showBitrate && widget.applyOnLoad) await options.setValues();
    if (!mounted) return;
    setState(() {
      _options = options;
      _quality = options.quality;
      _fps = options.fps;
      _more = _quality > kMaxQuality;
    });
  }

  @override
  Widget build(BuildContext context) {
    final options = _options;
    if (options == null) return const SizedBox.shrink();
    final zh = translate('Connect') == '连接';
    return Column(children: [
      if (widget.showBitrate) ...[
        Row(children: [
          Expanded(child: Text(zh ? '目标码率' : translate('Bitrate'))),
          Text('${_quality.round()}%'),
          if (options.showMoreQuality) ...[
            Checkbox(
              value: _more,
              onChanged: (value) {
                if (value == null) return;
                setState(() => _more = value);
                if (!value && _quality > kMaxQuality) {
                  _quality = kMaxQuality;
                  options.setValues(quality: _quality);
                }
              },
            ),
            Flexible(child: Text(translate('More'))),
          ],
        ]),
        // Commit at the end of a drag, never on a delayed timer that could
        // reactivate custom after the user has already switched presets.
        Slider(
          min: kMinQuality,
          max: _more ? kMaxMoreQuality : kMaxQuality,
          // Discrete sliders restart a thumb animation on every touch update.
          // Paint immediately and round the displayed/committed values here.
          value: _quality,
          onChanged: (v) => setState(() => _quality = v.roundToDouble()),
          onChangeEnd: (v) => options.setValues(quality: v.roundToDouble()),
        ),
      ],
      if (options.showFps) ...[
        Row(children: [
          Expanded(child: Text(zh ? '目标帧率' : translate('FPS'))),
          Text('${_fps.round()} FPS'),
        ]),
        Slider(
          min: kMinFps,
          max: kMaxFps,
          value: _fps,
          onChanged: (v) => setState(() => _fps = (v / 5).round() * 5.0),
          onChangeEnd: (v) => options.setValues(fps: (v / 5).round() * 5.0),
        ),
      ],
    ]);
  }
}
