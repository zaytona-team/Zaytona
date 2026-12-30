import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:zaytona/core/error/failure.dart';
import 'package:zaytona/core/error/result.dart';
import 'package:zaytona/core/usecase/usecase.dart';
import 'package:zaytona/features/groups/domain/entities/group.dart';
import 'package:zaytona/features/groups/domain/entities/group_member.dart';
import 'package:zaytona/features/groups/domain/usecases/delete_group_usecase.dart';
import 'package:zaytona/features/groups/domain/usecases/get_group_members_usecase.dart';
import 'package:zaytona/features/groups/domain/usecases/get_group_usecase.dart';
import 'package:zaytona/features/groups/domain/usecases/leave_group_usecase.dart';
import 'package:zaytona/features/groups/domain/usecases/list_groups_usecase.dart';
import 'package:zaytona/features/groups/domain/usecases/remove_member_usecase.dart';
import 'package:zaytona/features/groups/domain/usecases/transfer_admin_usecase.dart';
import 'package:zaytona/features/groups/domain/usecases/update_group_usecase.dart';
import 'package:zaytona/features/groups/presentation/cubit/groups/get_group_cubit.dart';
import 'package:zaytona/features/groups/presentation/cubit/groups/group_settings_cubit.dart';
import 'package:zaytona/features/groups/presentation/cubit/groups/list_groups_cubit.dart';
import 'package:zaytona/features/histories/domain/entities/history_model.dart';
import 'package:zaytona/features/histories/domain/entities/trip_history_entry.dart';
import 'package:zaytona/features/histories/domain/usecases/get_list_history_usecase.dart';
import 'package:zaytona/features/histories/domain/usecases/get_list_trips_usecase.dart';
import 'package:zaytona/features/histories/presentation/cubit/history_cubit.dart';
import 'package:zaytona/features/items/presentation/cubit/trip/active_trip_cubit.dart';
import 'package:zaytona/features/lists/domain/entities/shopping_list.dart';
import 'package:zaytona/features/lists/domain/usecases/delete_list_usecase.dart';
import 'package:zaytona/features/lists/domain/usecases/get_group_lists_usecase.dart';
import 'package:zaytona/features/lists/presentation/cubit/lists/group_lists_cubit.dart';
import 'package:zaytona/features/notifications/domain/entities/active_trip.dart';
import 'package:zaytona/features/notifications/domain/usecases/assign_buyer_usecase.dart';
import 'package:zaytona/features/notifications/domain/usecases/get_active_trip_usecase.dart';

import '../core/realtime/mock_socket_service.dart';

class _ListGroups extends Mock implements ListGroupsUseCase {}

class _GetGroup extends Mock implements GetGroupUseCase {}

class _GetMembers extends Mock implements GetGroupMembersUseCase {}

class _GetLists extends Mock implements GetGroupListsUseCase {}

class _GetTrip extends Mock implements GetActiveTripUseCase {}

class _GetHistory extends Mock implements GetListHistoryUseCase {}

class _GetTrips extends Mock implements GetListTripsUseCase {}

class _DeleteList extends Mock implements DeleteListUseCase {}

class _AssignBuyer extends Mock implements AssignBuyerUseCase {}

class _UpdateGroup extends Mock implements UpdateGroupUseCase {}

class _RemoveMember extends Mock implements RemoveMemberUseCase {}

class _TransferAdmin extends Mock implements TransferAdminUseCase {}

class _LeaveGroup extends Mock implements LeaveGroupUseCase {}

class _DeleteGroup extends Mock implements DeleteGroupUseCase {}

Group _group(String name) =>
    Group(groupId: 'g', createdBy: 'me', name: name, type: 'household');

// Every open screen catches up when the live connection is back, without
// going through its loading state (F-02). The items of a list have their
// own tests in items/list_items_cubit_test.dart.
void main() {
  late MockSocketService socket;
  late _GetGroup getGroup;
  late _GetMembers getMembers;

  setUpAll(() {
    registerFallbackValue(const NoParams());
    registerFallbackValue(const GetGroupParams(''));
    registerFallbackValue(const GetGroupMembersParams(''));
    registerFallbackValue(const GetGroupListsParams(''));
    registerFallbackValue(const GetActiveTripParams(''));
    registerFallbackValue(const GetListTripsParams(''));
    registerFallbackValue(
      GetListHistoryParams(
        listId: '',
        resolveName: (_) => '',
        resolveAvatar: (_) => null,
      ),
    );
  });

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'user_id': 'me'});
    socket = MockSocketService();
    getGroup = _GetGroup();
    getMembers = _GetMembers();
    when(() => getGroup(any())).thenAnswer((_) async => Success(_group('Old')));
    when(() => getMembers(any()))
        .thenAnswer((_) async => const Success(<GroupMember>[]));
  });

  /// The states [cubit] goes through because of a reconnection.
  Future<List<S>> reconnect<S>(Cubit<S> cubit) async {
    final states = <S>[];
    final subscription = cubit.stream.listen(states.add);
    socket.reconnected();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await subscription.cancel();
    return states;
  }

  test('groups in the drawer', () async {
    final listGroups = _ListGroups();
    when(() => listGroups(any()))
        .thenAnswer((_) async => Success([_group('Old')]));
    final cubit = ListGroupsCubit(listGroups, socket);
    addTearDown(cubit.close);

    expect(await reconnect(cubit), isEmpty, reason: 'nothing loaded yet');

    await cubit.load();
    when(() => listGroups(any()))
        .thenAnswer((_) async => Success([_group('New')]));
    expect(await reconnect(cubit), [
      isA<ListGroupsRefreshing>(),
      isA<ListGroupsLoaded>().having((s) => s.groups.single.name, 'name', 'New'),
    ]);
  });

  test('group page', () async {
    final cubit = GetGroupCubit(getGroup, getMembers, socket);
    addTearDown(cubit.close);
    await cubit.load('g');

    when(() => getGroup(any())).thenAnswer((_) async => Success(_group('New')));
    expect(await reconnect(cubit), [
      isA<GetGroupLoaded>().having((s) => s.group.name, 'name', 'New'),
    ]);
  });

  test('lists of a group', () async {
    final getLists = _GetLists();
    when(() => getLists(any()))
        .thenAnswer((_) async => const Success(<ShoppingList>[]));
    final cubit = GroupListsCubit(getLists, _DeleteList(), socket);
    addTearDown(cubit.close);
    await cubit.load('g');

    when(() => getLists(any())).thenAnswer(
      (_) async => const Success([
        ShoppingList(listId: 'l', createdBy: 'b', name: 'New', status: 'active'),
      ]),
    );
    expect(await reconnect(cubit), [
      isA<GroupListsLoaded>().having((s) => s.lists.single.name, 'name', 'New'),
    ]);
  });

  test('group settings', () async {
    final cubit = GroupSettingsCubit(
      getGroup,
      getMembers,
      _UpdateGroup(),
      _RemoveMember(),
      _TransferAdmin(),
      _LeaveGroup(),
      _DeleteGroup(),
      ListGroupsCubit(_ListGroups(), socket),
      socket,
    );
    addTearDown(cubit.close);
    await cubit.load('g');
    Matcher shows(String name, {required bool disabled, String? error}) =>
        isA<GroupSettingsLoaded>()
            .having((s) => s.group.name, 'name', name)
            .having((s) => s.actionInFlight, 'disabled', disabled)
            .having((s) => s.actionError, 'error', error);

    when(() => getGroup(any()))
        .thenAnswer((_) async => const ResultError(ServerFailure('oops')));
    expect(await reconnect(cubit), [
      shows('Old', disabled: true),
      shows('Old', disabled: false, error: 'oops'),
    ]);

    when(() => getGroup(any())).thenAnswer((_) async => Success(_group('New')));
    expect(await reconnect(cubit), [
      shows('Old', disabled: true),
      shows('New', disabled: false),
    ]);
  });

  test('buyer of a list', () async {
    final getTrip = _GetTrip();
    when(() => getTrip(any())).thenAnswer((_) async => const Success(null));
    final cubit = ActiveTripCubit(getTrip, _AssignBuyer(), socket);
    addTearDown(cubit.close);
    await cubit.load('l');

    when(() => getTrip(any()))
        .thenAnswer((_) async => const ResultError(NetworkFailure()));
    expect(await reconnect(cubit), isEmpty);

    when(() => getTrip(any())).thenAnswer(
      (_) async => const Success(ActiveTrip(tripId: 't', buyerId: 'me')),
    );
    expect(await reconnect(cubit), [
      isA<ActiveTripLoaded>().having((s) => s.isMine, 'isMine', true),
    ]);
  });

  test('history', () async {
    final getHistory = _GetHistory();
    final getTrips = _GetTrips();
    when(() => getHistory(any()))
        .thenAnswer((_) async => const Success(<HistoryModel>[]));
    when(() => getTrips(any()))
        .thenAnswer((_) async => const Success(<TripHistoryEntry>[]));
    final cubit = HistoryCubit(getHistory, getMembers, getTrips, socket);
    addTearDown(cubit.close);
    await cubit.load('g', 'l');

    expect(await reconnect(cubit), [isA<HistoryLoaded>()]);

    when(() => getHistory(any()))
        .thenAnswer((_) async => const ResultError(NetworkFailure()));
    expect(await reconnect(cubit), isEmpty);
  });
}
