import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zaytona/core/network/token_refresher.dart';
import 'package:zaytona/core/network/token_storage.dart';

import 'fake_auth_api.dart';

void main() {
  late FakeAuthApi api;
  late TokenRefresher refresher;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'refresh_token': 'refresh-a'});
    api = FakeAuthApi();
    refresher = TokenRefresher.withDio(api.dio);
  });

  test('a token that is still good is used as it is', () async {
    final token = fakeJwt('a', expiresIn: const Duration(minutes: 5));
    await TokenStorage.saveToken(token);

    expect(await refresher.freshAccessToken(), token);
    expect(api.requests, isEmpty);
  });

  test('an expired, nearly expired or unreadable token is refreshed', () async {
    api.onRefresh = (_) => 'new';
    for (final stale in [
      fakeJwt('a', expiresIn: const Duration(minutes: -1)),
      fakeJwt('a', expiresIn: const Duration(seconds: 30)),
      'not-a-jwt',
    ]) {
      await TokenStorage.saveToken(stale);
      expect(await refresher.freshAccessToken(), 'new');
      expect(await TokenStorage.readToken(), 'new');
    }
  });

  test('tells a finished session from a network problem', () async {
    api.onRefresh = (_) => throw FakeAuthApi.offline;
    expect(await refresher.refresh(), isNull);
    expect(refresher.sessionEnded, isFalse);

    api.onRefresh = (_) => throw FakeAuthApi.refused;
    expect(await refresher.refresh(), isNull);
    expect(refresher.sessionEnded, isTrue);
  });

  test('a slow refresh cannot overwrite the next account\'s token', () async {
    final answer = Completer<String>();
    api.onRefresh = (_) => answer.future;
    final refresh = refresher.refresh();
    await pumpEventQueue();

    await TokenStorage.clearToken();
    await TokenStorage.saveToken('token-b');
    await TokenStorage.saveRefreshToken('refresh-b');
    answer.complete('late-token-a');

    expect(await refresh, isNull);
    expect(await TokenStorage.readToken(), 'token-b');
  });
}
