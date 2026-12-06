import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The four destinations of the shell, in branch order.
enum AppTab { latest, explore, library, settings }

/// What a tab exposes to the shell: how to return to its top, and whether it
/// is scrolled far enough for the floating «back to top» button.
@immutable
class ScrollTopHandle {
  const ScrollTopHandle({
    required this.scrollToTop,
    required this.deep,
    this.dispose,
  });

  final Future<void> Function() scrollToTop;
  final ValueListenable<bool> deep;

  /// Releases the notifier the tab owns, when it owns one.
  final VoidCallback? dispose;
}

/// The one place a tab registers its scroll behaviour, so a tap on the active
/// tab and the floating button never need to know which screen is showing.
class ScrollTopHub extends ChangeNotifier {
  final Map<AppTab, ScrollTopHandle> _handles = <AppTab, ScrollTopHandle>{};
  final ValueNotifier<AppTab> active = ValueNotifier<AppTab>(AppTab.latest);

  ScrollTopHandle? get current => _handles[active.value];

  void register(AppTab tab, ScrollTopHandle handle) {
    final ScrollTopHandle? previous = _handles[tab];
    if (previous != null && !identical(previous, handle)) previous.dispose?.call();
    _handles[tab] = handle;
    notifyListeners();
  }

  void unregister(AppTab tab, ScrollTopHandle handle) {
    if (!identical(_handles[tab], handle)) return;
    _handles.remove(tab);
    handle.dispose?.call();
    notifyListeners();
  }

  Future<void> request() async => current?.scrollToTop();

  void select(AppTab tab) {
    if (active.value == tab) return;
    active.value = tab;
    notifyListeners();
  }

  @override
  void dispose() {
    for (final ScrollTopHandle handle in _handles.values) {
      handle.dispose?.call();
    }
    _handles.clear();
    active.dispose();
    super.dispose();
  }
}

final scrollTopHubProvider = Provider<ScrollTopHub>((Ref ref) {
  final ScrollTopHub hub = ScrollTopHub();
  ref.onDispose(hub.dispose);
  return hub;
});

/// Which tab to open on launch: the stored one, unless the app was opened by a
/// deep link (any path other than the shell root) or this device restored it
/// before.
int? lastTabToRestore({
  required int? saved,
  required bool restored,
  required String path,
}) {
  if (restored || saved == null) return null;
  const Set<String> roots = <String>{'/latest', '/', ''};
  if (!roots.contains(path)) return null;
  return saved;
}
