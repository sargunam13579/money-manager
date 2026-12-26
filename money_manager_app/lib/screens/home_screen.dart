import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../common.dart';
import '../models.dart';
import '../store.dart';
import '../widgets/search_filter_bar.dart';
import '../widgets/styled_more_menu.dart';
import 'detail_screen.dart';
import 'forms.dart';

enum _MainSort {
  newest('Newest'),
  oldest('Oldest'),
  highestBalance('Highest Balance'),
  lowestBalance('Lowest Balance');

  const _MainSort(this.label);
  final String label;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store});

  final TransactionStore store;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _searchCtrl = TextEditingController();
  final _closeMenuSignal = ValueNotifier<int>(0);
  String _query = '';
  _MainSort _sort = _MainSort.newest;
  Set<String> _balanceFilters = {};
  Set<String> _categoryFilters = {};

  int get _activeFilterCount =>
      (_sort != _MainSort.newest ? 1 : 0) +
      _balanceFilters.length +
      _categoryFilters.length;

  Future<void> _openFilters() async {
    final result = await showFilterDropdownSheet(
      context,
      groups: [
        FilterGroup(
          key: 'sort',
          title: 'Sort by',
          multiSelect: false,
          selectedIds: {_sort.name},
          options: [
            for (final s in _MainSort.values)
              FilterOption(id: s.name, label: s.label),
          ],
        ),
        FilterGroup(
          key: 'balance',
          title: 'Balance (multi-select)',
          selectedIds: _balanceFilters,
          options: const [
            FilterOption(
              id: 'positive',
              label: 'Positive',
              icon: Icons.trending_up_rounded,
              color: creditGreen,
            ),
            FilterOption(
              id: 'negative',
              label: 'Negative',
              icon: Icons.trending_down_rounded,
              color: debitRed,
            ),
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
    final sortName = result['sort']?.firstOrNull;
    setState(() {
      _sort = _MainSort.values.firstWhere(
        (s) => s.name == sortName,
        orElse: () => _MainSort.newest,
      );
      _balanceFilters = result['balance'] ?? {};
      _categoryFilters = result['category'] ?? {};
    });
  }

  bool _matchesBalanceFilter(MainTransaction tx) {
    if (_balanceFilters.isEmpty) return true;
    if (_balanceFilters.contains('positive') && tx.balance >= 0) return true;
    if (_balanceFilters.contains('negative') && tx.balance < 0) return true;
    return false;
  }

  @override
  void dispose() {
    _closeMenuSignal.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final result = await Navigator.push<MainTransaction>(
      context,
      MaterialPageRoute(
        builder: (_) => MainTransactionForm(store: widget.store),
      ),
    );
    if (result != null && mounted) {
      await runSafely(context, () => widget.store.addMain(result));
    }
  }

  Future<void> _showArchivedSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListenableBuilder(
          listenable: widget.store,
          builder: (_, _) {
            final archived = widget.store.archivedItems;
            return ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.72,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Archived Accounts (${archived.length})',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (archived.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(child: Text('No archived accounts')),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: archived.length,
                          separatorBuilder: (_, _) => const Divider(height: 12),
                          itemBuilder: (_, i) {
                            final tx = archived[i];
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CategoryBadge(
                                category: tx.category,
                                size: 40,
                              ),
                              title: Text(
                                tx.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              subtitle: Text(
                                'Balance ${money(tx.balance)} • ${tx.descendantCount} entries',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(ctx)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                              trailing: TextButton.icon(
                                onPressed: () => runSafely(
                                  ctx,
                                  () => widget.store.toggleArchive(tx.id),
                                ),
                                icon: const Icon(
                                  Icons.unarchive_outlined,
                                  size: 18,
                                ),
                                label: const Text('Restore'),
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => DetailScreen(
                                      store: widget.store,
                                      mainId: tx.id,
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _showDueRemindersSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListenableBuilder(
          listenable: widget.store,
          builder: (_, _) {
            final reminders = widget.store.dueReminders(DateTime.now());
            return ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.72,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Due Recurring Entries',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    if (reminders.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Center(child: Text('All due reminders handled!')),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: reminders.length,
                          separatorBuilder: (_, _) => const Divider(height: 16),
                          itemBuilder: (_, i) {
                            final r = reminders[i];
                            final color = r.isCredit ? creditGreen : debitRed;
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    CategoryBadge(category: r.category, size: 38),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            r.title,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          Text(
                                            '${r.targetLabel} • Due ${shortDateText(r.nextDueDate)}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Theme.of(ctx)
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      '${r.isCredit ? '+' : '-'}${money(r.amount)}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: color,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    TextButton(
                                      onPressed: () => runSafely(
                                        ctx,
                                        () => widget.store.skipDueReminder(r.id),
                                      ),
                                      child: const Text('Skip'),
                                    ),
                                    const SizedBox(width: 8),
                                    FilledButton.tonal(
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size(0, 40),
                                      ),
                                      onPressed: () => runSafely(
                                        ctx,
                                        () => widget.store.applyDueReminder(r.id),
                                      ),
                                      child: const Text('Add Now'),
                                    ),
                                  ],
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _showBudgetAlertsSheet(List<BudgetAlert> alerts) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.72,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Budget Alerts',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: alerts.length,
                    separatorBuilder: (_, _) => const Divider(height: 20),
                    itemBuilder: (_, i) {
                      final a = alerts[i];
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: a.mainId == null
                            ? null
                            : () {
                                Navigator.pop(ctx);
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => DetailScreen(
                                      store: widget.store,
                                      mainId: a.mainId!,
                                    ),
                                  ),
                                );
                              },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                a.subtitle,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: a.accentColor,
                                ),
                              ),
                              const SizedBox(height: 4),
                              BudgetProgressSection(
                                spent: a.spent,
                                limit: a.limit,
                                title: a.title,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<TreeSearchHit> _findEntryHits(List<MainTransaction> raw) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final hits = <TreeSearchHit>[];
    for (final tx in raw) {
      if (!_matchesBalanceFilter(tx)) continue;
      for (final (e, ancestors) in walkWithAncestors(tx.items)) {
        if (_categoryFilters.isNotEmpty &&
            !_categoryFilters.contains(e.categoryId)) {
          continue;
        }
        final matched = e.title.toLowerCase().contains(q) ||
            e.note.toLowerCase().contains(q) ||
            e.category.label.toLowerCase().contains(q) ||
            e.paymentMode.label.toLowerCase().contains(q);
        if (!matched) continue;
        hits.add(
          TreeSearchHit(
            mainId: tx.id,
            parentPath: ancestors.map((a) => a.id).toList(),
            crumbTitles: [tx.title, ...ancestors.map((a) => a.title)],
            entry: e,
          ),
        );
      }
    }
    return hits;
  }

  List<MainTransaction> _applyFilters(List<MainTransaction> raw) {
    final q = _query.trim().toLowerCase();
    final filtered = raw.where((tx) {
      if (!_matchesBalanceFilter(tx)) return false;
      if (_categoryFilters.isNotEmpty &&
          !_categoryFilters.contains(tx.categoryId)) {
        return false;
      }
      if (q.isEmpty) return true;
      if (tx.title.toLowerCase().contains(q)) return true;
      if (tx.note.toLowerCase().contains(q)) return true;
      if (tx.category.label.toLowerCase().contains(q)) return true;
      for (final e in walkEntries(tx.items)) {
        if (e.title.toLowerCase().contains(q) ||
            e.note.toLowerCase().contains(q)) {
          return true;
        }
      }
      return false;
    }).toList();

    filtered.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      switch (_sort) {
        case _MainSort.newest:
          return b.dateTime.compareTo(a.dateTime);
        case _MainSort.oldest:
          return a.dateTime.compareTo(b.dateTime);
        case _MainSort.highestBalance:
          return b.balance.compareTo(a.balance);
        case _MainSort.lowestBalance:
          return a.balance.compareTo(b.balance);
      }
    });
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Money Manager'),
        actions: [
          ListenableBuilder(
            listenable: widget.store,
            builder: (context, _) {
              final archivedCount = widget.store.archivedItems.length;
              if (archivedCount == 0) return const SizedBox.shrink();
              return IconButton(
                tooltip: 'Archived accounts',
                icon: Badge.count(
                  count: archivedCount,
                  child: const Icon(Icons.inventory_2_outlined),
                ),
                onPressed: _showArchivedSheet,
              );
            },
          ),
          IconButton(
            tooltip: 'Transfer',
            icon: const Icon(Icons.swap_horiz_rounded),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => TransferForm(store: widget.store),
              ),
            ),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final allItems = widget.store.items;
          final items = _applyFilters(allItems);
          final entryHits = _findEntryHits(allItems);
          final hasFilter = _query.isNotEmpty || _activeFilterCount > 0;
          final now = DateTime.now();
          final budgetAlerts = widget.store.budgetAlerts(now);
          final dueReminders = widget.store.dueReminders(now);

          return NotificationListener<ScrollStartNotification>(
            onNotification: (_) {
              _closeMenuSignal.value++;
              return false;
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 100),
              children: [
              _HeroSummaryCard(store: widget.store),
              if (dueReminders.isNotEmpty) ...[
                const SizedBox(height: 10),
                _DueRemindersBanner(
                  reminders: dueReminders,
                  onTap: _showDueRemindersSheet,
                ),
              ],
              if (budgetAlerts.isNotEmpty) ...[
                const SizedBox(height: 10),
                _BudgetAlertBanner(
                  alerts: budgetAlerts,
                  onTap: () => _showBudgetAlertsSheet(budgetAlerts),
                ),
              ],
              const SizedBox(height: 12),
              SearchFilterBar(
                controller: _searchCtrl,
                query: _query,
                hintText: 'Search transactions or entries...',
                onQueryChanged: (v) => setState(() => _query = v),
                onClearQuery: () {
                  _searchCtrl.clear();
                  setState(() => _query = '');
                },
                activeFilterCount: _activeFilterCount,
                onFilterTap: _openFilters,
              ),
              const SizedBox(height: 10),
              if (entryHits.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 2, 4, 6),
                  child: Text(
                    'Matching Entries (${entryHits.length})',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: scheme.primary,
                    ),
                  ),
                ),
                for (final hit in entryHits)
                  SearchHitTile(
                    hit: hit,
                    query: _query,
                    onTap: () => openEntryInTree(
                      context,
                      widget.store,
                      hit.mainId,
                      hit.parentPath,
                      hit.entry.id,
                      currentLevel: 0,
                    ),
                  ),
                if (items.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
                    child: Text(
                      'Matching Accounts',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
              if (allItems.isEmpty)
                EmptyState(
                  icon: Icons.savings_outlined,
                  title: widget.store.archivedItems.isNotEmpty
                      ? 'All transactions are archived'
                      : 'No transactions yet',
                  subtitle: widget.store.archivedItems.isNotEmpty
                      ? 'Tap the archive box above to restore, or + to add new'
                      : 'Tap + to add your first transaction',
                )
              else if (items.isEmpty && entryHits.isEmpty && hasFilter)
                const EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'No matching transactions',
                  subtitle: 'Try clearing your search or filters',
                )
              else
                for (final t in items)
                  _MainCard(
                    key: ValueKey(t.id),
                    store: widget.store,
                    tx: t,
                    highlightQuery: _query,
                    closeMenuSignal: _closeMenuSignal,
                  ),
            ],
          ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add transaction',
        onPressed: _add,
        child: const Icon(Icons.add, size: 30),
      ),
    );
  }
}

class _HeroSummaryCard extends StatelessWidget {
  const _HeroSummaryCard({required this.store});

  final TransactionStore store;

  @override
  Widget build(BuildContext context) {
    final count = store.items.length;
    final hide = store.hideBalances;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [brandPrimary, brandAccent],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: brandPrimary.withValues(alpha: 0.28),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Total Balance',
                style: TextStyle(
                  color: Color(0xE6FFFFFF),
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: hide ? 'Show balances' : 'Hide balances',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                icon: Icon(
                  hide
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: const Color(0xE6FFFFFF),
                  size: 19,
                ),
                onPressed: () => runSafely(context, store.toggleHideBalances),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$count ${count == 1 ? 'account' : 'accounts'}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              maskedMoney(store.totalBalance, hide: hide),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 32,
                fontWeight: FontWeight.bold,
                letterSpacing: -0.5,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _HeroMiniStat(
                  icon: Icons.arrow_downward_rounded,
                  iconColor: const Color(0xFF6EE7B7),
                  label: 'Credit',
                  value: maskedMoney(store.totalCredit, hide: hide),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _HeroMiniStat(
                  icon: Icons.arrow_upward_rounded,
                  iconColor: const Color(0xFFFCA5A5),
                  label: 'Debit',
                  value: maskedMoney(store.totalDebit, hide: hide),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroMiniStat extends StatelessWidget {
  const _HeroMiniStat({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 16, color: iconColor),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: 11),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MainCard extends StatelessWidget {
  const _MainCard({
    super.key,
    required this.store,
    required this.tx,
    this.highlightQuery = '',
    this.closeMenuSignal,
  });

  final TransactionStore store;
  final MainTransaction tx;
  final String highlightQuery;
  final Listenable? closeMenuSignal;

  Future<void> _edit(BuildContext context) async {
    final result = await Navigator.push<MainTransaction>(
      context,
      MaterialPageRoute(
        builder: (_) => MainTransactionForm(store: store, initial: tx),
      ),
    );
    if (result != null && context.mounted) {
      await runSafely(context, () => store.updateMain(result));
    }
  }

  Future<bool> _delete(BuildContext context) async {
    if (await confirmDelete(context, tx.title) && context.mounted) {
      await runSafely(context, () => store.deleteMain(tx.id));
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bal = tx.balance;
    final balColor = balanceColor(bal);
    final cat = tx.category;
    final totalInflow = tx.amount + tx.credit;
    final spendRatio = totalInflow > 0
        ? (tx.debit / totalInflow).clamp(0.0, 1.0)
        : (tx.debit > 0 ? 1.0 : 0.0);
    final image = tx.imagePath;
    final hasImage = image != null && File(image).existsSync();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Dismissible(
        key: ValueKey('dismiss_${tx.id}'),
        background: Container(
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: brandPrimary,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Row(
            children: [
              Icon(Icons.edit_outlined, color: Colors.white),
              SizedBox(width: 8),
              Text(
                'Edit',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
        secondaryBackground: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: debitRed,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                'Delete',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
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
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              colors: [
                cat.color.withValues(alpha: isDark ? 0.14 : 0.07),
                isDark ? const Color(0xFF162032) : Colors.white,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(
              color: cat.color.withValues(alpha: isDark ? 0.32 : 0.22),
              width: 1.2,
            ),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: cat.color.withValues(alpha: 0.08),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => DetailScreen(store: store, mainId: tx.id),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top section: Image (60x60 aligned across title/note/amt) + Title & 3-dot (top-right) + Note/Amt beside Balance
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: hasImage
                              ? GestureDetector(
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => ImageViewer(
                                        path: image,
                                        title: tx.title,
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
                              : CategoryBadge(category: cat, size: 60),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  if (tx.isPinned) ...[
                                    const Icon(
                                      Icons.push_pin_rounded,
                                      size: 15,
                                      color: brandPrimary,
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  Expanded(
                                    child: HighlightedText(
                                      text: tx.title,
                                      query: highlightQuery,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 16.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  StyledMoreMenu<String>(
                                    closeSignal: closeMenuSignal,
                                    items: [
                                      MoreMenuItem(
                                        value: 'pin',
                                        icon: tx.isPinned
                                            ? Icons.push_pin_rounded
                                            : Icons.push_pin_outlined,
                                        color: brandPrimary,
                                        label: tx.isPinned ? 'Unpin' : 'Pin to Top',
                                      ),
                                      const MoreMenuItem(
                                        value: 'archive',
                                        icon: Icons.archive_outlined,
                                        color: Color(0xFF64748B),
                                        label: 'Archive',
                                      ),
                                      const MoreMenuItem(
                                        value: 'edit',
                                        icon: Icons.edit_outlined,
                                        color: Color(0xFF0EA5E9),
                                        label: 'Edit',
                                      ),
                                      const MoreMenuItem(
                                        value: 'delete',
                                        icon: Icons.delete_outline,
                                        color: debitRed,
                                        label: 'Delete',
                                        isDestructive: true,
                                      ),
                                    ],
                                    onSelected: (a) {
                                      if (a == 'pin') {
                                        runSafely(
                                          context,
                                          () => store.togglePin(tx.id),
                                        );
                                      } else if (a == 'archive') {
                                        runSafely(
                                          context,
                                          () => store.toggleArchive(tx.id),
                                        );
                                        ScaffoldMessenger.of(context)
                                          ..hideCurrentSnackBar()
                                          ..showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'Archived "${tx.title}"',
                                              ),
                                            ),
                                          );
                                      } else if (a == 'edit') {
                                        _edit(context);
                                      } else if (a == 'delete') {
                                        _delete(context);
                                      }
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (tx.note.isNotEmpty) ...[
                                          Text(
                                            tx.note,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                          const SizedBox(height: 5),
                                        ],
                                        _MiniChip(
                                          label:
                                              'Amt ${maskedMoney(tx.amount, hide: store.hideBalances)}',
                                          color: scheme.primary,
                                          bg: scheme.primary.withValues(
                                            alpha: isDark ? 0.20 : 0.12,
                                          ),
                                          borderColor: scheme.primary
                                              .withValues(alpha: 0.28),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: balColor.withValues(
                                        alpha: isDark ? 0.18 : 0.11,
                                      ),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: balColor.withValues(alpha: 0.3),
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          maskedMoney(
                                            bal,
                                            hide: store.hideBalances,
                                          ),
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold,
                                            color: balColor,
                                          ),
                                        ),
                                        Text(
                                          'Balance',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                            color:
                                                balColor.withValues(alpha: 0.85),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (tx.hasBudget) ...[
                      const SizedBox(height: 10),
                      BudgetProgressSection(
                        spent: tx.debit,
                        limit: tx.budgetLimit!,
                        title: 'Budget',
                        compact: true,
                        hideAmounts: store.hideBalances,
                      ),
                    ] else if (totalInflow > 0 || tx.debit > 0) ...[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: spendRatio,
                          minHeight: 5,
                          color: spendRatio >= 0.9 ? debitRed : cat.color,
                          backgroundColor: scheme.surfaceContainerHighest
                              .withValues(alpha: 0.65),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    // Cr & Dr on one single line
                    Row(
                      children: [
                        Expanded(
                          child: _MiniChip(
                            label:
                                'Cr ${maskedMoney(tx.credit, hide: store.hideBalances)}',
                            icon: Icons.arrow_downward_rounded,
                            color: creditGreen,
                            bg: creditGreen.withValues(alpha: 0.12),
                            expand: true,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _MiniChip(
                            label:
                                'Dr ${maskedMoney(tx.debit, hide: store.hideBalances)}',
                            icon: Icons.arrow_upward_rounded,
                            color: debitRed,
                            bg: debitRed.withValues(alpha: 0.12),
                            expand: true,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // Bottom row: Category + Entries count (left) + Date & Time (right)
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: cat.color.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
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
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0EA5E9)
                                .withValues(alpha: isDark ? 0.20 : 0.12),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: const Color(0xFF0EA5E9)
                                  .withValues(alpha: 0.28),
                            ),
                          ),
                          child: Text(
                            '${tx.descendantCount} ${tx.descendantCount == 1 ? 'entry' : 'entries'}',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0EA5E9),
                            ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          dateTimeText(tx.dateTime),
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

class _MiniChip extends StatelessWidget {
  const _MiniChip({
    required this.label,
    required this.color,
    required this.bg,
    this.borderColor,
    this.icon,
    this.expand = false,
  });

  final String label;
  final Color color;
  final Color bg;
  final Color? borderColor;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final row = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment:
          expand ? MainAxisAlignment.center : MainAxisAlignment.start,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: borderColor != null ? Border.all(color: borderColor!) : null,
      ),
      child: row,
    );
  }
}

class _BudgetAlertBanner extends StatelessWidget {
  const _BudgetAlertBanner({required this.alerts, required this.onTap});

  final List<BudgetAlert> alerts;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final top = alerts.first;
    final hasExceeded = alerts.any((a) => a.isExceeded);
    final color = hasExceeded ? debitRed : budgetWarnAmber;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final headline = alerts.length == 1
        ? '${top.isExceeded ? 'Budget exceeded' : 'Budget near limit'}: ${top.title} (${(top.ratio * 100).round()}%)'
        : '${alerts.length} budget alerts • ${top.title} (${(top.ratio * 100).round()}%)';

    return Material(
      color: color.withValues(alpha: isDark ? 0.18 : 0.10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: color.withValues(alpha: 0.35)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(
                hasExceeded
                    ? Icons.warning_amber_rounded
                    : Icons.notifications_active_outlined,
                color: color,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  headline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 18, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

class _DueRemindersBanner extends StatelessWidget {
  const _DueRemindersBanner({required this.reminders, required this.onTap});

  final List<RecurringRule> reminders;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final first = reminders.first;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const color = Color(0xFF0EA5E9);
    final headline = reminders.length == 1
        ? 'Recurring due: ${first.title} (${money(first.amount)})'
        : '${reminders.length} recurring entries due • ${first.title}';

    return Material(
      color: color.withValues(alpha: isDark ? 0.18 : 0.10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: color.withValues(alpha: 0.35)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              const Icon(Icons.event_repeat_rounded, color: color, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  headline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
              const Icon(Icons.chevron_right_rounded, size: 18, color: color),
            ],
          ),
        ),
      ),
    );
  }
}
