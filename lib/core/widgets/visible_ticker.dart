import 'package:material_ui/material_ui.dart';
import 'package:visibility_detector/visibility_detector.dart';

/// Stops the looping animation inside [child] whenever it cannot be seen.
///
/// Wrapped around the few widgets that animate forever — a pulsing mark, a
/// glow — this parks their tickers while the widget is scrolled away, a route
/// covers it, its tab is hidden, or the app is in the background, and starts
/// them again without a jump: a ticker resumes from the phase it stopped at.
class VisibleTicker extends StatefulWidget {
  const VisibleTicker({required this.child, super.key});

  final Widget child;

  @override
  State<VisibleTicker> createState() => _VisibleTickerState();
}

class _VisibleTickerState extends State<VisibleTicker>
    with WidgetsBindingObserver {
  final GlobalKey _detectorKey = GlobalKey();
  bool _inView = true;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final bool foreground = state == AppLifecycleState.resumed;
    if (foreground == _foreground) return;
    _foreground = foreground;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    // ModalRoute.of registers a dependency on the route's current state, so a
    // pushed screen rebuilds this and the covered one stops.
    final bool onTop = ModalRoute.of(context)?.isCurrent ?? true;
    final bool enabled = _inView && _foreground && onTop;
    return VisibilityDetector(
      key: _detectorKey,
      onVisibilityChanged: (VisibilityInfo info) {
        final bool inView = info.visibleFraction > 0.02;
        if (inView == _inView) return;
        _inView = inView;
        if (mounted) setState(() {});
      },
      child: TickerMode(enabled: enabled, child: widget.child),
    );
  }
}
