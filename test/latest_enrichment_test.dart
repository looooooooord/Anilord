import 'dart:async';

import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/latest_enricher.dart';
import 'package:anilord/core/sources/models/anime_details.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/features/latest/presentation/widgets/hero_carousel.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeRepository extends Fake implements AnimeRepository {
  final List<String> cancelledTags = <String>[];
  final List<String> releasedTags = <String>[];
  int detailsCalls = 0;
  Completer<AnimeDetails>? detailsGate;

  @override
  Future<AnimeDetails> details(AnimeRef ref, {String? cancelTag}) {
    detailsCalls++;
    return (detailsGate ??= Completer<AnimeDetails>()).future;
  }

  @override
  void cancelTag(String tag) => cancelledTags.add(tag);

  @override
  void releaseTag(String tag) => releasedTags.add(tag);
}

LatestEpisode _item(String anime) => LatestEpisode(
  animeRef: AnimeRef(sourceId: 's', key: anime),
  animeTitle: anime,
  episodeRef: EpisodeRef(sourceId: 's', animeKey: anime, key: 'ep1'),
  episodeNumber: 1,
  coverUrl: '',
);

void main() {
  test('enrichment coalesces per work and cancels only when the last subscriber leaves', () async {
    final _FakeRepository repository = _FakeRepository();
    final LatestEnricher enricher = LatestEnricher(repository);
    final LatestEnrichmentHandle first = enricher.start(
      _item('same'),
      visible: true,
      tag: 'enrich:same:1',
    );
    final LatestEnrichmentHandle second = enricher.start(
      _item('same'),
      visible: true,
      tag: 'enrich:same:2',
    );
    await Future<void>.delayed(Duration.zero);
    expect(repository.detailsCalls, 1);

    first.cancel();
    expect(repository.cancelledTags, isEmpty);
    expect(enricher.pendingWorkCount, 1);
    // The remaining subscriber still gets its answer.
    final AnimeDetails details = AnimeDetails(
      summary: const AnimeSummaryStub().build(),
    );
    repository.detailsGate!.complete(details);
    final LatestEpisode result = await second.result;
    expect(result.animeTitle, 'same');
    expect(repository.releasedTags, contains('enrich:same:1'));

    final _FakeRepository repository2 = _FakeRepository();
    final LatestEnricher enricher2 = LatestEnricher(repository2);
    final LatestEnrichmentHandle only = enricher2.start(
      _item('other'),
      tag: 'enrich:other:1',
    );
    await Future<void>.delayed(Duration.zero);
    expect(repository2.detailsCalls, 1);
    only.cancel();
    expect(repository2.cancelledTags, <String>['enrich:other:1']);
    expect(enricher2.pendingWorkCount, 0);
  });

  test('enrichment queues background after visible and limits concurrency', () async {
    final _FakeRepository repository = _FakeRepository();
    final LatestEnricher enricher = LatestEnricher(repository);
    expect(enricher.activeLimit, LatestEnricher.startConcurrent);
    for (int i = 0; i < 4; i++) {
      enricher.start(_item('v$i'), visible: true, tag: 'v$i');
    }
    for (int i = 0; i < 3; i++) {
      enricher.start(_item('b$i'), visible: false, tag: 'b$i');
    }
    await Future<void>.delayed(Duration.zero);
    expect(repository.detailsCalls, LatestEnricher.startConcurrent);
    expect(enricher.pendingWorkCount, 7);
    expect(enricher.activeCount, LatestEnricher.startConcurrent);
  });

  test('hero carousel autoplay stops when hidden, touched or paused', () {
    expect(
      heroCarouselAutoplay(
        itemCount: 3,
        touching: false,
        tickerEnabled: true,
        resumed: true,
      ),
      isTrue,
    );
    expect(
      heroCarouselAutoplay(
        itemCount: 3,
        touching: false,
        tickerEnabled: false,
        resumed: true,
      ),
      isFalse,
    );
    expect(
      heroCarouselAutoplay(
        itemCount: 3,
        touching: false,
        tickerEnabled: true,
        resumed: false,
      ),
      isFalse,
    );
    expect(
      heroCarouselAutoplay(
        itemCount: 3,
        touching: true,
        tickerEnabled: true,
        resumed: true,
      ),
      isFalse,
    );
    expect(
      heroCarouselAutoplay(
        itemCount: 1,
        touching: false,
        tickerEnabled: true,
        resumed: true,
      ),
      isFalse,
    );
  });
}

class AnimeSummaryStub {
  const AnimeSummaryStub();
  AnimeSummary build() => const AnimeSummary(
    ref: AnimeRef(sourceId: 's', key: 'same'),
    title: 'same',
    coverUrl: '',
  );
}
