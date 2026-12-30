import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:socket_io_client/socket_io_client.dart' as socket_io;

import '../network/api_config.dart';
import '../network/token_refresher.dart';
import '../network/token_storage.dart';

/// Single Socket.IO connection for the whole app — the client-side half of
/// the backend's real-time sync (see zaytona_api/app/sockets and
/// app/services/facade/realtime.py). Registered as a GetIt lazy singleton
/// so every cubit shares one connection instead of opening its own.
///
/// Cubits never touch the underlying `socket_io.Socket` directly — they
/// call [on] for the event names they care about, which lazily creates a
/// broadcast stream fed by a single `onAny` listener. New backend events
/// never require touching this file: just call `.on('some.event')`
/// wherever it's needed.
///
/// The connection looks after itself between [connect] and [disconnect]:
/// every handshake — including the library's own automatic reconnects —
/// sends a fresh access token, and a refused one is retried. Events sent
/// while it was down are lost, so listen to [onReconnected] to reload.
class SocketService {
  SocketService({
    String? host,
    TokenRefresher? tokenRefresher,
    this._handshakeTimeout = const Duration(seconds: 20),
  }) : // The REST API lives at `<host>/api/v1`; Flask-SocketIO mounts the
      // socket endpoint at the bare host root (`/socket.io/`), so strip
      // the API suffix rather than hardcoding a second base URL.
      _host =
          host ?? ApiConfig.baseUrl.replaceFirst(RegExp(r'/api/v1/?$'), ''),
      _tokenRefresher = tokenRefresher ?? TokenRefresher.instance;

  static const _reconnectedEvent = 'client.reconnected';

  final String _host;
  final TokenRefresher _tokenRefresher;

  /// How long the server gets to answer a handshake before we start over.
  final Duration _handshakeTimeout;

  final Map<String, StreamController<Map<String, dynamic>>> _controllers = {};

  socket_io.Socket? _socket;
  Timer? _retryTimer;

  /// Bumped by [connect] and [disconnect], so that a [connect] still
  /// waiting on storage can tell it has been overtaken (e.g. by a logout).
  int _connectId = 0;

  /// Bumped per handshake, so that only the latest one sends its token.
  int _handshakeId = 0;

  /// Failed handshakes in a row, for the retry delay.
  int _failures = 0;

  /// The server refused the current token, so don't trust its expiry date.
  bool _tokenRefused = false;

  /// The connection was down for a while, so events may have been missed.
  bool _missedEvents = false;

  /// Opens a new connection for the signed-in user, replacing any existing
  /// one. Safe to call repeatedly — e.g. on every app-foreground resume,
  /// since a connection that slept through a background stint may be dead
  /// without knowing it. No-ops if there's no session to connect with.
  Future<void> connect() async {
    final connectId = ++_connectId;
    final token = await TokenStorage.readToken();
    if (token == null || connectId != _connectId) return;

    if (_socket != null) _missedEvents = true;
    _closeSocket();

    late final socket_io.Socket socket;
    socket = socket_io.io(
      _host,
      socket_io.OptionBuilder()
          .setTransports(['websocket'])
          // A new socket every time: by default the library hands back the
          // first one it made for this host, and the callbacks below rely
          // on telling an old connection from the current one.
          .enableForceNew()
          .disableAutoConnect()
          // A function, so that every handshake asks for the token again.
          // A plain value would be reused for as long as the socket lives.
          .setAuthFn((send) => unawaited(_authenticate(socket, send)))
          .build(),
    );
    _socket = socket;

    socket.onConnect((_) => _onConnected(socket));
    socket.onConnectError((error) => _onConnectError(socket, error));
    socket.onDisconnect((_) => _onDisconnected(socket));
    socket.onAny((event, data) {
      if (data is Map) _dispatch(event, Map<String, dynamic>.from(data));
    });
    socket.connect();
  }

  /// A broadcast stream of every payload received for [event]. Multiple
  /// listeners (e.g. a page-scoped cubit and a global one) can subscribe to
  /// the same event independently.
  Stream<Map<String, dynamic>> on(String event) {
    return (_controllers[event] ??=
            StreamController<Map<String, dynamic>>.broadcast())
        .stream;
  }

  /// Fires (with an empty payload) once the connection is back after being
  /// down. The user is in all their rooms again by then, so data loaded in
  /// response to this has no gap before the next live event. Doesn't fire
  /// for a first connection that succeeds right away.
  Stream<Map<String, dynamic>> get onReconnected => on(_reconnectedEvent);

  /// Ends the connection for good, e.g. on logout.
  void disconnect() {
    _connectId++;
    _closeSocket();
    _missedEvents = false;
  }

  void _closeSocket() {
    _retryTimer?.cancel();
    _failures = 0;
    _tokenRefused = false;
    final socket = _socket;
    _socket = null; // first, so that the callbacks below ignore the closing
    socket?.dispose();
  }

  /// Called by the library each time a transport opens and needs a token.
  Future<void> _authenticate(
    socket_io.Socket socket,
    void Function(Map auth) send,
  ) async {
    final handshakeId = ++_handshakeId;
    String? token;
    var sessionEnded = false;
    try {
      token = _tokenRefused
          ? await _tokenRefresher.refresh()
          : await _tokenRefresher.freshAccessToken();
      sessionEnded = token == null && _tokenRefresher.sessionEnded;
    } catch (e) {
      debugPrint('Could not read a token for the live connection: $e');
    }
    if (socket != _socket || handshakeId != _handshakeId) return;

    if (token != null) {
      send({'token': token});
      _retryAfter(socket, _handshakeTimeout);
    } else if (sessionEnded) {
      // Nothing to retry with. The next REST call gets the same answer and
      // sends the user to the login screen (see RefreshInterceptor).
      _closeSocket();
    } else {
      _retryWithBackoff(socket);
    }
  }

  void _onConnected(socket_io.Socket socket) {
    if (socket != _socket) return;
    _retryTimer?.cancel();
    _failures = 0;
    _tokenRefused = false;
    if (_missedEvents) {
      _missedEvents = false;
      _dispatch(_reconnectedEvent, const {});
    }
  }

  void _onConnectError(socket_io.Socket socket, dynamic error) {
    if (socket != _socket) return;
    _missedEvents = true;
    // Still active means the server couldn't be reached; the library keeps
    // retrying that by itself. It gives up when the server says no.
    if (socket.active) return;
    debugPrint('Live connection refused: $error');
    final reason = error is Map ? error['message'] : null;
    _tokenRefused = reason != 'server_error';
    _retryWithBackoff(socket);
  }

  void _onDisconnected(socket_io.Socket socket) {
    if (socket != _socket) return;
    _missedEvents = true;
    // As above: a lost connection is retried by the library, one that the
    // server closed on purpose isn't.
    if (!socket.active) _retryWithBackoff(socket);
  }

  /// Right away the first time, then after 2, 4, 8 … up to 64 seconds.
  void _retryWithBackoff(socket_io.Socket socket) {
    final seconds = _failures == 0 ? 0 : 1 << math.min(_failures, 6);
    _failures++;
    _retryAfter(socket, Duration(seconds: seconds));
  }

  void _retryAfter(socket_io.Socket socket, Duration delay) {
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () {
      socket.disconnect();
      socket.connect();
    });
  }

  void _dispatch(String event, Map<String, dynamic> data) {
    final controller = _controllers[event];
    if (controller == null || controller.isClosed) return;
    controller.add(data);
  }
}
