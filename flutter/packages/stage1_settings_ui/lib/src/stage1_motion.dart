import 'package:flutter/material.dart';

import 'stage1_home_style.dart';

/// Animate the existing subtree so fields and focus survive navigation.
class Stage1Reveal extends StatefulWidget {
  const Stage1Reveal({
    super.key,
    required this.child,
    this.page,
    this.animateOnMount = true,
  });

  final Widget child;
  final Object? page;
  final bool animateOnMount;

  @override
  State<Stage1Reveal> createState() => _Stage1RevealState();
}

class _Stage1RevealState extends State<Stage1Reveal>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
      vsync: this, duration: Stage1HomeStyle.interaction, value: 1);
  late final _opacity = _controller
      .drive(CurveTween(curve: Stage1HomeStyle.curve))
      .drive(Tween<double>(begin: .72, end: 1));
  bool _initial = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (_initial && widget.animateOnMount) {
      _controller.forward(from: 0);
    }
    _initial = false;
  }

  @override
  void didUpdateWidget(Stage1Reveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page != widget.page &&
        !MediaQuery.disableAnimationsOf(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _opacity, child: widget.child);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

class Stage1BusyIndicator extends StatelessWidget {
  const Stage1BusyIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    final accent = Stage1HomeStyle.accent(context);
    return SizedBox.square(
      dimension: 22,
      child: MediaQuery.disableAnimationsOf(context)
          ? Icon(Icons.hourglass_top_rounded, color: accent, size: 22)
          : CircularProgressIndicator(
              strokeWidth: 2.5,
              strokeCap: StrokeCap.round,
              color: accent,
              backgroundColor: accent.withOpacity(.12)),
    );
  }
}
