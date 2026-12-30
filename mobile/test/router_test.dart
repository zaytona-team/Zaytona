import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:zaytona/core/di/injection_container.dart';
import 'package:zaytona/core/error/result.dart';
import 'package:zaytona/core/usecase/usecase.dart';
import 'package:zaytona/features/groups/domain/entities/group.dart';
import 'package:zaytona/features/groups/domain/entities/group_member.dart';
import 'package:zaytona/features/groups/domain/usecases/get_group_members_usecase.dart';
import 'package:zaytona/features/groups/domain/usecases/get_group_usecase.dart';
import 'package:zaytona/features/groups/domain/usecases/list_groups_usecase.dart';
import 'package:zaytona/features/groups/presentation/cubit/groups/get_group_cubit.dart';
import 'package:zaytona/features/groups/presentation/cubit/groups/list_groups_cubit.dart';
import 'package:zaytona/features/lists/domain/entities/shopping_list.dart';
import 'package:zaytona/features/lists/domain/usecases/delete_list_usecase.dart';
import 'package:zaytona/features/lists/domain/usecases/get_group_lists_usecase.dart';
import 'package:zaytona/features/lists/presentation/cubit/lists/group_lists_cubit.dart';
import 'package:zaytona/l10n/app_localizations.dart';
import 'package:zaytona/router.dart';

import 'core/realtime/mock_socket_service.dart';

class _ListGroups extends Mock implements ListGroupsUseCase {}

class _GetGroup extends Mock implements GetGroupUseCase {}

class _GetMembers extends Mock implements GetGroupMembersUseCase {}

class _GetLists extends Mock implements GetGroupListsUseCase {}

class _DeleteList extends Mock implements DeleteListUseCase {}

const _groups = [
  Group(groupId: 'private', createdBy: 'me', name: 'Me', type: 'individual'),
  Group(groupId: 'shared', createdBy: 'me', name: 'Home', type: 'household'),
];

// /home and /groups only forward to the default group. That page must not stay
// alive under a group: each reload of the groups would forward again and pull
// the user out of the screen they are on (F-02).
void main() {
  late MockSocketService socket;

  setUpAll(() {
    registerFallbackValue(const NoParams());
    registerFallbackValue(const GetGroupParams(''));
    registerFallbackValue(const GetGroupMembersParams(''));
    registerFallbackValue(const GetGroupListsParams(''));
  });

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'access_token': 'token',
      'user_id': 'me',
    });
    socket = MockSocketService();
    final listGroups = _ListGroups();
    final getGroup = _GetGroup();
    final getMembers = _GetMembers();
    final getLists = _GetLists();
    when(() => listGroups(any()))
        .thenAnswer((_) async => const Success(_groups));
    when(() => getGroup(any())).thenAnswer((call) async {
      final id = (call.positionalArguments.single as GetGroupParams).groupId;
      return Success(_groups.firstWhere((g) => g.groupId == id));
    });
    when(() => getMembers(any()))
        .thenAnswer((_) async => const Success(<GroupMember>[]));
    when(() => getLists(any()))
        .thenAnswer((_) async => const Success(<ShoppingList>[]));
    sl
      ..registerLazySingleton(() => ListGroupsCubit(listGroups, socket))
      ..registerFactory(() => GetGroupCubit(getGroup, getMembers, socket))
      ..registerFactory(() => GroupListsCubit(getLists, _DeleteList(), socket));
  });

  tearDown(() => sl.reset());

  String location() => appRouter.routerDelegate.currentConfiguration.uri.path;

  // Not pumpAndSettle: the loading logo never stops spinning.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(WidgetTester tester, String path) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    appRouter.go(path);
    await tester.pumpWidget(MaterialApp.router(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      routerConfig: appRouter,
    ));
    await settle(tester);
  }

  testWidgets('a reconnection keeps the open group on screen', (tester) async {
    await open(tester, '/home');
    expect(location(), '/groups/private');
    appRouter.go('/groups/shared');
    await settle(tester);
    expect(location(), '/groups/shared');

    socket.reconnected();
    await settle(tester);

    expect(location(), '/groups/shared');
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('a group update from another member keeps it too', (tester) async {
    await open(tester, '/home');
    appRouter.go('/groups/shared');
    await settle(tester);

    socket.emit('group.membership_changed', {'reason': 'left', 'group_id': 'x'});
    await settle(tester);

    expect(location(), '/groups/shared');
  });

  testWidgets('a cold start on a group, as from a notification, stays there',
      (tester) async {
    await open(tester, '/groups/shared');

    expect(location(), '/groups/shared');
  });

  testWidgets('back on a group leaves the app, not to an endless spinner',
      (tester) async {
    await open(tester, '/home');

    expect(appRouter.canPop(), isFalse);
  });
}
