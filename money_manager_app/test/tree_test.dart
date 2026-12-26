import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager_app/models.dart';
import 'package:money_manager_app/services/export_service.dart';
import 'package:money_manager_app/store.dart';

SubTransaction e(
  String id,
  double amount,
  EntryType type, {
  List<SubTransaction> children = const [],
  String? image,
}) =>
    SubTransaction(
      id: id,
      title: 'T$id',
      amount: amount,
      dateTime: DateTime(2026, 12, 21),
      type: type,
      imagePath: image,
      children: children,
    );

void main() {
  late Directory tmp;

  setUp(() async => tmp = await Directory.systemTemp.createTemp('mm_tree'));
  tearDown(() async => tmp.delete(recursive: true));

  TransactionStore newStore() => TransactionStore(baseDir: () async => tmp);

  MainTransaction trip() => MainTransaction(
        id: 'm1',
        title: 'Trip',
        amount: 10000,
        dateTime: DateTime(2026, 12, 20),
      );

  test('parent amount is auto total of children and rolls up to main', () async {
    final store = newStore();
    await store.load();
    await store.addMain(trip());
    // Folder-style entry with amount 0: adding children computes the total without carrying.
    await store.addSub('m1', e('food', 0, EntryType.debit));
    expect(store.byId('m1')!.balance, 10000);

    await store.addSub('m1', e('bf', 500, EntryType.debit), parentId: 'food');
    await store.addSub('m1', e('lunch', 0, EntryType.debit), parentId: 'food');

    final food = findEntry(store.byId('m1')!.items, 'food')!;
    expect(food.children.length, 2);
    expect(food.effectiveAmount, 500);
    expect(store.byId('m1')!.debit, 500);
    expect(store.byId('m1')!.balance, 9500);

    // 3rd level: Lunch (0) split into Meals 600 + a Refund credit 100
    await store.addSub('m1', e('meals', 600, EntryType.debit), parentId: 'lunch');
    await store.addSub('m1', e('refund', 100, EntryType.credit), parentId: 'lunch');
    final lunch = findEntry(store.byId('m1')!.items, 'lunch')!;
    expect(lunch.children.length, 2);
    expect(lunch.effectiveAmount, 500); // 600 - 100
    expect(findEntry(store.byId('m1')!.items, 'food')!.effectiveAmount, 1000);
    expect(store.byId('m1')!.balance, 9000);
    expect(store.totalEntries, 5);
    expect(store.byId('m1')!.descendantCount, 5);
  });

  test('adding first child to entry with amount > 0 auto-carries it inside (same title) recursively', () async {
    final src = File('${tmp.path}/bill.jpg')..writeAsBytesSync([3, 4, 5]);
    final store = newStore();
    await store.load();
    await store.addMain(
      MainTransaction(
        id: 'hc',
        title: 'Home Construction',
        amount: 100000,
        dateTime: DateTime(2026, 12, 20),
      ),
    );
    final billPath = await store.saveImage(src.path);
    await store.addSub(
      'hc',
      SubTransaction(
        id: 'manal',
        title: 'Manal',
        amount: 10000,
        note: 'First load',
        dateTime: DateTime(2026, 12, 21, 9, 0),
        type: EntryType.debit,
        categoryId: 'bills',
        paymentMode: PaymentMode.cash,
        imagePath: billPath,
      ),
    );

    // Add second entry inside Manal -> original Manal (10,000 + photo + note) moves inside.
    await store.addSub(
      'hc',
      SubTransaction(
        id: 'load2',
        title: 'Manal load 2',
        amount: 12000,
        dateTime: DateTime(2026, 12, 22, 10, 0),
        type: EntryType.debit,
      ),
      parentId: 'manal',
    );

    final manal = findEntry(store.byId('hc')!.items, 'manal')!;
    expect(manal.amount, 0);
    expect(manal.imagePath, isNull);
    expect(manal.children.length, 2);
    expect(manal.effectiveAmount, 22000);
    expect(store.byId('hc')!.balance, 78000);

    final carried = manal.children.first;
    expect(carried.title, 'Manal');
    expect(carried.amount, 10000);
    expect(carried.note, 'First load');
    expect(carried.categoryId, 'bills');
    expect(carried.paymentMode, PaymentMode.cash);
    expect(carried.imagePath, billPath);
    expect(File(billPath).existsSync(), isTrue);

    // Adding a 3rd entry does NOT re-carry or duplicate.
    await store.addSub(
      'hc',
      SubTransaction(
        id: 'load3',
        title: 'Manal load 3',
        amount: 3000,
        dateTime: DateTime(2026, 12, 23, 11, 0),
        type: EntryType.debit,
      ),
      parentId: 'manal',
    );
    expect(findEntry(store.byId('hc')!.items, 'manal')!.children.length, 3);
    expect(store.byId('hc')!.balance, 75000);

    // Recursive loop: adding inside the carried Manal (10,000) carries it one level deeper!
    await store.addSub(
      'hc',
      SubTransaction(
        id: 'tip',
        title: 'Unloading tip',
        amount: 500,
        dateTime: DateTime(2026, 12, 23, 12, 0),
        type: EntryType.debit,
      ),
      parentId: carried.id,
    );

    final carriedParent = findEntry(store.byId('hc')!.items, carried.id)!;
    expect(carriedParent.amount, 0);
    expect(carriedParent.imagePath, isNull);
    expect(carriedParent.children.length, 2);
    expect(carriedParent.children.first.title, 'Manal');
    expect(carriedParent.children.first.amount, 10000);
    expect(carriedParent.children.first.imagePath, billPath);
    expect(carriedParent.children.last.id, 'tip');
    expect(carriedParent.effectiveAmount, 10500);
    expect(findEntry(store.byId('hc')!.items, 'manal')!.effectiveAmount, 25500);
    expect(store.byId('hc')!.balance, 74500);
  });

  test('adding first child to zero-amount entry does NOT auto-carry', () async {
    final store = newStore();
    await store.load();
    await store.addMain(trip());
    await store.addSub('m1', e('folder', 0, EntryType.debit));
    await store.addSub('m1', e('item', 250, EntryType.debit), parentId: 'folder');

    final folder = findEntry(store.byId('m1')!.items, 'folder')!;
    expect(folder.children.length, 1);
    expect(folder.children.single.id, 'item');
    expect(folder.effectiveAmount, 250);
  });

  test('tree persists and resolves breadcrumb chain', () async {
    final store = newStore();
    await store.load();
    await store.addMain(trip());
    await store.addSub('m1', e('a', 0, EntryType.debit));
    await store.addSub('m1', e('b', 0, EntryType.debit), parentId: 'a');
    await store.addSub('m1', e('c', 70, EntryType.debit), parentId: 'b');

    final reloaded = newStore();
    await reloaded.load();
    final chain = reloaded.entryChain('m1', ['a', 'b', 'c'])!;
    expect(chain.map((x) => x.id), ['a', 'b', 'c']);
    expect(chain.first.effectiveAmount, 70);
    expect(reloaded.entryChain('m1', ['a', 'missing']), isNull);
  });

  test('updating a parent keeps its children; deleting removes subtree images', () async {
    final src = File('${tmp.path}/pic.jpg')..writeAsBytesSync([1, 2]);
    final store = newStore();
    await store.load();
    await store.addMain(trip());
    await store.addSub('m1', e('food', 0, EntryType.debit));
    final img = await store.saveImage(src.path);
    await store.addSub('m1', e('bf', 50, EntryType.debit, image: img), parentId: 'food');

    // Edit form returns the entry without children: they must be kept.
    await store.updateSub(
      'm1',
      SubTransaction(
        id: 'food',
        title: 'Food & Drinks',
        amount: 0,
        dateTime: DateTime(2026, 12, 21),
        type: EntryType.debit,
      ),
    );
    final food = findEntry(store.byId('m1')!.items, 'food')!;
    expect(food.title, 'Food & Drinks');
    expect(food.children.single.id, 'bf');

    await store.deleteSub('m1', 'food');
    expect(store.byId('m1')!.items, isEmpty);
    expect(File(img).existsSync(), isFalse);
  });

  test('backup round-trips nested entries with nested images', () async {
    final src = File('${tmp.path}/r.jpg')..writeAsBytesSync([7, 7, 7]);
    final store = newStore();
    await store.load();
    await store.addMain(trip());
    await store.addSub('m1', e('food', 0, EntryType.debit));
    final img = await store.saveImage(src.path);
    await store.addSub('m1', e('bf', 50, EntryType.debit, image: img), parentId: 'food');

    final json = await store.exportBackupJson();

    final tmp2 = await Directory.systemTemp.createTemp('mm_tree2');
    addTearDown(() => tmp2.delete(recursive: true));
    final store2 = TransactionStore(baseDir: () async => tmp2);
    await store2.load();
    await store2.importBackupJson(json, replaceAll: true);

    final bf = findEntry(store2.byId('m1')!.items, 'bf')!;
    expect(bf.imagePath, isNotNull);
    expect(File(bf.imagePath!).readAsBytesSync(), [7, 7, 7]);
    expect(store2.byId('m1')!.balance, 9950);
  });

  test('CSV lists every level with path; PDF builds for deep trees', () async {
    final tx = trip().copyWith(items: [
      e('food', 0, EntryType.debit, children: [
        e('lunch', 0, EntryType.debit, children: [e('dosa', 120, EntryType.debit)]),
      ]),
    ]);
    final csv = buildCsv([tx]);
    expect(csv, contains('Trip > Tfood > Tlunch > Tdosa'));
    expect(csv, contains(',3,Tdosa,'));
    expect(csv.split('\n').where((l) => l.trim().isNotEmpty).length, 4);

    final pdf = await buildPdfBytes([tx]);
    expect(ascii.decode(pdf.sublist(0, 5)), '%PDF-');
  });

  test('legacy entries without children still load', () {
    final sub = SubTransaction.fromJson({
      'id': 'x',
      'title': 'Old',
      'amount': 10,
      'type': 'debit',
      'dateTime': '2025-01-01T00:00:00.000',
    });
    expect(sub.children, isEmpty);
    expect(sub.effectiveAmount, 10);
  });
}
