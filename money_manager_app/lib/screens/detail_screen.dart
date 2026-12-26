import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../common.dart';
import '../models.dart';
import '../services/export_service.dart';
import '../store.dart';
import '../widgets/search_filter_bar.dart';
import '../widgets/styled_more_menu.dart';
import 'forms.dart';

/// Navigates directly to [highlightEntryId] inside [targetParentPath] while
/// pushing any missing ancestor [DetailScreen] routes with zero transition
/// duration so breadcrumb jumps and the system Back button always work.
void openEntryInTree(
  BuildContext context,
  TransactionStore store,
  String mainId,
  List<String> targetParentPath,
  String highlightEntryId, {
  required int currentLevel,
}) {
  final nav = Navigator.of(context);
  for (var i = currentLevel; i < targetParentPath.length; i++) {
    final stepPath = targetParentPath.sublist(0, i);
    nav.push(
      PageRouteBuilder<void>(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, _, _) => DetailScreen(
          store: store,
          mainId: mainId,
          path: stepPath,
        ),
      ),
    );
  }
  nav.push(
    MaterialPageRoute<void>(
      builder: (_) => DetailScreen(
        store: store,
        mainId: mainId,
        path: targetParentPath,
        highlightEntryId: highlightEntryId,
      ),
    ),
  );
}

Future<void> _runWithBudgetAlertCheck(
  BuildContext context,
  TransactionStore store,
  String mainId,
  Future<void> Function() action,
) async {
  final now = DateTime.now();
  final prevTx = store.byId(mainId);
  final prevTxRatio = prevTx?.budgetRatio ?? 0.0;
  final prevCatDebits = store.monthlyCategoryDebits(now);
  final prevCatRatios = <String, double>{
    for (final e in store.categoryBudgets.entries)
      e.key: e.value > 0 ? (prevCatDebits[e.key] ?? 0) / e.value : 0.0,
  };

  await runSafely(context, action);
  if (!context.mounted) return;

  final nextTx = store.byId(mainId);
  void showAlertSnack(String message, Color color) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), backgroundColor: color));
  }

  if (nextTx != null && nextTx.hasBudget) {
    final nextRatio = nextTx.budgetRatio;
    if (prevTxRatio < 1.0 && nextRatio >= 1.0) {
      showAlertSnack(
        'Budget exceeded: ${nextTx.title} (${money(nextTx.debit)} / ${money(nextTx.budgetLimit!)})',
        debitRed,
      );
      return;
    }
    if (prevTxRatio < 0.8 && nextRatio >= 0.8) {
      showAlertSnack(
        'Budget warning: ${nextTx.title} reached ${(nextRatio * 100).round()}% of ${money(nextTx.budgetLimit!)}',
        budgetWarnAmber,
      );
      return;
    }
  }

  if (store.categoryBudgets.isNotEmpty) {
    final nextCatDebits = store.monthlyCategoryDebits(now);
    for (final e in store.categoryBudgets.entries) {
      if (e.value <= 0) continue;
      final prevRatio = prevCatRatios[e.key] ?? 0.0;
      final spent = nextCatDebits[e.key] ?? 0;
      final nextRatio = spent / e.value;
      final cat = categoryById(e.key);
      if (prevRatio < 1.0 && nextRatio >= 1.0) {
        showAlertSnack(
          'Monthly ${cat.label} budget exceeded (${money(spent)} / ${money(e.value)})',
          debitRed,
        );
        return;
      }
      if (prevRatio < 0.8 && nextRatio >= 0.8) {
        showAlertSnack(
          'Monthly ${cat.label} budget reached ${(nextRatio * 100).round()}%',
          budgetWarnAmber,
        );
        return;
      }
    }
  }
}

/// Shows one level of the tree: either the main transaction's entries
/// ([path] empty) or the entries nested inside the entry at [path].
class DetailScreen extends StatefulWidget {
  const DetailScreen({
    super.key,
    required this.store,
    required this.mainId,
    this.path = const [],
    this.highlightEntryId,
  });

  final TransactionStore store;
  final String mainId;

  /// Entry ids from the main transaction down to the current entry.
  final List<String> path;

  /// Optional entry id to auto-scroll to and highlight on open.
  final String? highlightEntryId;

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  final _searchCtrl = TextEditingController();
  final _closeMenuSignal = ValueNotifier<int>(0);
  final Map<String, GlobalKey> _entryKeys = {};
  String _query = '';
  Set<String> _typeFilters = {};
  Set<String> _modeFilters = {};
  Set<String> _categoryFilters = {};
  String? _highlightedId;
  Timer? _highlightTimer;

  int get _activeFilterCount =>
      _typeFilters.length + _modeFilters.length + _categoryFilters.length;

  Future<void> _openFilters() async {
    final result = await showFilterDropdownSheet(
      context,
      groups: [
        FilterGroup(
          key: 'type',
          title: 'Type (multi-select)',
          selectedIds: _typeFilters,
          options: const [
            FilterOption(
              id: 'credit',
              label: 'Credit',
              icon: Icons.arrow_downward_rounded,
              color: creditGreen,
            ),
            FilterOption(
              id: 'debit',
              label: 'Debit',
              icon: Icons.arrow_upward_rounded,
              color: debitRed,
            ),
          ],
        ),
        FilterGroup(
          key: 'mode',
          title: 'Payment Mode (multi-select)',
          selectedIds: _modeFilters,
          options: [
            for (final m in PaymentMode.values)
              FilterOption(id: m.name, label: m.label, icon: m.icon),
          ],
        ),
        FilterGroup(
          key: 'category',
          title: 'Categories (multi-select)',
          selectedIds: _categoryFilters,
          options: [
            for (final c in allCategories)
              FilterOption(
                id: c.id,
                label: c.label,
                icon: c.icon,
                color: c.color,
              ),
          ],
        ),
      ],
    );
    if (result == null || !mounted) return;
    setState(() {
      _typeFilters = result['type'] ?? {};
      _modeFilters = result['mode'] ?? {};
      _categoryFilters = result['category'] ?? {};
    });
  }

  TransactionStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    final id = widget.highlightEntryId;
    if (id != null) {
      _focusEntry(id);
    }
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _closeMenuSignal.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _focusEntry(String id) {
    _highlightTimer?.cancel();
    _highlightedId = id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _entryKeys[id]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 350),
          alignment: 0.35,
          curve: Curves.easeOutCubic,
        );
      }
    });
    _highlightTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) {
        setState(() => _highlightedId = null);
      }
    });
  }

  Future<void> _addEntry(
    SubTransaction? parent,
    TreeNodeLocation currentLocation,
  ) async {
    final result = await Navigator.push<SubTransaction>(
      context,
      MaterialPageRoute(
        builder: (_) => SubTransactionForm(
          store: store,
          currentLocation: currentLocation,
        ),
      ),
    );
    if (result != null && mounted) {
      await _runWithBudgetAlertCheck(
        context,
        store,
        widget.mainId,
        () => store.addSub(widget.mainId, result, parentId: parent?.id),
      );
    }
  }

  Future<void> _editCurrent(MainTransaction tx, SubTransaction? node) async {
    if (node == null) {
      final result = await Navigator.push<MainTransaction>(
        context,
        MaterialPageRoute(
          builder: (_) => MainTransactionForm(store: store, initial: tx),
        ),
      );
      if (result != null && mounted) {
        await runSafely(context, () => store.updateMain(result));
      }
    } else {
      final result = await Navigator.push<SubTransaction>(
        context,
        MaterialPageRoute(
          builder: (_) => SubTransactionForm(store: store, initial: node),
        ),
      );
      if (result != null && mounted) {
        await _runWithBudgetAlertCheck(
          context,
          store,
          widget.mainId,
          () => store.updateSub(widget.mainId, result),
        );
      }
    }
  }

  Future<void> _export(
    MainTransaction tx,
    SubTransaction? node,
    String pathTitle,
    String format,
  ) async {
    await runSafely(context, () async {
      // At a nested level, export that entry's subtree.
      final target = node == null
          ? tx
          : MainTransaction(
              id: node.id,
              title: pathTitle,
              amount: 0,
              note: node.note,
              dateTime: node.dateTime,
              categoryId: node.categoryId,
              items: node.children,
            );
      final safeTitle =
          (node?.title ?? tx.title).replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      if (format == 'pdf') {
        final bytes = await buildPdfBytes([target], reportTitle: pathTitle);
        await shareBytesAsFile(
          fileName: 'statement_$safeTitle.pdf',
          bytes: bytes,
          subject: '$pathTitle — PDF Statement',
        );
      } else {
        await shareBytesAsFile(
          fileName: 'statement_$safeTitle.csv',
          bytes: utf8.encode(buildCsv([target])),
          subject: '$pathTitle — CSV Export',
        );
      }
    });
  }

  bool _entryTextMatches(SubTransaction e, String q) =>
      e.title.toLowerCase().contains(q) ||
      e.note.toLowerCase().contains(q) ||
      e.category.label.toLowerCase().contains(q) ||
      e.paymentMode.label.toLowerCase().contains(q);

  bool _entryMatchesFilters(SubTransaction e) {
    if (_typeFilters.isNotEmpty && !_typeFilters.contains(e.type.name)) {
      return false;
    }
    if (_modeFilters.isNotEmpty && !_modeFilters.contains(e.paymentMode.name)) {
      return false;
    }
    if (_categoryFilters.isNotEmpty &&
        !_categoryFilters.contains(e.categoryId)) {
      return false;
    }
    return true;
  }

  bool _matchesSubtree(SubTransaction e, String q) {
    for (final n in walkEntries([e])) {
      if (_entryTextMatches(n, q)) return true;
    }
    return false;
  }

  List<SubTransaction> _applyFilters(List<SubTransaction> raw) {
    final q = _query.trim().toLowerCase();
    final filtered = raw.where((e) {
      if (!_entryMatchesFilters(e)) return false;
      return q.isEmpty || _matchesSubtree(e, q);
    }).toList();
    filtered.sort((a, b) => b.dateTime.compareTo(a.dateTime));
    return filtered;
  }

  List<TreeSearchHit> _findDeepHits(
    List<SubTransaction> children,
    List<String> currentCrumbs,
  ) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final hits = <TreeSearchHit>[];
    for (final (e, ancestors) in walkWithAncestors(children)) {
      if (ancestors.isEmpty) continue;
      if (!_entryMatchesFilters(e)) continue;
      if (!_entryTextMatches(e, q)) continue;
      hits.add(
        TreeSearchHit(
          mainId: widget.mainId,
          parentPath: [...widget.path, ...ancestors.map((a) => a.id)],
          crumbTitles: [...currentCrumbs, ...ancestors.map((a) => a.title)],
          entry: e,
        ),
      );
    }
    return hits;
  }

  /// Pops back to breadcrumb level [level] (0 = Home, 1 = main transaction,
  /// 2.. = nested entries).
  void _popToLevel(int level) {
    final currentLevel = widget.path.length + 1;
    final pops = currentLevel - level;
    if (pops <= 0) return;
    var count = 0;
    Navigator.of(context).popUntil((_) => count++ >= pops);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final tx = store.byId(widget.mainId);
        final chain = store.entryChain(widget.mainId, widget.path);
        if (tx == null || chain == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('Transaction not found')),
          );
        }
        final node = chain.isEmpty ? null : chain.last;
        final children = node?.children ?? tx.items;
        final crumbs = [tx.title, ...chain.map((e) => e.title)];
        final pathTitle = crumbs.join(' › ');
        final currentLocation = TreeNodeLocation(
          mainId: widget.mainId,
          parentPath: widget.path,
          label: pathTitle,
        );
        final entries = _applyFilters(children);
        final deepHits = _findDeepHits(children, crumbs);
        final hasFilter = _query.isNotEmpty || _activeFilterCount > 0;

        return Scaffold(
          appBar: AppBar(
            title: Text(node?.title ?? tx.title, overflow: TextOverflow.ellipsis),
            actions: [
              IconButton(
                tooltip: 'Transfer',
                icon: const Icon(Icons.swap_horiz_rounded),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => TransferForm(
                      store: store,
                      initialFrom: currentLocation,
                    ),
                  ),
                ),
              ),
              StyledMoreMenu<String>(
                tooltip: 'Export',
                icon: Icons.ios_share_rounded,
                plainIcon: true,
                closeSignal: _closeMenuSignal,
                items: const [
                  MoreMenuItem(
                    value: 'pdf',
                    icon: Icons.picture_as_pdf_outlined,
                    color: debitRed,
                    label: 'Export PDF',
                  ),
                  MoreMenuItem(
                    value: 'csv',
                    icon: Icons.table_chart_outlined,
                    color: creditGreen,
                    label: 'Export CSV',
                  ),
                ],
                onSelected: (f) => _export(tx, node, pathTitle, f),
              ),
              IconButton(
                tooltip: 'Edit',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _editCurrent(tx, node),
              ),
            ],
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: _Breadcrumbs(crumbs: crumbs, onTap: _popToLevel),
              ),
              Expanded(
                child: NotificationListener<ScrollStartNotification>(
                  onNotification: (_) {
                    _closeMenuSignal.value++;
                    return false;
                  },
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 100),
                    child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                if (node == null)
                  _MainHeaderCard(tx: tx)
                else
                  _EntryHeaderCard(entry: node),
                const SizedBox(height: 12),
                if (children.isNotEmpty) ...[
                  SearchFilterBar(
                    controller: _searchCtrl,
                    query: _query,
                    hintText: 'Search entries...',
                    onQueryChanged: (v) => setState(() => _query = v),
                    onClearQuery: () {
                      _searchCtrl.clear();
                      setState(() => _query = '');
                    },
                    activeFilterCount: _activeFilterCount,
                    onFilterTap: _openFilters,
                  ),
                  const SizedBox(height: 10),
                ],
                if (deepHits.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 2, 4, 6),
                    child: Text(
                      'Found Inside (${deepHits.length})',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                  for (final hit in deepHits)
                    SearchHitTile(
                      hit: hit,
                      query: _query,
                      onTap: () => openEntryInTree(
                        context,
                        store,
                        hit.mainId,
                        hit.parentPath,
                        hit.entry.id,
                        currentLevel: widget.path.length + 1,
                      ),
                    ),
                  if (entries.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
                      child: Text(
                        'In This Level',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
                if (store.templates.isNotEmpty) ...[
                  _QuickTemplatesBar(
                    templates: store.templates,
                    onApply: (t) async {
                      await _runWithBudgetAlertCheck(
                        context,
                        store,
                        widget.mainId,
                        () => store.addSub(
                          widget.mainId,
                          t.toSubTransaction(),
                          parentId: node?.id,
                        ),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Added ${t.title} (${money(t.amount)})'),
                            backgroundColor: creditGreen,
                          ),
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                ],
                if (children.isEmpty)
                  EmptyState(
                    icon: Icons.account_tree_outlined,
                    title: 'No entries yet',
                    subtitle: node == null
                        ? 'Tap + to add a credit or debit'
                        : node.amount > 0
                            ? 'Tap + to add an entry inside "${node.title}".\nExisting ${money(node.amount)} will automatically move inside.'
                            : 'Tap + to add entries inside "${node.title}".\nIts total will be calculated automatically.',
                  )
                else if (entries.isEmpty && deepHits.isEmpty && hasFilter)
                  const EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'No matching entries',
                    subtitle: 'Try clearing your search or filters',
                  )
                else
                  for (final e in entries)
                    KeyedSubtree(
                      key: _entryKeys.putIfAbsent(e.id, GlobalKey.new),
                      child: _EntryCard(
                        store: store,
                        mainId: widget.mainId,
                        path: widget.path,
                        parentLabel: pathTitle,
                        entry: e,
                        highlighted: _highlightedId == e.id,
                        highlightQuery: _query,
                        closeMenuSignal: _closeMenuSignal,
                      ),
                    ),
                    ],
                  ),
                  ),
                ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            tooltip: 'Add entry',
            onPressed: () => _addEntry(node, currentLocation),
            child: const Icon(Icons.add, size: 30),
          ),
        );
      },
    );
  }
}

class _Breadcrumbs extends StatelessWidget {
  const _Breadcrumbs({required this.crumbs, required this.onTap});

  /// Titles from the main transaction down to the current level.
  final List<String> crumbs;

  /// Called with the level to go back to (0 = Home).
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = <Widget>[
      _Crumb(
        icon: Icons.home_rounded,
        label: 'Home',
        onTap: () => onTap(0),
      ),
    ];
    for (var i = 0; i < crumbs.length; i++) {
      final isLast = i == crumbs.length - 1;
      items.add(
        Icon(Icons.chevron_right_rounded, size: 18, color: scheme.onSurfaceVariant),
      );
      items.add(
        _Crumb(
          label: crumbs[i],
          current: isLast,
          onTap: isLast ? null : () => onTap(i + 1),
        ),
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      reverse: true,
      child: Row(children: items),
    );
  }
}

class _Crumb extends StatelessWidget {
  const _Crumb({
    required this.label,
    this.icon,
    this.onTap,
    this.current = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = current ? scheme.onSurface : scheme.primary;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 3),
            ],
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 140),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: color,
                  fontWeight: current ? FontWeight.bold : FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MainHeaderCard extends StatelessWidget {
  const _MainHeaderCard({required this.tx});

  final MainTransaction tx;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cat = tx.category;
    final image = tx.imagePath;
    final hasImage = image != null && File(image).existsSync();
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (hasImage)
                  GestureDetector(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ImageViewer(path: image, title: tx.title),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.file(
                        File(image),
                        width: 46,
                        height: 46,
                        fit: BoxFit.cover,
                        cacheWidth: 140,
                      ),
                    ),
                  )
                else
                  CategoryBadge(category: cat, size: 46),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cat.label,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: cat.color,
                        ),
                      ),
                      Text(
                        dateTimeText(tx.dateTime),
                        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                      ),
                      if (tx.note.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          tx.note,
                          style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            Row(
              children: [
                Expanded(child: StatTile(label: 'Amount', value: money(tx.amount))),
                Expanded(
                  child: StatTile(
                    label: 'Balance',
                    value: money(tx.balance),
                    color: balanceColor(tx.balance),
                    valueSize: 18,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: StatTile(label: 'Credit', value: money(tx.credit), color: creditGreen),
                ),
                Expanded(
                  child: StatTile(label: 'Debit', value: money(tx.debit), color: debitRed),
                ),
              ],
            ),
            if (tx.hasBudget) ...[
              const Divider(height: 24),
              BudgetProgressSection(
                spent: tx.debit,
                limit: tx.budgetLimit!,
                title: 'Target / Budget Limit',
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EntryHeaderCard extends StatelessWidget {
  const _EntryHeaderCard({required this.entry});

  final SubTransaction entry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = entry.isCredit ? creditGreen : debitRed;
    final image = entry.imagePath;
    final hasImage = image != null && File(image).existsSync();

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (hasImage)
                  GestureDetector(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ImageViewer(path: image, title: entry.title),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.file(
                        File(image),
                        width: 46,
                        height: 46,
                        fit: BoxFit.cover,
                        cacheWidth: 140,
                      ),
                    ),
                  )
                else
                  CategoryBadge(category: entry.category, size: 46),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          _Pill(
                            label: entry.isCredit ? 'Credit' : 'Debit',
                            color: color,
                          ),
                          _Pill(label: entry.category.label, color: entry.category.color),
                          _Pill(label: entry.paymentMode.label, color: scheme.onSurfaceVariant),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        dateTimeText(entry.dateTime),
                        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                      ),
                      if (entry.note.isNotEmpty)
                        Text(
                          entry.note,
                          style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            Row(
              children: [
                Expanded(
                  child: StatTile(
                    label: entry.hasChildren ? 'Total (auto)' : 'Amount',
                    value: money(entry.effectiveAmount),
                    color: color,
                    valueSize: 18,
                  ),
                ),
                Expanded(
                  child: StatTile(
                    label: 'Nested entries',
                    value: '${entry.descendantCount}',
                  ),
                ),
              ],
            ),
            if (entry.hasChildren) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: StatTile(
                      label: 'Credit inside',
                      value: money(entry.childCredit),
                      color: creditGreen,
                    ),
                  ),
                  Expanded(
                    child: StatTile(
                      label: 'Debit inside',
                      value: money(entry.childDebit),
                      color: debitRed,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({
    required this.store,
    required this.mainId,
    required this.path,
    required this.parentLabel,
    required this.entry,
    this.highlighted = false,
    this.highlightQuery = '',
    this.closeMenuSignal,
  });

  final TransactionStore store;
  final String mainId;
  final List<String> path;
  final String parentLabel;
  final SubTransaction entry;
  final bool highlighted;
  final String highlightQuery;
  final Listenable? closeMenuSignal;

  void _open(BuildContext context) => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DetailScreen(
            store: store,
            mainId: mainId,
            path: [...path, entry.id],
          ),
        ),
      );

  void _jumpToPeer(BuildContext context) {
    final tid = entry.transferId;
    if (tid == null) return;
    final peer = store.findTransferPeer(tid, entry.id);
    if (peer == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Linked transfer entry not found.')),
      );
      return;
    }
    final nav = Navigator.of(context);
    nav.popUntil((r) => r.isFirst);
    openEntryInTree(
      nav.context,
      store,
      peer.mainId,
      peer.parentPath,
      peer.entry.id,
      currentLevel: 0,
    );
  }

  Future<void> _edit(BuildContext context) async {
    final result = await Navigator.push<SubTransaction>(
      context,
      MaterialPageRoute(
        builder: (_) => SubTransactionForm(store: store, initial: entry),
      ),
    );
    if (result != null && context.mounted) {
      await _runWithBudgetAlertCheck(
        context,
        store,
        mainId,
        () => store.updateSub(mainId, result),
      );
    }
  }

  Future<void> _duplicate(BuildContext context) async {
    final result = await Navigator.push<SubTransaction>(
      context,
      MaterialPageRoute(
        builder: (_) => SubTransactionForm(
          store: store,
          currentLocation: TreeNodeLocation(
            mainId: mainId,
            parentPath: path,
            label: parentLabel,
          ),
          prefill: entry,
        ),
      ),
    );
    if (result != null && context.mounted) {
      await _runWithBudgetAlertCheck(
        context,
        store,
        mainId,
        () => store.addSub(
          mainId,
          result,
          parentId: path.isEmpty ? null : path.last,
        ),
      );
    }
  }

  Future<void> _saveAsTemplate(BuildContext context) async {
    await runSafely(
      context,
      () => store.addTemplate(
        EntryTemplate(
          id: newId(),
          title: entry.title,
          amount: entry.effectiveAmount,
          note: entry.note,
          type: entry.type,
          categoryId: entry.categoryId,
          paymentMode: entry.paymentMode,
        ),
      ),
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved "${entry.title}" as Quick Template'),
          backgroundColor: creditGreen,
        ),
      );
    }
  }

  Future<bool> _delete(BuildContext context) async {
    final parts = <String>[];
    if (entry.hasChildren) {
      parts.add('This will also delete ${entry.descendantCount} nested entries.');
    }
    if (entry.isTransfer) {
      parts.add('This will also delete the linked transfer entry.');
    }
    final extra = parts.isEmpty ? null : parts.join(' ');
    if (await confirmDelete(context, entry.title, extra: extra) && context.mounted) {
      await runSafely(context, () => store.deleteSub(mainId, entry.id));
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = entry.isCredit ? creditGreen : debitRed;
    final cat = entry.category;
    final image = entry.imagePath;
    final hasImage = image != null && File(image).existsSync();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = highlighted
        ? brandAccent
        : const Color(0xFFA78BFA).withValues(alpha: isDark ? 0.30 : 0.45);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Dismissible(
        key: ValueKey('dismiss_sub_${entry.id}'),
        background: Container(
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: brandPrimary,
            borderRadius: BorderRadius.circular(18),
          ),
          child: const Row(
            children: [
              Icon(Icons.edit_outlined, color: Colors.white),
              SizedBox(width: 8),
              Text('Edit', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
        secondaryBackground: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: debitRed,
            borderRadius: BorderRadius.circular(18),
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text('Delete', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              SizedBox(width: 8),
              Icon(Icons.delete_outline, color: Colors.white),
            ],
          ),
        ),
        confirmDismiss: (dir) async {
          if (dir == DismissDirection.startToEnd) {
            await _edit(context);
            return false;
          }
          return _delete(context);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: highlighted
                  ? [
                      brandAccent.withValues(alpha: isDark ? 0.24 : 0.15),
                      brandAccent.withValues(alpha: isDark ? 0.18 : 0.10),
                    ]
                  : (isDark
                      ? [
                          const Color(0xFFA78BFA).withValues(alpha: 0.14),
                          const Color(0xFF1A162D),
                        ]
                      : const [Color(0xFFF3E8FF), Color(0xFFFAF5FF)]),
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: borderColor,
              width: highlighted ? 2.5 : 1.2,
            ),
            boxShadow: highlighted
                ? [
                    BoxShadow(
                      color: brandAccent.withValues(alpha: isDark ? 0.35 : 0.25),
                      blurRadius: 14,
                      spreadRadius: 1,
                    ),
                  ]
                : (isDark
                    ? null
                    : [
                        BoxShadow(
                          color: const Color(0xFFA78BFA).withValues(alpha: 0.12),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ]),
          ),
          clipBehavior: Clip.antiAlias,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: () => _open(context),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Upper section: Left (Image 60x60 + Title/Note + [Category, Inside, PaymentMode]) & Right (3-dot + Credit/Debit pill)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  if (hasImage)
                                    GestureDetector(
                                      onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => ImageViewer(
                                            path: image,
                                            title: entry.title,
                                          ),
                                        ),
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(14),
                                        child: Image.file(
                                          File(image),
                                          width: 60,
                                          height: 60,
                                          fit: BoxFit.cover,
                                          cacheWidth: 180,
                                        ),
                                      ),
                                    )
                                  else
                                    CategoryBadge(category: cat, size: 60),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: HighlightedText(
                                                text: entry.title,
                                                query: highlightQuery,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 15.5,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                            if (highlighted) ...[
                                              const SizedBox(width: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 7,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: brandAccent,
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                child: const Text(
                                                  'Found',
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        if (entry.note.isNotEmpty) ...[
                                          const SizedBox(height: 3),
                                          Text(
                                            entry.note,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              // Category, Inside, Payment Mode side-by-side on one line
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color:
                                            cat.color.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(7),
                                      ),
                                      child: Text(
                                        cat.label,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: cat.color,
                                        ),
                                      ),
                                    ),
                                    if (entry.hasChildren) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: scheme.primary
                                              .withValues(alpha: 0.13),
                                          borderRadius:
                                              BorderRadius.circular(7),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.account_tree_outlined,
                                              size: 11,
                                              color: scheme.primary,
                                            ),
                                            const SizedBox(width: 3),
                                            Text(
                                              '${entry.descendantCount} inside',
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.bold,
                                                color: scheme.primary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: entry.paymentMode.color
                                            .withValues(
                                          alpha: isDark ? 0.20 : 0.12,
                                        ),
                                        borderRadius: BorderRadius.circular(7),
                                        border: Border.all(
                                          color: entry.paymentMode.color
                                              .withValues(alpha: 0.28),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            entry.paymentMode.icon,
                                            size: 11,
                                            color: entry.paymentMode.color,
                                          ),
                                          const SizedBox(width: 3),
                                          Text(
                                            entry.paymentMode.label,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                              color: entry.paymentMode.color,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            StyledMoreMenu<String>(
                              closeSignal: closeMenuSignal,
                              items: const [
                                MoreMenuItem(
                                  value: 'edit',
                                  icon: Icons.edit_outlined,
                                  color: Color(0xFF0EA5E9),
                                  label: 'Edit',
                                ),
                                MoreMenuItem(
                                  value: 'duplicate',
                                  icon: Icons.copy_all_outlined,
                                  color: brandPrimary,
                                  label: 'Duplicate',
                                ),
                                MoreMenuItem(
                                  value: 'template',
                                  icon: Icons.bookmark_add_outlined,
                                  color: Color(0xFFF59E0B),
                                  label: 'Save as Template',
                                ),
                                MoreMenuItem(
                                  value: 'delete',
                                  icon: Icons.delete_outline,
                                  color: debitRed,
                                  label: 'Delete',
                                  isDestructive: true,
                                ),
                              ],
                              onSelected: (a) {
                                if (a == 'edit') {
                                  _edit(context);
                                } else if (a == 'duplicate') {
                                  _duplicate(context);
                                } else if (a == 'template') {
                                  _saveAsTemplate(context);
                                } else if (a == 'delete') {
                                  _delete(context);
                                }
                              },
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: color.withValues(
                                  alpha: isDark ? 0.18 : 0.11,
                                ),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: color.withValues(alpha: 0.28),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '${entry.isCredit ? '+' : '-'} ${money(entry.effectiveAmount)}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13.5,
                                      color: color,
                                    ),
                                  ),
                                  Text(
                                    entry.hasChildren
                                        ? '${entry.isCredit ? 'Credit' : 'Debit'} • auto'
                                        : (entry.isCredit ? 'Credit' : 'Debit'),
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: color.withValues(alpha: 0.85),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // Bottom row: Transfer (left) + Date & Time (right)
                    Row(
                      children: [
                        if (entry.isTransfer)
                          InkWell(
                            borderRadius: BorderRadius.circular(7),
                            onTap: () => _jumpToPeer(context),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: brandPrimary.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.swap_horiz_rounded,
                                    size: 12,
                                    color: scheme.primary,
                                  ),
                                  const SizedBox(width: 4),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 165,
                                    ),
                                    child: Text(
                                      '${entry.isCredit ? 'From' : 'To'} ${entry.transferPeerLabel ?? 'account'}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                        color: scheme.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        const Spacer(),
                        Text(
                          dateTimeText(entry.dateTime),
                          style: TextStyle(
                            fontSize: 11,
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ImageViewer extends StatelessWidget {
  const ImageViewer({super.key, required this.path, required this.title});

  final String path;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(title),
      ),
      body: Center(
        child: InteractiveViewer(maxScale: 5, child: Image.file(File(path))),
      ),
    );
  }
}

class _QuickTemplatesBar extends StatelessWidget {
  const _QuickTemplatesBar({
    required this.templates,
    required this.onApply,
  });

  final List<EntryTemplate> templates;
  final ValueChanged<EntryTemplate> onApply;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Row(
            children: [
              const Icon(Icons.bolt_rounded, size: 15, color: Color(0xFFF59E0B)),
              const SizedBox(width: 4),
              Text(
                'Quick Templates (1-tap add)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: templates.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final t = templates[i];
              final color = t.isCredit ? creditGreen : t.category.color;
              return ActionChip(
                avatar: Icon(t.category.icon, size: 16, color: color),
                label: Text(
                  '${t.title} • ${amountInput(t.amount)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
                backgroundColor:
                    color.withValues(alpha: isDark ? 0.18 : 0.09),
                side: BorderSide(color: color.withValues(alpha: 0.3)),
                onPressed: () => onApply(t),
              );
            },
          ),
        ),
      ],
    );
  }
}
