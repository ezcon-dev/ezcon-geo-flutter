import 'dart:convert';
import 'dart:math';

import 'package:clock/clock.dart';

/// Autocomplete session managed by the SDK (internal).
///
/// A session starts with the first autocomplete call, is reused by the
/// following ones, and ends when `place()` sends it or when it is older than
/// [maxAge]. The id is only used by the server to count usage.
class AutocompleteSessions {
  AutocompleteSessions({
    Random? random,
    this.maxAge = const Duration(minutes: 3),
  }) : _random = random ?? Random.secure();

  final Random _random;

  /// Sessions older than this are replaced by a new one.
  final Duration maxAge;

  String? _id;
  DateTime? _startedAt;

  /// The current session id, starting a new session when there is none or
  /// the current one has expired.
  String current() {
    final now = clock.now();
    if (_id == null || now.difference(_startedAt!) > maxAge) {
      _id = _newId();
      _startedAt = now;
    }
    return _id!;
  }

  /// The current session id if it has not expired, or `null`. Does not start
  /// a session.
  String? get active {
    final id = _id;
    if (id == null) return null;
    if (clock.now().difference(_startedAt!) > maxAge) return null;
    return id;
  }

  /// Returns the active session (or `null`) and ends it.
  String? take() {
    final id = active;
    reset();
    return id;
  }

  /// Ends the current session.
  void reset() {
    _id = null;
    _startedAt = null;
  }

  /// 16 random bytes as unpadded base64url: 22 URL-safe characters.
  String _newId() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }
}
