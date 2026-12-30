import 'dart:async';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zaytona/core/network/token_refresher.dart';
import 'package:zaytona/core/network/token_storage.dart';
import 'package:zaytona/core/realtime/socket_service.dart';

import '../network/fake_auth_api.dart';
import 'fake_socket_server.dart';

// Regression tests for QA finding F-02: live updates stopped after the app
// had been away for 15 minutes. These use the real socket library against a
// local server, since the causes were in how the two work together.
void main() {
  late FakeSocketServer server;
  late FakeAuthApi api;
  late SocketService service;
  late int reconnections;

  final expired = fakeJwt('a', expiresIn: const Duration(minutes: -1));

  setUp(() async {
    HttpOverrides.global = null; // flutter_test blocks real connections
    FlutterSecureStorage.setMockInitialValues({'refresh_token': 'refresh-a'});
    server = await FakeSocketServer.start();
    api = FakeAuthApi();
    service = SocketService(
      host: server.url,
      tokenRefresher: TokenRefresher.withDio(api.dio),
      handshakeTimeout: const Duration(seconds: 1),
    );
    reconnections = 0;
    service.onReconnected.listen((_) => reconnections++);
  });

  tearDown(() async {
    service.disconnect();
    await server.stop();
  });

  Future<void> until(bool Function() condition) async {
    final deadline = DateTime.now().add(const Duration(seconds: 6));
    while (!condition()) {
      if (DateTime.now().isAfter(deadline)) fail('Timed out waiting');
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 300));

  test('an expired token is refreshed before the handshake', () async {
    await TokenStorage.saveToken(expired);
    api.onRefresh = (_) => 'fresh';

    await service.connect();
    await until(() => server.tokens.isNotEmpty);
    await settle();

    expect(server.tokens, ['fresh']);
    expect(reconnections, 0, reason: 'nothing was missed on a first connect');
  });

  test('reconnecting uses the current token, not the first one', () async {
    final first = fakeJwt('a');
    final second = fakeJwt('a', expiresIn: const Duration(minutes: 20));
    await TokenStorage.saveToken(first);
    await service.connect();
    await until(() => server.tokens.length == 1);
    await settle();

    await TokenStorage.saveToken(second);
    await service.connect();
    await until(() => reconnections == 1);

    expect(server.tokens, [first, second]);
    await settle();
    expect(server.openClients, 1);
  });

  test('after a re-login the connection belongs to the new user', () async {
    final userA = fakeJwt('a');
    final userB = fakeJwt('b');
    await TokenStorage.saveToken(userA);
    await service.connect();
    await until(() => server.tokens.length == 1);
    await settle();

    await TokenStorage.clearToken();
    service.disconnect();
    await TokenStorage.saveToken(userB);
    await service.connect();
    await until(() => server.tokens.length == 2);
    await settle();

    expect(server.tokens, [userA, userB]);
    expect(reconnections, 0);
  });

  test('a dropped connection comes back with a fresh token', () async {
    await TokenStorage.saveToken(fakeJwt('a'));
    await service.connect();
    await until(() => server.tokens.length == 1);
    await settle();

    await TokenStorage.saveToken(expired); // 15 minutes later
    api.onRefresh = (_) => 'fresh';
    await server.dropConnections();
    await until(() => reconnections == 1);

    expect(server.tokens.last, 'fresh');
    final event = service.on('list.created').first;
    server.emit('list.created', {'group_id': 'g1'});
    expect(await event, {'group_id': 'g1'});
  });

  test('a refused token is replaced and the handshake retried', () async {
    // Looks valid to this device, e.g. because its clock is behind.
    final refused = fakeJwt('a');
    await TokenStorage.saveToken(refused);
    server.refuse = (token) => token == refused ? 'token_expired' : null;
    api.onRefresh = (_) => 'fresh';

    await service.connect();
    await until(() => reconnections == 1);

    expect(server.tokens, [refused, 'fresh']);
  });

  test('a server error is retried with the same token', () async {
    final token = fakeJwt('a');
    await TokenStorage.saveToken(token);
    server.refuse = (_) => server.tokens.length == 1 ? 'server_error' : null;

    await service.connect();
    await until(() => reconnections == 1);

    expect(server.tokens, [token, token]);
    expect(api.requests, isEmpty);
  });

  test('a handshake that is never answered is started over', () async {
    await TokenStorage.saveToken(fakeJwt('a'));
    server.answer = false;
    await service.connect();
    await until(() => server.tokens.length == 1);

    server.answer = true;
    await until(() => server.tokens.length == 2);
    await settle();
    expect(server.openClients, 1);
  });

  test('a failed refresh is retried', () async {
    await TokenStorage.saveToken(expired);
    api.onRefresh = (_) =>
        api.requests.length == 1 ? throw FakeAuthApi.offline : 'fresh';

    await service.connect();
    await until(() => server.tokens.isNotEmpty);

    expect(server.tokens, ['fresh']);
  });

  test('gives up when the session itself is over', () async {
    await TokenStorage.saveToken(expired);
    api.onRefresh = (_) => throw FakeAuthApi.refused;

    await service.connect();
    await until(() => api.requests.isNotEmpty);
    await Future<void>.delayed(const Duration(seconds: 3));

    expect(api.requests, hasLength(1));
    expect(server.tokens, isEmpty);
    expect(server.openClients, 0);
  });

  test('logging out during a refresh leaves no connection behind', () async {
    await TokenStorage.saveToken(expired);
    final answer = Completer<String>();
    api.onRefresh = (_) => answer.future;
    await service.connect();
    await until(() => api.requests.isNotEmpty);

    await TokenStorage.clearToken();
    service.disconnect();
    answer.complete('fresh');
    await settle();

    expect(server.tokens, isEmpty);
    expect(server.openClients, 0);
  });
}
