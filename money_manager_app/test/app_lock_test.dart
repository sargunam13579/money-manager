import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:money_manager_app/main.dart';
import 'package:money_manager_app/store.dart';

void main() {
  group('App Lock persistence', () {
    late Directory tmp;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('mm_lock_test_');
    });

    tearDown(() async {
      if (await tmp.exists()) {
        await tmp.delete(recursive: true);
      }
    });

    test('PIN hash and biometric setting persist and clear cleanly', () async {
      final store = TransactionStore(baseDir: () async => tmp);
      await store.load();
      expect(store.isAppLockEnabled, isFalse);
      expect(store.biometricEnabled, isFalse);

      await store.setAppPin('2580');
      await store.setBiometricEnabled(true);
      expect(store.isAppLockEnabled, isTrue);
      expect(store.biometricEnabled, isTrue);
      expect(store.verifyAppPin('2580'), isTrue);
      expect(store.verifyAppPin('0000'), isFalse);

      final reloaded = TransactionStore(baseDir: () async => tmp);
      await reloaded.load();
      expect(reloaded.isAppLockEnabled, isTrue);
      expect(reloaded.biometricEnabled, isTrue);
      expect(reloaded.verifyAppPin('2580'), isTrue);

      await reloaded.disableAppLock();
      expect(reloaded.isAppLockEnabled, isFalse);
      expect(reloaded.biometricEnabled, isFalse);

      final reloaded2 = TransactionStore(baseDir: () async => tmp);
      await reloaded2.load();
      expect(reloaded2.isAppLockEnabled, isFalse);
    });
  });

  testWidgets('startup PIN lock rejects wrong PIN and unlocks on correct PIN', (tester) async {
    final store = TransactionStore(inMemory: true);
    await store.load();
    await store.setAppPin('2580');

    await tester.pumpWidget(MoneyManagerApp(store: store));
    await tester.pumpAndSettle();

    expect(find.text('Money Manager Locked'), findsOneWidget);

    // Wrong PIN: 1234
    for (final d in ['1', '2', '3', '4']) {
      await tester.tap(find.text(d));
    }
    await tester.pumpAndSettle();
    expect(find.text('Incorrect PIN. Try again.'), findsOneWidget);
    expect(find.text('Money Manager Locked'), findsOneWidget);

    // Correct PIN: 2580
    for (final d in ['2', '5', '8', '0']) {
      await tester.tap(find.text(d));
    }
    await tester.pumpAndSettle();
    expect(find.text('Money Manager Locked'), findsNothing);
    expect(find.text('Total Balance'), findsOneWidget);
  });

  testWidgets('biometric unlock opens app automatically when enabled', (tester) async {
    final store = TransactionStore(inMemory: true);
    await store.load();
    await store.setAppPin('2580');
    await store.setBiometricEnabled(true);

    await tester.pumpWidget(
      MoneyManagerApp(
        store: store,
        biometricAuth: () async => true,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Money Manager Locked'), findsNothing);
    expect(find.text('Total Balance'), findsOneWidget);
  });

  testWidgets('Settings enables and disables App Lock PIN', (tester) async {
    final store = TransactionStore(inMemory: true);
    await store.load();

    await tester.pumpWidget(MoneyManagerApp(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('App Lock (PIN)'),
      200,
      scrollable: find
          .byWidgetPredicate((w) => w is Scrollable && w.axis == Axis.vertical)
          .last,
    );
    await tester.pumpAndSettle();
    expect(find.text('App Lock (PIN)'), findsOneWidget);
    await tester.tap(find.text('App Lock (PIN)'));
    await tester.pumpAndSettle();

    // Create PIN: 1357
    expect(find.text('Create 4-digit PIN'), findsOneWidget);
    for (final d in ['1', '3', '5', '7']) {
      await tester.tap(find.text(d));
    }
    await tester.pumpAndSettle();

    // Confirm PIN: 1357
    expect(find.text('Confirm your PIN'), findsOneWidget);
    for (final d in ['1', '3', '5', '7']) {
      await tester.tap(find.text(d));
    }
    await tester.pumpAndSettle();

    expect(store.isAppLockEnabled, isTrue);
    expect(store.verifyAppPin('1357'), isTrue);
    expect(find.text('Change PIN'), findsOneWidget);
    expect(find.text('Fingerprint / Biometric'), findsOneWidget);

    // Disable App Lock by verifying 1357
    await tester.tap(find.text('App Lock (PIN)'));
    await tester.pumpAndSettle();
    expect(find.text('Disable App Lock'), findsWidgets);
    for (final d in ['1', '3', '5', '7']) {
      await tester.tap(find.text(d));
    }
    await tester.pumpAndSettle();

    expect(store.isAppLockEnabled, isFalse);
    expect(find.text('Change PIN'), findsNothing);
  });
}
