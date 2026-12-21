import 'package:anilord/core/sources/models/anime_filters.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Carries a filter from another screen into the Explore tab. The request is
/// consumed once, so opening Explore later starts clean again.
class ExploreRequestController extends Notifier<AnimeFilters?> {
  @override
  AnimeFilters? build() => null;

  void request(AnimeFilters filters) => state = filters;

  void consume() => state = null;
}

final exploreRequestProvider =
    NotifierProvider<ExploreRequestController, AnimeFilters?>(
      ExploreRequestController.new,
    );
