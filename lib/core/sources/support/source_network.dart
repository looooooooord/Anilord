import 'dart:async';
import 'dart:math';

import 'package:anilord/core/sources/failures/anime_failure.dart';
import 'package:anilord/core/sources/support/source_http.dart';
import 'package:dio/dio.dart';

/// Priority of a queued catalogue request. Visible content goes first;
/// background prefetch and enrichment go last.
enum RequestPriority { visible, prefetch }

/// Whether [error] is worth retrying.
///
/// Only transient transport failures are retried: timeouts, connection errors,
/// 5xx and throttling. A 4xx, a missing title, a cancellation or a parse error
/// is final, so a bad request never burns the retry budget of the source.
bool isTransientRequestError(Object error) {
  if (error is NotFoundFailure ||
      error is NoServersFailure ||
      error is RestrictedContentFailure ||
      error is RequestCancelledFailure) {
    return false;
  }
  if (error is NetworkFailure ||
      error is SourceUnavailableFailure ||
      error is AnimeSourceUnavailable) {
    return true;
  }
  if (error is TimeoutException) return true;
  if (error is DioException) {
    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.transformTimeout ||
      DioExceptionType.connectionError ||
      DioExceptionType.badCertificate ||
      DioExceptionType.unknown => true,
      DioExceptionType.badResponse =>
        (error.response?.statusCode ?? 0) >= 500 ||
            error.response?.statusCode == 429,
      DioExceptionType.cancel => false,
    };
  }
  return false;
}

/// Reported when a source's circuit is open, or it did not answer a probe.
typedef AnimeSourceUnavailable = SourceUnavailableFailure;

/// Per-source settings for the shared request gate.
class SourcePolicy {
  const SourcePolicy({
    this.minInterval = const Duration(milliseconds: 120),
    this.burst = 3,
    this.maxConcurrent = 2,
    this.failureThreshold = 3,
    this.baseCooldown = const Duration(seconds: 30),
    this.maxCooldown = const Duration(minutes: 5),
    this.maxAttempts = 3,
    this.retryBaseDelay = const Duration(milliseconds: 200),
  });

  final Duration minInterval;
  final int burst;
  final int maxConcurrent;
  final int failureThreshold;
  final Duration baseCooldown;
  final Duration maxCooldown;
  final int maxAttempts;
  final Duration retryBaseDelay;
}

class _SourceGate {
  _SourceGate(this.policy);

  final SourcePolicy policy;
  int active = 0;
  int failures = 0;
  int consecutiveFailures = 0;
  DateTime? openUntil;
  bool probing = false;
  double tokens = 0;
  DateTime? lastRefill;

  bool isOpen(DateTime now) => openUntil != null && now.isBefore(openUntil!);

  bool get isHalfOpen => openUntil != null;

  void resetSuccess() {
    failures = 0;
    consecutiveFailures = 0;
    openUntil = null;
    probing = false;
  }

  void recordFailure(DateTime now) {
    consecutiveFailures++;
    if (openUntil == null) {
      if (consecutiveFailures >= policy.failureThreshold) {
        failures = 1;
        openUntil = now.add(_cooldown(1));
        probing = false;
      }
      return;
    }
    failures++;
    openUntil = now.add(_cooldown(failures));
    probing = false;
  }

  Duration _cooldown(int power) {
    final int factor = pow(2, (power - 1).clamp(0, 6)).toInt();
    final Duration value = policy.baseCooldown * factor;
    return value > policy.maxCooldown ? policy.maxCooldown : value;
  }
}

class _Waiter {
  _Waiter(this.sourceId, this.priority, this.done);

  final String sourceId;
  final RequestPriority priority;
  final Completer<void> done;
}

/// One logical request shared by every caller with the same dedupe key.
class _SharedRequest {
  _SharedRequest(this.token);

  final CancelToken token;
  Future<Object?>? future;
  final Set<Object> subscribers = <Object>{};
  bool cancelled = false;
  bool completed = false;
}

class _Subscription {
  const _Subscription(this.request, this.tag);

  final _SharedRequest request;
  final String? tag;
}

/// One shared gate for every source request in the app.
///
/// It provides:
///  * in-flight de-duplication by key with reference counting for cancellation;
///  * a real cancellation token per request passed into the HTTP layer;
///  * a global and a per-source concurrency limit with a priority queue;
///  * a per-source token bucket (burst + minimum interval);
///  * a per-source circuit breaker with exponential cooldown and a single
///    half-open probe;
///  * bounded retries with exponential backoff and jitter for transient errors.
class SourceNetwork {
  SourceNetwork({
    SourcePolicy policy = const SourcePolicy(),
    this.policies = const <String, SourcePolicy>{},
    this.maxGlobalConcurrent = 8,
    this.jitter = _defaultJitter,
    Future<void> Function(Duration)? delay,
    DateTime Function()? clock,
  }) : _defaultPolicy = policy,
       _delay = delay ?? Future<void>.delayed,
       _clock = clock ?? DateTime.now;

  final SourcePolicy _defaultPolicy;
  final Map<String, SourcePolicy> policies;
  final int maxGlobalConcurrent;
  final double Function() jitter;
  final Future<void> Function(Duration) _delay;
  final DateTime Function() _clock;

  final Map<String, _SourceGate> _gates = <String, _SourceGate>{};
  final Map<String, _SharedRequest> _inFlight = <String, _SharedRequest>{};
  final Set<String> _cancelled = <String>{};
  final Map<String, Set<Object>> _tagSubscribers = <String, Set<Object>>{};
  final Map<Object, _Subscription> _subscriptions = <Object, _Subscription>{};
  int _globalActive = 0;
  final List<_Waiter> _waiters = <_Waiter>[];

  static double _defaultJitter() => Random().nextDouble() * 0.25;

  SourcePolicy policyFor(String sourceId) =>
      policies[sourceId] ?? _defaultPolicy;

  _SourceGate _gateOf(String sourceId) =>
      _gates.putIfAbsent(sourceId, () => _SourceGate(policyFor(sourceId)));

  /// Runs [run] as one logical request for [sourceId].
  ///
  /// Concurrent calls with the same non-empty [dedupeKey] share one future.
  /// Each caller is one subscriber; cancelling a tag removes its subscribers
  /// and cancels the shared HTTP request only when no subscriber remains.
  Future<T> run<T>({
    required String sourceId,
    required String operation,
    required Future<T> Function() run,
    String? dedupeKey,
    String? cancelTag,
    RequestPriority priority = RequestPriority.visible,
    Duration timeout = const Duration(seconds: 10),
    int? attempts,
  }) {
    if (cancelTag != null && _cancelled.contains(cancelTag)) {
      return Future<T>.error(const RequestCancelledFailure());
    }
    final String? key = dedupeKey == null || dedupeKey.isEmpty
        ? null
        : '$sourceId|$operation|$dedupeKey';
    final Object subscriber = Object();
    _SharedRequest request;
    Future<Object?> future;
    final _SharedRequest? existing = key == null ? null : _inFlight[key];
    if (existing != null) {
      request = existing;
      future = existing.future!;
    } else {
      final CancelToken token = CancelToken();
      request = _SharedRequest(token);
      future = _execute(
        sourceId: sourceId,
        priority: priority,
        timeout: timeout,
        attempts: attempts,
        run: run,
        token: token,
        cancelTag: cancelTag,
      );
      request.future = future;
      if (key != null) {
        _inFlight[key] = request;
        future.whenComplete(() {
          request.completed = true;
          if (identical(_inFlight[key], request)) _inFlight.remove(key);
        }).ignore();
      } else {
        future.whenComplete(() => request.completed = true).ignore();
      }
    }
    request.subscribers.add(subscriber);
    _subscriptions[subscriber] = _Subscription(request, cancelTag);
    if (cancelTag != null) {
      _tagSubscribers
          .putIfAbsent(cancelTag, () => <Object>{})
          .add(subscriber);
    }
    return future
        .then<T>(
          (Object? value) => value as T,
          onError: (Object error, StackTrace stack) {
            Error.throwWithStackTrace(error, stack);
          },
        )
        .whenComplete(() => _forget(subscriber));
  }

  void _forget(Object subscriber) {
    final _Subscription? subscription = _subscriptions.remove(subscriber);
    if (subscription == null) return;
    subscription.request.subscribers.remove(subscriber);
    final String? tag = subscription.tag;
    if (tag != null) {
      final Set<Object>? set = _tagSubscribers[tag];
      set?.remove(subscriber);
      if (set != null && set.isEmpty) _tagSubscribers.remove(tag);
    }
    if (subscription.request.subscribers.isEmpty &&
        !subscription.request.cancelled &&
        !subscription.request.completed) {
      subscription.request.cancelled = true;
      if (!subscription.request.token.isCancelled) {
        subscription.request.token.cancel('cancelled');
      }
    }
  }

  /// Cancels every in-flight request that carries [tag]. The HTTP transfer is
  /// aborted through its cancel token; queued requests never start.
  void cancelTag(String tag) {
    _cancelled.add(tag);
    final Set<Object>? subscribers = _tagSubscribers.remove(tag);
    if (subscribers == null) return;
    for (final Object subscriber in <Object>[...subscribers]) {
      final _Subscription? subscription = _subscriptions.remove(subscriber);
      if (subscription == null) continue;
      subscription.request.subscribers.remove(subscriber);
      if (subscription.request.subscribers.isEmpty &&
          !subscription.request.cancelled) {
        subscription.request.cancelled = true;
        if (!subscription.request.token.isCancelled) {
          subscription.request.token.cancel('cancelled');
        }
      }
    }
  }

  /// Allows [tag] to be used again after it was cancelled or finished.
  void releaseTag(String tag) => _cancelled.remove(tag);

  /// Whether [tag] was cancelled and has not been released yet.
  bool isTagCancelled(String tag) => _cancelled.contains(tag);

  Future<T> _execute<T>({
    required String sourceId,
    required RequestPriority priority,
    required Duration timeout,
    required Future<T> Function() run,
    required CancelToken token,
    String? cancelTag,
    int? attempts,
  }) async {
    final SourcePolicy policy = policyFor(sourceId);
    final _SourceGate gate = _gateOf(sourceId);
    final int tries = (attempts ?? policy.maxAttempts).clamp(1, 5);
    Object? lastError;
    // Only the shared request's own token decides cancellation: it is
    // cancelled when the last subscriber leaves, so a cancelled tag whose
    // request is still shared by another subscriber keeps running.
    bool cancelled() => token.isCancelled;
    for (int attempt = 0; attempt < tries; attempt++) {
      if (cancelled()) throw const RequestCancelledFailure();
      if (attempt > 0 && !isTransientRequestError(lastError!)) break;
      final DateTime now = _clock();
      if (gate.isOpen(now)) throw const AnimeSourceUnavailable();
      final bool probe = gate.isHalfOpen;
      if (probe) {
        if (gate.probing) throw const SourceUnavailableFailure();
        gate.probing = true;
      }
      try {
        await _acquire(sourceId, priority);
        try {
          await _waitForRateSlot(gate, policy);
          if (cancelled()) {
            if (probe) gate.probing = false;
            throw const RequestCancelledFailure();
          }
          final T value = await runZoned<Future<T>>(
            () => _runWithTimeout(run, timeout),
            zoneValues: <Object?, Object?>{kSourceCancelTokenZoneKey: token},
          );
          if (cancelled()) {
            if (probe) gate.probing = false;
            throw const RequestCancelledFailure();
          }
          gate.resetSuccess();
          return value;
        } finally {
          _release(sourceId);
        }
      } on Object catch (error) {
        if (error is RequestCancelledFailure ||
            cancelled() ||
            (error is DioException && error.type == DioExceptionType.cancel)) {
          // Cancellation is neutral: no failure for the gate, no retry, no
          // error state. Clear a half-open probe so the next request can try.
          if (probe) gate.probing = false;
          throw const RequestCancelledFailure();
        }
        lastError = error;
        final bool transient = isTransientRequestError(error);
        if (transient) {
          gate.recordFailure(_clock());
        } else {
          gate.resetSuccess();
        }
        if (attempt + 1 >= tries || !transient) rethrow;
        final int jitterMs = (policy.retryBaseDelay.inMilliseconds * jitter())
            .round();
        await _delay(
          policy.retryBaseDelay * (1 << attempt) +
              Duration(milliseconds: jitterMs),
        );
      }
    }
    throw animeFailureFrom(lastError ?? const NetworkFailure());
  }

  Future<T> _runWithTimeout<T>(Future<T> Function() run, Duration timeout) {
    return run().timeout(
      timeout,
      onTimeout: () => throw TimeoutException('source timeout', timeout),
    );
  }

  Future<void> _waitForRateSlot(_SourceGate gate, SourcePolicy policy) async {
    if (policy.burst <= 0 || policy.minInterval == Duration.zero) return;
    final DateTime now = _clock();
    final DateTime? last = gate.lastRefill;
    if (last == null) {
      gate.tokens = policy.burst.toDouble();
    } else {
      final int elapsed = now.difference(last).inMicroseconds;
      final double refill = elapsed / policy.minInterval.inMicroseconds;
      gate.tokens = min(policy.burst.toDouble(), gate.tokens + refill);
    }
    gate.lastRefill = now;
    if (gate.tokens >= 1) {
      gate.tokens -= 1;
      return;
    }
    final double missing = 1 - gate.tokens;
    final Duration wait = Duration(
      microseconds: (missing * policy.minInterval.inMicroseconds).ceil(),
    );
    await _delay(wait);
    gate.lastRefill = _clock();
    gate.tokens = 0;
  }

  bool _canAcquire(String sourceId) {
    final _SourceGate gate = _gateOf(sourceId);
    return _globalActive < maxGlobalConcurrent &&
        gate.active < gate.policy.maxConcurrent;
  }

  Future<void> _acquire(String sourceId, RequestPriority priority) async {
    if (_canAcquire(sourceId)) {
      _globalActive++;
      _gateOf(sourceId).active++;
      return;
    }
    final Completer<void> done = Completer<void>();
    _waiters.add(_Waiter(sourceId, priority, done));
    await done.future;
  }

  void _release(String sourceId) {
    _globalActive--;
    _gateOf(sourceId).active--;
    _drain();
  }

  void _drain() {
    // Visible work first, then prefetch; within a priority keep FIFO order.
    for (final RequestPriority priority in RequestPriority.values) {
      while (true) {
        final int index = _waiters.indexWhere(
          (_Waiter waiter) =>
              waiter.priority == priority && _canAcquire(waiter.sourceId),
        );
        if (index < 0) break;
        final _Waiter waiter = _waiters.removeAt(index);
        _globalActive++;
        _gateOf(waiter.sourceId).active++;
        waiter.done.complete();
      }
    }
  }

  /// Visible for tests: number of requests sharing one future right now.
  int get inFlightCount => _inFlight.length;

  /// Visible for tests: whether the circuit for [sourceId] is open.
  bool isCircuitOpen(String sourceId) => _gateOf(sourceId).isOpen(_clock());

  /// Test/debug helper: resets all circuit breakers and queues.
  void reset() {
    _gates.clear();
    _inFlight.clear();
    _cancelled.clear();
    _tagSubscribers.clear();
    _subscriptions.clear();
    _waiters.clear();
    _globalActive = 0;
  }
}
