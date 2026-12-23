import 'dart:math';

final _random = Random();

String newId() =>
    '${DateTime.now().microsecondsSinceEpoch}${_random.nextInt(1 << 20)}';

enum EntryType { credit, debit }

/// A credit/debit entry inside a main transaction.
class SubTransaction {
  final String id;
  final String title;
  final double amount;
  final String note;
  final DateTime dateTime;
  final EntryType type;

  /// Absolute path of the attached image (stored in app documents), if any.
  final String? imagePath;

  const SubTransaction({
    required this.id,
    required this.title,
    required this.amount,
    this.note = '',
    required this.dateTime,
    required this.type,
    this.imagePath,
  });

  bool get isCredit => type == EntryType.credit;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'amount': amount,
        'note': note,
        'dateTime': dateTime.toIso8601String(),
        'type': type.name,
        'imagePath': imagePath,
      };

  factory SubTransaction.fromJson(Map<String, dynamic> j) => SubTransaction(
        id: j['id'] as String? ?? newId(),
        title: j['title'] as String? ?? '',
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        note: j['note'] as String? ?? '',
        dateTime:
            DateTime.tryParse(j['dateTime'] as String? ?? '') ?? DateTime.now(),
        type: j['type'] == 'credit' ? EntryType.credit : EntryType.debit,
        imagePath: j['imagePath'] as String?,
      );
}

/// A top-level transaction (e.g. "Trip") holding credit/debit entries.
class MainTransaction {
  final String id;
  final String title;
  final double amount;
  final String note;
  final DateTime dateTime;
  final List<SubTransaction> items;

  const MainTransaction({
    required this.id,
    required this.title,
    required this.amount,
    this.note = '',
    required this.dateTime,
    this.items = const [],
  });

  double get credit => items
      .where((e) => e.type == EntryType.credit)
      .fold(0.0, (sum, e) => sum + e.amount);

  double get debit => items
      .where((e) => e.type == EntryType.debit)
      .fold(0.0, (sum, e) => sum + e.amount);

  double get balance => amount + credit - debit;

  MainTransaction copyWith({
    String? title,
    double? amount,
    String? note,
    DateTime? dateTime,
    List<SubTransaction>? items,
  }) =>
      MainTransaction(
        id: id,
        title: title ?? this.title,
        amount: amount ?? this.amount,
        note: note ?? this.note,
        dateTime: dateTime ?? this.dateTime,
        items: items ?? this.items,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'amount': amount,
        'note': note,
        'dateTime': dateTime.toIso8601String(),
        'items': items.map((e) => e.toJson()).toList(),
      };

  factory MainTransaction.fromJson(Map<String, dynamic> j) => MainTransaction(
        id: j['id'] as String? ?? newId(),
        title: j['title'] as String? ?? '',
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        note: j['note'] as String? ?? '',
        dateTime:
            DateTime.tryParse(j['dateTime'] as String? ?? '') ?? DateTime.now(),
        items: ((j['items'] as List?) ?? const [])
            .map((e) => SubTransaction.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
}
