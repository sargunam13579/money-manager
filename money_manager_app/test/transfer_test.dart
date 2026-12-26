import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:money_manager_app/main.dart';
import 'package:money_manager_app/models.dart';
import 'package:money_manager_app/store.dart';

void main() {
  late Directory tmp;

  setUp(() async => tmp = await Directory.systemTemp.createTemp('mm_transfer'));
  tearDown(() async => tmp.delete(recursive: true));

  TransactionStore newStore() => TransactionStore(baseDir: () async => tmp);

  test('transfer between two main transactions updates both balances', () async {
    final store = newStore();
    await store.load();
    await store.addMain(
      MainTransaction(
        id: 'salary',
        title: 'Salary',
        amount: 50000,
        dateTime: DateTime(2026, 12, 1),
      ),
    );
    await store.addMain(
      MainTransaction(
        id: 'hc',
        title: 'Home Construction',
        amount: 10000,
        dateTime: DateTime(2026, 12, 2),
      ),
    );

    final res = await store.addTransfer(
      from: const TreeNodeLocation(mainId: 'salary', label: 'Salary'),
      to: const TreeNodeLocation(mainId: 'hc', label: 'Home Construction'),
      amount: 20000,
      note: 'Budget shift',
      dateTime: DateTime(2026, 12, 10, 11, 30),
      categoryId: 'savings',
      paymentMode: PaymentMode.bank,
    );

    expect(store.byId('salary')!.balance, 30000);
    expect(store.byId('hc')!.balance, 30000);

    final debit = findEntry(store.byId('salary')!.items, res.fromEntryId)!;
    final credit = findEntry(store.byId('hc')!.items, res.toEntryId)!;
    expect(debit.isTransfer, isTrue);
    expect(credit.isTransfer, isTrue);
    expect(debit.transferId, credit.transferId);
    expect(debit.type, EntryType.debit);
    expect(credit.type, EntryType.credit);
    expect(debit.transferPeerLabel, 'Home Construction');
    expect(credit.transferPeerLabel, 'Salary');

    final peer = store.findTransferPeer(debit.transferId!, debit.id)!;
    expect(peer.mainId, 'hc');
    expect(peer.entry.id, credit.id);
  });

  test('transfer between nested leaf entries preserves amounts via auto carry-inside', () async {
    final store = newStore();
    await store.load();
    await store.addMain(
      MainTransaction(
        id: 'hc',
        title: 'Home Construction',
        amount: 100000,
        dateTime: DateTime(2026, 12, 1),
        items: [
          SubTransaction(
            id: 'manal',
            title: 'Manal',
            amount: 10000,
            dateTime: DateTime(2026, 12, 2),
            type: EntryType.debit,
          ),
          SubTransaction(
            id: 'cement',
            title: 'Cement',
            amount: 5000,
            dateTime: DateTime(2026, 12, 3),
            type: EntryType.debit,
          ),
        ],
      ),
    );

    await store.addTransfer(
      from: const TreeNodeLocation(
        mainId: 'hc',
        parentPath: ['manal'],
        label: 'Home Construction › Manal',
      ),
      to: const TreeNodeLocation(
        mainId: 'hc',
        parentPath: ['cement'],
        label: 'Home Construction › Cement',
      ),
      amount: 2000,
      dateTime: DateTime(2026, 12, 10),
    );

    final manal = findEntry(store.byId('hc')!.items, 'manal')!;
    final cement = findEntry(store.byId('hc')!.items, 'cement')!;
    // Manal carried original 10000 inside + 2000 debit = 12000 debit total.
    expect(manal.children.length, 2);
    expect(manal.children.first.amount, 10000);
    expect(manal.effectiveAmount, 12000);

    // Cement carried original 5000 inside + 2000 credit = 3000 net debit total.
    expect(cement.children.length, 2);
    expect(cement.children.first.amount, 5000);
    expect(cement.effectiveAmount, 3000);

    // Overall Home Construction debit stays exactly 15000 (internal transfer cancels out)!
    expect(store.byId('hc')!.balance, 85000);
  });

  test('editing or deleting one side of a transfer syncs to the peer side', () async {
    final store = newStore();
    await store.load();
    await store.addMain(
      MainTransaction(
        id: 'a',
        title: 'A',
        amount: 1000,
        dateTime: DateTime(2026, 12, 1),
      ),
    );
    await store.addMain(
      MainTransaction(
        id: 'b',
        title: 'B',
        amount: 1000,
        dateTime: DateTime(2026, 12, 1),
      ),
    );

    final res = await store.addTransfer(
      from: const TreeNodeLocation(mainId: 'a', label: 'A'),
      to: const TreeNodeLocation(mainId: 'b', label: 'B'),
      amount: 300,
      note: 'Initial',
      dateTime: DateTime(2026, 12, 5),
      categoryId: 'bills',
      paymentMode: PaymentMode.upi,
    );

    // Edit debit side -> peer credit side syncs shared fields.
    final debit = findEntry(store.byId('a')!.items, res.fromEntryId)!;
    final newDate = DateTime(2026, 12, 9, 14, 0);
    await store.updateSub(
      'a',
      debit.copyWith(
        amount: 450,
        note: 'Updated',
        dateTime: newDate,
        categoryId: 'rent',
        paymentMode: PaymentMode.bank,
      ),
    );

    final syncedCredit = findEntry(store.byId('b')!.items, res.toEntryId)!;
    expect(syncedCredit.amount, 450);
    expect(syncedCredit.note, 'Updated');
    expect(syncedCredit.dateTime, newDate);
    expect(syncedCredit.categoryId, 'rent');
    expect(syncedCredit.paymentMode, PaymentMode.bank);
    expect(store.byId('a')!.balance, 550);
    expect(store.byId('b')!.balance, 1450);

    // Delete debit side -> both sides are deleted atomically.
    await store.deleteSub('a', res.fromEntryId);
    expect(store.byId('a')!.items, isEmpty);
    expect(store.byId('b')!.items, isEmpty);
    expect(store.byId('a')!.balance, 1000);
    expect(store.byId('b')!.balance, 1000);
  });

  testWidgets('inline Send inside Add Entry creates transfer and jumps to highlighted peer', (tester) async {
    final store = TransactionStore(inMemory: true);
    await store.load();
    await store.addMain(
      MainTransaction(
        id: 'salary',
        title: 'Salary',
        amount: 20000,
        dateTime: DateTime(2026, 12, 1),
      ),
    );
    await store.addMain(
      MainTransaction(
        id: 'hc',
        title: 'Home Construction',
        amount: 10000,
        dateTime: DateTime(2026, 12, 2),
      ),
    );

    Future<void> tapVisible(Finder f) async {
      if (f.evaluate().isEmpty) {
        final scrollable = find.byWidgetPredicate(
          (w) => w is Scrollable && w.axis == Axis.vertical,
        );
        await tester.scrollUntilVisible(f, 200, scrollable: scrollable.last);
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(MoneyManagerApp(store: store));
    await tester.pumpAndSettle();

    // Open Salary
    await tapVisible(find.text('Salary'));
    // Tap + to add entry
    await tapVisible(find.byTooltip('Add entry'));

    // Choose inline "Send" mode
    await tapVisible(find.text('Send'));
    // Pick destination from Tree Node Picker (tap row to drill inside, then Select)
    await tapVisible(find.text('Select transaction or nested entry'));
    await tapVisible(find.text('Home Construction'));
    await tapVisible(find.text('Select'));

    // Enter amount and submit
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), '5000');
    await tapVisible(find.text('Send Transfer'));

    // Verify Salary balance updated and Debit entry shows transfer pill
    expect(store.byId('salary')!.balance, 15000);
    expect(store.byId('hc')!.balance, 15000);
    expect(find.text('To Home Construction'), findsWidgets);

    // Wait for the confirmation SnackBar to dismiss so it doesn't obscure the pill
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Tap the transfer pill to jump to Home Construction and highlight linked entry
    await tester.tap(find.text('To Home Construction').last);
    await tester.pumpAndSettle();

    expect(find.text('Home Construction'), findsWidgets);
    expect(find.text('From Salary'), findsWidgets);
    expect(find.text('Found'), findsOneWidget);

    // Drain highlight timer cleanly
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('picker row border-select, arrow-drill, and live-title Add New Entry flow', (tester) async {
    final store = TransactionStore(inMemory: true);
    await store.load();
    await store.addMain(
      MainTransaction(
        id: 'salary',
        title: 'Salary',
        amount: 10000,
        dateTime: DateTime(2026, 12, 1),
      ),
    );

    await tester.pumpWidget(MoneyManagerApp(store: store));
    await tester.pumpAndSettle();

    // Open Transfer screen from Home AppBar
    await tester.tap(find.byTooltip('Transfer'));
    await tester.pumpAndSettle();

    // Open "From (Debit)" picker -> tap Salary row (border highlight) -> tap Select
    await tester.tap(find.text('Select source transaction or entry'));
    await tester.pumpAndSettle();
    expect(find.text('Add New Transaction'), findsOneWidget);
    expect(find.text('Select'), findsNothing);
    await tester.tap(find.text('Salary'));
    await tester.pumpAndSettle();
    expect(find.text('Select'), findsOneWidget);
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    expect(find.text('Salary'), findsOneWidget);

    // Open "To (Credit)" picker -> tap arrow to drill inside Salary -> Add New Entry
    await tester.tap(find.text('Select destination transaction or entry'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open Salary'));
    await tester.pumpAndSettle();
    expect(find.text('Add New Entry'), findsOneWidget);
    await tester.tap(find.text('Add New Entry'));
    await tester.pumpAndSettle();

    // Back on Transfer page, To shows live placeholder and updates as Title is typed
    expect(find.text('Salary › New Entry (type Title below)'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Title'),
      'Medical',
    );
    await tester.pump();
    expect(find.text('Salary › Medical (New Entry)'), findsOneWidget);

    // Submit transfer -> creates Medical inside Salary and transfers 500
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Amount'),
      '500',
    );
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Transfer'));
    await tester.tap(find.widgetWithText(FilledButton, 'Transfer'));
    await tester.pumpAndSettle();

    expect(store.byId('salary')!.items.any((e) => e.title == 'Medical'), isTrue);
  });
}
