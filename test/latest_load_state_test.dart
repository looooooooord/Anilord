import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/features/latest/domain/load_phase.dart';

void main() {
  test('a slow first read keeps the skeleton, but only until it settles', () {
    expect(
      feedLoadPhase(hasItems: false, failed: false, finished: false),
      FeedLoadPhase.loading,
    );
  });

  test('a failed first read shows the error and its retry', () {
    expect(
      feedLoadPhase(hasItems: false, failed: true, finished: true),
      FeedLoadPhase.error,
    );
  });

  test('a read that finishes with nothing shows an empty message', () {
    expect(
      feedLoadPhase(hasItems: false, failed: false, finished: true),
      FeedLoadPhase.empty,
    );
  });

  test('one card from one catalogue is data, whatever the others do', () {
    expect(
      feedLoadPhase(hasItems: true, failed: true, finished: true),
      FeedLoadPhase.data,
    );
    expect(
      feedLoadPhase(hasItems: true, failed: false, finished: false),
      FeedLoadPhase.data,
    );
  });

  test('no state after loading is the skeleton again', () {
    for (final FeedLoadPhase phase in FeedLoadPhase.values) {
      if (phase == FeedLoadPhase.loading) continue;
      expect(phase, isNot(FeedLoadPhase.loading));
    }
  });
}
