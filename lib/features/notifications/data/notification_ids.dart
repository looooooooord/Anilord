/// Stable notification ids.
///
/// Android updates a notification by id, and a cancel needs the very same id.
/// `String.hashCode` is not stable across runs, so every card takes its id
/// from the key with an FNV-1a hash that never changes.
library;

/// Where the per-item ids start. The summary and the legacy progress ids live
/// below this range in [AppNotificationTokens], so nothing collides.
const int _firstItemId = 10000;
const int _itemIdSpan = 1 << 20;

/// The id of one episode or one download card, from its stable key.
int notificationIdFor(String key) {
  int hash = 0x811C9DC5;
  for (final int unit in key.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return _firstItemId + (hash % _itemIdSpan);
}
