/// Whether the episode title card belongs on screen at [position].
///
/// It is for a fresh start only: a viewer resuming a minute in is watching the
/// episode, not its opening. Movies get nothing, the setting can turn it off,
/// and it is shown once per episode.
bool shouldShowTitleCard({
  required bool enabled,
  required bool isMovie,
  required bool shown,
  required Duration position,
}) =>
    enabled &&
    !isMovie &&
    !shown &&
    position > Duration.zero &&
    position < const Duration(seconds: 10);
