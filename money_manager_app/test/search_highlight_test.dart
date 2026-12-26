import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:money_manager_app/main.dart';
import 'package:money_manager_app/models.dart';
import 'package:money_manager_app/store.dart';

void main() {
  Future<TransactionStore> buildDeepStore() async {
    final store = TransactionStore(inMemory: true);
    await store.load();
    await store.addMain(
      MainTransaction(
        id: 'trip',
        title: 'Trip',
        amount: 5000,
        dateTime: DateTime(2026, 12, 20),
        categoryId: 'travel',
        items: [
          SubTransaction(
            id: 'food',
            title: 'Food',
            amount: 0,
            dateTime: DateTime(2026, 12, 21),
            type: EntryType.debit,
            categoryId: 'food',
            children: [
              SubTransaction(
                id: 'lunch',
                title: 'Lunch',
                amount: 0,
                dateTime: DateTime(2026, 12, 21, 13),
                type: EntryType.debit,
                categoryId: 'food',
                children: [
                  SubTransaction(
                    id: 'dosa',
                    title: 'Dosa',
                    amount: 120,
                    note: 'Masala dosa',
                    dateTime: DateTime(2026, 12, 21, 13, 15),
                    type: EntryType.debit,
                    categoryId: 'food',
                    paymentMode: PaymentMode.cash,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
    return store;
  }

  testWidgets('Home deep search jumps to nested entry, highlights it, and keeps breadcrumb stack', (tester) async {
    final store = await buildDeepStore();
    await tester.pumpWidget(MoneyManagerApp(store: store));
    await tester.pumpAndSettle();

    // Search "Dosa" from HomeScreen
    await tester.enterText(find.byType(TextField), 'Dosa');
    await tester.pumpAndSettle();

    expect(find.text('Matching Entries (1)'), findsOneWidget);
    expect(find.text('Trip › Food › Lunch'), findsOneWidget);

    // Tap the deep search hit
    await tester.tap(find.text('Trip › Food › Lunch'));
    await tester.pumpAndSettle();

    // Should land inside Lunch with Dosa highlighted ("Found" badge visible)
    expect(find.text('Lunch'), findsWidgets);
    expect(find.text('Dosa'), findsOneWidget);
    expect(find.text('Found'), findsOneWidget);

    // Tapping "Trip" breadcrumb jumps cleanly back to Trip level
    await tester.tap(find.text('Trip'));
    await tester.pumpAndSettle();
    expect(find.text('Dosa'), findsNothing);
    expect(find.text('Food'), findsWidgets);

    // Search "Dosa" from DetailScreen (Trip)
    await tester.enterText(find.byType(TextField), 'Dosa');
    await tester.pumpAndSettle();

    expect(find.text('Found Inside (1)'), findsOneWidget);
    await tester.tap(find.text('Trip › Food › Lunch'));
    await tester.pumpAndSettle();

    expect(find.text('Found'), findsOneWidget);

    // Pump past the 4-second highlight timer so highlight clears cleanly
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Found'), findsNothing);
  });

  testWidgets('search bar and multi-select filter dropdown sit on one line and filter multiple values', (tester) async {
    final store = TransactionStore(inMemory: true);
    await store.load();
    await store.addMain(
      MainTransaction(
        id: 't1',
        title: 'Goa',
        amount: 5000,
        dateTime: DateTime(2026, 12, 20),
        categoryId: 'travel',
        items: [
          SubTransaction(
            id: 'e1',
            title: 'Flight',
            amount: 2000,
            dateTime: DateTime(2026, 12, 20),
            type: EntryType.debit,
            categoryId: 'travel',
            paymentMode: PaymentMode.card,
          ),
          SubTransaction(
            id: 'e2',
            title: 'Cashback',
            amount: 200,
            dateTime: DateTime(2026, 12, 21),
            type: EntryType.credit,
            categoryId: 'other',
            paymentMode: PaymentMode.upi,
          ),
          SubTransaction(
            id: 'e3',
            title: 'Coffee',
            amount: 100,
            dateTime: DateTime(2026, 12, 22),
            type: EntryType.debit,
            categoryId: 'food',
            paymentMode: PaymentMode.cash,
          ),
        ],
      ),
    );
    await store.addMain(
      MainTransaction(
        id: 't2',
        title: 'Cafe',
        amount: 1000,
        dateTime: DateTime(2026, 12, 21),
        categoryId: 'food',
      ),
    );
    await store.addMain(
      MainTransaction(
        id: 't3',
        title: 'Hospital',
        amount: 3000,
        dateTime: DateTime(2026, 12, 22),
        categoryId: 'health',
      ),
    );

    await tester.pumpWidget(MoneyManagerApp(store: store));
    await tester.pumpAndSettle();

    // Verify Search TextField and Filters button are on the same horizontal line
    final searchCenter = tester.getCenter(find.byType(TextField));
    final filterCenter = tester.getCenter(find.byTooltip('Filters'));
    expect((searchCenter.dy - filterCenter.dy).abs(), lessThan(8));

    // Open Filters sheet on HomeScreen and select BOTH Food and Travel
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    final foodChip = find.widgetWithText(FilterChip, 'Food');
    await tester.ensureVisible(foodChip);
    await tester.pumpAndSettle();
    await tester.tap(foodChip);
    await tester.pumpAndSettle();
    final travelChip = find.widgetWithText(FilterChip, 'Travel');
    await tester.ensureVisible(travelChip);
    await tester.pumpAndSettle();
    await tester.tap(travelChip);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    expect(find.text('2'), findsOneWidget); // active filter badge count
    expect(find.text('Cafe'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Goa'),
      200,
      scrollable: find
          .byWidgetPredicate((w) => w is Scrollable && w.axis == Axis.vertical)
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Goa'), findsOneWidget);
    expect(find.text('Hospital'), findsNothing);

    // Scroll back up to Filters & Reset to restore all transactions
    await tester.scrollUntilVisible(
      find.byTooltip('Filters'),
      -200,
      scrollable: find
          .byWidgetPredicate((w) => w is Scrollable && w.axis == Axis.vertical)
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(find.text('Hospital'), findsOneWidget);

    // Open Goa DetailScreen and verify single-line alignment + multi-select Payment Mode
    await tester.scrollUntilVisible(
      find.text('Goa'),
      200,
      scrollable: find
          .byWidgetPredicate((w) => w is Scrollable && w.axis == Axis.vertical)
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Goa'));
    await tester.pumpAndSettle();

    final dSearchCenter = tester.getCenter(find.byType(TextField));
    final dFilterCenter = tester.getCenter(find.byTooltip('Filters'));
    expect((dSearchCenter.dy - dFilterCenter.dy).abs(), lessThan(8));

    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    final upiChip = find.widgetWithText(FilterChip, 'UPI');
    await tester.ensureVisible(upiChip);
    await tester.pumpAndSettle();
    await tester.tap(upiChip);
    await tester.pumpAndSettle();
    final cashChip = find.widgetWithText(FilterChip, 'Cash');
    await tester.ensureVisible(cashChip);
    await tester.pumpAndSettle();
    await tester.tap(cashChip);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    expect(find.text('Cashback'), findsOneWidget);
    expect(find.text('Coffee'), findsOneWidget);
    expect(find.text('Flight'), findsNothing);
    expect(find.text('2'), findsOneWidget);
  });
}
