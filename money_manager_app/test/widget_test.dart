import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:money_manager_app/main.dart';
import 'package:money_manager_app/screens/analytics_screen.dart';
import 'package:money_manager_app/store.dart';

void main() {
  testWidgets('full user flow: add, search, detail, analytics, settings', (tester) async {
    final store = TransactionStore(inMemory: true);
    await store.load();

    Future<void> tapInScrollable(Finder finder) async {
      if (finder.evaluate().isEmpty) {
        final scrollable = find.byWidgetPredicate(
          (w) => w is Scrollable && w.axis == Axis.vertical,
        );
        await tester.scrollUntilVisible(
          finder,
          200,
          scrollable: scrollable.last,
        );
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(MoneyManagerApp(store: store));
    expect(find.text('No transactions yet'), findsOneWidget);

    // Add main transaction with Travel category & Bank mode (following top-to-bottom field order)
    await tapInScrollable(find.byTooltip('Add transaction'));
    expect(find.text('Add New Transaction'), findsOneWidget);

    // Validation: empty form shows error
    await tapInScrollable(find.text('Save'));
    expect(find.text('Please enter a title'), findsOneWidget);

    await tapInScrollable(find.widgetWithText(TextFormField, 'Title'));
    await tester.enterText(find.widgetWithText(TextFormField, 'Title'), 'Trip');
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), '1000');
    await tapInScrollable(find.text('Bank'));
    await tapInScrollable(find.byType(DropdownButtonFormField<String>));
    await tester.tap(find.text('Travel').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Camera'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Camera'), findsOneWidget);
    expect(find.text('Gallery'), findsOneWidget);
    await tapInScrollable(find.text('Save'));

    expect(find.text('Trip'), findsOneWidget);
    expect(store.items.single.amount, 1000);
    expect(store.items.single.categoryId, 'travel');
    expect(store.items.single.paymentMode.name, 'bank');

    // Search filters out non-matching query
    await tester.enterText(find.byType(TextField), 'zzznomatch');
    await tester.pumpAndSettle();
    expect(find.text('No matching transactions'), findsOneWidget);
    await tapInScrollable(find.byTooltip('Clear search'));
    expect(find.text('Trip'), findsOneWidget);

    // Open detail, add a debit entry with Food category & Cash mode
    await tapInScrollable(find.text('Trip'));
    expect(find.text('No entries yet'), findsOneWidget);
    await tapInScrollable(find.byTooltip('Add entry'));
    expect(find.text('Add New Entry'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Title'), 'Lunch');
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), '200');
    // Verify all 4 Payment Mode chips sit on one horizontal line
    await tester.ensureVisible(find.text('UPI'));
    await tester.pumpAndSettle();
    final upiCenter = tester.getCenter(find.text('UPI'));
    final cardCenter = tester.getCenter(find.text('Card'));
    expect((upiCenter.dy - cardCenter.dy).abs(), lessThan(8));
    await tapInScrollable(find.text('Cash'));
    await tapInScrollable(find.byType(DropdownButtonFormField<String>));
    await tester.tap(find.text('Food').last);
    await tester.pumpAndSettle();
    await tapInScrollable(find.text('Save'));

    expect(find.text('Lunch'), findsOneWidget);
    expect(find.textContaining('- ₹200.00'), findsOneWidget);
    expect(store.items.single.balance, 800);
    expect(store.items.single.items.single.categoryId, 'food');
    expect(store.items.single.items.single.paymentMode.name, 'cash');

    // Go one level deeper: open Lunch and split it into Dosa + Coffee
    await tapInScrollable(find.text('Lunch'));
    expect(find.text('No entries yet'), findsOneWidget);
    await tapInScrollable(find.byTooltip('Add entry'));
    await tester.enterText(find.widgetWithText(TextFormField, 'Title'), 'Dosa');
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), '120');
    await tapInScrollable(find.text('Save'));
    await tapInScrollable(find.byTooltip('Add entry'));
    await tester.enterText(find.widgetWithText(TextFormField, 'Title'), 'Coffee');
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), '30');
    await tapInScrollable(find.text('Save'));

    expect(find.text('Dosa'), findsOneWidget);
    expect(find.text('Coffee'), findsOneWidget);
    // Original Lunch (200) auto-moved inside, so Lunch now has 3 entries:
    // Lunch (200) + Dosa (120) + Coffee (30) = 350, Trip = 1000 - 350 = 650.
    expect(store.items.single.items.single.children.length, 3);
    expect(store.items.single.items.single.effectiveAmount, 350);
    expect(store.items.single.balance, 650);

    // Breadcrumb: jump back to the Trip level
    await tester.tap(find.text('Trip'));
    await tester.pumpAndSettle();
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('3 inside'), findsOneWidget);
    expect(find.textContaining('- ₹350.00'), findsOneWidget);

    // Back to home shows updated balance
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.textContaining('650.00'), findsWidgets);

    // 3-dot menu opens with Edit & Delete only (no Send / Receive), and scrolling works immediately
    await tester.tap(find.byTooltip('More').first);
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    expect(find.text('Send / Receive'), findsNothing);
    await tester.drag(find.byType(ListView).first, const Offset(0, -150));
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsNothing);

    // Switch to Analytics tab
    await tapInScrollable(find.text('Analytics'));
    final analyticsScrollable = find
        .descendant(
          of: find.byType(AnalyticsScreen),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axis == Axis.vertical,
          ),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Last 6 Months'),
      250,
      scrollable: analyticsScrollable,
    );
    expect(find.text('Last 6 Months'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('By Category'),
      250,
      scrollable: analyticsScrollable,
    );
    expect(find.text('By Category'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Top 5 Largest Entries'),
      250,
      scrollable: analyticsScrollable,
    );
    expect(find.text('Top 5 Largest Entries'), findsOneWidget);

    // Switch to Settings tab and toggle Dark Mode
    await tapInScrollable(find.text('Settings'));
    expect(find.text('Theme Mode'), findsOneWidget);
    await tapInScrollable(find.text('Dark'));
    expect(store.themeMode, ThemeMode.dark);
  });
}
