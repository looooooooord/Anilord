/// The one launch state of a feed.
///
/// A feed is loading only until the first read has settled. After that it has
/// either data, nothing, or a problem — never an endless skeleton. The whole
/// screen reads this, so a slow catalogue or an empty answer cannot leave the
/// placeholder on top of real cards.
enum FeedLoadPhase { loading, data, empty, error }

/// [hasItems] wins over everything: as soon as one card exists the feed is
/// data, even if another catalogue is still reading or one of them failed.
FeedLoadPhase feedLoadPhase({
  required bool hasItems,
  required bool failed,
  required bool finished,
}) {
  if (hasItems) return FeedLoadPhase.data;
  if (failed) return FeedLoadPhase.error;
  return finished ? FeedLoadPhase.empty : FeedLoadPhase.loading;
}
