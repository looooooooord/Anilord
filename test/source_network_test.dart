import 'dart:async';

import 'package:anilord/core/sources/failures/anime_failure.dart';
import 'package:anilord/core/sources/support/source_network.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DateTime now;
  late List<Duration> delays;

  Future<void> fakeDelay(Duration duration) async {
    delays.add(duration);
    now = now.add(duration);
  }

  setUp(() {
    now = DateTime(2026, 1, 1, 12);
    delays = <Duration>[];
  });

  test('identical concurrent requests share one future', () async {
    final SourceNetwork network = SourceNetwork(
      delay: fakeDelay,
      clock: () => now,
      jitter: () => 0,
    );
    final Completer<int> gate = Completer<int>();
    var calls = 0;
    Future<int> run() => network.run<int>(
      sourceId: 'a',
      operation: 'feed',
      dedupeKey: 'page0',
      run: () {
        calls++;
        return gate.future;
      },
    );
    final Future<int> first = run();
    final Future<int> second = run();
    expect(network.inFlightCount, 1);
    gate.complete(7);
    expect(await first, 7);
    expect(await second, 7);
    expect(calls, 1);
    expect(network.inFlightCount, 0);
  });

  test(
    'retries transient failures with exponential backoff and jitter',
    () async {
      final SourceNetwork network = SourceNetwork(
        policy: const SourcePolicy(
          minInterval: Duration.zero,
          burst: 0,
          maxAttempts: 3,
          retryBaseDelay: Duration(milliseconds: 100),
        ),
        delay: fakeDelay,
        clock: () => now,
        jitter: () => 0.5,
      );
      var attempts = 0;
      final String value = await network.run<String>(
        sourceId: 'a',
        operation: 'get',
        run: () async {
          attempts++;
          if (attempts < 3) throw const NetworkFailure();
          return 'ok';
        },
      );
      expect(value, 'ok');
      expect(attempts, 3);
      expect(delays, <Duration>[
        const Duration(milliseconds: 150),
        const Duration(milliseconds: 250),
      ]);
    },
  );

  test('does not retry a 4xx / not-found error', () async {
    final SourceNetwork network = SourceNetwork(
      policy: const SourcePolicy(
        minInterval: Duration.zero,
        burst: 0,
        maxAttempts: 3,
      ),
      delay: fakeDelay,
      clock: () => now,
    );
    var attempts = 0;
    await expectLater(
      network.run<String>(
        sourceId: 'a',
        operation: 'get',
        run: () async {
          attempts++;
          throw const NotFoundFailure();
        },
      ),
      throwsA(isA<NotFoundFailure>()),
    );
    expect(attempts, 1);
    expect(delays, isEmpty);
  });

  test('circuit opens after repeated failures, probes once, closes on success', () async {
    final SourceNetwork network = SourceNetwork(
      policy: const SourcePolicy(
        minInterval: Duration.zero,
        burst: 0,
        maxConcurrent: 2,
        failureThreshold: 2,
        baseCooldown: Duration(seconds: 10),
        maxCooldown: Duration(seconds: 60),
        maxAttempts: 1,
      ),
      delay: fakeDelay,
      clock: () => now,
    );
    Future<void> failing() => network.run<void>(
      sourceId: 'a',
      operation: 'get',
      run: () async => throw const NetworkFailure(),
    );
    for (var i = 0; i < 2; i++) {
      await expectLater(failing(), throwsA(isA<NetworkFailure>()));
    }
    expect(network.isCircuitOpen('a'), isTrue);
    var calls = 0;
    await expectLater(
      network.run<String>(
        sourceId: 'a',
        operation: 'get',
        run: () async {
          calls++;
          return 'never';
        },
      ),
      throwsA(isA<SourceUnavailableFailure>()),
    );
    expect(calls, 0, reason: 'an open circuit costs nothing');

    // Other sources stay unaffected.
    final String other = await network.run<String>(
      sourceId: 'b',
      operation: 'get',
      run: () async => 'b',
    );
    expect(other, 'b');

    now = now.add(const Duration(seconds: 11));
    expect(network.isCircuitOpen('a'), isFalse);

    // Half-open: a single probe is allowed; a concurrent second request waits.
    final Completer<String> probe = Completer<String>();
    final Future<String> first = network.run<String>(
      sourceId: 'a',
      operation: 'get',
      run: () => probe.future,
    );
    await expectLater(
      network.run<String>(
        sourceId: 'a',
        operation: 'get',
        run: () async => 'second',
      ),
      throwsA(isA<SourceUnavailableFailure>()),
    );
    probe.complete('alive');
    expect(await first, 'alive');
    expect(network.isCircuitOpen('a'), isFalse);
  });

  test('rate limits bursts per source and queues with priority', () async {
    final SourceNetwork network = SourceNetwork(
      policy: const SourcePolicy(
        minInterval: Duration(milliseconds: 100),
        burst: 1,
        maxConcurrent: 1,
        maxAttempts: 1,
      ),
      maxGlobalConcurrent: 1,
      delay: fakeDelay,
      clock: () => now,
      jitter: () => 0,
    );
    final List<String> order = <String>[];
    final Completer<void> firstGate = Completer<void>();
    final Future<void> first = network.run<void>(
      sourceId: 'a',
      operation: 'feed',
      run: () async {
        order.add('first');
        await firstGate.future;
      },
    );
    await Future<void>.delayed(Duration.zero);
    final Future<void> low = network.run<void>(
      sourceId: 'b',
      operation: 'prefetch',
      priority: RequestPriority.prefetch,
      run: () async => order.add('prefetch'),
    );
    final Future<void> high = network.run<void>(
      sourceId: 'a',
      operation: 'visible',
      priority: RequestPriority.visible,
      run: () async => order.add('visible'),
    );
    final Future<void> highTwo = network.run<void>(
      sourceId: 'b',
      operation: 'visible',
      priority: RequestPriority.visible,
      run: () async => order.add('visible2'),
    );
    firstGate.complete();
    await Future.wait(<Future<void>>[first, low, high, highTwo]);
    expect(order.first, 'first');
    expect(order.indexOf('prefetch'), order.length - 1);
    expect(delays, contains(const Duration(milliseconds: 100)));
  });
}
