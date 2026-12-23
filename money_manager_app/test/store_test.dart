import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager_app/models.dart';
import 'package:money_manager_app/store.dart';

void main() {
  late Directory tmp;

  setUp(() async => tmp = await Directory.systemTemp.createTemp('mm_test'));
  tearDown(() async => tmp.delete(recursive: true));

  TransactionStore newStore() => TransactionStore(baseDir: () async => tmp);

  MainTransaction trip() => MainTransaction(
        id: 'm1',
        title: 'Trip',
        amount: 1000,
        note: 'Goa',
        dateTime: DateTime(2026, 12, 20, 10, 30),
      );

  SubTransaction entry(String id, double amount, EntryType type, {String? image}) => SubTransaction(
        id: id,
        title: 'E$id',
        amount: amount,
        dateTime: DateTime(2026, 12, 21),
        type: type,
        imagePath: image,
      );

  test('balance = amount + credit - debit', () async {
    final store = newStore();
    await store.load();
    await store.addMain(trip());
    await store.addSub('m1', entry('s1', 200, EntryType.debit));
    await store.addSub('m1', entry('s2', 50, EntryType.credit));

    final t = store.byId('m1')!;
    expect(t.debit, 200);
    expect(t.credit, 50);
    expect(t.balance, 850);
    expect(store.totalBalance, 850);
  });

  test('data persists and dates keep local time', () async {
    final store = newStore();
    await store.load();
    await store.addMain(trip());
    await store.addSub('m1', entry('s1', 200, EntryType.debit));

    final reloaded = newStore();
    await reloaded.load();
    final t = reloaded.byId('m1')!;
    expect(t.title, 'Trip');
    expect(t.note, 'Goa');
    expect(t.dateTime, DateTime(2026, 12, 20, 10, 30));
    expect(t.items.single.amount, 200);
  });

  test('editing main keeps its entries', () async {
    final store = newStore();
    await store.load();
    await store.addMain(trip());
    await store.addSub('m1', entry('s1', 200, EntryType.debit));
    await store.updateMain(trip().copyWith(title: 'Trip 2', amount: 2000, items: const []));

    final t = store.byId('m1')!;
    expect(t.title, 'Trip 2');
    expect(t.items.length, 1);
    expect(t.balance, 1800);
  });

  test('images are copied and cleaned up', () async {
    final src = File('${tmp.path}/picked.jpg')..writeAsBytesSync([1, 2, 3]);
    final store = newStore();
    await store.load();
    await store.addMain(trip());

    final stored = await store.saveImage(src.path);
    expect(File(stored).existsSync(), isTrue);
    await store.addSub('m1', entry('s1', 10, EntryType.debit, image: stored));

    // replacing the image deletes the old file
    final stored2 = await store.saveImage(src.path);
    await store.updateSub('m1', entry('s1', 10, EntryType.debit, image: stored2));
    expect(File(stored).existsSync(), isFalse);
    expect(File(stored2).existsSync(), isTrue);

    // deleting the main transaction deletes entry images
    await store.deleteMain('m1');
    expect(File(stored2).existsSync(), isFalse);
    expect(store.items, isEmpty);
  });

  test('corrupt data file does not crash', () async {
    File('${tmp.path}/transactions.json').writeAsStringSync('not json');
    final store = newStore();
    await store.load();
    expect(store.items, isEmpty);
  });
}
