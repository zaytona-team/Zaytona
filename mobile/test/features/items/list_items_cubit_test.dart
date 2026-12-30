import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:zaytona/core/error/failure.dart';
import 'package:zaytona/core/error/result.dart';
import 'package:zaytona/features/items/domain/entities/list_item.dart';
import 'package:zaytona/features/items/domain/usecases/delete_all_items_usecase.dart';
import 'package:zaytona/features/items/domain/usecases/delete_item_usecase.dart';
import 'package:zaytona/features/items/domain/usecases/get_list_items_usecase.dart';
import 'package:zaytona/features/items/domain/usecases/set_purchased_usecase.dart';
import 'package:zaytona/features/items/domain/usecases/update_item_usecase.dart';
import 'package:zaytona/features/items/presentation/cubit/items/list_items_cubit.dart';
import 'package:zaytona/features/lists/domain/usecases/delete_list_usecase.dart';
import 'package:zaytona/features/lists/domain/usecases/rename_list_usecase.dart';

import '../../core/realtime/mock_socket_service.dart';

class _GetItems extends Mock implements GetListItemsUseCase {}

class _SetPurchased extends Mock implements SetPurchasedUseCase {}

class _UpdateItem extends Mock implements UpdateItemUseCase {}

class _DeleteItem extends Mock implements DeleteItemUseCase {}

class _DeleteAll extends Mock implements DeleteAllItemsUseCase {}

class _DeleteList extends Mock implements DeleteListUseCase {}

class _RenameList extends Mock implements RenameListUseCase {}

ListItem _item(String id, {double quantity = 1}) => ListItem(
  listItemId: id,
  listId: 'list',
  name: id,
  quantity: quantity,
  unit: 'pcs',
);

typedef _Items = Result<Failure, List<ListItem>>;

// What the open list does when the live connection is back (F-02).
void main() {
  late _GetItems getItems;
  late _UpdateItem updateItem;
  late MockSocketService socket;
  late ListItemsCubit cubit;
  late List<ListItemsState> states;

  setUpAll(() {
    registerFallbackValue(const GetListItemsParams(''));
    registerFallbackValue(UpdateItemParams(listId: '', item: _item('')));
  });

  void serverHas(List<ListItem> items) =>
      when(() => getItems(any())).thenAnswer((_) async => Success(items));

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({'user_id': 'me'});
    getItems = _GetItems();
    updateItem = _UpdateItem();
    socket = MockSocketService();
    cubit = ListItemsCubit(
      getItems,
      _SetPurchased(),
      updateItem,
      _DeleteItem(),
      _DeleteAll(),
      _DeleteList(),
      _RenameList(),
      socket,
    );
    serverHas([_item('milk'), _item('eggs')]);
    await cubit.load('list');
    states = [];
    cubit.stream.listen(states.add);
  });

  tearDown(() => cubit.close());

  Map<String, double> onScreen() => {
    for (final i in (cubit.state as ListItemsLoaded).items)
      i.listItemId: i.quantity,
  };

  test('shows what changed meanwhile, without a loading state', () async {
    serverHas([_item('eggs', quantity: 6), _item('bread')]);
    socket.reconnected();
    await pumpEventQueue();

    expect(onScreen(), {'eggs': 6, 'bread': 1});
    expect(states, [isA<ListItemsLoaded>()]);
  });

  test('keeps the list when the reload fails', () async {
    when(() => getItems(any()))
        .thenAnswer((_) async => const ResultError(NetworkFailure()));
    socket.reconnected();
    await pumpEventQueue();

    expect(onScreen(), {'milk': 1, 'eggs': 1});
    expect(states, isEmpty);
  });

  test('keeps a quantity that is still being saved', () async {
    final saved = Completer<Result<Failure, ListItem>>();
    when(() => updateItem(any())).thenAnswer((_) => saved.future);
    unawaited(cubit.changeQuantity(_item('milk'), 5));

    // The server answers before it has the new quantity.
    serverHas([_item('milk'), _item('eggs'), _item('bread')]);
    socket.reconnected();
    await pumpEventQueue();
    saved.complete(Success(_item('milk', quantity: 5)));
    await pumpEventQueue();

    expect(onScreen(), {'milk': 5, 'eggs': 1, 'bread': 1});
  });

  test('keeps a live event that arrives during the reload', () async {
    final slow = Completer<_Items>();
    when(() => getItems(any())).thenAnswer((_) => slow.future);
    socket.reconnected();
    await pumpEventQueue();

    serverHas([_item('milk'), _item('eggs'), _item('bread')]);
    socket.emit('item.added', {
      'list_id': 'list',
      'actor_user_id': 'someone-else',
      'item': {'list_item_id': 'bread', 'list_id': 'list', 'name': 'bread'},
    });
    await pumpEventQueue();
    slow.complete(Success([_item('milk'), _item('eggs')]));
    await pumpEventQueue();

    expect(onScreen().keys, ['milk', 'eggs', 'bread']);
  });
}
