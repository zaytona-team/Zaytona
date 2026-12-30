import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// An access token whose `exp` claim is [expiresIn] from now. Unsigned: the
/// app only ever reads the claims.
String fakeJwt(String user, {Duration expiresIn = const Duration(minutes: 15)}) {
  String encode(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final expiry = DateTime.now().add(expiresIn);
  return [
    encode({'alg': 'HS256'}),
    encode({'sub': user, 'exp': expiry.millisecondsSinceEpoch ~/ 1000}),
    'signature',
  ].join('.');
}

/// Stands in for POST /auth/refresh.
class FakeAuthApi implements HttpClientAdapter {
  /// The refresh tokens received so far, in order.
  final List<String> requests = [];

  /// Answers a refresh token with a new access token, or throws.
  FutureOr<String> Function(String refreshToken) onRefresh = (_) =>
      throw offline;

  static final offline = DioException.connectionError(
    requestOptions: RequestOptions(),
    reason: 'offline',
  );
  static const refused = _Refused();

  Dio get dio => Dio(BaseOptions(baseUrl: 'http://api.test'))
    ..httpClientAdapter = this;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final refreshToken = (options.data as Map)['refresh_token'] as String;
    requests.add(refreshToken);
    try {
      return _json(200, {'access_token': await onRefresh(refreshToken)});
    } on _Refused {
      return _json(401, {'message': 'Refresh token expired'});
    }
  }

  ResponseBody _json(int status, Object body) => ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

class _Refused implements Exception {
  const _Refused();
}
