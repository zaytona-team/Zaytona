import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'api_config.dart';
import 'token_storage.dart';

/// Exchanges the stored refresh_token for a new access_token by calling
/// POST /auth/refresh. Uses its own bare Dio instance (no interceptors) so
/// the call never attaches the dying access token and a 401 here can't
/// recursively re-enter NetworkClient's error interceptor. Concurrent 401s
/// share a single in-flight refresh instead of each firing their own call.
class TokenRefresher {
  TokenRefresher._()
    : _bareDio = Dio(
        BaseOptions(
          baseUrl: ApiConfig.baseUrl,
          connectTimeout: ApiConfig.connectTimeout,
          receiveTimeout: ApiConfig.receiveTimeout,
        ),
      );

  @visibleForTesting
  TokenRefresher.withDio(this._bareDio);

  static final instance = TokenRefresher._();

  /// Refresh this long before the token really expires, so that it can't
  /// run out on the way to the server.
  static const _expiryMargin = Duration(seconds: 60);

  final Dio _bareDio;

  Future<String?>? _inFlight;
  bool _sessionEnded = false;

  /// Whether the last [refresh] failed because the session itself is over —
  /// there is no refresh token, or the server refused it — as opposed to a
  /// network problem that is worth retrying.
  bool get sessionEnded => _sessionEnded;

  /// The stored access token, refreshed first if it has expired or is about
  /// to. Null if there is no session or the refresh failed.
  Future<String?> freshAccessToken() async {
    final token = await TokenStorage.readToken();
    if (token != null && !_isExpiring(token)) return token;
    return refresh();
  }

  /// Returns the new access token on success, or null if there was no
  /// stored refresh token or the refresh call failed.
  Future<String?> refresh() {
    return _inFlight ??= _doRefresh().whenComplete(() => _inFlight = null);
  }

  Future<String?> _doRefresh() async {
    final refreshToken = await TokenStorage.readRefreshToken();
    _sessionEnded = refreshToken == null;
    if (refreshToken == null) return null;
    try {
      final res = await _bareDio.post(
        '/auth/refresh',
        data: {'refresh_token': refreshToken},
      );
      final data = res.data;
      final newAccessToken = data is Map ? data['access_token'] as String? : null;
      if (newAccessToken == null) return null;
      // The user may have logged out, or into another account, meanwhile —
      // this token must not end up in that session.
      if (await TokenStorage.readRefreshToken() != refreshToken) return null;
      await TokenStorage.saveToken(newAccessToken);
      return newAccessToken;
    } on DioException catch (e) {
      _sessionEnded = e.response?.statusCode == 401;
      return null;
    }
  }

  /// Reads the `exp` claim of a JWT. A token that can't be read counts as
  /// expiring: refreshing it needlessly is harmless.
  static bool _isExpiring(String token) {
    try {
      final payload = base64Url.normalize(token.split('.')[1]);
      final claims = jsonDecode(utf8.decode(base64Url.decode(payload))) as Map;
      final expiry = DateTime.fromMillisecondsSinceEpoch(
        (claims['exp'] as num).toInt() * 1000,
      );
      return expiry.isBefore(DateTime.now().add(_expiryMargin));
    } catch (_) {
      return true;
    }
  }
}
