import 'package:anilord/core/sources/models/anime_details.dart';
import 'package:anilord/core/sources/models/anime_filters.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/sources/models/paged_result.dart';
import 'package:anilord/core/sources/models/video_stream.dart';

/// One catalogue behind the app's single content contract.
///
/// The interface never sees which catalogue answered: every screen works with
/// the unified models only.
abstract interface class AnimeSource {
  /// Internal identifier used to route a handle back to its catalogue.
  String get id;

  /// Which filters this catalogue applies itself.
  FilterCapabilities get filterCapabilities;

  /// Whether [url] is a real cover for this catalogue, not an empty value or
  /// a generic placeholder image the source serves instead of artwork.
  bool isRealCover(String? url);

  Future<PagedResult<LatestEpisode>> getLatestEpisodes(int page);

  /// Popular titles, used for the hero and the suggestions.
  Future<PagedResult<AnimeSummary>> getFeatured(int page);

  Future<PagedResult<AnimeSummary>> search(
    String query,
    AnimeFilters filters,
    int page,
  );

  Future<AnimeDetails> getDetails(AnimeRef ref);

  Future<List<Episode>> getEpisodes(AnimeRef ref);

  Future<List<VideoServer>> getServers(EpisodeRef ref);
}
