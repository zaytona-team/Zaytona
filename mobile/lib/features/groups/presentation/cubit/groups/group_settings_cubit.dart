import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../../core/network/token_storage.dart';
import '../../../../../core/realtime/socket_service.dart';
import '../../../domain/entities/group.dart';
import '../../../domain/entities/group_member.dart';
import '../../../domain/usecases/delete_group_usecase.dart';
import '../../../domain/usecases/get_group_members_usecase.dart';
import '../../../domain/usecases/get_group_usecase.dart';
import '../../../domain/usecases/leave_group_usecase.dart';
import '../../../domain/usecases/remove_member_usecase.dart';
import '../../../domain/usecases/transfer_admin_usecase.dart';
import '../../../domain/usecases/update_group_usecase.dart';
import 'list_groups_cubit.dart';

part 'group_settings_state.dart';

/// Group settings screen state: loads group + members together, runs
/// mutations with a per-action in-flight flag, reloads after each success.
///
/// Also stays live via Socket.IO: any relevant group.* event just reloads
/// (matching this cubit's existing reload-not-patch convention), except a
/// removal/deletion that affects the current user, which closes the
/// screen via [GroupSettingsClosed] instead of reloading a group they can
/// no longer see.
class GroupSettingsCubit extends Cubit<GroupSettingsState> {
  GroupSettingsCubit(
    this._getGroup,
    this._getMembers,
    this._updateGroup,
    this._removeMember,
    this._transferAdmin,
    this._leaveGroup,
    this._deleteGroup,
    this._listGroupsCubit,
    this._socketService,
  ) : super(GroupSettingsInitial());

  final GetGroupUseCase _getGroup;
  final GetGroupMembersUseCase _getMembers;
  final UpdateGroupUseCase _updateGroup;
  final RemoveMemberUseCase _removeMember;
  final TransferAdminUseCase _transferAdmin;
  final LeaveGroupUseCase _leaveGroup;
  final DeleteGroupUseCase _deleteGroup;
  final ListGroupsCubit _listGroupsCubit;
  final SocketService _socketService;

  final List<StreamSubscription<Map<String, dynamic>>> _socketSubs = [];
  String? _subscribedGroupId;
  bool _isLoading = false;
  bool _pendingRefresh = false;
  bool _isClosing = false;
  bool _groupUnavailable = false;
  bool get _canOperate => !isClosed && !_isClosing && !_groupUnavailable;

  Future<void> initialize({
    required String groupId,
    Group? group,
    List<GroupMember> members = const [],
  }) async {
    if (!_canOperate || _isLoading) return;

    if (group == null || group.groupId != groupId) {
      await load(groupId);
      return;
    }

    _isLoading = true;

    try {
      await _subscribeToRealtime(groupId);

      if (!_canOperate) return;

      emit(GroupSettingsLoaded(group: group, members: members));
    } finally {
      _isLoading = false;

      if (_pendingRefresh && _canOperate) {
        _pendingRefresh = false;
        await load(groupId);
      }
    }
  }

  /// With [keepContent], a loaded screen stays visible — its actions are
  /// disabled while loading, and a failure only shows a message on it.
  Future<void> load(String groupId, {bool keepContent = false}) async {
    if (!_canOperate) return;

    final current = state;

    if (_isLoading ||
        (current is GroupSettingsLoaded && current.actionInFlight)) {
      _pendingRefresh = true;
      return;
    }

    _isLoading = true;

    final kept = keepContent && current is GroupSettingsLoaded ? current : null;
    void fail(String message) => emit(
      kept?.copyWith(actionError: message) ?? GroupSettingsError(message),
    );

    try {
      await _subscribeToRealtime(groupId);

      if (!_canOperate) return;

      emit(kept?.copyWith(actionInFlight: true) ?? GroupSettingsLoading());

      final groupResult = await _getGroup(GetGroupParams(groupId));

      if (!_canOperate) return;

      await groupResult.fold(
        (failure) async => fail(failure.message),
        (group) async {
          if (group.isPrivate) {
            emit(GroupSettingsLoaded(group: group, members: const []));
            return;
          }

          final membersResult = await _getMembers(
            GetGroupMembersParams(groupId),
          );

          if (!_canOperate) return;

          membersResult.fold(
            (failure) => fail(failure.message),
            (members) =>
                emit(GroupSettingsLoaded(group: group, members: members)),
          );
        },
      );
    } finally {
      _isLoading = false;

      if (_pendingRefresh && _canOperate) {
        _pendingRefresh = false;
        await load(groupId);
      }
    }
  }

  Future<void> _subscribeToRealtime(String groupId) async {
    if (!_canOperate || _subscribedGroupId == groupId) return;

    for (final sub in _socketSubs) {
      await sub.cancel();
    }

    _socketSubs.clear();

    if (!_canOperate) return;

    final myId = await TokenStorage.readUserId();

    if (!_canOperate) return;

    _subscribedGroupId = groupId;

    void listen(String event, void Function(Map<String, dynamic>) handler) {
      _socketSubs.add(
        _socketService.on(event).listen((data) {
          if (!_canOperate) return;
          if (data['group_id'] != groupId) return;

          handler(data);
        }),
      );
    }

    _socketSubs.add(
      _socketService.onReconnected.listen(
        (_) => load(groupId, keepContent: true),
      ),
    );

    listen('group.member_joined', (_) => load(groupId));

    listen('group.member_removed', (data) {
      if (myId != null && data['target_user_id'] == myId) {
        _markGroupUnavailable();
      } else {
        load(groupId);
      }
    });

    listen('group.admin_transferred', (_) => load(groupId));
    listen('group.member_left', (_) => load(groupId));
    listen('group.updated', (_) => load(groupId));
    listen('group.deleted', (_) => _markGroupUnavailable());
  }

  @override
  Future<void> close() async {
    _isClosing = true;
    _pendingRefresh = false;

    for (final sub in _socketSubs) {
      await sub.cancel();
    }

    _socketSubs.clear();
    _subscribedGroupId = null;

    return super.close();
  }

  Future<void> _flushPendingRefresh(String groupId) async {
    if (!_canOperate || !_pendingRefresh) return;

    _pendingRefresh = false;
    await load(groupId);
  }

  Future<void> updateIdentity({String? name, String? icon}) async {
    if (!_canOperate || _isLoading) return;

    final current = state;

    if (current is! GroupSettingsLoaded || current.actionInFlight) return;

    emit(current.copyWith(actionInFlight: true));

    final result = await _updateGroup(
      UpdateGroupParams(groupId: current.group.groupId, name: name, icon: icon),
    );

    if (!_canOperate) return;

    result.fold(
      (failure) => emit(
        current.copyWith(actionInFlight: false, actionError: failure.message),
      ),
      (group) {
        _listGroupsCubit.upsertGroup(group);
        emit(current.copyWith(group: group, actionInFlight: false));
      },
    );

    await _flushPendingRefresh(current.group.groupId);
  }

  Future<void> removeMember(String userId) async {
    await _mutateAndReload(
      (groupId) =>
          _removeMember(RemoveMemberParams(groupId: groupId, userId: userId)),
    );
  }

  Future<void> transferAdmin(String userId) async {
    await _mutateAndReload(
      (groupId) =>
          _transferAdmin(TransferAdminParams(groupId: groupId, userId: userId)),
    );
  }

  Future<void> leave() async {
    await _closeGroup((groupId) => _leaveGroup(LeaveGroupParams(groupId)));
  }

  Future<void> deleteGroup() async {
    await _closeGroup((groupId) => _deleteGroup(DeleteGroupParams(groupId)));
  }

  Future<void> _mutateAndReload(Future<dynamic> Function(String) action) async {
    if (!_canOperate || _isLoading) return;

    final current = state;

    if (current is! GroupSettingsLoaded || current.actionInFlight) return;

    emit(current.copyWith(actionInFlight: true));

    final result = await action(current.group.groupId);

    if (!_canOperate) return;

    await result.fold(
      (failure) async {
        emit(
          current.copyWith(actionInFlight: false, actionError: failure.message),
        );

        await _flushPendingRefresh(current.group.groupId);
      },
      (_) async {
        _pendingRefresh = false;

        emit(current.copyWith(actionInFlight: false));

        await load(current.group.groupId);
      },
    );
  }

  void _markGroupUnavailable() {
    if (!_canOperate) return;

    _groupUnavailable = true;
    _pendingRefresh = false;

    emit(GroupSettingsClosed());
  }

  Future<void> _closeGroup(Future<dynamic> Function(String) action) async {
    if (!_canOperate || _isLoading) return;

    final current = state;

    if (current is! GroupSettingsLoaded || current.actionInFlight) return;

    emit(current.copyWith(actionInFlight: true));

    final result = await action(current.group.groupId);

    if (!_canOperate) return;

    await result.fold(
      (failure) async {
        emit(
          current.copyWith(actionInFlight: false, actionError: failure.message),
        );

        await _flushPendingRefresh(current.group.groupId);
      },
      (_) async {
        _listGroupsCubit.removeGroup(current.group.groupId);
        _markGroupUnavailable();
      },
    );
  }
}
