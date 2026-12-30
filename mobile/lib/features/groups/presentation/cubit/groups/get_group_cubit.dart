import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../../core/realtime/socket_service.dart';
import '../../../domain/entities/group.dart';
import '../../../domain/entities/group_member.dart';
import '../../../domain/usecases/get_group_members_usecase.dart';
import '../../../domain/usecases/get_group_usecase.dart';

part 'get_group_state.dart';

class GetGroupCubit extends Cubit<GetGroupState> {
  GetGroupCubit(
    this._getGroupUseCase,
    this._getMembersUseCase,
    this._socketService,
  ) : super(GetGroupInitial());

  final GetGroupUseCase _getGroupUseCase;
  final GetGroupMembersUseCase _getMembersUseCase;
  final SocketService _socketService;

  final List<StreamSubscription<Map<String, dynamic>>> _socketSubs = [];

  String? _groupId;
  bool _isLoading = false;
  bool _pendingRefresh = false;
  bool _isClosing = false;
  bool _groupUnavailable = false;

  bool get _canOperate => !isClosed && !_isClosing && !_groupUnavailable;

  Future<void> load(String groupId, {bool force = false}) async {
    if (!_canOperate) return;

    if (_isLoading) {
      if (force && _groupId == groupId) {
        _pendingRefresh = true;
      }
      return;
    }

    if (!force && _groupId == groupId && state is GetGroupLoaded) {
      return;
    }

    _isLoading = true;

    try {
      if (_groupId != groupId) {
        _groupId = groupId;
        await _subscribeToRealtime(groupId);
      }

      if (!_canOperate) return;

      final current = state;

      if (current is! GetGroupLoaded || current.group.groupId != groupId) {
        emit(GetGroupLoading());
      }

      final result = await _getGroupUseCase(GetGroupParams(groupId));

      if (!_canOperate) return;

      await result.fold(
        (failure) async => emit(GetGroupError(failure.message)),
        (group) async {
          if (group.isPrivate) {
            emit(GetGroupLoaded(group));
            return;
          }

          final membersResult = await _getMembersUseCase(
            GetGroupMembersParams(groupId),
          );

          if (!_canOperate) return;

          membersResult.fold(
            (failure) => emit(GetGroupError(failure.message)),
            (members) => emit(GetGroupLoaded(group, members: members)),
          );
        },
      );
    } finally {
      _isLoading = false;

      if (_pendingRefresh && _canOperate) {
        _pendingRefresh = false;
        await load(groupId, force: true);
      }
    }
  }

  Future<void> _subscribeToRealtime(String groupId) async {
    for (final sub in _socketSubs) {
      await sub.cancel();
    }

    _socketSubs.clear();

    if (!_canOperate) return;

    void listen(String event) {
      _socketSubs.add(
        _socketService.on(event).listen((data) {
          if (!_canOperate) return;
          if (data['group_id'] != groupId) return;

          load(groupId, force: true);
        }),
      );
    }

    _socketSubs.add(
      _socketService.onReconnected.listen((_) => load(groupId, force: true)),
    );

    listen('group.updated');
    listen('group.member_joined');
    listen('group.member_removed');
    listen('group.member_left');
    listen('group.admin_transferred');

    _socketSubs.add(
      _socketService.on('group.deleted').listen((data) {
        if (!_canOperate) return;
        if (data['group_id'] != groupId) return;

        _markGroupUnavailable();
      }),
    );

    _socketSubs.add(
      _socketService.on('group.membership_changed').listen((data) {
        if (!_canOperate) return;
        if (data['group_id'] != groupId) return;

        if (data['reason'] != 'joined') {
          _markGroupUnavailable();
        }
      }),
    );
  }

  void _markGroupUnavailable() {
    if (!_canOperate) return;

    _groupUnavailable = true;
    _pendingRefresh = false;

    emit(GetGroupClosed());
  }

  @override
  Future<void> close() async {
    _isClosing = true;
    _pendingRefresh = false;

    for (final sub in _socketSubs) {
      await sub.cancel();
    }

    _socketSubs.clear();

    return super.close();
  }
}
