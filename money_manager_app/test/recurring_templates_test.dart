import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager_app/main.dart';
import 'package:money_manager_app/models.dart';
import 'package:money_manager_app/store.dart';

void main() {
  group('Recurring & Templates store logic', () {
    late Directory tmp;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('mm_rec_test_');
    });

    tearDown(() async {
      if (await tmp.exists()) {
        await tmp.delete(recursive: true);
      }
    });

    test('computeNextDate clamps month-end days cleanly', () {
      final jan31 = RecurringRule(
        id: 'r1',
        title: 'Rent',
        amount: 10000,
        targetMainId: 'm1',
        targetLabel: 'Home',
        frequency: RepeatFrequency.monthly,
        nextDueDate: DateTime(2026, 1, 31, 9, 0),
      );
      final feb = jan31.computeNextDate(jan31.nextDueDate);
      expect(feb, DateTime(2026, 2, 28, 9, 0));
    });

    test('autoAdd recurring rule runs on load & reminders apply/skip + backup', () async {
      final now = DateTime.now();
      final yesterday = DateTime(now.year, now.month, now.day - 1, 10, 0);
      final store = TransactionStore(baseDir: () async => tmp);
      await store.load();

      await store.addMain(
        MainTransaction(
          id: 'm1',
          title: 'Monthly',
          amount: 20000,
          dateTime: now,
        ),
      );

      // Auto-add rule starting tomorrow first, then save as due on reload
      await store.addRecurringRule(
        RecurringRule(
          id: 'auto1',
          title: 'Wi-Fi',
          amount: 799,
          targetMainId: 'm1',
          targetLabel: 'Monthly',
          frequency: RepeatFrequency.monthly,
          nextDueDate: yesterday,
          autoAdd: true,
        ),
      );
      // addRecurringRule immediately runs due autoAdd rule!
      expect(store.byId('m1')!.items.length, 1);
      expect(store.byId('m1')!.items.single.title, 'Wi-Fi');
      expect(store.recurringRules.single.nextDueDate.isAfter(yesterday), isTrue);

      // Reminder-only rule due today
      await store.addRecurringRule(
        RecurringRule(
          id: 'rem1',
          title: 'EB Bill',
          amount: 1200,
          targetMainId: 'm1',
          targetLabel: 'Monthly',
          frequency: RepeatFrequency.monthly,
          nextDueDate: yesterday,
          autoAdd: false,
        ),
      );
      await store.addTemplate(
        const EntryTemplate(
          id: 't1',
          title: 'Tea',
          amount: 20,
          categoryId: 'food',
          paymentMode: PaymentMode.cash,
        ),
      );

      final reloaded = TransactionStore(baseDir: () async => tmp);
      await reloaded.load();
      expect(reloaded.templates.single.title, 'Tea');
      expect(reloaded.dueReminders(now).length, 1);
      expect(reloaded.dueReminders(now).single.title, 'EB Bill');

      await reloaded.applyDueReminder('rem1', now);
      expect(reloaded.byId('m1')!.items.length, 2);
      expect(reloaded.dueReminders(now), isEmpty);

      // Backup & restore preserves templates and recurring rules
      final backupJson = await reloaded.exportBackupJson();
      final tmp2 = await Directory.systemTemp.createTemp('mm_rec_restore_');
      try {
        final restored = TransactionStore(baseDir: () async => tmp2);
        await restored.load();
        await restored.importBackupJson(backupJson, replaceAll: true);
        expect(restored.templates.single.title, 'Tea');
        expect(restored.recurringRules.length, 2);
      } finally {
        if (await tmp2.exists()) {
          await tmp2.delete(recursive: true);
        }
      }
    });
  });

  testWidgets('due reminder banner, Duplicate Entry, and 1-tap Quick Templates UI', (tester) async {
    final now = DateTime.now();
    final store = TransactionStore(inMemory: true);
    await store.load();
    await store.addMain(
      MainTransaction(
        id: 'm1',
        title: 'Expenses',
        amount: 5000,
        dateTime: now,
      ),
    );
    await store.addRecurringRule(
      RecurringRule(
        id: 'rem1',
        title: 'Milk Bill',
        amount: 600,
        targetMainId: 'm1',
        targetLabel: 'Expenses',
        frequency: RepeatFrequency.monthly,
        nextDueDate: now,
        autoAdd: false,
      ),
    );

    await tester.pumpWidget(MoneyManagerApp(store: store));
    await tester.pumpAndSettle();

    // 1. Due reminder banner appears on Home -> Add Now
    expect(find.textContaining('Recurring due: Milk Bill'), findsOneWidget);
    await tester.tap(find.textContaining('Recurring due: Milk Bill'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Now'));
    await tester.pumpAndSettle();
    expect(store.byId('m1')!.items.single.title, 'Milk Bill');
    // Close bottom sheet
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // 2. Open Detail -> Duplicate Milk Bill via 3-dot menu
    await tester.tap(find.text('Expenses'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Duplicate'));
    await tester.pumpAndSettle();
    expect(find.text('Add New Entry'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.byId('m1')!.items.length, 2);

    // 3. Save as Template -> 1-tap Quick Template chip adds 3rd entry
    await tester.tap(find.byTooltip('More').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save as Template'));
    await tester.pumpAndSettle();
    expect(find.text('Quick Templates (1-tap add)'), findsOneWidget);
    await tester.tap(find.text('Milk Bill • 600'));
    await tester.pumpAndSettle();
    expect(store.byId('m1')!.items.length, 3);
  });
}
