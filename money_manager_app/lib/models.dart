import 'dart:math';

import 'package:material_ui/material_ui.dart';

final _random = Random();

String newId() =>
    '${DateTime.now().microsecondsSinceEpoch}${_random.nextInt(1 << 20)}';

enum EntryType { credit, debit }

enum PaymentMode {
  upi('UPI', Icons.qr_code_2_rounded, Color(0xFF6C2BD9)),
  cash('Cash', Icons.payments_outlined, Color(0xFF10B981)),
  bank('Bank', Icons.account_balance_outlined, Color(0xFF0EA5E9)),
  card('Card', Icons.credit_card_outlined, Color(0xFFF97316));

  const PaymentMode(this.label, this.icon, this.color);

  final String label;
  final IconData icon;
  final Color color;
}

PaymentMode paymentModeFromName(String? name) {
  for (final m in PaymentMode.values) {
    if (m.name == name) return m;
  }
  return PaymentMode.upi;
}

const Map<String, IconData> kCategoryIconChoices = {
  'wallet': Icons.wallet_outlined,
  'food': Icons.restaurant_outlined,
  'travel': Icons.flight_takeoff_outlined,
  'shopping': Icons.shopping_bag_outlined,
  'bills': Icons.receipt_long_outlined,
  'home': Icons.home_outlined,
  'health': Icons.medical_services_outlined,
  'fun': Icons.movie_outlined,
  'salary': Icons.work_outline,
  'business': Icons.storefront_outlined,
  'savings': Icons.savings_outlined,
  'category': Icons.category_outlined,
  'car': Icons.directions_car_outlined,
  'school': Icons.school_outlined,
  'pets': Icons.pets_outlined,
  'gift': Icons.card_giftcard_outlined,
  'fitness': Icons.fitness_center_outlined,
  'phone': Icons.phone_android_outlined,
  'coffee': Icons.local_cafe_outlined,
  'build': Icons.construction_outlined,
};

const List<Color> kCategoryColorChoices = [
  Color(0xFF6C2BD9),
  Color(0xFFF97316),
  Color(0xFF0EA5E9),
  Color(0xFFEC4899),
  Color(0xFFEAB308),
  Color(0xFF8B5CF6),
  Color(0xFFEF4444),
  Color(0xFF14B8A6),
  Color(0xFF10B981),
  Color(0xFF3B82F6),
  Color(0xFF059669),
  Color(0xFF64748B),
];

class TxCategory {
  final String id;
  final String label;
  final IconData icon;
  final Color color;
  final String iconKey;
  final bool isCustom;

  const TxCategory({
    required this.id,
    required this.label,
    required this.icon,
    required this.color,
    this.iconKey = 'category',
    this.isCustom = false,
  });

  TxCategory copyWith({
    String? label,
    IconData? icon,
    Color? color,
    String? iconKey,
  }) =>
      TxCategory(
        id: id,
        label: label ?? this.label,
        icon: icon ?? this.icon,
        color: color ?? this.color,
        iconKey: iconKey ?? this.iconKey,
        isCustom: isCustom,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'iconKey': iconKey,
        'color': color.toARGB32(),
      };

  factory TxCategory.fromJson(Map<String, dynamic> j) {
    final key = j['iconKey'] as String? ?? 'category';
    final colorVal = (j['color'] as num?)?.toInt();
    return TxCategory(
      id: j['id'] as String? ?? 'custom_${newId()}',
      label: j['label'] as String? ?? 'Custom',
      icon: kCategoryIconChoices[key] ?? Icons.category_outlined,
      color: colorVal != null ? Color(colorVal) : const Color(0xFF6C2BD9),
      iconKey: kCategoryIconChoices.containsKey(key) ? key : 'category',
      isCustom: true,
    );
  }
}

const List<TxCategory> kCategories = [
  TxCategory(id: 'general', label: 'General', icon: Icons.wallet_outlined, color: Color(0xFF6C2BD9), iconKey: 'wallet'),
  TxCategory(id: 'food', label: 'Food', icon: Icons.restaurant_outlined, color: Color(0xFFF97316), iconKey: 'food'),
  TxCategory(id: 'travel', label: 'Travel', icon: Icons.flight_takeoff_outlined, color: Color(0xFF0EA5E9), iconKey: 'travel'),
  TxCategory(id: 'shopping', label: 'Shopping', icon: Icons.shopping_bag_outlined, color: Color(0xFFEC4899), iconKey: 'shopping'),
  TxCategory(id: 'bills', label: 'Bills', icon: Icons.receipt_long_outlined, color: Color(0xFFEAB308), iconKey: 'bills'),
  TxCategory(id: 'rent', label: 'Rent', icon: Icons.home_outlined, color: Color(0xFF8B5CF6), iconKey: 'home'),
  TxCategory(id: 'health', label: 'Health', icon: Icons.medical_services_outlined, color: Color(0xFFEF4444), iconKey: 'health'),
  TxCategory(id: 'entertainment', label: 'Fun', icon: Icons.movie_outlined, color: Color(0xFF14B8A6), iconKey: 'fun'),
  TxCategory(id: 'salary', label: 'Salary', icon: Icons.work_outline, color: Color(0xFF10B981), iconKey: 'salary'),
  TxCategory(id: 'business', label: 'Business', icon: Icons.storefront_outlined, color: Color(0xFF3B82F6), iconKey: 'business'),
  TxCategory(id: 'savings', label: 'Savings', icon: Icons.savings_outlined, color: Color(0xFF059669), iconKey: 'savings'),
  TxCategory(id: 'other', label: 'Other', icon: Icons.category_outlined, color: Color(0xFF64748B), iconKey: 'category'),
];

List<TxCategory> _customCategoriesRegistry = const [];

void setCustomCategories(List<TxCategory> custom) {
  _customCategoriesRegistry = List.unmodifiable(custom);
}

List<TxCategory> get allCategories => [...kCategories, ..._customCategoriesRegistry];

TxCategory categoryById(String? id) {
  for (final c in allCategories) {
    if (c.id == id) return c;
  }
  return kCategories.first;
}

const Object _noChange = Object();

double _sumCredit(List<SubTransaction> list) => list
    .where((e) => e.type == EntryType.credit)
    .fold(0.0, (s, e) => s + e.effectiveAmount);

double _sumDebit(List<SubTransaction> list) => list
    .where((e) => e.type == EntryType.debit)
    .fold(0.0, (s, e) => s + e.effectiveAmount);

/// Identifies a node in the transaction tree (either a main transaction
/// when [parentPath] is empty, or a nested entry at [parentPath]).
class TreeNodeLocation {
  const TreeNodeLocation({
    required this.mainId,
    this.parentPath = const [],
    required this.label,
    this.isNewNode = false,
  });

  final String mainId;

  /// Entry ids from the main transaction down to this node.
  /// Empty means the main transaction itself.
  final List<String> parentPath;

  /// Human-readable breadcrumb path (e.g. `Home Construction › Manal`).
  final String label;

  /// When true, represents a pending new transaction (`mainId` empty) or new
  /// nested entry inside `mainId`/`parentPath` to be created using the form's Title.
  final bool isNewNode;

  /// The id of the entry to attach children to, or null for a main transaction.
  String? get parentId => parentPath.isEmpty ? null : parentPath.last;

  String displayLabel(String liveTitle) {
    if (!isNewNode) return label;
    final t = liveTitle.trim();
    if (mainId.isEmpty) {
      return t.isEmpty
          ? 'New Transaction (type Title below)'
          : '$t (New Transaction)';
    }
    return t.isEmpty
        ? '$label › New Entry (type Title below)'
        : '$label › $t (New Entry)';
  }

  bool sameAs(TreeNodeLocation other) {
    if (isNewNode || other.isNewNode) return false;
    if (mainId != other.mainId ||
        parentPath.length != other.parentPath.length) {
      return false;
    }
    for (var i = 0; i < parentPath.length; i++) {
      if (parentPath[i] != other.parentPath[i]) return false;
    }
    return true;
  }
}

/// A credit/debit entry. Entries can contain nested entries (a tree);
/// when they do, their amount is calculated automatically from children.
class SubTransaction {
  final String id;
  final String title;

  /// Amount typed by the user. Used only when the entry has no children.
  final double amount;
  final String note;
  final DateTime dateTime;
  final EntryType type;
  final String categoryId;
  final PaymentMode paymentMode;

  /// Absolute path of the attached image (stored in app documents), if any.
  final String? imagePath;

  /// Shared id linking the Debit and Credit sides of an internal transfer.
  final String? transferId;

  /// Label of the opposite side of a transfer (e.g. `Home Construction › Cement`).
  final String? transferPeerLabel;

  /// Nested entries inside this entry.
  final List<SubTransaction> children;

  const SubTransaction({
    required this.id,
    required this.title,
    required this.amount,
    this.note = '',
    required this.dateTime,
    required this.type,
    this.categoryId = 'general',
    this.paymentMode = PaymentMode.upi,
    this.imagePath,
    this.transferId,
    this.transferPeerLabel,
    this.children = const [],
  });

  bool get isCredit => type == EntryType.credit;
  bool get hasChildren => children.isNotEmpty;
  bool get isTransfer => transferId != null && transferId!.isNotEmpty;

  TxCategory get category => categoryById(categoryId);

  /// Total of credit children (effective amounts).
  double get childCredit => _sumCredit(children);

  /// Total of debit children (effective amounts).
  double get childDebit => _sumDebit(children);

  /// The amount that counts towards the parent.
  /// Leaf: the typed amount. Parent: same-type children minus opposite-type.
  double get effectiveAmount {
    if (children.isEmpty) return amount;
    return isCredit ? childCredit - childDebit : childDebit - childCredit;
  }

  /// Number of all entries nested below this one (any depth).
  int get descendantCount =>
      children.fold(0, (s, c) => s + 1 + c.descendantCount);

  SubTransaction copyWith({
    String? title,
    double? amount,
    String? note,
    DateTime? dateTime,
    EntryType? type,
    String? categoryId,
    PaymentMode? paymentMode,
    Object? imagePath = _noChange,
    Object? transferId = _noChange,
    Object? transferPeerLabel = _noChange,
    List<SubTransaction>? children,
  }) =>
      SubTransaction(
        id: id,
        title: title ?? this.title,
        amount: amount ?? this.amount,
        note: note ?? this.note,
        dateTime: dateTime ?? this.dateTime,
        type: type ?? this.type,
        categoryId: categoryId ?? this.categoryId,
        paymentMode: paymentMode ?? this.paymentMode,
        imagePath: identical(imagePath, _noChange)
            ? this.imagePath
            : imagePath as String?,
        transferId: identical(transferId, _noChange)
            ? this.transferId
            : transferId as String?,
        transferPeerLabel: identical(transferPeerLabel, _noChange)
            ? this.transferPeerLabel
            : transferPeerLabel as String?,
        children: children ?? this.children,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'amount': amount,
        'note': note,
        'dateTime': dateTime.toIso8601String(),
        'type': type.name,
        'categoryId': categoryId,
        'paymentMode': paymentMode.name,
        'imagePath': imagePath,
        if (transferId != null) 'transferId': transferId,
        if (transferPeerLabel != null) 'transferPeerLabel': transferPeerLabel,
        'children': children.map((e) => e.toJson()).toList(),
      };

  factory SubTransaction.fromJson(Map<String, dynamic> j) => SubTransaction(
        id: j['id'] as String? ?? newId(),
        title: j['title'] as String? ?? '',
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        note: j['note'] as String? ?? '',
        dateTime:
            DateTime.tryParse(j['dateTime'] as String? ?? '') ?? DateTime.now(),
        type: j['type'] == 'credit' ? EntryType.credit : EntryType.debit,
        categoryId: categoryById(j['categoryId'] as String?).id,
        paymentMode: paymentModeFromName(j['paymentMode'] as String?),
        imagePath: j['imagePath'] as String?,
        transferId: j['transferId'] as String?,
        transferPeerLabel: j['transferPeerLabel'] as String?,
        children: ((j['children'] as List?) ?? const [])
            .map((e) => SubTransaction.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
}

/// A top-level transaction (e.g. "Trip") holding a tree of entries.
class MainTransaction {
  final String id;
  final String title;
  final double amount;
  final String note;
  final DateTime dateTime;
  final String categoryId;
  final PaymentMode paymentMode;

  /// Optional target / budget limit for debit spending inside this account.
  final double? budgetLimit;

  final bool isPinned;
  final bool isArchived;

  /// Absolute path of the attached image (stored in app documents), if any.
  final String? imagePath;
  final List<SubTransaction> items;

  const MainTransaction({
    required this.id,
    required this.title,
    required this.amount,
    this.note = '',
    required this.dateTime,
    this.categoryId = 'general',
    this.paymentMode = PaymentMode.upi,
    this.budgetLimit,
    this.isPinned = false,
    this.isArchived = false,
    this.imagePath,
    this.items = const [],
  });

  TxCategory get category => categoryById(categoryId);

  double get credit => _sumCredit(items);

  double get debit => _sumDebit(items);

  double get balance => amount + credit - debit;

  bool get hasBudget => budgetLimit != null && budgetLimit! > 0;

  double get budgetRatio => hasBudget ? (debit / budgetLimit!) : 0;

  /// Number of all entries in the tree (any depth).
  int get descendantCount => items.fold(0, (s, c) => s + 1 + c.descendantCount);

  MainTransaction copyWith({
    String? title,
    double? amount,
    String? note,
    DateTime? dateTime,
    String? categoryId,
    PaymentMode? paymentMode,
    Object? budgetLimit = _noChange,
    bool? isPinned,
    bool? isArchived,
    Object? imagePath = _noChange,
    List<SubTransaction>? items,
  }) =>
      MainTransaction(
        id: id,
        title: title ?? this.title,
        amount: amount ?? this.amount,
        note: note ?? this.note,
        dateTime: dateTime ?? this.dateTime,
        categoryId: categoryId ?? this.categoryId,
        paymentMode: paymentMode ?? this.paymentMode,
        budgetLimit: identical(budgetLimit, _noChange)
            ? this.budgetLimit
            : budgetLimit as double?,
        isPinned: isPinned ?? this.isPinned,
        isArchived: isArchived ?? this.isArchived,
        imagePath: identical(imagePath, _noChange)
            ? this.imagePath
            : imagePath as String?,
        items: items ?? this.items,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'amount': amount,
        'note': note,
        'dateTime': dateTime.toIso8601String(),
        'categoryId': categoryId,
        'paymentMode': paymentMode.name,
        if (budgetLimit != null) 'budgetLimit': budgetLimit,
        if (isPinned) 'isPinned': true,
        if (isArchived) 'isArchived': true,
        'imagePath': imagePath,
        'items': items.map((e) => e.toJson()).toList(),
      };

  factory MainTransaction.fromJson(Map<String, dynamic> j) => MainTransaction(
        id: j['id'] as String? ?? newId(),
        title: j['title'] as String? ?? '',
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        note: j['note'] as String? ?? '',
        dateTime:
            DateTime.tryParse(j['dateTime'] as String? ?? '') ?? DateTime.now(),
        categoryId: categoryById(j['categoryId'] as String?).id,
        paymentMode: paymentModeFromName(j['paymentMode'] as String?),
        budgetLimit: (j['budgetLimit'] as num?)?.toDouble(),
        isPinned: j['isPinned'] as bool? ?? false,
        isArchived: j['isArchived'] as bool? ?? false,
        imagePath: j['imagePath'] as String?,
        items: ((j['items'] as List?) ?? const [])
            .map((e) => SubTransaction.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
}

/// Represents a transaction or monthly category budget at >= 80% usage.
class BudgetAlert {
  const BudgetAlert({
    required this.title,
    required this.subtitle,
    required this.spent,
    required this.limit,
    required this.accentColor,
    this.mainId,
    this.categoryId,
  });

  final String title;
  final String subtitle;
  final double spent;
  final double limit;
  final Color accentColor;
  final String? mainId;
  final String? categoryId;

  double get ratio => limit > 0 ? spent / limit : 0;
  bool get isExceeded => ratio >= 1.0;
}

// ---------------------------------------------------------------------------
// Tree helpers
// ---------------------------------------------------------------------------

/// Every entry in [list] at any depth (pre-order).
Iterable<SubTransaction> walkEntries(List<SubTransaction> list) sync* {
  for (final e in list) {
    yield e;
    yield* walkEntries(e.children);
  }
}

/// Every entry together with its ancestor chain (excluding itself), pre-order.
Iterable<(SubTransaction, List<SubTransaction>)> walkWithAncestors(
  List<SubTransaction> list, [
  List<SubTransaction> ancestors = const [],
]) sync* {
  for (final e in list) {
    yield (e, ancestors);
    yield* walkWithAncestors(e.children, [...ancestors, e]);
  }
}

/// Leaf entries (no children) with their ancestor chain.
Iterable<(SubTransaction, List<SubTransaction>)> walkLeaves(
  List<SubTransaction> list,
) =>
    walkWithAncestors(list).where((r) => !r.$1.hasChildren);

/// Resolves a chain of entry ids from [roots] downwards.
/// Returns null if any id in [ids] is missing.
List<SubTransaction>? resolveChain(List<SubTransaction> roots, List<String> ids) {
  final chain = <SubTransaction>[];
  var level = roots;
  for (final id in ids) {
    SubTransaction? found;
    for (final e in level) {
      if (e.id == id) {
        found = e;
        break;
      }
    }
    if (found == null) return null;
    chain.add(found);
    level = found.children;
  }
  return chain;
}

/// Finds an entry by id at any depth.
SubTransaction? findEntry(List<SubTransaction> list, String id) {
  for (final e in walkEntries(list)) {
    if (e.id == id) return e;
  }
  return null;
}

/// Returns a new tree where the entry with [id] is replaced by [update(entry)].
List<SubTransaction> replaceEntry(
  List<SubTransaction> list,
  String id,
  SubTransaction Function(SubTransaction) update,
) =>
    [
      for (final e in list)
        if (e.id == id)
          update(e)
        else if (e.hasChildren)
          e.copyWith(children: replaceEntry(e.children, id, update))
        else
          e,
    ];

/// Returns a new tree with [child] appended under [parentId]
/// (or at the root when [parentId] is null).
///
/// When adding the very first child under a leaf entry that has `amount > 0`,
/// the parent's existing details (same title, amount, note, date, category,
/// payment mode, and photo) automatically move inside as the first child so
/// nothing is lost when splitting further at any depth.
List<SubTransaction> addEntry(
  List<SubTransaction> list,
  String? parentId,
  SubTransaction child,
) {
  if (parentId == null) return [...list, child];
  return replaceEntry(list, parentId, (p) {
    if (!p.hasChildren && p.amount > 0) {
      final carried = SubTransaction(
        id: newId(),
        title: p.title,
        amount: p.amount,
        note: p.note,
        dateTime: p.dateTime,
        type: p.type,
        categoryId: p.categoryId,
        paymentMode: p.paymentMode,
        imagePath: p.imagePath,
      );
      return p.copyWith(
        amount: 0,
        imagePath: null,
        children: [carried, child],
      );
    }
    return p.copyWith(children: [...p.children, child]);
  });
}

/// Returns a new tree without the entry [id] (and its whole subtree).
/// [onRemoved] receives the removed entry.
List<SubTransaction> removeEntry(
  List<SubTransaction> list,
  String id,
  void Function(SubTransaction removed) onRemoved,
) {
  final result = <SubTransaction>[];
  for (final e in list) {
    if (e.id == id) {
      onRemoved(e);
      continue;
    }
    result.add(
      e.hasChildren
          ? e.copyWith(children: removeEntry(e.children, id, onRemoved))
          : e,
    );
  }
  return result;
}

// ---------------------------------------------------------------------------
// Quick Templates & Recurring Rules
// ---------------------------------------------------------------------------

/// Reusable entry preset for 1-tap adding.
class EntryTemplate {
  final String id;
  final String title;
  final double amount;
  final String note;
  final EntryType type;
  final String categoryId;
  final PaymentMode paymentMode;

  const EntryTemplate({
    required this.id,
    required this.title,
    required this.amount,
    this.note = '',
    this.type = EntryType.debit,
    this.categoryId = 'general',
    this.paymentMode = PaymentMode.upi,
  });

  TxCategory get category => categoryById(categoryId);
  bool get isCredit => type == EntryType.credit;

  SubTransaction toSubTransaction({DateTime? dateTime}) => SubTransaction(
        id: newId(),
        title: title,
        amount: amount,
        note: note,
        dateTime: dateTime ?? DateTime.now(),
        type: type,
        categoryId: categoryId,
        paymentMode: paymentMode,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'amount': amount,
        'note': note,
        'type': type.name,
        'categoryId': categoryId,
        'paymentMode': paymentMode.name,
      };

  factory EntryTemplate.fromJson(Map<String, dynamic> j) => EntryTemplate(
        id: j['id'] as String? ?? newId(),
        title: j['title'] as String? ?? '',
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        note: j['note'] as String? ?? '',
        type: j['type'] == 'credit' ? EntryType.credit : EntryType.debit,
        categoryId: categoryById(j['categoryId'] as String?).id,
        paymentMode: paymentModeFromName(j['paymentMode'] as String?),
      );
}

enum RepeatFrequency {
  daily('Daily'),
  weekly('Weekly'),
  monthly('Monthly'),
  yearly('Yearly');

  const RepeatFrequency(this.label);
  final String label;
}

RepeatFrequency repeatFrequencyFromName(String? name) {
  for (final f in RepeatFrequency.values) {
    if (f.name == name) return f;
  }
  return RepeatFrequency.monthly;
}

/// Recurring / auto-repeat entry rule attached to a transaction or nested node.
class RecurringRule {
  final String id;
  final String title;
  final double amount;
  final String note;
  final EntryType type;
  final String categoryId;
  final PaymentMode paymentMode;
  final String targetMainId;
  final List<String> targetParentPath;
  final String targetLabel;
  final RepeatFrequency frequency;
  final DateTime nextDueDate;
  final bool autoAdd;
  final bool enabled;
  final DateTime? lastRunAt;

  const RecurringRule({
    required this.id,
    required this.title,
    required this.amount,
    this.note = '',
    this.type = EntryType.debit,
    this.categoryId = 'general',
    this.paymentMode = PaymentMode.upi,
    required this.targetMainId,
    this.targetParentPath = const [],
    required this.targetLabel,
    this.frequency = RepeatFrequency.monthly,
    required this.nextDueDate,
    this.autoAdd = true,
    this.enabled = true,
    this.lastRunAt,
  });

  TxCategory get category => categoryById(categoryId);
  bool get isCredit => type == EntryType.credit;

  bool isDueOn(DateTime now) {
    if (!enabled) return false;
    final endOfToday = DateTime(now.year, now.month, now.day, 23, 59, 59);
    return !nextDueDate.isAfter(endOfToday);
  }

  /// Advances [from] by one [frequency] cycle, clamping month-end days.
  DateTime computeNextDate(DateTime from) {
    switch (frequency) {
      case RepeatFrequency.daily:
        return DateTime(from.year, from.month, from.day + 1, from.hour, from.minute);
      case RepeatFrequency.weekly:
        return DateTime(from.year, from.month, from.day + 7, from.hour, from.minute);
      case RepeatFrequency.monthly:
        final nextMonth = DateTime(from.year, from.month + 1, 1);
        final lastDay = DateTime(nextMonth.year, nextMonth.month + 1, 0).day;
        final clampedDay = from.day > lastDay ? lastDay : from.day;
        return DateTime(
          nextMonth.year,
          nextMonth.month,
          clampedDay,
          from.hour,
          from.minute,
        );
      case RepeatFrequency.yearly:
        final lastDay = DateTime(from.year + 1, from.month + 1, 0).day;
        final clampedDay = from.day > lastDay ? lastDay : from.day;
        return DateTime(from.year + 1, from.month, clampedDay, from.hour, from.minute);
    }
  }

  RecurringRule copyWith({
    String? title,
    double? amount,
    String? note,
    EntryType? type,
    String? categoryId,
    PaymentMode? paymentMode,
    String? targetMainId,
    List<String>? targetParentPath,
    String? targetLabel,
    RepeatFrequency? frequency,
    DateTime? nextDueDate,
    bool? autoAdd,
    bool? enabled,
    Object? lastRunAt = _noChange,
  }) =>
      RecurringRule(
        id: id,
        title: title ?? this.title,
        amount: amount ?? this.amount,
        note: note ?? this.note,
        type: type ?? this.type,
        categoryId: categoryId ?? this.categoryId,
        paymentMode: paymentMode ?? this.paymentMode,
        targetMainId: targetMainId ?? this.targetMainId,
        targetParentPath: targetParentPath ?? this.targetParentPath,
        targetLabel: targetLabel ?? this.targetLabel,
        frequency: frequency ?? this.frequency,
        nextDueDate: nextDueDate ?? this.nextDueDate,
        autoAdd: autoAdd ?? this.autoAdd,
        enabled: enabled ?? this.enabled,
        lastRunAt: identical(lastRunAt, _noChange)
            ? this.lastRunAt
            : lastRunAt as DateTime?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'amount': amount,
        'note': note,
        'type': type.name,
        'categoryId': categoryId,
        'paymentMode': paymentMode.name,
        'targetMainId': targetMainId,
        'targetParentPath': targetParentPath,
        'targetLabel': targetLabel,
        'frequency': frequency.name,
        'nextDueDate': nextDueDate.toIso8601String(),
        'autoAdd': autoAdd,
        'enabled': enabled,
        if (lastRunAt != null) 'lastRunAt': lastRunAt!.toIso8601String(),
      };

  factory RecurringRule.fromJson(Map<String, dynamic> j) => RecurringRule(
        id: j['id'] as String? ?? newId(),
        title: j['title'] as String? ?? '',
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        note: j['note'] as String? ?? '',
        type: j['type'] == 'credit' ? EntryType.credit : EntryType.debit,
        categoryId: categoryById(j['categoryId'] as String?).id,
        paymentMode: paymentModeFromName(j['paymentMode'] as String?),
        targetMainId: j['targetMainId'] as String? ?? '',
        targetParentPath: ((j['targetParentPath'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
        targetLabel: j['targetLabel'] as String? ?? '',
        frequency: repeatFrequencyFromName(j['frequency'] as String?),
        nextDueDate:
            DateTime.tryParse(j['nextDueDate'] as String? ?? '') ?? DateTime.now(),
        autoAdd: j['autoAdd'] as bool? ?? true,
        enabled: j['enabled'] as bool? ?? true,
        lastRunAt: DateTime.tryParse(j['lastRunAt'] as String? ?? ''),
      );
}
