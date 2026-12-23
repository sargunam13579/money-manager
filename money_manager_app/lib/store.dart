import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'models.dart';

/// Holds all transactions in memory and persists them as a JSON file
/// in the app's private documents directory. Images are copied into
/// an `images/` folder next to it.
class TransactionStore extends ChangeNotifier {
  TransactionStore({Future<Directory> Function()? baseDir, this.inMemory = false})
      : _baseDir = baseDir ?? getApplicationDocumentsDirectory;

  final Future<Directory> Function() _baseDir;

  /// When true, nothing is read from or written to disk (used in widget tests).
  final bool inMemory;
  List<MainTransaction> _items = [];

  /// Newest first.
  List<MainTransaction> get items {
    final list = [..._items]..sort((a, b) => b.dateTime.compareTo(a.dateTime));
    return List.unmodifiable(list);
  }

  double get totalBalance => _items.fold(0.0, (s, t) => s + t.balance);
  double get totalCredit => _items.fold(0.0, (s, t) => s + t.credit);
  double get totalDebit => _items.fold(0.0, (s, t) => s + t.debit);

  MainTransaction? byId(String id) {
    for (final t in _items) {
      if (t.id == id) return t;
    }
    return null;
  }

  Future<File> _dataFile() async =>
      File(p.join((await _baseDir()).path, 'transactions.json'));

  Future<Directory> _imagesDir() async {
    final dir = Directory(p.join((await _baseDir()).path, 'images'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<void> load() async {
    if (inMemory) return notifyListeners();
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
    notifyListeners();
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
    if (path == null) return;
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (e) {
      debugPrint('Failed to delete image: $e');
    }
  }

  // ---- Main transactions ----

  Future<void> addMain(MainTransaction t) => _commit(() => _items.add(t));

  /// Updates title/amount/note/date; keeps existing entries.
  Future<void> updateMain(MainTransaction t) => _commit(() {
        final i = _items.indexWhere((e) => e.id == t.id);
        if (i != -1) _items[i] = t.copyWith(items: _items[i].items);
      });

  Future<void> deleteMain(String id) async {
    final t = byId(id);
    if (t == null) return;
    await _commit(() => _items.removeWhere((e) => e.id == id));
    for (final s in t.items) {
      await _deleteImage(s.imagePath);
    }
  }

  // ---- Sub transactions ----

  Future<void> addSub(String mainId, SubTransaction s) => _commit(() {
        final i = _items.indexWhere((e) => e.id == mainId);
        if (i != -1) {
          _items[i] = _items[i].copyWith(items: [..._items[i].items, s]);
        }
      });

  Future<void> updateSub(String mainId, SubTransaction s) async {
    String? oldImage;
    await _commit(() {
      final i = _items.indexWhere((e) => e.id == mainId);
      if (i == -1) return;
      final subs = [..._items[i].items];
      final j = subs.indexWhere((e) => e.id == s.id);
      if (j == -1) return;
      oldImage = subs[j].imagePath;
      subs[j] = s;
      _items[i] = _items[i].copyWith(items: subs);
    });
    if (oldImage != null && oldImage != s.imagePath) await _deleteImage(oldImage);
  }

  Future<void> deleteSub(String mainId, String subId) async {
    String? image;
    await _commit(() {
      final i = _items.indexWhere((e) => e.id == mainId);
      if (i == -1) return;
      final subs = [..._items[i].items];
      final j = subs.indexWhere((e) => e.id == subId);
      if (j == -1) return;
      image = subs.removeAt(j).imagePath;
      _items[i] = _items[i].copyWith(items: subs);
    });
    await _deleteImage(image);
  }
}
