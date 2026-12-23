import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager_app/main.dart';
import 'package:money_manager_app/store.dart';

void main() {
  testWidgets('add a transaction and an entry', (tester) async {
    final store = TransactionStore(inMemory: true);
    await store.load();

    await tester.pumpWidget(MoneyManagerApp(store: store));
    expect(find.text('No transactions yet'), findsOneWidget);

    // Add main transaction
    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    expect(find.text('New Transaction'), findsOneWidget);

    // Validation: empty form shows errors
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Please enter a title'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Title'), 'Trip');
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), '1000');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Trip'), findsOneWidget);
    expect(store.items.single.amount, 1000);

    // Open detail, add a debit
    await tester.tap(find.text('Trip'));
    await tester.pumpAndSettle();
    expect(find.text('No entries yet'), findsOneWidget);
    await tester.tap(find.byTooltip('Add entry'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Title'), 'Food');
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), '200');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Food'), findsOneWidget);
    expect(find.textContaining('- ₹200.00'), findsOneWidget);
    expect(store.items.single.balance, 800);

    // Back to home shows updated balance
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.textContaining('800.00'), findsWidgets);
  });
}
