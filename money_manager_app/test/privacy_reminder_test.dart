import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:money_manager_app/main.dart';
import 'package:money_manager_app/models.dart';
import 'package:money_manager_app/store.dart';

void main() {
  group('Daily Reminder persistence', () {
    late Directory tmp;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('mm_rem_test_');
    });

    tearDown(() async {
      if (await tmp.exists()) {
        await tmp.delete(recursive: true);
      }
    });

    test('dailyReminder settings persist cleanly', () async {
      final store = TransactionStore(baseDir: () async => tmp);
      await store.load();
      expect(store.dailyReminderEnabled, isFalse);
      expect(store.dailyReminderHour, 21);
      expect(store.dailyReminderMinute, 0);

      await store.setDailyReminder(enabled: true, hour: 20, minute: 30);

      final reloaded = TransactionStore(baseDir: () async => tmp);
      await reloaded.load();
      expect(reloaded.dailyReminderEnabled, isTrue);
      expect(reloaded.dailyReminderHour, 20);
      expect(reloaded.dailyReminderMinute, 30);
    });
  });

  testWidgets('Settings toggles Daily Reminder & Sort By chips do not shift on tap', (tester) async {
    final store = TransactionStore(inMemory: true);
    await store.load();
    await store.addMain(
      MainTransaction(
        id: 'm1',
        title: 'Wallet',
        amount: 1500,
        dateTime: DateTime(2026, 12, 26),
      ),
    );

    await tester.pumpWidget(MoneyManagerApp(store: store));
    await tester.pumpAndSettle();

    // Privacy eye icon is removed
    expect(find.byTooltip('Hide balances'), findsNothing);
    expect(find.text('₹1,500.00'), findsWidgets);

    // Filter Sort By options keep exact position when tapped (no checkmark shift)
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    final oldestBefore = tester.getTopLeft(find.text('Oldest'));
    final highestBefore = tester.getTopLeft(find.text('Highest Balance'));
    await tester.tap(find.text('Oldest'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Oldest')), oldestBefore);
    expect(tester.getTopLeft(find.text('Highest Balance')), highestBefore);
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    // Settings -> Daily Reminder
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.drag(
      find
          .byWidgetPredicate((w) => w is Scrollable && w.axis == Axis.vertical)
          .last,
      const Offset(0, -250),
    );
    await tester.pumpAndSettle();
    expect(find.text('Daily Reminder'), findsOneWidget);
    await tester.tap(find.text('Daily Reminder'));
    await tester.pumpAndSettle();

    expect(store.dailyReminderEnabled, isTrue);
    expect(find.text('Reminder Time'), findsOneWidget);
  });
}
