import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:money_manager_app/main.dart';
import 'package:money_manager_app/models.dart';
import 'package:money_manager_app/store.dart';

void main() {
  group('Budget & Target Limit persistence', () {
    late Directory tmp;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('mm_budget_test_');
    });

    tearDown(() async {
      if (await tmp.exists()) {
        await tmp.delete(recursive: true);
      }
    });

    test('MainTransaction.budgetLimit and categoryBudgets persist & backup/restore', () async {
      final now = DateTime.now();
      final store = TransactionStore(baseDir: () async => tmp);
      await store.load();

      await store.addMain(
        MainTransaction(
          id: 'b1',
          title: 'Home Construction',
          amount: 10000,
          budgetLimit: 5000,
          dateTime: now,
          categoryId: 'bills',
        ),
      );
      await store.addSub(
        'b1',
        SubTransaction(
          id: 's1',
          title: 'Cement',
          amount: 4500,
          dateTime: now,
          type: EntryType.debit,
          categoryId: 'bills',
        ),
      );
      await store.setCategoryBudgets({'bills': 4000, 'food': 3000});

      final reloaded = TransactionStore(baseDir: () async => tmp);
      await reloaded.load();
      expect(reloaded.byId('b1')!.budgetLimit, 5000);
      expect(reloaded.byId('b1')!.budgetRatio, closeTo(0.9, 0.001));
      expect(reloaded.categoryBudgets['bills'], 4000);
      expect(reloaded.categoryBudgets['food'], 3000);

      final alerts = reloaded.budgetAlerts(now);
      expect(alerts.length, 2);
      expect(alerts.first.title, 'Bills');
      expect(alerts.first.isExceeded, isTrue);
      expect(alerts[1].title, 'Home Construction');
      expect(alerts[1].isExceeded, isFalse);

      // Backup export & restore preserves both budgetLimit and categoryBudgets
      final backupJson = await reloaded.exportBackupJson();
      final tmp2 = await Directory.systemTemp.createTemp('mm_budget_restore_');
      try {
        final restored = TransactionStore(baseDir: () async => tmp2);
        await restored.load();
        final count = await restored.importBackupJson(backupJson, replaceAll: true);
        expect(count, 1);
        expect(restored.byId('b1')!.budgetLimit, 5000);
        expect(restored.categoryBudgets['bills'], 4000);
        expect(restored.categoryBudgets['food'], 3000);
      } finally {
        if (await tmp2.exists()) {
          await tmp2.delete(recursive: true);
        }
      }
    });
  });

  testWidgets('budget limit progress bar, alerts, and monthly category limits UI', (tester) async {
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
    await tester.pumpAndSettle();

    // 1. Add transaction with Target / Budget Limit = 1000
    await tapInScrollable(find.byTooltip('Add transaction'));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Title'),
      'Renovation',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Amount'),
      '5000',
    );
    await tester.scrollUntilVisible(
      find.widgetWithText(TextFormField, 'Target / Budget Limit (optional)'),
      200,
      scrollable: find
          .byWidgetPredicate((w) => w is Scrollable && w.axis == Axis.vertical)
          .last,
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Target / Budget Limit (optional)'),
      '1000',
    );
    await tapInScrollable(find.text('Save'));

    expect(find.text('Renovation'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);

    // 2. Open Detail and add debit entry of 850 -> triggers 80% warning
    await tapInScrollable(find.text('Renovation'));
    await tapInScrollable(find.byTooltip('Add entry'));
    await tester.enterText(find.widgetWithText(TextFormField, 'Title'), 'Paint');
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), '850');
    await tapInScrollable(find.text('Save'));

    expect(find.textContaining('Budget warning: Renovation reached 85%'), findsOneWidget);
    expect(find.text('85% • Near limit'), findsOneWidget);
    expect(find.textContaining('Left'), findsWidgets);

    // 3. Add another debit entry of 250 -> crosses 100% (110%)
    await tapInScrollable(find.byTooltip('Add entry'));
    await tester.enterText(find.widgetWithText(TextFormField, 'Title'), 'Brush');
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), '250');
    await tapInScrollable(find.text('Save'));

    expect(find.textContaining('Budget exceeded: Renovation'), findsOneWidget);
    expect(find.text('110% • Over'), findsOneWidget);
    expect(find.textContaining('Over by'), findsWidgets);

    // 4. Back on Home, alert banner and card progress bar are visible
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.textContaining('Budget exceeded: Renovation (110%)'), findsOneWidget);

    // 5. Switch to Analytics and set a monthly Food budget
    await tapInScrollable(find.text('Analytics'));
    expect(find.text('Monthly Budgets'), findsOneWidget);
    await tapInScrollable(find.text('Set Limits'));
    expect(find.text('Monthly Category Budgets'), findsOneWidget);
    // General is index 0, Food is index 1 inside the sheet's TextFields
    final sheetFields = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(TextField),
    );
    await tester.enterText(sheetFields.at(1), '2000');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(store.categoryBudgets['food'], 2000);
    expect(find.textContaining('Food:'), findsOneWidget);
  });
}
