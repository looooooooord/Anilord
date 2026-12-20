import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/features/explore/domain/search_state.dart';

AnimeSummary _anime(String title) => AnimeSummary(
  ref: AnimeRef(sourceId: 's', key: title),
  title: title,
  coverUrl: '',
);

void main() {
  group('search state machine', () {
    test('starts loading, becomes partial on first source', () {
      final SearchStateMachine machine = SearchStateMachine();
      final SearchState start = machine.begin(
        query: 'naruto',
        sources: <String>['a', 'b'],
      );
      expect(start.phase, SearchPhase.loading);
      expect(start.isPending, isTrue);

      final SearchState? partial = machine.sourceResult(
        start.generation,
        'a',
        <AnimeSummary>[_anime('Naruto')],
      );
      expect(partial!.phase, SearchPhase.partial);
      expect(partial.items.single.title, 'Naruto');
      expect(partial.isPending, isTrue);
    });

    test('never shows empty while any source is still pending', () {
      final SearchStateMachine machine = SearchStateMachine();
      final SearchState start = machine.begin(
        query: 'naruto',
        sources: <String>['a', 'b'],
      );
      final SearchState? afterEmpty = machine.sourceResult(
        start.generation,
        'a',
        const <AnimeSummary>[],
      );
      expect(afterEmpty!.isEmpty, isFalse);
      expect(afterEmpty.phase, SearchPhase.loading);

      final SearchState? finished = machine.sourceFailed(
        start.generation,
        'b',
      );
      expect(finished!.phase, SearchPhase.empty);
      expect(finished.isEmpty, isTrue);
    });

    test('empty only when every source finished with no items', () {
      final SearchStateMachine machine = SearchStateMachine();
      final SearchState start = machine.begin(
        query: 'nothing',
        sources: <String>['a', 'b'],
      );
      machine.sourceFailed(start.generation, 'a');
      final SearchState? done = machine.sourceResult(
        start.generation,
        'b',
        const <AnimeSummary>[],
      );
      expect(done!.phase, SearchPhase.empty);
    });

    test('error when every source failed', () {
      final SearchStateMachine machine = SearchStateMachine();
      final SearchState start = machine.begin(
        query: 'naruto',
        sources: <String>['a', 'b'],
      );
      machine.sourceFailed(start.generation, 'a');
      final SearchState? done = machine.sourceFailed(start.generation, 'b');
      expect(done!.phase, SearchPhase.error);
    });

    test('timeout ends loading and keeps what arrived', () {
      final SearchStateMachine machine = SearchStateMachine();
      final SearchState start = machine.begin(
        query: 'naruto',
        sources: <String>['a', 'b'],
      );
      final SearchState? before = machine.seedCached(
        start.generation,
        <AnimeSummary>[_anime('Naruto')],
      );
      expect(before!.phase, SearchPhase.partial);
      expect(before.hasCached, isTrue);

      final SearchState? timedOut = machine.timeout(start.generation);
      expect(timedOut!.phase, SearchPhase.results);
      expect(timedOut.items.single.title, 'Naruto');
      expect(timedOut.timedOut, isTrue);
    });

    test('timeout with nothing arrived becomes error or empty, not loading', () {
      final SearchStateMachine machine = SearchStateMachine();
      final SearchState start = machine.begin(
        query: 'naruto',
        sources: <String>['a'],
      );
      final SearchState? timedOut = machine.timeout(start.generation);
      expect(timedOut!.isPending, isFalse);
      expect(timedOut.isLoading, isFalse);
      expect(
        timedOut.phase,
        anyOf(SearchPhase.error, SearchPhase.empty),
      );
    });

    test('a late answer from an older query is ignored', () {
      final SearchStateMachine machine = SearchStateMachine();
      final SearchState first = machine.begin(
        query: 'naruto',
        sources: <String>['a'],
      );
      final SearchState second = machine.begin(
        query: 'bleach',
        sources: <String>['a'],
      );
      final SearchState? stale = machine.sourceResult(
        first.generation,
        'a',
        <AnimeSummary>[_anime('Naruto')],
      );
      expect(stale, isNull);
      expect(machine.state.query, 'bleach');
      expect(machine.state.generation, second.generation);
      expect(machine.state.phase, SearchPhase.loading);

      final SearchState? fresh = machine.sourceResult(
        second.generation,
        'a',
        <AnimeSummary>[_anime('Bleach')],
      );
      expect(fresh!.phase, SearchPhase.results);
      expect(fresh.items.single.title, 'Bleach');
    });

    test('cancel returns to idle', () {
      final SearchStateMachine machine = SearchStateMachine();
      machine.begin(query: 'naruto', sources: <String>['a']);
      final SearchState? idle = machine.cancel();
      expect(idle!.phase, SearchPhase.idle);
      expect(idle.items, isEmpty);
    });
  });
}
