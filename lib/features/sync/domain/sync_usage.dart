import 'dart:async';

import 'package:anilord/features/sync/domain/sync_rules.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Counters for one collection: since this process started and for today.
class CollectionUsage {
  const CollectionUsage({
    this.readsSinceStart = 0,
    this.writesSinceStart = 0,
    this.readsToday = 0,
    this.writesToday = 0,
  });

  final int readsSinceStart;
  final int writesSinceStart;
  final int readsToday;
  final int writesToday;
}

/// A snapshot of the Firestore budget counters for diagnostics.
class SyncUsageSnapshot {
  const SyncUsageSnapshot({
    required this.dayKey,
    required this.collections,
    required this.readsToday,
    required this.writesToday,
    required this.throttled,
    required this.triggerCount,
  });

  final String dayKey;
  final Map<String, CollectionUsage> collections;
  final int readsToday;
  final int writesToday;
  final bool throttled;
  final int triggerCount;
}

/// Counts every document read and write that the sync layer causes.
///
/// The counters live in one place so the daily safety valve can fall back to
/// a throttled sync when this device gets close to the free-plan budget. The
/// per-collection totals are persisted per account and per day; a new day
/// starts from zero automatically.
class SyncUsage {
  SyncUsage({
    required this._preferences,
    DateTime Function()? clock,
    this.readLimit = kDailyReadBudget,
    this.writeLimit = kDailyWriteBudget,
    this.onThrottle,
  }) : _clock = clock ?? DateTime.now;

  final SharedPreferences _preferences;
  final DateTime Function() _clock;
  final int readLimit;
  final int writeLimit;
  final void Function()? onThrottle;

  String? _uid;
  String _loadedDay = '';
  final Map<String, int> _sessionReads = <String, int>{};
  final Map<String, int> _sessionWrites = <String, int>{};
  final Map<String, int> _todayReads = <String, int>{};
  final Map<String, int> _todayWrites = <String, int>{};
  bool _throttled = false;

  bool get throttled => _throttled;
  String get dayKey => _dayKey(_clock());
  String? get uid => _uid;

  int get readsToday =>
      _todayReads.values.fold<int>(0, (int sum, int value) => sum + value);
  int get writesToday =>
      _todayWrites.values.fold<int>(0, (int sum, int value) => sum + value);

  int get triggerCount =>
      _preferences.getInt(_triggerKey) ?? 0;

  String get _dayKeyOfClock => _dayKey(_clock());

  static String _dayKey(DateTime at) =>
      '${at.year.toString().padLeft(4, '0')}-'
      '${at.month.toString().padLeft(2, '0')}-'
      '${at.day.toString().padLeft(2, '0')}';

  String get _accountPart => _uid ?? 'none';
  String _readKey(String collection) =>
      'sync.usage.$_accountPart.$_loadedDay.$collection.reads';
  String _writeKey(String collection) =>
      'sync.usage.$_accountPart.$_loadedDay.$collection.writes';
  String get _triggerKey => 'sync.safetyValve.$_accountPart.count';
  String get _triggerDayKey => 'sync.safetyValve.$_accountPart.day';

  /// Starts counting for [uid]. Counters from the previous account are
  /// dropped from memory; today's disk totals belong to this account only.
  void setAccount(String? uid) {
    _uid = uid;
    _sessionReads.clear();
    _sessionWrites.clear();
    _loadedDay = '';
    _reloadToday();
  }

  /// Reloads when the calendar day changed. Returns true when throttling
  /// changed, so a caller can attach or detach listeners.
  bool refreshDay() {
    final bool was = _throttled;
    final String day = _dayKeyOfClock;
    if (_loadedDay != day) _reloadToday();
    return was != _throttled;
  }

  void _reloadToday() {
    _loadedDay = _dayKeyOfClock;
    _todayReads.clear();
    _todayWrites.clear();
    final String prefix = 'sync.usage.$_accountPart.$_loadedDay.';
    for (final String key in _preferences.getKeys()) {
      if (!key.startsWith(prefix)) continue;
      final String rest = key.substring(prefix.length);
      if (rest.endsWith('.reads')) {
        final String collection = rest.substring(0, rest.length - 6);
        _todayReads[collection] = _preferences.getInt(key) ?? 0;
      } else if (rest.endsWith('.writes')) {
        final String collection = rest.substring(0, rest.length - 7);
        _todayWrites[collection] = _preferences.getInt(key) ?? 0;
      }
    }
    _updateThrottle(notify: false);
  }

  void recordRead(String collection, [int count = 1]) {
    if (count <= 0) return;
    _ensureCurrentDay();
    _sessionReads[collection] = (_sessionReads[collection] ?? 0) + count;
    _todayReads[collection] = (_todayReads[collection] ?? 0) + count;
    unawaited(_preferences.setInt(_readKey(collection), _todayReads[collection]!));
    _updateThrottle();
  }

  void recordWrite(String collection, [int count = 1]) {
    if (count <= 0) return;
    _ensureCurrentDay();
    _sessionWrites[collection] = (_sessionWrites[collection] ?? 0) + count;
    _todayWrites[collection] = (_todayWrites[collection] ?? 0) + count;
    unawaited(
      _preferences.setInt(_writeKey(collection), _todayWrites[collection]!),
    );
    _updateThrottle();
  }

  void _ensureCurrentDay() {
    if (_loadedDay != _dayKeyOfClock) _reloadToday();
  }

  void _updateThrottle({bool notify = true}) {
    final bool next = readsToday >= readLimit || writesToday >= writeLimit;
    final bool was = _throttled;
    _throttled = next;
    if (next && !was && notify) {
      final String day = _loadedDay;
      if (_preferences.getString(_triggerDayKey) != day) {
        unawaited(_preferences.setString(_triggerDayKey, day));
        unawaited(_preferences.setInt(_triggerKey, triggerCount + 1));
        onThrottle?.call();
      }
    }
  }

  /// Diagnostics view. Contains no account ids or content.
  SyncUsageSnapshot snapshot() {
    _ensureCurrentDay();
    final Set<String> names = <String>{
      ..._sessionReads.keys,
      ..._sessionWrites.keys,
      ..._todayReads.keys,
      ..._todayWrites.keys,
    };
    final List<String> sorted = names.toList()..sort();
    return SyncUsageSnapshot(
      dayKey: _loadedDay,
      collections: <String, CollectionUsage>{
        for (final String name in sorted)
          name: CollectionUsage(
            readsSinceStart: _sessionReads[name] ?? 0,
            writesSinceStart: _sessionWrites[name] ?? 0,
            readsToday: _todayReads[name] ?? 0,
            writesToday: _todayWrites[name] ?? 0,
          ),
      },
      readsToday: readsToday,
      writesToday: writesToday,
      throttled: _throttled,
      triggerCount: triggerCount,
    );
  }
}
