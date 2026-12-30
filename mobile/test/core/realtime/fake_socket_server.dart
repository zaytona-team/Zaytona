import 'dart:convert';
import 'dart:io';

/// A tiny in-process Socket.IO server (Engine.IO v4 over websocket) — just
/// enough to test the real client library against real handshakes.
class FakeSocketServer {
  FakeSocketServer._(this._http) {
    _http.listen(_accept);
  }

  static Future<FakeSocketServer> start() async =>
      FakeSocketServer._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _http;
  final List<WebSocket> _clients = [];

  /// The token presented by every handshake so far, in order.
  final List<String?> tokens = [];

  /// Returns why to refuse a token, or null to accept it.
  String? Function(String? token) refuse = (_) => null;

  /// Set to false to leave handshakes without any answer.
  bool answer = true;

  String get url => 'http://${_http.address.host}:${_http.port}';

  /// Sockets whose transport is currently open.
  int get openClients => _clients.length;

  Future<void> _accept(HttpRequest request) async {
    final client = await WebSocketTransformer.upgrade(request);
    _clients.add(client);
    client.add(
      '0{"sid":"engine","upgrades":[],"pingInterval":25000,'
      '"pingTimeout":20000,"maxPayload":1000000}',
    );
    client.listen((message) {
      if (message is! String || !message.startsWith('40')) return;
      final body = message.length > 2 ? jsonDecode(message.substring(2)) : null;
      final token = body is Map ? body['token'] as String? : null;
      tokens.add(token);
      if (!answer) return;
      final reason = refuse(token);
      client.add(
        reason == null
            ? '40{"sid":"socket"}'
            : '44${jsonEncode({'message': reason})}',
      );
    }, onDone: () => _clients.remove(client));
  }

  void emit(String event, Map<String, dynamic> data) {
    for (final client in _clients) {
      client.add('42${jsonEncode([event, data])}');
    }
  }

  /// Drops every connection, like a network change or a server restart.
  Future<void> dropConnections() async {
    for (final client in [..._clients]) {
      await client.close();
    }
  }

  Future<void> stop() async {
    await dropConnections();
    await _http.close(force: true);
  }
}
