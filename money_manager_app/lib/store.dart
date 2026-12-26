import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'models.dart';
import 'services/reminder_service.dart';

/// Holds all transactions and app preferences in memory and persists them
/// as JSON files in the app's private documents directory. Images are copied
/// into an `images/` folder next to them.
class TransactionStore extends ChangeNotifier {
  TransactionStore({Future<Directory> Function()? baseDir, this.inMemory = false})
      : _baseDir = baseDir ?? getApplicationDocumentsDirectory;

  final Future<Directory> Function() _baseDir;

  /// When true, nothing is read from or written to disk (used in widget tests).
  final bool inMemory;

  List<MainTransaction> _items = [];
  ThemeMode _themeMode = ThemeMode.system;
  Map<String, double> _categoryBudgets = {};
  List<TxCategory> _customCategories = [];
  List<EntryTemplate> _templates = [];
  List<RecurringRule> _recurringRules = [];
  String? _appPinHash;
  bool _biometricEnabled = false;
  bool _hideBalances = false;
  bool _dailyReminderEnabled = false;
  int _dailyReminderHour = 21;
  int _dailyReminderMinute = 0;

  /// Active (non-archived) transactions: pinned first, then newest first.
  List<MainTransaction> get items {
    final list = _items.where((t) => !t.isArchived).toList()
      ..sort((a, b) {
        if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
        return b.dateTime.compareTo(a.dateTime);
      });
    return List.unmodifiable(list);
  }

  /// Archived completed accounts, newest first.
  List<MainTransaction> get archivedItems {
    final list = _items.where((t) => t.isArchived).toList()
      ..sort((a, b) => b.dateTime.compareTo(a.dateTime));
    return List.unmodifiable(list);
  }

  /// All transactions (active + archived), newest first.
  List<MainTransaction> get allItems {
    final list = [..._items]..sort((a, b) => b.dateTime.compareTo(a.dateTime));
    return List.unmodifiable(list);
  }

  ThemeMode get themeMode => _themeMode;
  Map<String, double> get categoryBudgets => Map.unmodifiable(_categoryBudgets);
  List<TxCategory> get customCategories => List.unmodifiable(_customCategories);
  List<TxCategory> get categories => [...kCategories, ..._customCategories];
  List<EntryTemplate> get templates => List.unmodifiable(_templates);
  List<RecurringRule> get recurringRules => List.unmodifiable(_recurringRules);
  double? budgetForCategory(String categoryId) => _categoryBudgets[categoryId];
  bool get isAppLockEnabled => _appPinHash != null && _appPinHash!.isNotEmpty;
  bool get biometricEnabled => isAppLockEnabled && _biometricEnabled;
  bool get hideBalances => _hideBalances;
  bool get dailyReminderEnabled => _dailyReminderEnabled;
  int get dailyReminderHour => _dailyReminderHour;
  int get dailyReminderMinute => _dailyReminderMinute;

  double get totalBalance => _items.fold(0.0, (s, t) => s + t.balance);
  double get totalCredit => _items.fold(0.0, (s, t) => s + t.credit);
  double get totalDebit => _items.fold(0.0, (s, t) => s + t.debit);
  int get totalEntries => _items.fold(0, (s, t) => s + t.descendantCount);

  MainTransaction? byId(String id) {
    for (final t in _items) {
      if (t.id == id) return t;
    }
    return null;
  }

  Future<File> _dataFile() async =>
      File(p.join((await _baseDir()).path, 'transactions.json'));

  Future<File> _settingsFile() async =>
      File(p.join((await _baseDir()).path, 'settings.json'));

  Future<Directory> _imagesDir() async {
    final dir = Directory(p.join((await _baseDir()).path, 'images'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<void> load() async {
    if (inMemory) {
      setCustomCategories(_customCategories);
      notifyListeners();
      return;
    }
    try {
      final settings = await _settingsFile();
      if (await settings.exists()) {
        final map = Map<String, dynamic>.from(
          jsonDecode(await settings.readAsString()) as Map,
        );
        _themeMode = _themeModeFromName(map['themeMode'] as String?);
        final rawPinHash = map['appPinHash'] as String?;
        _appPinHash = (rawPinHash != null && rawPinHash.isNotEmpty)
            ? rawPinHash
            : null;
        _biometricEnabled =
            _appPinHash != null && (map['biometricEnabled'] as bool? ?? false);
        _hideBalances = map['hideBalances'] as bool? ?? false;
        _dailyReminderEnabled = map['dailyReminderEnabled'] as bool? ?? false;
        _dailyReminderHour = (map['dailyReminderHour'] as int?) ?? 21;
        _dailyReminderMinute = (map['dailyReminderMinute'] as int?) ?? 0;
        final rawCustom = map['customCategories'];
        if (rawCustom is List) {
          _customCategories = rawCustom
              .whereType<Map>()
              .map((e) => TxCategory.fromJson(Map<String, dynamic>.from(e)))
              .toList();
          setCustomCategories(_customCategories);
        }
        final rawTemplates = map['templates'];
        if (rawTemplates is List) {
          _templates = rawTemplates
              .whereType<Map>()
              .map((e) => EntryTemplate.fromJson(Map<String, dynamic>.from(e)))
              .toList();
        }
        final rawRules = map['recurringRules'];
        if (rawRules is List) {
          _recurringRules = rawRules
              .whereType<Map>()
              .map((e) => RecurringRule.fromJson(Map<String, dynamic>.from(e)))
              .toList();
        }
        final rawBudgets = map['categoryBudgets'];
        if (rawBudgets is Map) {
          _categoryBudgets = {
            for (final entry in rawBudgets.entries)
              if (entry.value is num && (entry.value as num).toDouble() > 0)
                categoryById(entry.key.toString()).id:
                    (entry.value as num).toDouble(),
          };
        }
      }
    } catch (e) {
      debugPrint('Failed to load settings: $e');
      _themeMode = ThemeMode.system;
      _categoryBudgets = {};
      _customCategories = [];
      _templates = [];
      _recurringRules = [];
      setCustomCategories(const []);
      _appPinHash = null;
      _biometricEnabled = false;
      _hideBalances = false;
      _dailyReminderEnabled = false;
      _dailyReminderHour = 21;
      _dailyReminderMinute = 0;
    }
    try {
      final file = await _dataFile();
      if (await file.exists()) {
        final data = jsonDecode(await file.readAsString()) as List;
        _items = data
            .map((e) => MainTransaction.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (e) {
      debugPrint('Failed to load transactions: $e');
      _items = [];
    }
    await processDueRecurringRules(DateTime.now());
    if (_dailyReminderEnabled) {
      await ReminderService.syncDailyReminder(
        enabled: true,
        hour: _dailyReminderHour,
        minute: _dailyReminderMinute,
      );
    }
    notifyListeners();
  }

  ThemeMode _themeModeFromName(String? name) {
    switch (name) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  String _hashPin(String pin) =>
      sha256.convert(utf8.encode('mm_pin_v1:$pin')).toString();

  bool verifyAppPin(String pin) =>
      _appPinHash != null && _hashPin(pin) == _appPinHash;

  Future<void> _saveSettings() async {
    if (inMemory) return;
    final file = await _settingsFile();
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(
      jsonEncode({
        'themeMode': _themeMode.name,
        'categoryBudgets': _categoryBudgets,
        if (_customCategories.isNotEmpty)
          'customCategories':
              _customCategories.map((c) => c.toJson()).toList(),
        if (_templates.isNotEmpty)
          'templates': _templates.map((t) => t.toJson()).toList(),
        if (_recurringRules.isNotEmpty)
          'recurringRules': _recurringRules.map((r) => r.toJson()).toList(),
        if (_appPinHash != null) 'appPinHash': _appPinHash,
        'biometricEnabled': _biometricEnabled,
        'hideBalances': _hideBalances,
        'dailyReminderEnabled': _dailyReminderEnabled,
        'dailyReminderHour': _dailyReminderHour,
        'dailyReminderMinute': _dailyReminderMinute,
      }),
      flush: true,
    );
    await tmp.rename(file.path);
  }

  Future<void> toggleHideBalances() async {
    final prev = _hideBalances;
    _hideBalances = !prev;
    try {
      await _saveSettings();
    } catch (e) {
      _hideBalances = prev;
      notifyListeners();
      rethrow;
    }
    notifyListeners();
  }

  Future<void> setDailyReminder({
    required bool enabled,
    int? hour,
    int? minute,
  }) async {
    final prevEnabled = _dailyReminderEnabled;
    final prevHour = _dailyReminderHour;
    final prevMinute = _dailyReminderMinute;
    _dailyReminderEnabled = enabled;
    if (hour != null) _dailyReminderHour = hour;
    if (minute != null) _dailyReminderMinute = minute;
    try {
      await _saveSettings();
      if (!inMemory) {
        await ReminderService.syncDailyReminder(
          enabled: _dailyReminderEnabled,
          hour: _dailyReminderHour,
          minute: _dailyReminderMinute,
        );
      }
    } catch (e) {
      _dailyReminderEnabled = prevEnabled;
      _dailyReminderHour = prevHour;
      _dailyReminderMinute = prevMinute;
      notifyListeners();
      rethrow;
    }
    notifyListeners();
  }

  Future<void> _commitCustomCategories(List<TxCategory> next) async {
    final prev = List<TxCategory>.from(_customCategories);
    _customCategories = next;
    setCustomCategories(_customCategories);
    try {
      await _saveSettings();
    } catch (e) {
      _customCategories = prev;
      setCustomCategories(_customCategories);
      notifyListeners();
      rethrow;
    }
    notifyListeners();
  }

  Future<void> addCustomCategory(TxCategory cat) => _commitCustomCategories([
        ..._customCategories,
        TxCategory(
          id: cat.id,
          label: cat.label.trim(),
          icon: cat.icon,
          color: cat.color,
          iconKey: cat.iconKey,
          isCustom: true,
        ),
      ]);

  Future<void> updateCustomCategory(TxCategory cat) => _commitCustomCategories([
        for (final c in _customCategories)
          if (c.id == cat.id)
            TxCategory(
              id: c.id,
              label: cat.label.trim(),
              icon: cat.icon,
              color: cat.color,
              iconKey: cat.iconKey,
              isCustom: true,
            )
          else
            c,
      ]);

  Future<void> deleteCustomCategory(String id) async {
    await _commitCustomCategories(
      _customCategories.where((c) => c.id != id).toList(),
    );
    if (_categoryBudgets.containsKey(id)) {
      final nextBudgets = Map<String, double>.from(_categoryBudgets)..remove(id);
      await setCategoryBudgets(nextBudgets);
    }
  }

  // ---- Quick Templates ----

  Future<void> _commitTemplates(List<EntryTemplate> next) async {
    final prev = List<EntryTemplate>.from(_templates);
    _templates = next;
    try {
      await _saveSettings();
    } catch (e) {
      _templates = prev;
      notifyListeners();
      rethrow;
    }
    notifyListeners();
  }

  Future<void> addTemplate(EntryTemplate template) =>
      _commitTemplates([..._templates, template]);

  Future<void> deleteTemplate(String id) =>
      _commitTemplates(_templates.where((t) => t.id != id).toList());

  // ---- Recurring Rules & Reminders ----

  Future<void> _commitRules(List<RecurringRule> next) async {
    final prev = List<RecurringRule>.from(_recurringRules);
    _recurringRules = next;
    try {
      await _saveSettings();
    } catch (e) {
      _recurringRules = prev;
      notifyListeners();
      rethrow;
    }
    notifyListeners();
  }

  Future<void> addRecurringRule(RecurringRule rule) async {
    await _commitRules([..._recurringRules, rule]);
    if (rule.autoAdd && rule.isDueOn(DateTime.now())) {
      await processDueRecurringRules(DateTime.now());
    }
  }

  Future<void> updateRecurringRule(RecurringRule rule) async {
    await _commitRules([
      for (final r in _recurringRules)
        if (r.id == rule.id) rule else r,
    ]);
    if (rule.autoAdd && rule.isDueOn(DateTime.now())) {
      await processDueRecurringRules(DateTime.now());
    }
  }

  Future<void> deleteRecurringRule(String id) =>
      _commitRules(_recurringRules.where((r) => r.id != id).toList());

  List<RecurringRule> dueReminders(DateTime now) => _recurringRules
      .where((r) => !r.autoAdd && r.isDueOn(now) && byId(r.targetMainId) != null)
      .toList();

  /// Auto-adds entries for enabled `autoAdd` rules whose `nextDueDate` <= today.
  Future<int> processDueRecurringRules(DateTime now) async {
    var addedCount = 0;
    var rulesChanged = false;
    final updatedRules = <RecurringRule>[];

    for (final rule in _recurringRules) {
      if (!rule.enabled || !rule.autoAdd || !rule.isDueOn(now)) {
        updatedRules.add(rule);
        continue;
      }
      final mainTx = byId(rule.targetMainId);
      if (mainTx == null) {
        updatedRules.add(rule);
        continue;
      }
      var cur = rule;
      var steps = 0;
      while (cur.isDueOn(now) && steps < 12) {
        final parentId =
            cur.targetParentPath.isEmpty ? null : cur.targetParentPath.last;
        await addSub(
          cur.targetMainId,
          SubTransaction(
            id: newId(),
            title: cur.title,
            amount: cur.amount,
            note: cur.note,
            dateTime: cur.nextDueDate,
            type: cur.type,
            categoryId: cur.categoryId,
            paymentMode: cur.paymentMode,
          ),
          parentId: parentId,
        );
        addedCount++;
        steps++;
        rulesChanged = true;
        cur = cur.copyWith(
          nextDueDate: cur.computeNextDate(cur.nextDueDate),
          lastRunAt: now,
        );
      }
      updatedRules.add(cur);
    }

    if (rulesChanged) {
      await _commitRules(updatedRules);
    }
    return addedCount;
  }

  /// Confirms and adds a due reminder rule, advancing its [nextDueDate].
  Future<void> applyDueReminder(String ruleId, [DateTime? now]) async {
    final idx = _recurringRules.indexWhere((r) => r.id == ruleId);
    if (idx == -1) return;
    final rule = _recurringRules[idx];
    if (byId(rule.targetMainId) == null) return;
    final stamp = now ?? DateTime.now();
    await addSub(
      rule.targetMainId,
      SubTransaction(
        id: newId(),
        title: rule.title,
        amount: rule.amount,
        note: rule.note,
        dateTime: rule.nextDueDate,
        type: rule.type,
        categoryId: rule.categoryId,
        paymentMode: rule.paymentMode,
      ),
      parentId:
          rule.targetParentPath.isEmpty ? null : rule.targetParentPath.last,
    );
    await updateRecurringRule(
      rule.copyWith(
        nextDueDate: rule.computeNextDate(rule.nextDueDate),
        lastRunAt: stamp,
      ),
    );
  }

  /// Skips the current occurrence of a reminder rule and advances [nextDueDate].
  Future<void> skipDueReminder(String ruleId) async {
    final idx = _recurringRules.indexWhere((r) => r.id == ruleId);
    if (idx == -1) return;
    final rule = _recurringRules[idx];
    await updateRecurringRule(
      rule.copyWith(nextDueDate: rule.computeNextDate(rule.nextDueDate)),
    );
  }

  Future<void> setAppPin(String pin) async {
    final prevHash = _appPinHash;
    _appPinHash = _hashPin(pin);
    try {
      await _saveSettings();
    } catch (e) {
      _appPinHash = prevHash;
      notifyListeners();
      rethrow;
    }
    notifyListeners();
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    final prev = _biometricEnabled;
    _biometricEnabled = isAppLockEnabled && enabled;
    try {
      await _saveSettings();
    } catch (e) {
      _biometricEnabled = prev;
      notifyListeners();
      rethrow;
    }
    notifyListeners();
  }

  Future<void> disableAppLock() async {
    final prevHash = _appPinHash;
    final prevBio = _biometricEnabled;
    _appPinHash = null;
    _biometricEnabled = false;
    try {
      await _saveSettings();
    } catch (e) {
      _appPinHash = prevHash;
      _biometricEnabled = prevBio;
      notifyListeners();
      rethrow;
    }
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final previous = _themeMode;
    _themeMode = mode;
    try {
      await _saveSettings();
    } catch (e) {
      _themeMode = previous;
      notifyListeners();
      rethrow;
    }
    notifyListeners();
  }

  Future<void> setCategoryBudgets(Map<String, double> next) async {
    final previous = Map<String, double>.from(_categoryBudgets);
    _categoryBudgets = {
      for (final e in next.entries)
        if (e.value > 0) categoryById(e.key).id: e.value,
    };
    try {
      await _saveSettings();
    } catch (e) {
      _categoryBudgets = previous;
      notifyListeners();
      rethrow;
    }
    notifyListeners();
  }

  /// Total leaf debit amount per category for [month].
  Map<String, double> monthlyCategoryDebits(
    DateTime month, {
    bool includeTransfers = false,
  }) {
    final totals = <String, double>{};
    for (final tx in _items) {
      for (final (e, _) in walkLeaves(tx.items)) {
        if (e.type != EntryType.debit) continue;
        if (!includeTransfers && e.isTransfer) continue;
        if (e.dateTime.year != month.year || e.dateTime.month != month.month) {
          continue;
        }
        totals[e.categoryId] = (totals[e.categoryId] ?? 0) + e.amount;
      }
    }
    return totals;
  }

  /// Active budget warnings (>= 80% used) across transactions and monthly categories.
  List<BudgetAlert> budgetAlerts(DateTime now) {
    final alerts = <BudgetAlert>[];
    for (final tx in items) {
      if (!tx.hasBudget) continue;
      if (tx.budgetRatio >= 0.8) {
        alerts.add(
          BudgetAlert(
            title: tx.title,
            subtitle: 'Account budget',
            spent: tx.debit,
            limit: tx.budgetLimit!,
            accentColor: tx.category.color,
            mainId: tx.id,
          ),
        );
      }
    }
    if (_categoryBudgets.isNotEmpty) {
      final debits = monthlyCategoryDebits(now);
      for (final e in _categoryBudgets.entries) {
        final limit = e.value;
        if (limit <= 0) continue;
        final spent = debits[e.key] ?? 0;
        if (spent / limit >= 0.8) {
          final cat = categoryById(e.key);
          alerts.add(
            BudgetAlert(
              title: cat.label,
              subtitle: 'Monthly category budget',
              spent: spent,
              limit: limit,
              accentColor: cat.color,
              categoryId: cat.id,
            ),
          );
        }
      }
    }
    alerts.sort((a, b) => b.ratio.compareTo(a.ratio));
    return alerts;
  }

  Future<void> _save() async {
    if (inMemory) return;
    final file = await _dataFile();
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(
      jsonEncode(_items.map((e) => e.toJson()).toList()),
      flush: true,
    );
    // Write to a temp file first so a crash never leaves a half-written file.
    await tmp.rename(file.path);
  }

  /// Applies [change] and saves; if saving fails, the change is rolled back.
  Future<void> _commit(void Function() change) async {
    final backup = [..._items];
    change();
    try {
      await _save();
    } catch (e) {
      _items = backup;
      notifyListeners();
      rethrow;
    }
    notifyListeners();
  }

  /// Copies a picked image into app storage and returns the new path.
  Future<String> saveImage(String sourcePath) async {
    final dir = await _imagesDir();
    final ext = p.extension(sourcePath).isEmpty ? '.jpg' : p.extension(sourcePath);
    final dest = p.join(dir.path, '${newId()}$ext');
    await File(sourcePath).copy(dest);
    return dest;
  }

  Future<void> _deleteImage(String? path) async {
    if (path == null || inMemory) return;
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (e) {
      debugPrint('Failed to delete image: $e');
    }
  }

  // ---- Main transactions ----

  Future<void> addMain(MainTransaction t) => _commit(() => _items.add(t));

  /// Updates title/amount/note/date/category/image; keeps existing entries.
  Future<void> updateMain(MainTransaction t) async {
    String? oldImage;
    await _commit(() {
      final i = _items.indexWhere((e) => e.id == t.id);
      if (i != -1) {
        oldImage = _items[i].imagePath;
        _items[i] = t.copyWith(items: _items[i].items);
      }
    });
    if (oldImage != null && oldImage != t.imagePath) await _deleteImage(oldImage);
  }

  Future<void> deleteMain(String id) async {
    final t = byId(id);
    if (t == null) return;
    await _commit(() => _items.removeWhere((e) => e.id == id));
    await _deleteImage(t.imagePath);
    for (final s in walkEntries(t.items)) {
      await _deleteImage(s.imagePath);
    }
  }

  Future<void> togglePin(String id) => _commit(() {
        final i = _items.indexWhere((e) => e.id == id);
        if (i != -1 && !_items[i].isArchived) {
          _items[i] = _items[i].copyWith(isPinned: !_items[i].isPinned);
        }
      });

  Future<void> toggleArchive(String id) => _commit(() {
        final i = _items.indexWhere((e) => e.id == id);
        if (i != -1) {
          final nextArchived = !_items[i].isArchived;
          _items[i] = _items[i].copyWith(
            isArchived: nextArchived,
            isPinned: nextArchived ? false : _items[i].isPinned,
          );
        }
      });

  // ---- Entries (tree) ----

  /// Resolves the entry chain for [ids] inside main transaction [mainId].
  List<SubTransaction>? entryChain(String mainId, List<String> ids) {
    final t = byId(mainId);
    if (t == null) return null;
    return resolveChain(t.items, ids);
  }

  /// Adds [s] under [parentId] (or directly under the main transaction).
  Future<void> addSub(String mainId, SubTransaction s, {String? parentId}) =>
      _commit(() {
        final i = _items.indexWhere((e) => e.id == mainId);
        if (i != -1) {
          _items[i] = _items[i].copyWith(
            items: addEntry(_items[i].items, parentId, s),
          );
        }
      });

  /// Creates a linked double-entry transfer (Debit at [from], Credit at [to])
  /// atomically. Auto carry-inside applies if either target is a leaf with
  /// `amount > 0`.
  Future<({String transferId, String fromEntryId, String toEntryId})>
      addTransfer({
    required TreeNodeLocation from,
    required TreeNodeLocation to,
    required double amount,
    String title = '',
    String note = '',
    required DateTime dateTime,
    String categoryId = 'general',
    PaymentMode paymentMode = PaymentMode.upi,
    String? imagePath,
  }) async {
    if (from.sameAs(to)) {
      throw ArgumentError('Source and destination must be different.');
    }
    if (amount <= 0) {
      throw ArgumentError('Transfer amount must be greater than zero.');
    }
    if (byId(from.mainId) == null || byId(to.mainId) == null) {
      throw ArgumentError('Source or destination transaction not found.');
    }

    final tid = newId();
    final debitId = newId();
    final creditId = newId();
    final trimmedTitle = title.trim();
    final trimmedNote = note.trim();

    final debitEntry = SubTransaction(
      id: debitId,
      title: trimmedTitle.isNotEmpty ? trimmedTitle : 'To ${to.label}',
      amount: amount,
      note: trimmedNote,
      dateTime: dateTime,
      type: EntryType.debit,
      categoryId: categoryId,
      paymentMode: paymentMode,
      imagePath: imagePath,
      transferId: tid,
      transferPeerLabel: to.label,
    );

    final creditEntry = SubTransaction(
      id: creditId,
      title: trimmedTitle.isNotEmpty ? trimmedTitle : 'From ${from.label}',
      amount: amount,
      note: trimmedNote,
      dateTime: dateTime,
      type: EntryType.credit,
      categoryId: categoryId,
      paymentMode: paymentMode,
      transferId: tid,
      transferPeerLabel: from.label,
    );

    await _commit(() {
      final fi = _items.indexWhere((e) => e.id == from.mainId);
      if (fi != -1) {
        _items[fi] = _items[fi].copyWith(
          items: addEntry(_items[fi].items, from.parentId, debitEntry),
        );
      }
      final ti = _items.indexWhere((e) => e.id == to.mainId);
      if (ti != -1) {
        _items[ti] = _items[ti].copyWith(
          items: addEntry(_items[ti].items, to.parentId, creditEntry),
        );
      }
    });

    return (transferId: tid, fromEntryId: debitId, toEntryId: creditId);
  }

  /// Finds the opposite side of a linked transfer anywhere in the store.
  ({String mainId, List<String> parentPath, SubTransaction entry})?
      findTransferPeer(String transferId, String excludeEntryId) {
    for (final tx in _items) {
      for (final (e, ancestors) in walkWithAncestors(tx.items)) {
        if (e.transferId == transferId && e.id != excludeEntryId) {
          return (
            mainId: tx.id,
            parentPath: ancestors.map((a) => a.id).toList(),
            entry: e,
          );
        }
      }
    }
    return null;
  }

  List<SubTransaction> _syncTransferPeerInList(
    List<SubTransaction> list,
    SubTransaction source,
  ) =>
      [
        for (final e in list)
          if (e.transferId == source.transferId && e.id != source.id)
            e.copyWith(
              amount: source.amount,
              note: source.note,
              dateTime: source.dateTime,
              categoryId: source.categoryId,
              paymentMode: source.paymentMode,
              children: e.hasChildren
                  ? _syncTransferPeerInList(e.children, source)
                  : e.children,
            )
          else if (e.hasChildren)
            e.copyWith(children: _syncTransferPeerInList(e.children, source))
          else
            e,
      ];

  List<SubTransaction> _removeByTransferIds(
    List<SubTransaction> list,
    Set<String> transferIds,
    void Function(SubTransaction removed) onRemoved,
  ) {
    final result = <SubTransaction>[];
    for (final e in list) {
      if (e.transferId != null && transferIds.contains(e.transferId)) {
        onRemoved(e);
        continue;
      }
      result.add(
        e.hasChildren
            ? e.copyWith(
                children: _removeByTransferIds(
                  e.children,
                  transferIds,
                  onRemoved,
                ),
              )
            : e,
      );
    }
    return result;
  }

  /// Updates an entry anywhere in the tree; its nested entries are kept.
  /// If it is a transfer entry, shared fields sync to the paired peer entry.
  Future<void> updateSub(String mainId, SubTransaction s) async {
    String? oldImage;
    await _commit(() {
      final i = _items.indexWhere((e) => e.id == mainId);
      if (i == -1) return;
      _items[i] = _items[i].copyWith(
        items: replaceEntry(_items[i].items, s.id, (old) {
          oldImage = old.imagePath;
          return s.copyWith(children: old.children);
        }),
      );
      if (s.isTransfer) {
        for (var k = 0; k < _items.length; k++) {
          _items[k] = _items[k].copyWith(
            items: _syncTransferPeerInList(_items[k].items, s),
          );
        }
      }
    });
    if (oldImage != null && oldImage != s.imagePath) await _deleteImage(oldImage);
  }

  /// Deletes an entry, everything nested inside it, and any linked transfer peers.
  Future<void> deleteSub(String mainId, String subId) async {
    final images = <String>[];
    final transferIds = <String>{};
    await _commit(() {
      final i = _items.indexWhere((e) => e.id == mainId);
      if (i == -1) return;
      _items[i] = _items[i].copyWith(
        items: removeEntry(_items[i].items, subId, (removed) {
          for (final n in walkEntries([removed])) {
            if (n.imagePath != null) images.add(n.imagePath!);
            if (n.isTransfer) transferIds.add(n.transferId!);
          }
        }),
      );
      if (transferIds.isNotEmpty) {
        for (var k = 0; k < _items.length; k++) {
          _items[k] = _items[k].copyWith(
            items: _removeByTransferIds(_items[k].items, transferIds, (removed) {
              for (final n in walkEntries([removed])) {
                if (n.imagePath != null) images.add(n.imagePath!);
              }
            }),
          );
        }
      }
    });
    for (final img in images) {
      await _deleteImage(img);
    }
  }

  // ---- Backup & Restore ----

  String? _safeImageName(String raw) {
    final normalized = raw.replaceAll('\\', '/');
    final name = p.posix.basename(normalized).trim();
    if (name.isEmpty || name == '.' || name == '..') return null;
    return name;
  }

  /// Exports all transactions and existing attached images into a v2 JSON string.
  Future<String> exportBackupJson() async {
    final images = <String, String>{};
    final exportedTxs = <Map<String, dynamic>>[];

    Future<String?> encodeImageIfExists(String? imgPath) async {
      if (inMemory || imgPath == null || imgPath.isEmpty) return null;
      final file = File(imgPath);
      if (!await file.exists()) return null;
      final name = _safeImageName(imgPath);
      if (name == null) return null;
      if (!images.containsKey(name)) {
        images[name] = base64Encode(await file.readAsBytes());
      }
      return name;
    }

    Future<SubTransaction> exportNode(SubTransaction sub) async {
      final exportedImgName = await encodeImageIfExists(sub.imagePath);
      final kids = <SubTransaction>[];
      for (final c in sub.children) {
        kids.add(await exportNode(c));
      }
      return sub.copyWith(imagePath: exportedImgName, children: kids);
    }

    for (final tx in _items) {
      final exportedMainImg = await encodeImageIfExists(tx.imagePath);
      final exportedSubs = <SubTransaction>[];
      for (final sub in tx.items) {
        exportedSubs.add(await exportNode(sub));
      }
      exportedTxs.add(
        tx.copyWith(imagePath: exportedMainImg, items: exportedSubs).toJson(),
      );
    }

    return const JsonEncoder.withIndent('  ').convert({
      'version': 2,
      'exportedAt': DateTime.now().toIso8601String(),
      'transactions': exportedTxs,
      if (_customCategories.isNotEmpty)
        'customCategories': _customCategories.map((c) => c.toJson()).toList(),
      if (_templates.isNotEmpty)
        'templates': _templates.map((t) => t.toJson()).toList(),
      if (_recurringRules.isNotEmpty)
        'recurringRules': _recurringRules.map((r) => r.toJson()).toList(),
      if (_categoryBudgets.isNotEmpty) 'categoryBudgets': _categoryBudgets,
      'images': images,
    });
  }

  /// Imports transactions from a v2 backup map or a raw JSON list.
  /// Returns the number of imported main transactions.
  Future<int> importBackupJson(String rawJson, {required bool replaceAll}) async {
    final dynamic decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException {
      rethrow;
    } catch (e) {
      throw FormatException('Invalid backup JSON: $e');
    }

    final List<dynamic> txListRaw;
    final Map<String, dynamic> imagesRaw;
    Map<String, double>? importedBudgets;
    List<TxCategory>? importedCustomCats;

    if (decoded is Map) {
      final txs = decoded['transactions'];
      if (txs is! List) {
        throw const FormatException('Backup JSON is missing "transactions" list.');
      }
      txListRaw = txs;
      final imgs = decoded['images'];
      imagesRaw = imgs is Map ? Map<String, dynamic>.from(imgs) : const {};
      final rawCustom = decoded['customCategories'];
      if (rawCustom is List) {
        importedCustomCats = rawCustom
            .whereType<Map>()
            .map((e) => TxCategory.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        if (replaceAll) {
          await _commitCustomCategories(importedCustomCats);
        } else {
          final existingIds = _customCategories.map((c) => c.id).toSet();
          final merged = [..._customCategories];
          for (final c in importedCustomCats) {
            if (existingIds.add(c.id)) merged.add(c);
          }
          await _commitCustomCategories(merged);
        }
      }
      final rawTemplates = decoded['templates'];
      if (rawTemplates is List) {
        final imported = rawTemplates
            .whereType<Map>()
            .map((e) => EntryTemplate.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        if (replaceAll) {
          await _commitTemplates(imported);
        } else {
          final ids = _templates.map((t) => t.id).toSet();
          await _commitTemplates([
            ..._templates,
            for (final t in imported)
              if (ids.add(t.id)) t,
          ]);
        }
      }
      final rawRules = decoded['recurringRules'];
      if (rawRules is List) {
        final imported = rawRules
            .whereType<Map>()
            .map((e) => RecurringRule.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        if (replaceAll) {
          await _commitRules(imported);
        } else {
          final ids = _recurringRules.map((r) => r.id).toSet();
          await _commitRules([
            ..._recurringRules,
            for (final r in imported)
              if (ids.add(r.id)) r,
          ]);
        }
      }
      final rawBudgets = decoded['categoryBudgets'];
      if (rawBudgets is Map) {
        importedBudgets = {
          for (final e in rawBudgets.entries)
            if (e.value is num && (e.value as num).toDouble() > 0)
              categoryById(e.key.toString()).id: (e.value as num).toDouble(),
        };
      }
    } else if (decoded is List) {
      txListRaw = decoded;
      imagesRaw = const {};
    } else {
      throw const FormatException('Unsupported backup JSON format.');
    }

    final parsedTxs = <MainTransaction>[];
    for (final entry in txListRaw) {
      if (entry is! Map) {
        throw const FormatException('Invalid transaction entry in backup.');
      }
      parsedTxs.add(MainTransaction.fromJson(Map<String, dynamic>.from(entry)));
    }

    // Restore embedded images safely inside _imagesDir() (skip disk when inMemory).
    final restoredImagePaths = <String, String>{};
    if (!inMemory && imagesRaw.isNotEmpty) {
      final imgDir = await _imagesDir();
      final dirCanon = p.normalize(imgDir.absolute.path);
      for (final entry in imagesRaw.entries) {
        final safeName = _safeImageName(entry.key);
        if (safeName == null) continue;
        final b64 = entry.value;
        if (b64 is! String || b64.isEmpty) continue;
        try {
          final bytes = base64Decode(b64);
          final destPath = p.normalize(p.join(dirCanon, safeName));
          if (!p.isWithin(dirCanon, destPath)) continue;
          await File(destPath).writeAsBytes(bytes, flush: true);
          restoredImagePaths[safeName] = destPath;
        } catch (e) {
          debugPrint('Skipped invalid backup image $safeName: $e');
        }
      }
    }

    String? resolveRestoredImage(String? rawPath) {
      if (rawPath == null || rawPath.isEmpty || inMemory) return null;
      final key = _safeImageName(rawPath);
      return key != null ? restoredImagePaths[key] : null;
    }

    SubTransaction rewriteNode(SubTransaction sub) {
      final kids = sub.children.map(rewriteNode).toList();
      return sub.copyWith(
        imagePath: resolveRestoredImage(sub.imagePath),
        children: kids,
      );
    }

    final rewrittenTxs = parsedTxs
        .map(
          (tx) => tx.copyWith(
            imagePath: resolveRestoredImage(tx.imagePath),
            items: tx.items.map(rewriteNode).toList(),
          ),
        )
        .toList();

    final oldImages = <String>{};
    for (final t in _items) {
      if (t.imagePath != null) oldImages.add(t.imagePath!);
      for (final s in walkEntries(t.items)) {
        if (s.imagePath != null) oldImages.add(s.imagePath!);
      }
    }

    var importedCount = 0;
    await _commit(() {
      if (replaceAll) {
        _items = rewrittenTxs;
        importedCount = rewrittenTxs.length;
      } else {
        final existingIds = _items.map((e) => e.id).toSet();
        for (final tx in rewrittenTxs) {
          if (existingIds.add(tx.id)) {
            _items.add(tx);
            importedCount++;
          }
        }
      }
    });

    if (importedBudgets != null) {
      if (replaceAll) {
        await setCategoryBudgets(importedBudgets);
      } else {
        final merged = Map<String, double>.from(_categoryBudgets);
        for (final e in importedBudgets.entries) {
          merged.putIfAbsent(e.key, () => e.value);
        }
        await setCategoryBudgets(merged);
      }
    } else if (replaceAll && _categoryBudgets.isNotEmpty) {
      await setCategoryBudgets(const {});
    }

    if (replaceAll && !inMemory) {
      final activeImages = <String>{};
      for (final t in _items) {
        if (t.imagePath != null) activeImages.add(t.imagePath!);
        for (final s in walkEntries(t.items)) {
          if (s.imagePath != null) activeImages.add(s.imagePath!);
        }
      }
      for (final oldPath in oldImages.difference(activeImages)) {
        await _deleteImage(oldPath);
      }
    }

    return importedCount;
  }
}
