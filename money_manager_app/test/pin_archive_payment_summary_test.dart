import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:money_manager_app/main.dart';
import 'package:money_manager_app/models.dart';
import 'package:money_manager_app/screens/analytics_screen.dart';
import 'package:money_manager_app/store.dart';

void main() {
  group('Pin & Archive persistence', () {
    late Directory tmp;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('mm_pin_arch_test_');
    });

    tearDown(() async {
      if (await tmp.exists()) {
        await tmp.delete(recursive: true);
      }
    });

    test('pinned items stay on top, archived items move to archivedItems, and persist', () async {
      final store = TransactionStore(baseDir: () async => tmp);
      await store.load();

      await store.addMain(
        MainTransaction(
          id: 'older',
          title: 'Older',
          amount: 1000,
          dateTime: DateTime(2026, 12, 1),
        ),
      );
      await store.addMain(
        MainTransaction(
          id: 'newer',
          title: 'Newer',
          amount: 2000,
          dateTime: DateTime(2026, 12, 10),
        ),
      );

      expect(store.items.map((e) => e.id).toList(), ['newer', 'older']);

      await store.togglePin('older');
      expect(store.items.map((e) => e.id).toList(), ['older', 'newer']);

      await store.toggleArchive('newer');
      expect(store.items.map((e) => e.id).toList(), ['older']);
      expect(store.archivedItems.map((e) => e.id).toList(), ['newer']);
      expect(store.allItems.length, 2);

      final reloaded = TransactionStore(baseDir: () async => tmp);
      await reloaded.load();
      expect(reloaded.items.single.id, 'older');
      expect(reloaded.items.single.isPinned, isTrue);
      expect(reloaded.archivedItems.single.id, 'newer');
      expect(reloaded.archivedItems.single.isArchived, isTrue);
    });
  });

  testWidgets('Pin to Top, Archive/Restore, and Payment Mode Summary UI', (tester) async {
    final store = TransactionStore(inMemory: true);
    await store.load();

    await store.addMain(
      MainTransaction(
        id: 'older',
        title: 'Older',
        amount: 1000,
        dateTime: DateTime(2026, 12, 1),
        items: [
          SubTransaction(
            id: 's1',
            title: 'Bus',
            amount: 150,
            dateTime: DateTime(2026, 12, 2),
            type: EntryType.debit,
            paymentMode: PaymentMode.cash,
          ),
        ],
      ),
    );
    await store.addMain(
      MainTransaction(
        id: 'newer',
        title: 'Newer',
        amount: 2000,
        dateTime: DateTime(2026, 12, 10),
        items: [
          SubTransaction(
            id: 's2',
            title: 'Bonus',
            amount: 500,
            dateTime: DateTime(2026, 12, 11),
            type: EntryType.credit,
            paymentMode: PaymentMode.bank,
          ),
        ],
      ),
    );

    await tester.pumpWidget(MoneyManagerApp(store: store));
    await tester.pumpAndSettle();

    // Newer is first initially; scroll down to reveal Older and pin it
    expect(find.text('Newer'), findsOneWidget);
    expect(store.items.map((e) => e.id).toList(), ['newer', 'older']);

    final homeScrollable = find
        .byWidgetPredicate((w) => w is Scrollable && w.axis == Axis.vertical)
        .first;
    await tester.scrollUntilVisible(
      find.text('Older'),
      200,
      scrollable: homeScrollable,
    );
    await tester.pumpAndSettle();

    // Pin Older -> moves to top above Newer
    await tester.tap(find.byTooltip('More').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pin to Top'));
    await tester.pumpAndSettle();

    expect(store.items.map((e) => e.id).toList(), ['older', 'newer']);
    await tester.drag(homeScrollable, const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(find.text('Older'), findsOneWidget);

    // Archive Older -> disappears from Home, Archived button appears
    await tester.tap(find.byTooltip('More').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();

    expect(find.text('Older'), findsNothing);
    expect(find.byTooltip('Archived accounts'), findsOneWidget);

    // Restore Older from Archived sheet
    await tester.tap(find.byTooltip('Archived accounts'));
    await tester.pumpAndSettle();
    expect(find.text('Archived Accounts (1)'), findsOneWidget);
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    // Dismiss sheet
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Older'), findsOneWidget);

    // Analytics -> Payment Mode Summary shows Cash debit and Bank credit
    await tester.tap(find.text('Analytics'));
    await tester.pumpAndSettle();
    final analyticsScrollable = find
        .descendant(
          of: find.byType(AnalyticsScreen),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axis == Axis.vertical,
          ),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Payment Mode Summary'),
      250,
      scrollable: analyticsScrollable,
    );
    expect(find.text('Payment Mode Summary'), findsOneWidget);
    expect(find.text('-₹150.00'), findsOneWidget);
    expect(find.text('+₹500.00'), findsOneWidget);
  });
}
