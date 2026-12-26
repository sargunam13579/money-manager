import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:money_manager_app/models.dart';
import 'package:money_manager_app/services/export_service.dart';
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
        categoryId: 'travel',
        paymentMode: PaymentMode.bank,
      );

  SubTransaction entry(
    String id,
    double amount,
    EntryType type, {
    String categoryId = 'food',
    PaymentMode paymentMode = PaymentMode.upi,
    String? image,
  }) =>
      SubTransaction(
        id: id,
        title: 'E$id',
        amount: amount,
        dateTime: DateTime(2026, 12, 21),
        type: type,
        categoryId: categoryId,
        paymentMode: paymentMode,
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
    expect(store.totalEntries, 2);
  });

  test('data persists with category, paymentMode and local time', () async {
    final store = newStore();
    await store.load();
    await store.addMain(trip());
    await store.addSub(
      'm1',
      entry(
        's1',
        200,
        EntryType.debit,
        categoryId: 'shopping',
        paymentMode: PaymentMode.card,
      ),
    );

    final reloaded = newStore();
    await reloaded.load();
    final t = reloaded.byId('m1')!;
    expect(t.title, 'Trip');
    expect(t.note, 'Goa');
    expect(t.categoryId, 'travel');
    expect(t.paymentMode, PaymentMode.bank);
    expect(t.dateTime, DateTime(2026, 12, 20, 10, 30));
    expect(t.items.single.amount, 200);
    expect(t.items.single.categoryId, 'shopping');
    expect(t.items.single.paymentMode, PaymentMode.card);
  });

  test('legacy JSON without categoryId/paymentMode loads safely', () async {
    final legacy = [
      {
        'id': 'old1',
        'title': 'Old Account',
        'amount': 500,
        'note': 'Legacy',
        'dateTime': '2025-01-01T09:00:00.000',
        'items': [
          {
            'id': 'olds1',
            'title': 'Tea',
            'amount': 20,
            'note': '',
            'dateTime': '2025-01-01T10:00:00.000',
            'type': 'debit',
          },
        ],
      },
    ];
    File('${tmp.path}/transactions.json').writeAsStringSync(jsonEncode(legacy));
    final store = newStore();
    await store.load();
    final t = store.byId('old1')!;
    expect(t.categoryId, 'general');
    expect(t.items.single.categoryId, 'general');
    expect(t.items.single.paymentMode, PaymentMode.upi);
    expect(t.balance, 480);
  });

  test('editing main keeps its entries', () async {
    final store = newStore();
    await store.load();
    await store.addMain(trip());
    await store.addSub('m1', entry('s1', 200, EntryType.debit));
    await store.updateMain(
      trip().copyWith(title: 'Trip 2', amount: 2000, items: const []),
    );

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

    final stored2 = await store.saveImage(src.path);
    await store.updateSub('m1', entry('s1', 10, EntryType.debit, image: stored2));
    expect(File(stored).existsSync(), isFalse);
    expect(File(stored2).existsSync(), isTrue);

    await store.deleteMain('m1');
    expect(File(stored2).existsSync(), isFalse);
    expect(store.items, isEmpty);
  });

  test('main transaction image persists, cleans up on update/delete and backup', () async {
    final src = File('${tmp.path}/main.jpg')..writeAsBytesSync([9, 8, 7]);
    final store = newStore();
    await store.load();
    final mainImg = await store.saveImage(src.path);
    await store.addMain(trip().copyWith(imagePath: mainImg));
    expect(File(mainImg).existsSync(), isTrue);

    final backupJson = await store.exportBackupJson();
    final mainImg2 = await store.saveImage(src.path);
    await store.updateMain(store.byId('m1')!.copyWith(imagePath: mainImg2));
    expect(File(mainImg).existsSync(), isFalse);
    expect(File(mainImg2).existsSync(), isTrue);

    await store.deleteMain('m1');
    expect(File(mainImg2).existsSync(), isFalse);

    final imported = await store.importBackupJson(backupJson, replaceAll: true);
    expect(imported, 1);
    final restoredMainImg = store.byId('m1')!.imagePath;
    expect(restoredMainImg, isNotNull);
    expect(File(restoredMainImg!).readAsBytesSync(), [9, 8, 7]);
  });

  test('corrupt data file does not crash', () async {
    File('${tmp.path}/transactions.json').writeAsStringSync('not json');
    final store = newStore();
    await store.load();
    expect(store.items, isEmpty);
  });

  test('themeMode persists in settings.json', () async {
    final store = newStore();
    await store.load();
    expect(store.themeMode, ThemeMode.system);
    await store.setThemeMode(ThemeMode.dark);
    expect(store.themeMode, ThemeMode.dark);

    final reloaded = newStore();
    await reloaded.load();
    expect(reloaded.themeMode, ThemeMode.dark);
  });

  test('backup export & restore supports images, merge, replaceAll & path safety', () async {
    final src = File('${tmp.path}/receipt.jpg')..writeAsBytesSync([10, 20, 30, 40]);
    final store1 = newStore();
    await store1.load();
    await store1.addMain(trip());
    final savedImg = await store1.saveImage(src.path);
    await store1.addSub(
      'm1',
      entry('s1', 250, EntryType.debit, image: savedImg),
    );

    final backupJson = await store1.exportBackupJson();
    final backupMap = jsonDecode(backupJson) as Map<String, dynamic>;
    expect(backupMap['version'], 2);
    expect((backupMap['images'] as Map).isNotEmpty, isTrue);

    // Restore into a fresh directory
    final tmp2 = await Directory.systemTemp.createTemp('mm_restore');
    addTearDown(() => tmp2.delete(recursive: true));
    final store2 = TransactionStore(baseDir: () async => tmp2);
    await store2.load();

    // Add an existing item to test merge
    await store2.addMain(
      MainTransaction(
        id: 'existing',
        title: 'Home',
        amount: 5000,
        dateTime: DateTime(2026, 12, 1),
      ),
    );

    // Merge imports m1 without deleting existing
    final mergedCount = await store2.importBackupJson(backupJson, replaceAll: false);
    expect(mergedCount, 1);
    expect(store2.items.length, 2);
    final restoredSub = store2.byId('m1')!.items.single;
    expect(restoredSub.imagePath, isNotNull);
    expect(File(restoredSub.imagePath!).existsSync(), isTrue);
    expect(File(restoredSub.imagePath!).readAsBytesSync(), [10, 20, 30, 40]);

    // Merge again skips duplicate id
    final mergedAgain = await store2.importBackupJson(backupJson, replaceAll: false);
    expect(mergedAgain, 0);

    // ReplaceAll removes existing and restores only backup (plus path-traversal safety)
    final traversalMap = Map<String, dynamic>.from(backupMap);
    traversalMap['images'] = {
      '../../evil.jpg': base64Encode([9, 9]),
    };
    final replacedCount = await store2.importBackupJson(
      jsonEncode(traversalMap),
      replaceAll: true,
    );
    expect(replacedCount, 1);
    expect(store2.items.length, 1);
    expect(File('${tmp2.path}/evil.jpg').existsSync(), isFalse);
  });

  test('CSV export includes UTF-8 BOM and escapes commas/quotes', () {
    final tx = MainTransaction(
      id: 'c1',
      title: 'Food, "Cafe"',
      amount: 1000,
      dateTime: DateTime(2026, 12, 20, 12, 0),
      categoryId: 'food',
      items: [
        SubTransaction(
          id: 'cs1',
          title: 'Dosa, Idli',
          amount: 120.5,
          note: 'With "chutney"',
          dateTime: DateTime(2026, 12, 20, 12, 30),
          type: EntryType.debit,
          categoryId: 'food',
          paymentMode: PaymentMode.cash,
        ),
      ],
    );
    final csv = buildCsv([tx]);
    expect(csv.startsWith('\uFEFF'), isTrue);
    expect(csv, contains('"Food, ""Cafe"""'));
    expect(csv, contains('"Dosa, Idli"'));
    expect(csv, contains('"With ""chutney"""'));
    expect(csv, contains('Cash'));
    expect(csv, contains('120.50'));
  });

  test('PDF export succeeds with ₹ and Tamil text and has %PDF- header', () async {
    final tx = MainTransaction(
      id: 'p1',
      title: 'சென்னை பயணம் ₹',
      amount: 5000,
      note: 'வரவு செலவு',
      dateTime: DateTime(2026, 12, 22, 9, 0),
      categoryId: 'travel',
      items: [
        SubTransaction(
          id: 'ps1',
          title: 'உணவு ₹200',
          amount: 200,
          note: 'Lunch — spicy',
          dateTime: DateTime(2026, 12, 22, 13, 0),
          type: EntryType.debit,
          categoryId: 'food',
          paymentMode: PaymentMode.upi,
        ),
      ],
    );
    final bytes = await buildPdfBytes([tx], reportTitle: 'Test ₹ தமிழ்');
    expect(bytes.length, greaterThan(500));
    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
  });
}
