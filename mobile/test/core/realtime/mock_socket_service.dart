import 'dart:async';

import 'package:mocktail/mocktail.dart';
import 'package:zaytona/core/realtime/socket_service.dart';

/// A [SocketService] whose events are sent by the test.
class MockSocketService extends Mock implements SocketService {
  final _events = StreamController<(String, Map<String, dynamic>)>.broadcast();

  void emit(String event, Map<String, dynamic> data) =>
      _events.add((event, data));

  void reconnected() => emit('reconnected', const {});

  @override
  Stream<Map<String, dynamic>> on(String event) =>
      _events.stream.where((e) => e.$1 == event).map((e) => e.$2);

  @override
  Stream<Map<String, dynamic>> get onReconnected => on('reconnected');
}
