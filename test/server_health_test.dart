import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/core/sources/server_health.dart';

String _id(String value) => value;

void main() {
  late DateTime now;
  late ServerHealth health;

  setUp(() {
    now = DateTime(2026, 5, 1, 12);
    health = ServerHealth(clock: () => now);
  });

  void succeed(String server, {int speed = 8 * 1024 * 1024}) {
    health.recordSuccess(
      sourceId: 's',
      serverId: server,
      network: NetworkKind.wifi,
      startLatency: const Duration(milliseconds: 120),
      throughputBps: speed,
    );
  }

  group('smart server', () {
    test('an unknown ranking keeps the published order', () {
      final List<String> ranked = health.rank<String>(
        servers: <String>['a', 'b', 'c'],
        sourceId: 's',
        idOf: _id,
        network: NetworkKind.wifi,
      );
      expect(ranked, <String>['a', 'b', 'c']);
    });

    test('a fast, reliable server moves in front and the rest follow', () {
      for (int index = 0; index < 4; index++) {
        succeed('c');
      }
      health.recordFailure(
        sourceId: 's',
        serverId: 'b',
        network: NetworkKind.wifi,
      );

      final List<String> ranked = health.rank<String>(
        servers: <String>['a', 'b', 'c'],
        sourceId: 's',
        idOf: _id,
        network: NetworkKind.wifi,
      );
      expect(ranked.first, 'c');
      expect(ranked.last, 'b');
    });

    test('a server that just failed drops behind one that works', () {
      succeed('a');
      for (int index = 0; index < 3; index++) {
        health.recordFailure(
          sourceId: 's',
          serverId: 'b',
          network: NetworkKind.wifi,
        );
      }
      final List<String> ranked = health.rank<String>(
        servers: <String>['b', 'a'],
        sourceId: 's',
        idOf: _id,
        network: NetworkKind.wifi,
      );
      expect(ranked, <String>['a', 'b']);
    });

    test('the toggle off returns the original order untouched', () {
      for (int index = 0; index < 4; index++) {
        succeed('b');
      }
      final List<String> ranked = health.rank<String>(
        servers: <String>['a', 'b'],
        sourceId: 's',
        idOf: _id,
        network: NetworkKind.wifi,
        smart: false,
      );
      expect(ranked, <String>['a', 'b']);
    });

    test('Wi-Fi and mobile data never share a score', () {
      for (int index = 0; index < 4; index++) {
        succeed('b');
      }
      final double onWifi = health.scoreOf(
        sourceId: 's',
        serverId: 'b',
        network: NetworkKind.wifi,
      );
      final double onMobile = health.scoreOf(
        sourceId: 's',
        serverId: 'b',
        network: NetworkKind.mobile,
      );
      expect(onWifi, greaterThan(onMobile));
    });

    test('two sources never share a score for the same server', () {
      for (int index = 0; index < 4; index++) {
        succeed('b');
      }
      expect(
        health.scoreOf(
          sourceId: 's',
          serverId: 'b',
          network: NetworkKind.wifi,
        ),
        greaterThan(
          health.scoreOf(
            sourceId: 'other',
            serverId: 'b',
            network: NetworkKind.wifi,
          ),
        ),
      );
    });

    test('a day-old failure fades against fresh success', () {
      health.recordFailure(
        sourceId: 's',
        serverId: 'b',
        network: NetworkKind.wifi,
      );
      now = now.add(const Duration(days: 2));
      succeed('b');
      succeed('b');

      final List<String> ranked = health.rank<String>(
        servers: <String>['a', 'b'],
        sourceId: 's',
        idOf: _id,
        network: NetworkKind.wifi,
      );
      expect(ranked.first, 'b');
    });

    test('a server with stalls scores below one without', () {
      succeed('a');
      for (int index = 0; index < 3; index++) {
        health.recordSuccess(
          sourceId: 's',
          serverId: 'b',
          network: NetworkKind.wifi,
          throughputBps: 8 * 1024 * 1024,
          stalled: true,
        );
      }

      final double plain = health.scoreOf(
        sourceId: 's',
        serverId: 'a',
        network: NetworkKind.wifi,
      );
      final double stalled = health.scoreOf(
        sourceId: 's',
        serverId: 'b',
        network: NetworkKind.wifi,
      );
      expect(plain, greaterThan(stalled));
    });

    test('the stored model never holds a host or a url', () {
      health.recordSuccess(
        sourceId: 's',
        serverId: 'server-1',
        network: NetworkKind.wifi,
        throughputBps: 1024,
      );
      final String encoded = health.encode();
      expect(encoded.contains('http'), isFalse);
      expect(encoded.contains('server-1'), isFalse);
      // Every key is an internal 8-digit hash, not a name.
      final Map<String, dynamic> decoded =
          jsonDecode(encoded) as Map<String, dynamic>;
      expect(decoded.keys.every((String k) => RegExp(r'^[0-9a-f]{8}$').hasMatch(k)), isTrue);
    });

    test('the model survives a round trip through storage', () {
      for (int index = 0; index < 3; index++) {
        succeed('b');
      }
      final ServerHealth copy = ServerHealth.decode(health.encode());
      expect(
        copy.scoreOf(
          sourceId: 's',
          serverId: 'b',
          network: NetworkKind.wifi,
        ),
        greaterThan(
          copy.scoreOf(
            sourceId: 's',
            serverId: 'a',
            network: NetworkKind.wifi,
          ),
        ),
      );
    });

    test('a damaged stored value is ignored', () {
      final ServerHealth copy = ServerHealth.decode('not json');
      expect(
        copy.scoreOf(
          sourceId: 's',
          serverId: 'a',
          network: NetworkKind.wifi,
        ),
        greaterThan(0),
      );
    });
  });
}
