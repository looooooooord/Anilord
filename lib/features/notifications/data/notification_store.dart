import 'dart:async';
import 'dart:convert';

import 'package:hive_ce/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/features/notifications/domain/app_notification.dart';

const String _boxName = 'notifications';
const int _maxEntries = 200;
const Duration _retention = Duration(days: 30);

Map<String, Object?> _asMap(Object? value) => value is Map
    ? value.map<String, Object?>(
        (Object? key, Object? value) =>
            MapEntry<String, Object?>(key.toString(), value),
      )
    : const <String, Object?>{};

/// The notifications centre, stored in Hive and kept live for the badge.
///
/// The background isolate never writes the box itself: it appends to a small
/// shared-preferences inbox that [mergeInbox] folds in whenever the app comes
/// back, which keeps two isolates off the same database file.
class NotificationStore {
  NotificationStore._(this._box, this._preferences) {
    _items = _read();
    _prune();
  }

  static NotificationStore? instance;

  final Box<dynamic> _box;
  final SharedPreferences _preferences;
  final StreamController<List<AppNotification>> _changes =
      StreamController<List<AppNotification>>.broadcast();

  List<AppNotification> _items = const <AppNotification>[];
  bool _closed = false;

  List<AppNotification> get items => _items;

  int get unreadCount =>
      _items.where((AppNotification item) => !item.read).length;

  static Future<NotificationStore> open() async {
    final Box<dynamic> box = Hive.isBoxOpen(_boxName)
        ? Hive.box<dynamic>(_boxName)
        : await Hive.openBox<dynamic>(_boxName);
    final NotificationStore store = NotificationStore._(
      box,
      await SharedPreferences.getInstance(),
    );
    instance = store;
    await store.mergeInbox();
    return store;
  }

  Stream<List<AppNotification>> watch() async* {
    yield _items;
    yield* _changes.stream;
  }

  Future<void> add(AppNotification notification) async {
    if (notification.id.isEmpty) return;
    await _box.put(notification.id, notification.toJson());
    _items = _read();
    await _prune();
    _emit();
  }

  Future<void> markRead(String id) async {
    final Object? value = _box.get(id);
    if (value == null) return;
    final AppNotification item = AppNotification.fromJson(_asMap(value));
    if (item.read) return;
    await _box.put(id, item.copyWith(read: true).toJson());
    _items = _read();
    _emit();
  }

  Future<void> markAllRead() async {
    for (final AppNotification item in _items) {
      if (item.read) continue;
      await _box.put(item.id, item.copyWith(read: true).toJson());
    }
    _items = _read();
    _emit();
  }

  Future<void> remove(String id) async {
    await _box.delete(id);
    _items = _read();
    _emit();
  }

  Future<void> clear() async {
    await _box.clear();
    _items = const <AppNotification>[];
    _emit();
  }

  /// Keeps only the newest [AppNotification] and drops anything older than
  /// [_retention].
  Future<void> _prune() async {
    final DateTime cutoff = DateTime.now().subtract(_retention);
    final List<AppNotification> stale = <AppNotification>[
      for (final AppNotification item in _items)
        if (item.createdAt.isBefore(cutoff)) item,
    ];
    final List<AppNotification> overflow = _items.length > _maxEntries
        ? _items.sublist(_maxEntries)
        : const <AppNotification>[];
    for (final AppNotification item in <AppNotification>[...stale, ...overflow]) {
      await _box.delete(item.id);
    }
    if (stale.isNotEmpty || overflow.isNotEmpty) _items = _read();
  }

  /// Folds in what the background check recorded while the app was away.
  ///
  /// The background isolate writes plain strings to shared preferences, so
  /// this isolate reloads them first: its cached copy is older than the
  /// worker's write.
  Future<void> mergeInbox() async {
    await _preferences.reload();
    final List<String> raw =
        _preferences.getStringList(StorageKeys.notificationInbox) ??
        const <String>[];
    if (raw.isEmpty) return;
    for (final String entry in raw) {
      try {
        final Object? decoded = jsonDecode(entry);
        if (decoded is! Map) continue;
        final AppNotification item = AppNotification.fromJson(
          _asMap(decoded),
        );
        if (item.id.isEmpty) continue;
        await _box.put(item.id, item.toJson());
      } on Object {
        // A malformed entry is skipped.
      }
    }
    await _preferences.remove(StorageKeys.notificationInbox);
    _items = _read();
    await _prune();
    _emit();
  }

  List<AppNotification> _read() {
    final List<AppNotification> items = <AppNotification>[
      for (final Object? value in _box.values)
        if (value is Map) AppNotification.fromJson(_asMap(value)),
    ];
    items.sort(
      (AppNotification a, AppNotification b) =>
          b.createdAt.compareTo(a.createdAt),
    );
    return items;
  }

  void _emit() {
    if (_closed) return;
    _changes.add(_items);
  }

  void dispose() {
    _closed = true;
    _changes.close();
  }
}
