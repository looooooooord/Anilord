import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/core/system/connectivity_provider.dart';

void main() {
  test('an unknown network counts as online', () {
    // A phone that has not answered yet must not hide cached content or
    // disable a form.
    expect(const NetworkStatus().offline, isFalse);
    expect(const NetworkStatus(state: NetworkState.online).offline, isFalse);
    expect(const NetworkStatus(state: NetworkState.offline).offline, isTrue);
  });

  test('the link type is carried beside the internet answer', () {
    const NetworkStatus wifi = NetworkStatus(
      state: NetworkState.online,
      wifi: true,
    );
    expect(wifi.copyWith(state: NetworkState.offline).wifi, isTrue);
    expect(wifi.copyWith(wifi: false).state, NetworkState.online);
  });
}
