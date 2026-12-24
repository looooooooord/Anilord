import 'package:anilord/core/navigation/focus_policy.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Keeps all four tab branches mounted, so each keeps its state and scroll
/// position, and switches between them with one short crossfade plus an
/// 8px slide in the direction of travel — no scale, so nothing jitters.
///
/// Every branch is built once and only ever shown or hidden: the first visit
/// to a tab is not a build of the whole screen during the transition, it was
/// already mounted, which is why switching never stalls.
class ShellNavigatorContainer extends StatefulWidget {
  const ShellNavigatorContainer({
    required this.navigationShell,
    required this.children,
    this.scrollControllers,
    super.key,
  });

  final StatefulNavigationShell navigationShell;
  final List<Widget> children;

  /// One controller per branch, shared with [AppShell] so tapping the active
  /// dock tab or the back-to-top control can scroll that branch to the top.
  final List<ScrollController>? scrollControllers;

  @override
  State<ShellNavigatorContainer> createState() =>
      _ShellNavigatorContainerState();
}

class _ShellNavigatorContainerState extends State<ShellNavigatorContainer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _outgoingOpacity;
  late final Animation<double> _incomingOpacity;
  late final Animation<double> _incomingShift;
  late final Animation<double> _outgoingShift;

  late int _currentIndex;
  late int _outgoingIndex;

  /// `1` when moving forward through the tabs, `-1` when moving back.
  int _direction = 1;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.navigationShell.currentIndex;
    _outgoingIndex = _currentIndex;

    _controller = AnimationController(
      vsync: this,
      duration: AppDurations.tabSwitch,
      value: 1,
    )..addStatusListener(_handleStatus);

    final CurvedAnimation incoming = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    final CurvedAnimation outgoing = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    _incomingOpacity = Tween<double>(begin: 0, end: 1).animate(incoming);
    _incomingShift = Tween<double>(
      begin: AppMotion.tabShift,
      end: 0,
    ).animate(incoming);
    _outgoingOpacity = Tween<double>(begin: 1, end: 0).animate(outgoing);
    _outgoingShift = Tween<double>(
      begin: 0,
      end: -AppMotion.tabShift / 2,
    ).animate(outgoing);
  }

  @override
  void didUpdateWidget(covariant ShellNavigatorContainer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final int nextIndex = widget.navigationShell.currentIndex;
    if (nextIndex == _currentIndex) return;
    _direction = nextIndex > _currentIndex ? 1 : -1;
    _outgoingIndex = _currentIndex;
    _currentIndex = nextIndex;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    if (_outgoingIndex == _currentIndex) return;
    setState(() => _outgoingIndex = _currentIndex);
  }

  @override
  Widget build(BuildContext context) {
    // The horizontal shift follows the reading direction.
    final int signed = Directionality.of(context) == TextDirection.rtl
        ? -_direction
        : _direction;
    final bool animate =
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        for (int index = 0; index < widget.children.length; index++)
          _branch(index, signed, animate),
      ],
    );
  }

  Widget _branch(int index, int signed, bool animate) {
    final bool isCurrent = index == _currentIndex;
    final bool isOutgoing = index == _outgoingIndex && !isCurrent;
    final bool visible = isCurrent || isOutgoing;

    Widget content = widget.children[index];
    final List<ScrollController>? controllers = widget.scrollControllers;
    if (controllers != null && index < controllers.length) {
      content = PrimaryScrollController(
        controller: controllers[index],
        child: content,
      );
    }

    if (animate && isCurrent && _controller.value < 1) {
      content = AnimatedBuilder(
        animation: _controller,
        child: content,
        builder: (BuildContext context, Widget? child) {
          return Opacity(
            opacity: _incomingOpacity.value,
            child: Transform.translate(
              offset: Offset(_incomingShift.value * signed, 0),
              child: child,
            ),
          );
        },
      );
    } else if (animate && isOutgoing) {
      content = AnimatedBuilder(
        animation: _controller,
        child: content,
        builder: (BuildContext context, Widget? child) {
          return Opacity(
            opacity: _outgoingOpacity.value,
            child: Transform.translate(
              offset: Offset(_outgoingShift.value * signed, 0),
              child: child,
            ),
          );
        },
      );
    }

    // Every branch keeps its own focus scope. A hidden tab is removed from
    // the focus tree, so a search field left in it can never take or keep the
    // primary focus (and the keyboard) while another tab is on screen.
    return Offstage(
      offstage: !visible,
      child: TickerMode(
        enabled: isCurrent,
        child: TabFocusScope(
          active: isCurrent,
          child: IgnorePointer(ignoring: !isCurrent, child: content),
        ),
      ),
    );
  }
}
