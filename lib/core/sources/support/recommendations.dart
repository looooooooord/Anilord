/// Pure recommendation ranking for «قد يعجبك أيضاً».
///
/// Group 1: same franchise, same source (seasons, movies, OVA/ONA, specials).
/// Group 2: same franchise from other sources (dubbed / alternative versions).
/// Group 3: similar works by genre and tag overlap from the same source, only
/// while fewer than six items remain. Candidates below the threshold are
/// dropped; nothing unrelated is used as filler.
library;

import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/sources/models/anime_details.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/support/title_normalization.dart';

enum RecommendationGroup { sameSourceFranchise, otherSource, similar }

class RecommendationItem {
  const RecommendationItem({
    required this.anime,
    required this.group,
  });

  final AnimeSummary anime;
  final RecommendationGroup group;
}

class RecommendationGroups {
  const RecommendationGroups({
    this.sameSource = const <AnimeSummary>[],
    this.otherSources = const <AnimeSummary>[],
    this.similar = const <AnimeSummary>[],
  });

  final List<AnimeSummary> sameSource;
  final List<AnimeSummary> otherSources;
  final List<AnimeSummary> similar;

  List<AnimeSummary> get merged => <AnimeSummary>[
    ...sameSource,
    ...otherSources,
    ...similar,
  ];
}

class _Profile {
  _Profile(AnimeDetails details)
    : summary = details.summary,
      keys = franchiseKeysOfSummary(details.summary),
      type = detectAnimeType(
        sourceType: details.summary.type,
        title: details.summary.title,
      ),
      tags = normalizedTags(<String>[
        ...details.summary.genres,
      ]),
      studio = (details.studio?.trim().isEmpty ?? true)
          ? null
          : foldTitle(details.studio!.trim());

  final AnimeSummary summary;
  final Set<String> keys;
  final AnimeType type;
  final Set<String> tags;
  final String? studio;
}

class _Candidate {
  _Candidate({
    required this.anime,
    required this.info,
    required this.type,
    required this.tags,
    required this.relationOrder,
    required this.relationData,
  });

  final AnimeSummary anime;
  final TitleInfo info;
  final AnimeType type;
  final Set<String> tags;
  final int? relationOrder;
  final bool relationData;

  String get sourceId => anime.ref.sourceId;
}

_Candidate _candidateOf(AnimeSummary anime, {int? relationOrder, bool relationData = false}) {
  final TitleInfo info = parseTitle(anime.title);
  return _Candidate(
    anime: anime,
    info: info,
    type: detectAnimeType(sourceType: anime.type, title: anime.title),
    tags: normalizedTags(anime.genres),
    relationOrder: relationOrder,
    relationData: relationData,
  );
}

bool _sameFranchise(
  _Profile subject,
  _Candidate candidate, {
  required bool otherSource,
}) {
  if (candidate.relationData && !otherSource) return true;
  final Set<String> candidateKeys = franchiseKeysOfSummary(candidate.anime);
  if (candidateKeys.intersection(subject.keys).isNotEmpty) return true;
  for (final String left in subject.keys) {
    for (final String right in candidateKeys) {
      if (left.length < 2 || right.length < 2) continue;
      final double score = titleSimilarity(left, right);
      if (score >= (otherSource ? 0.92 : 0.88)) return true;
      // A long base fully contained in the other title, e.g. «Naruto» and
      // «Naruto Shippuden», is the same franchise only when the overlap is a
      // whole word and the remaining part is a subtitle, not a new work.
      if (score >= 0.72 &&
          (left.contains(right) || right.contains(left)) &&
          (left.length >= 6 && right.length >= 6)) {
        return true;
      }
    }
  }
  return false;
}

int _categoryOf(_Candidate candidate) {
  if (candidate.type == AnimeType.movie) return 1;
  if (candidate.type == AnimeType.ova || candidate.type == AnimeType.ona) {
    return 2;
  }
  if (candidate.type == AnimeType.special) return 3;
  return 0;
}

int _seasonOf(_Candidate candidate) {
  if (candidate.type == AnimeType.movie ||
      candidate.type == AnimeType.ova ||
      candidate.type == AnimeType.ona ||
      candidate.type == AnimeType.special) {
    return 0;
  }
  return candidate.info.seasonNumber ?? 1;
}

int _yearOf(AnimeSummary anime) => anime.year ?? 9999;

bool _isDubbed(_Candidate candidate) =>
    candidate.anime.dubbed || candidate.info.dub;

int _compareFranchise(_Candidate a, _Candidate b) {
  final int category = _categoryOf(a).compareTo(_categoryOf(b));
  if (category != 0) return category;
  final int leftCategory = _categoryOf(a);
  if (leftCategory == 0) {
    final int season = _seasonOf(a).compareTo(_seasonOf(b));
    if (season != 0) return season;
  }
  final int year = _yearOf(a.anime).compareTo(_yearOf(b.anime));
  if (year != 0) return year;
  final int relation = (a.relationOrder ?? 9999).compareTo(
    b.relationOrder ?? 9999,
  );
  if (relation != 0) return relation;
  return a.anime.title.compareTo(b.anime.title);
}

int _compareOtherSource(_Candidate a, _Candidate b) {
  final int season = _seasonOf(a).compareTo(_seasonOf(b));
  if (season != 0) return season;
  final int dub = (_isDubbed(a) ? 0 : 1).compareTo(_isDubbed(b) ? 0 : 1);
  if (dub != 0) return dub;
  final int category = _categoryOf(a).compareTo(_categoryOf(b));
  if (category != 0) return category;
  final int year = _yearOf(a.anime).compareTo(_yearOf(b.anime));
  if (year != 0) return year;
  return (b.anime.rating ?? 0).compareTo(a.anime.rating ?? 0);
}

/// Ranks the same-source franchise entries: seasons, movies, OVA/ONA, specials.
List<AnimeSummary> rankSameSourceFranchise({
  required AnimeDetails subject,
  required List<AnimeSummary> candidates,
  ContentGate gate = ContentGate.open,
  int limit = 12,
}) {
  final _Profile profile = _Profile(subject);
  final Map<String, int> relationOrder = <String, int>{};
  for (int i = 0; i < subject.related.length; i++) {
    relationOrder[subject.related[i].ref.opaque] = i;
  }
  final Set<String> seenRefs = <String>{profile.summary.ref.opaque};
  final Set<String> seenSlots = <String>{};
  final List<_Candidate> matched = <_Candidate>[];
  for (final AnimeSummary anime in candidates) {
    if (anime.ref.sourceId != profile.summary.ref.sourceId) continue;
    if (anime.ref == profile.summary.ref) continue;
    if (!seenRefs.add(anime.ref.opaque)) continue;
    if (gate.hidesSummary(anime)) continue;
    final int? order = relationOrder[anime.ref.opaque];
    final _Candidate candidate = _candidateOf(
      anime,
      relationOrder: order,
      relationData: order != null,
    );
    if (!_sameFranchise(profile, candidate, otherSource: false)) continue;
    final String slot =
        '${candidate.sourceId}|${candidate.info.baseKey}|'
        '${_categoryOf(candidate)}|${_seasonOf(candidate)}|'
        '${_isDubbed(candidate) ? 'd' : 'n'}';
    if (!seenSlots.add(slot)) continue;
    matched.add(candidate);
  }
  matched.sort(_compareFranchise);
  return <AnimeSummary>[
    for (final _Candidate item in matched.take(limit)) item.anime,
  ];
}

/// Ranks dubbed / alternative versions of the same work from other sources.
List<AnimeSummary> rankOtherSourceVersions({
  required AnimeDetails subject,
  required Iterable<AnimeSummary> candidates,
  Iterable<AnimeSummary> exclude = const <AnimeSummary>[],
  ContentGate gate = ContentGate.open,
  int limit = 12,
}) {
  final _Profile profile = _Profile(subject);
  final Set<String> seenRefs = <String>{
    profile.summary.ref.opaque,
    for (final AnimeSummary item in exclude) item.ref.opaque,
  };
  final Set<String> subjectKeys = profile.keys;
  final int subjectSeason = _seasonOf(_candidateOf(profile.summary, relationData: false));
  final List<_Candidate> matched = <_Candidate>[];
  for (final AnimeSummary anime in candidates) {
    if (anime.ref.sourceId == profile.summary.ref.sourceId) continue;
    if (!seenRefs.add(anime.ref.opaque)) continue;
    if (gate.hidesSummary(anime)) continue;
    final _Candidate candidate = _candidateOf(anime);
    if (!_sameFranchise(profile, candidate, otherSource: true)) continue;
    // Type and season must agree: a movie is not season 2, an OVA is not the
    // TV series, and another season is a different entry.
    final bool typesMatch =
        candidate.type == profile.type ||
        candidate.type == AnimeType.unknown ||
        profile.type == AnimeType.unknown;
    if (!typesMatch) continue;
    final int season = _seasonOf(candidate);
    if (season != subjectSeason && subjectSeason != 0 && season != 0) continue;
    final bool altTitle = franchiseKeysOfSummary(anime).intersection(subjectKeys).isEmpty;
    if (altTitle) continue;
    matched.add(candidate);
  }
  matched.sort(_compareOtherSource);
  return <AnimeSummary>[
    for (final _Candidate item in matched.take(limit)) item.anime,
  ];
}

/// Similar works from the same source, by genre/tag overlap only.
List<AnimeSummary> rankSimilar({
  required AnimeDetails subject,
  required List<AnimeSummary> candidates,
  Iterable<AnimeSummary> exclude = const <AnimeSummary>[],
  ContentGate gate = ContentGate.open,
  int limit = 6,
  double minScore = 10,
}) {
  final _Profile profile = _Profile(subject);
  final Set<String> seenRefs = <String>{
    profile.summary.ref.opaque,
    for (final AnimeSummary item in exclude) item.ref.opaque,
  };
  final Set<String> seenSlots = <String>{};
  final List<({AnimeSummary anime, double score})> ranked =
      <({AnimeSummary anime, double score})>[];
  for (final AnimeSummary anime in candidates) {
    if (anime.ref.sourceId != profile.summary.ref.sourceId) continue;
    if (!seenRefs.add(anime.ref.opaque)) continue;
    if (gate.hidesSummary(anime)) continue;
    final _Candidate candidate = _candidateOf(anime);
    if (_sameFranchise(profile, candidate, otherSource: false)) continue;
    final int shared = candidate.tags.intersection(profile.tags).length;
    if (shared == 0) continue;
    final int union = candidate.tags.union(profile.tags).length;
    final double ratio = union == 0 ? 0 : shared / union;
    final bool sameStudio =
        profile.studio != null &&
        profile.studio == foldTitle('${anime.ref.sourceId}');
    final int? subjectYear = profile.summary.year;
    final int? year = anime.year;
    final bool closeYear =
        subjectYear != null && year != null && (subjectYear - year).abs() <= 2;
    // One shared tag is too loose unless the works are otherwise close.
    final bool strong =
        shared >= 2 || (shared == 1 && (ratio >= 0.5 || closeYear));
    if (!strong) continue;
    double score = shared * 10 + ratio * 4;
    if (sameStudio) score += 2;
    if (closeYear) score += 2;
    if (score < minScore) continue;
    final String slot =
        '${candidate.sourceId}|${candidate.info.baseKey}|${candidate.type.name}';
    if (!seenSlots.add(slot)) continue;
    ranked.add((anime: anime, score: score));
  }
  ranked.sort((a, b) {
    final int byScore = b.score.compareTo(a.score);
    if (byScore != 0) return byScore;
    final int byRating = (b.anime.rating ?? 0).compareTo(a.anime.rating ?? 0);
    if (byRating != 0) return byRating;
    return a.anime.title.compareTo(b.anime.title);
  });
  return <AnimeSummary>[
    for (final row in ranked.take(limit)) row.anime,
  ];
}

/// Builds all three groups in strict priority order.
RecommendationGroups buildRecommendationGroups({
  required AnimeDetails subject,
  required List<AnimeSummary> sameSourceCandidates,
  required Iterable<AnimeSummary> otherSourceCandidates,
  ContentGate gate = ContentGate.open,
  int limit = 12,
  int minimumBeforeSimilar = 6,
}) {
  final List<AnimeSummary> sameSource = rankSameSourceFranchise(
    subject: subject,
    candidates: sameSourceCandidates,
    gate: gate,
    limit: limit,
  );
  final List<AnimeSummary> otherSources = rankOtherSourceVersions(
    subject: subject,
    candidates: otherSourceCandidates,
    exclude: sameSource,
    gate: gate,
    limit: limit,
  );
  final int count = sameSource.length + otherSources.length;
  final List<AnimeSummary> similar = count < minimumBeforeSimilar
      ? rankSimilar(
          subject: subject,
          candidates: sameSourceCandidates,
          exclude: <AnimeSummary>[...sameSource, ...otherSources],
          gate: gate,
          limit: (limit - count).clamp(0, limit),
        )
      : const <AnimeSummary>[];
  return RecommendationGroups(
    sameSource: sameSource,
    otherSources: otherSources,
    similar: similar,
  );
}

/// One-line summary used by diagnostics; pure so it is easy to test.
RecommendationGroups recommend({
  required AnimeDetails subject,
  required List<AnimeSummary> sameSourceCandidates,
  required Iterable<AnimeSummary> otherSourceCandidates,
  ContentGate gate = ContentGate.open,
  int limit = 12,
}) => buildRecommendationGroups(
  subject: subject,
  sameSourceCandidates: sameSourceCandidates,
  otherSourceCandidates: otherSourceCandidates,
  gate: gate,
  limit: limit,
);
