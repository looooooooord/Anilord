import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';

/// What the app knows about the network right now.
enum NetworkState { unknown, online, offline }

/// The app's single answer to «is there internet?».
///
/// [wifi] is the *link* the device is on, which the data saver and a
/// «downloads on Wi-Fi only» rule need; the platform reports it without any
/// traffic. Whether the internet actually answers is the checker's job, so a
/// blocked catalogue or a failing source never looks like an offline phone.
@immutable
class NetworkStatus {
  const NetworkStatus({
    this.state = NetworkState.unknown,
    this.wifi = false,
    this.changedAt,
  });

  final NetworkState state;
  final bool wifi;
  final DateTime? changedAt;

  /// Unknown counts as online: a phone that has not answered yet must not have
  /// its forms disabled or its cached content hidden.
  bool get offline => state == NetworkState.offline;

  NetworkStatus copyWith({
    NetworkState? state,
    bool? wifi,
    DateTime? changedAt,
  }) => NetworkStatus(
    state: state ?? this.state,
    wifi: wifi ?? this.wifi,
    changedAt: changedAt ?? this.changedAt,
  );

  @override
  bool operator ==(Object other) =>
      other is NetworkStatus &&
      other.state == state &&
      other.wifi == wifi &&
      other.changedAt == changedAt;

  @override
  int get hashCode => Object.hash(state, wifi, changedAt);
}

final networkStatusProvider =
    NotifierProvider<NetworkStatusController, NetworkStatus>(
      NetworkStatusController.new,
    );

/// Keeps [networkStatusProvider] in step with the device without polling hard:
/// the checker watches its own interval, a change is debounced so a weak
/// network does not flicker, and the whole watch stops while the app is in the
/// background (the platform still holds the last answer).
class NetworkStatusController extends Notifier<NetworkStatus>
    with WidgetsBindingObserver {
  static const Duration _settle = Duration(milliseconds: 700);

  StreamSubscription<InternetStatus>? _internet;
  StreamSubscription<List<ConnectivityResult>>? _links;
  Timer? _debounce;
  Timer? _retry;
  bool _watching = false;
  NetworkState _pending = NetworkState.unknown;

  @override
  NetworkStatus build() {
    WidgetsBinding.instance.addObserver(this);
    ref.onDispose(() {
      WidgetsBinding.instance.removeObserver(this);
      _stop();
    });
    _start();
    // The first answer decides the offline notice and every gated action, so
    // it is asked for now instead of waiting for the checker's first change.
    unawaited(refresh());
    _armRetry();
    return const NetworkStatus();
  }

  /// If the checker could not be opened or never answered (a platform plugin
  /// missing from this build, a stream that died), keep asking instead of
  /// staying «unknown» for the whole session.
  void _armRetry() {
    _retry?.cancel();
    _retry = Timer.periodic(const Duration(seconds: 20), (_) {
      if (_internet == null) {
        _watching = false;
        _start();
      }
      if (_internet == null || state.state == NetworkState.unknown) {
        unawaited(refresh());
      }
    });
  }

  void _start() {
    if (_watching) return;
    _watching = true;
    try {
      _internet = InternetConnection().onStatusChange.listen((
        InternetStatus status,
      ) {
        _pending = status == InternetStatus.connected
            ? NetworkState.online
            : NetworkState.offline;
        _schedule();
      });
    } on Object {
      // No checker on this platform: the state stays unknown (which is
      // treated as online) instead of guessing.
      _watching = false;
    }
    try {
      _links = Connectivity().onConnectivityChanged.listen((
        List<ConnectivityResult> results,
      ) {
        _applyWifi(_isWifi(results));
        // A link that just appeared (or changed) is the moment to ask the
        // internet again: the platform can have been offline while Wi-Fi was
        // on and switched upstream without the checker seeing it.
        if (results.isNotEmpty) unawaited(refresh());
      });
    } on Object {
      // Without the link type the Wi-Fi flag keeps its last answer.
    }
  }

  void _stop() {
    _debounce?.cancel();
    _debounce = null;
    _retry?.cancel();
    _retry = null;
    _internet?.cancel();
    _internet = null;
    _links?.cancel();
    _links = null;
    _watching = false;
  }

  static bool _isWifi(List<ConnectivityResult> results) =>
      results.contains(ConnectivityResult.wifi) ||
      results.contains(ConnectivityResult.ethernet);

  void _applyWifi(bool wifi) {
    if (state.wifi == wifi) return;
    state = state.copyWith(wifi: wifi);
  }

  /// A change is only believed once the network has stopped flapping.
  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(_settle, () {
      if (_pending == state.state) return;
      state = state.copyWith(state: _pending, changedAt: DateTime.now());
    });
  }

  /// Reads the network once, for a resume or a retry that cannot wait for the
  /// next change event.
  Future<void> refresh() async {
    try {
      final bool online = await InternetConnection().hasInternetAccess;
      _pending = online ? NetworkState.online : NetworkState.offline;
      _schedule();
    } on Object {
      // Keep the last answer.
    }
    try {
      _applyWifi(_isWifi(await Connectivity().checkConnectivity()));
    } on Object {
      // Keep the last answer.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _start();
      _armRetry();
      unawaited(refresh());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _stop();
    }
  }
}

/// Whether the device is certainly offline right now.
final offlineProvider = Provider<bool>(
  (Ref ref) => ref.watch(networkStatusProvider).offline,
);
