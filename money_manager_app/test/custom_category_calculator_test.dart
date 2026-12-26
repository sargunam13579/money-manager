import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:money_manager_app/main.dart';
import 'package:money_manager_app/models.dart';
import 'package:money_manager_app/store.dart';
import 'package:money_manager_app/widgets/amount_calculator.dart';

void main() {
  tearDown(() {
    setCustomCategories(const []);
  });

  group('Built-in Calculator expression evaluator', () {
    test('handles precedence, decimals, unicode operators & div-by-zero', () {
      expect(evaluateAmountExpression('120+85.5*2-10'), 281.0);
      expect(evaluateAmountExpression('100÷4+25×2'), 75.0);
      expect(evaluateAmountExpression('10/3'), 3.33);
      expect(evaluateAmountExpression('10÷0'), isNull);
      expect(evaluateAmountExpression(''), isNull);
      expect(evaluateAmountExpression('12+'), isNull);
    });
  });

  group('Custom Categories persistence & backup', () {
    late Directory tmp;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('mm_cat_test_');
    });

    tearDown(() async {
      setCustomCategories(const []);
      if (await tmp.exists()) {
        await tmp.delete(recursive: true);
      }
    });

    test('add, edit, persist, backup/restore, and delete custom category', () async {
      final store = TransactionStore(baseDir: () async => tmp);
      await store.load();

      final petrol = TxCategory(
        id: 'custom_petrol',
        label: 'Petrol',
        icon: Icons.directions_car_outlined,
        color: const Color(0xFFF97316),
        iconKey: 'car',
        isCustom: true,
      );
      await store.addCustomCategory(petrol);
      await store.addMain(
        MainTransaction(
          id: 'tx1',
          title: 'Bike Fuel',
          amount: 500,
          dateTime: DateTime(2026, 12, 20),
          categoryId: petrol.id,
        ),
      );

      // Update custom category
      await store.updateCustomCategory(petrol.copyWith(label: 'Fuel'));

      // Reload from disk: custom categories load before transactions
      setCustomCategories(const []);
      final reloaded = TransactionStore(baseDir: () async => tmp);
      await reloaded.load();
      expect(reloaded.customCategories.single.label, 'Fuel');
      expect(reloaded.byId('tx1')!.categoryId, 'custom_petrol');
      expect(reloaded.byId('tx1')!.category.label, 'Fuel');

      // Backup & restore preserves custom categories
      final backupJson = await reloaded.exportBackupJson();
      final tmp2 = await Directory.systemTemp.createTemp('mm_cat_restore_');
      try {
        setCustomCategories(const []);
        final restored = TransactionStore(baseDir: () async => tmp2);
        await restored.load();
        await restored.importBackupJson(backupJson, replaceAll: true);
        expect(restored.customCategories.single.label, 'Fuel');
        expect(restored.byId('tx1')!.category.label, 'Fuel');

        // Deleting falls back gracefully to General
        await restored.deleteCustomCategory('custom_petrol');
        expect(restored.customCategories, isEmpty);
        expect(restored.byId('tx1')!.category.id, 'general');
      } finally {
        if (await tmp2.exists()) {
          await tmp2.delete(recursive: true);
        }
      }
    });
  });

  testWidgets('calculator populates amount & custom category adds/edits end-to-end', (tester) async {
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

    // 1. Open Add New Transaction and use built-in calculator on Amount
    await tapInScrollable(find.byTooltip('Add transaction'));
    await tester.enterText(find.widgetWithText(TextFormField, 'Title'), 'Bike');
    await tester.tap(find.byTooltip('Calculator'));
    await tester.pumpAndSettle();

    final sheet = find.byType(BottomSheet);
    for (final key in ['1', '5', '0', '+', '7', '5']) {
      await tester.tap(
        find.descendant(of: sheet, matching: find.text(key)).last,
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.textContaining('225.00'), findsOneWidget);

    await tester.tap(find.text('Use'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, '225'), findsOneWidget);

    // 2. Add a custom category inline via '+' next to Category dropdown
    await tapInScrollable(find.byTooltip('Add category'));
    expect(find.text('New Custom Category'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Category Name'),
      'Petrol',
    );
    await tester.tap(find.text('Add Category'));
    await tester.pumpAndSettle();

    await tapInScrollable(find.text('Save'));
    expect(find.text('Bike'), findsOneWidget);
    expect(find.text('Petrol'), findsOneWidget);
    expect(store.items.single.amount, 225);

    // 3. Edit custom category in Settings -> Manage Categories
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tapInScrollable(find.text('Manage Categories'));
    expect(find.text('Petrol'), findsOneWidget);
    await tester.tap(find.byTooltip('Edit Petrol'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Category Name'),
      'Diesel',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Diesel'), findsOneWidget);
    expect(store.customCategories.single.label, 'Diesel');
  });
}
