import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../../core/realtime/socket_service.dart';
import '../../../domain/entities/shopping_list.dart';
import '../../../domain/usecases/delete_list_usecase.dart';
import '../../../domain/usecases/get_group_lists_usecase.dart';

part 'group_lists_state.dart';

class GroupListsCubit extends Cubit<GroupListsState> {
  GroupListsCubit(
    this._getGroupListsUseCase,
    this._deleteListUseCase,
    this._socketService,
  ) : super(GroupListsInitial());

  final GetGroupListsUseCase _getGroupListsUseCase;
  final DeleteListUseCase _deleteListUseCase;
  final SocketService _socketService;

  final List<StreamSubscription<Map<String, dynamic>>> _socketSubs = [];

  String? _groupId;
  bool _isLoading = false;
  bool _pendingRefresh = false;
  bool _isClosing = false;
  Timer? _refreshTimer;

  Future<void> load(String groupId, {bool force = false}) async {
    if (isClosed || _isClosing) return;

    if (_isLoading) {
      if (force && _groupId == groupId) {
        _pendingRefresh = true;
      }
      return;
    }

    if (!force && _groupId == groupId && state is GroupListsLoaded) {
      return;
    }

    _isLoading = true;

    try {
      final groupChanged = _groupId != groupId;

      if (groupChanged) {
        _groupId = groupId;
        await _subscribeToRealtime(groupId);
      }

      if (isClosed || _isClosing) return;

      if (groupChanged || state is! GroupListsLoaded) {
        emit(GroupListsLoading());
      }

      final result = await _getGroupListsUseCase(GetGroupListsParams(groupId));

      if (isClosed || _isClosing) return;

      result.fold(
        (failure) => emit(GroupListsError(failure.message)),
        (lists) => emit(GroupListsLoaded(lists)),
      );
    } finally {
      _isLoading = false;

      if (_pendingRefresh && !isClosed && !_isClosing) {
        _pendingRefresh = false;
        await load(groupId, force: true);
      }
    }
  }

  void _scheduleRefresh(String groupId) {
    if (isClosed || _isClosing || _groupId != groupId) return;

    _refreshTimer?.cancel();

    _refreshTimer = Timer(const Duration(milliseconds: 300), () {
      if (isClosed || _isClosing || _groupId != groupId) return;

      load(groupId, force: true);
    });
  }

  Future<void> _subscribeToRealtime(String groupId) async {
    for (final sub in _socketSubs) {
      await sub.cancel();
    }

    _socketSubs.clear();

    if (isClosed || _isClosing) return;

    void listen(String event, {bool matchList = false}) {
      _socketSubs.add(
        _socketService.on(event).listen((data) {
          if (isClosed || _isClosing) return;

          if (data['group_id'] != groupId) {
            if (!matchList || data['group_id'] != null) return;

            final current = state;

            if (current is! GroupListsLoaded) return;

            final belongsToGroup = current.lists.any(
              (list) => list.listId == data['list_id'],
            );

            if (!belongsToGroup) return;
          }

          _scheduleRefresh(groupId);
        }),
      );
    }

    _socketSubs.add(
      _socketService.onReconnected.listen((_) => _scheduleRefresh(groupId)),
    );

    listen('list.created');
    listen('list.updated');
    listen('list.deleted');
    listen('list.completed');
    listen('list.items_imported');

    listen('item.added', matchList: true);
    listen('item.updated', matchList: true);
    listen('item.deleted', matchList: true);
    listen('item.purchased', matchList: true);
    listen('item.unpurchased', matchList: true);
    listen('item.bulk_deleted', matchList: true);
    listen('trip.completed', matchList: true);
  }

  Future<bool> deleteList({
    required String groupId,
    required String listId,
  }) async {
    if (isClosed || _isClosing) return false;

    final result = await _deleteListUseCase(
      DeleteListParams(groupId: groupId, listId: listId),
    );

    if (isClosed || _isClosing) return false;

    return result.fold(
      (failure) {
        emit(GroupListsError(failure.message));
        return false;
      },
      (_) {
        final currentState = state;

        if (_groupId == groupId && currentState is GroupListsLoaded) {
          emit(
            GroupListsLoaded(
              currentState.lists
                  .where((list) => list.listId != listId)
                  .toList(),
            ),
          );
        }

        if (_isLoading && _groupId == groupId) {
          _pendingRefresh = true;
        }

        return true;
      },
    );
  }

  @override
  Future<void> close() async {
    _isClosing = true;
    _refreshTimer?.cancel();

    for (final sub in _socketSubs) {
      await sub.cancel();
    }

    _socketSubs.clear();
    return super.close();
  }
}
