import 'dart:async';

import 'package:dio/dio.dart';

/// A failure the interface can show. It never carries a source name, a domain
/// or a raw upstream error: only the kind of problem that happened.
sealed class AnimeFailure implements Exception {
  const AnimeFailure();
}

/// The connection failed, timed out or was refused.
final class NetworkFailure extends AnimeFailure {
  const NetworkFailure();
}

/// The source is paused by its circuit breaker after repeated failures.
final class SourceUnavailableFailure extends AnimeFailure {
  const SourceUnavailableFailure();
}

/// The requested title or episode does not exist.
final class NotFoundFailure extends AnimeFailure {
  const NotFoundFailure();
}

/// The episode exists but publishes no playable mirror.
final class NoServersFailure extends AnimeFailure {
  const NoServersFailure();
}

/// The work exists but the content gate keeps it out of this account's view.
final class RestrictedContentFailure extends AnimeFailure {
  const RestrictedContentFailure();
}

/// The answer was unusable, or nothing answered at all.
final class UnexpectedFailure extends AnimeFailure {
  const UnexpectedFailure();
}

/// The request was cancelled on purpose (a superseded query, a screen that
/// was left). It is neutral: never a failure, never shown to the user.
final class RequestCancelledFailure extends AnimeFailure {
  const RequestCancelledFailure();
}

/// Translates any internal error into one of the generic failures.
AnimeFailure animeFailureFrom(Object error) {
  if (error is AnimeFailure) return error;
  if (error is TimeoutException) return const NetworkFailure();
  if (error is DioException) {
    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.transformTimeout ||
      DioExceptionType.connectionError => const NetworkFailure(),
      DioExceptionType.badResponse => _fromStatus(error.response?.statusCode),
      DioExceptionType.cancel => const RequestCancelledFailure(),
      DioExceptionType.badCertificate ||
      DioExceptionType.unknown => const NetworkFailure(),
    };
  }
  return const UnexpectedFailure();
}

AnimeFailure _fromStatus(int? status) {
  if (status == null) return const NetworkFailure();
  if (status == 404 || status == 410 || status == 400) {
    return const NotFoundFailure();
  }
  if (status >= 500 || status == 429 || status == 401 || status == 403) {
    return const NetworkFailure();
  }
  return const UnexpectedFailure();
}
