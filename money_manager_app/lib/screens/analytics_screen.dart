import 'package:material_ui/material_ui.dart';

import '../common.dart';
import '../models.dart';
import '../store.dart';
import '../widgets/charts.dart';
import '../widgets/styled_more_menu.dart';

enum _Period {
  thisMonth('This Month', Icons.today_rounded, Color(0xFF0EA5E9)),
  last3Months('Last 3 Months', Icons.date_range_rounded, brandPrimary),
  thisYear('This Year', Icons.calendar_month_rounded, Color(0xFF10B981)),
  allTime('All Time', Icons.all_inclusive_rounded, brandAccent);

  const _Period(this.label, this.icon, this.color);
  final String label;
  final IconData icon;
  final Color color;
}

class _EntryRef {
  const _EntryRef({required this.mainTitle, required this.entry});

  final String mainTitle;
  final SubTransaction entry;
}

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key, required this.store});

  final TransactionStore store;

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  final _closeDropdownSignal = ValueNotifier<int>(0);
  _Period _period = _Period.allTime;
  EntryType _donutType = EntryType.debit;
  bool _includeTransfers = false;

  Future<void> _editCategoryBudgets() async {
    final saved = await showModalBottomSheet<Map<String, double>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CategoryBudgetsSheet(initial: widget.store.categoryBudgets),
    );
    if (saved != null && mounted) {
      await runSafely(
        context,
        () => widget.store.setCategoryBudgets(saved),
      );
    }
  }

  @override
  void dispose() {
    _closeDropdownSignal.dispose();
    super.dispose();
  }

  bool _inPeriod(DateTime dt, DateTime now) {
    switch (_period) {
      case _Period.thisMonth:
        return dt.year == now.year && dt.month == now.month;
      case _Period.last3Months:
        final start = DateTime(now.year, now.month - 2, 1);
        return !dt.isBefore(start);
      case _Period.thisYear:
        return dt.year == now.year;
      case _Period.allTime:
        return true;
    }
  }

  List<MonthTotal> _buildLast6Months(List<MainTransaction> txs, DateTime now) {
    final buckets = <DateTime, ({double credit, double debit})>{};
    for (var i = 5; i >= 0; i--) {
      final m = DateTime(now.year, now.month - i, 1);
      buckets[m] = (credit: 0, debit: 0);
    }
    for (final tx in txs) {
      for (final (e, _) in walkLeaves(tx.items)) {
        if (!_includeTransfers && e.isTransfer) continue;
        final key = DateTime(e.dateTime.year, e.dateTime.month, 1);
        final cur = buckets[key];
        if (cur == null) continue;
        buckets[key] = e.isCredit
            ? (credit: cur.credit + e.amount, debit: cur.debit)
            : (credit: cur.credit, debit: cur.debit + e.amount);
      }
    }
    return [
      for (final entry in buckets.entries)
        MonthTotal(
          month: entry.key,
          credit: entry.value.credit,
          debit: entry.value.debit,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(title: const Text('Analytics')),
      body: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final txs = widget.store.allItems;
          // Only leaf entries are counted, so nested totals are never doubled.
          final entries = <_EntryRef>[];
          for (final tx in txs) {
            for (final (e, ancestors) in walkLeaves(tx.items)) {
              if (!_includeTransfers && e.isTransfer) continue;
              if (_inPeriod(e.dateTime, now)) {
                entries.add(
                  _EntryRef(
                    mainTitle: [tx.title, ...ancestors.map((a) => a.title)]
                        .join(' › '),
                    entry: e,
                  ),
                );
              }
            }
          }

          final credit = entries
              .where((r) => r.entry.isCredit)
              .fold(0.0, (s, r) => s + r.entry.amount);
          final debit = entries
              .where((r) => !r.entry.isCredit)
              .fold(0.0, (s, r) => s + r.entry.amount);
          final net = credit - debit;

          // Category totals for donut
          final catTotals = <String, double>{};
          for (final r in entries) {
            if (r.entry.type != _donutType) continue;
            catTotals[r.entry.categoryId] =
                (catTotals[r.entry.categoryId] ?? 0) + r.entry.amount;
          }
          final slices = catTotals.entries
              .map(
                (e) => CategorySlice(
                  category: categoryById(e.key),
                  amount: e.value,
                ),
              )
              .toList()
            ..sort((a, b) => b.amount.compareTo(a.amount));
          final sliceTotal = slices.fold(0.0, (s, e) => s + e.amount);

          // Top 5 largest entries in selected period
          final topEntries = [...entries]
            ..sort((a, b) => b.entry.amount.compareTo(a.entry.amount));
          final top5 = topEntries.take(5).toList();

          final months = _buildLast6Months(txs, now);
          final modeStats = {
            for (final m in PaymentMode.values)
              m: (credit: 0.0, debit: 0.0, count: 0),
          };
          for (final r in entries) {
            final cur = modeStats[r.entry.paymentMode]!;
            modeStats[r.entry.paymentMode] = (
              credit: cur.credit + (r.entry.isCredit ? r.entry.amount : 0),
              debit: cur.debit + (!r.entry.isCredit ? r.entry.amount : 0),
              count: cur.count + 1,
            );
          }
          final maxModeDebit = modeStats.values.fold(
            0.0,
            (m, s) => s.debit > m ? s.debit : m,
          );
          final catBudgets = widget.store.categoryBudgets;
          final monthDebits = widget.store.monthlyCategoryDebits(
            now,
            includeTransfers: _includeTransfers,
          );
          final budgetedCategories = catBudgets.entries
              .where((e) => e.value > 0)
              .map((e) {
                final spent = monthDebits[e.key] ?? 0;
                return (
                  cat: categoryById(e.key),
                  spent: spent,
                  limit: e.value,
                  ratio: spent / e.value,
                );
              })
              .toList()
            ..sort((a, b) => b.ratio.compareTo(a.ratio));

          final isDark = Theme.of(context).brightness == Brightness.dark;

          return NotificationListener<ScrollStartNotification>(
            onNotification: (_) {
              _closeDropdownSignal.value++;
              return false;
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
              children: [
                // Period dropdown & transfers toggle on one line
                Row(
                  children: [
                    Expanded(
                      child: StyledMoreMenu<_Period>(
                        tooltip: 'Period',
                        alignLeft: true,
                        selectedValue: _period,
                        closeSignal: _closeDropdownSignal,
                        items: [
                          for (final p in _Period.values)
                            MoreMenuItem(
                              value: p,
                              icon: p.icon,
                              color: p.color,
                              label: p.label,
                            ),
                        ],
                        onSelected: (p) => setState(() => _period = p),
                        trigger: Container(
                          height: 46,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF1E293B) : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: _period.color.withValues(alpha: 0.45),
                              width: 1.2,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: _period.color.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  _period.icon,
                                  size: 16,
                                  color: _period.color,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _period.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: scheme.onSurface,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.arrow_drop_down_rounded,
                                color: scheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilterChip(
                      avatar: const Icon(Icons.swap_horiz_rounded, size: 16),
                      label: const Text('Transfers'),
                      selected: _includeTransfers,
                      onSelected: (v) => setState(() => _includeTransfers = v),
                    ),
                  ],
                ),
              const SizedBox(height: 12),

              // KPI summary row
              Row(
                children: [
                  Expanded(
                    child: _KpiTile(
                      label: 'Credit',
                      value: money(credit),
                      color: creditGreen,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _KpiTile(
                      label: 'Debit',
                      value: money(debit),
                      color: debitRed,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _KpiTile(
                      label: 'Net Flow',
                      value: money(net),
                      color: balanceColor(net),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Monthly Category Budgets
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Monthly Budgets',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  '${monthYearText(now)} spend vs limit',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _editCategoryBudgets,
                            icon: const Icon(Icons.tune_rounded, size: 17),
                            label: Text(
                              budgetedCategories.isEmpty ? 'Set Limits' : 'Edit',
                            ),
                          ),
                        ],
                      ),
                      if (budgetedCategories.isEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Set limits for Food, Travel, Shopping, etc. to track progress & alerts.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ] else ...[
                        const SizedBox(height: 12),
                        for (var i = 0; i < budgetedCategories.length; i++) ...[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CategoryBadge(
                                category: budgetedCategories[i].cat,
                                size: 36,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: BudgetProgressSection(
                                  spent: budgetedCategories[i].spent,
                                  limit: budgetedCategories[i].limit,
                                  title: budgetedCategories[i].cat.label,
                                ),
                              ),
                            ],
                          ),
                          if (i != budgetedCategories.length - 1)
                            const Divider(height: 20),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Payment Mode Summary (UPI / Cash / Bank / Card)
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Payment Mode Summary',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Credit & Debit breakdown by UPI, Cash, Bank, Card',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 14),
                      for (var i = 0; i < PaymentMode.values.length; i++) ...[
                        Builder(
                          builder: (context) {
                            final mode = PaymentMode.values[i];
                            final st = modeStats[mode]!;
                            final ratio = maxModeDebit > 0
                                ? (st.debit / maxModeDebit).clamp(0.0, 1.0)
                                : 0.0;
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 34,
                                      height: 34,
                                      decoration: BoxDecoration(
                                        color: mode.color.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        mode.icon,
                                        size: 18,
                                        color: mode.color,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            mode.label,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13.5,
                                            ),
                                          ),
                                          Text(
                                            '${st.count} ${st.count == 1 ? 'entry' : 'entries'}',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          '-${money(st.debit)}',
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.bold,
                                            color: debitRed,
                                          ),
                                        ),
                                        Text(
                                          '+${money(st.credit)}',
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: creditGreen,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: LinearProgressIndicator(
                                    value: ratio,
                                    minHeight: 6,
                                    color: mode.color,
                                    backgroundColor: scheme
                                        .surfaceContainerHighest
                                        .withValues(alpha: 0.65),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                        if (i != PaymentMode.values.length - 1)
                          const SizedBox(height: 12),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Monthly Bar Chart
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Last 6 Months',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Tap a month to inspect Credit vs Debit',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      MonthlyBarChart(months: months),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Category Donut Chart & Breakdown
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'By Category',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          SegmentedButton<EntryType>(
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment(
                                value: EntryType.debit,
                                label: Text('Debit'),
                              ),
                              ButtonSegment(
                                value: EntryType.credit,
                                label: Text('Credit'),
                              ),
                            ],
                            selected: {_donutType},
                            onSelectionChanged: (s) =>
                                setState(() => _donutType = s.first),
                            style: const ButtonStyle(
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      CategoryDonutChart(
                        slices: slices,
                        centerLabel:
                            _donutType == EntryType.debit ? 'Total Debit' : 'Total Credit',
                      ),
                      if (slices.isNotEmpty) ...[
                        const Divider(height: 28),
                        for (final slice in slices) ...[
                          _CategoryRankRow(
                            slice: slice,
                            ratio: sliceTotal > 0 ? slice.amount / sliceTotal : 0,
                          ),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Top 5 entries
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Top 5 Largest Entries',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (top5.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Center(
                            child: Text(
                              'No entries in this period',
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                          ),
                        )
                      else
                        for (var i = 0; i < top5.length; i++) ...[
                          _TopEntryRow(refItem: top5[i]),
                          if (i != top5.length - 1) const Divider(height: 16),
                        ],
                    ],
                  ),
                ),
              ),
            ],
          ),
          );
        },
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: StatTile(label: label, value: value, color: color, valueSize: 14),
      ),
    );
  }
}

class _CategoryRankRow extends StatelessWidget {
  const _CategoryRankRow({required this.slice, required this.ratio});

  final CategorySlice slice;
  final double ratio;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pct = (ratio * 100).toStringAsFixed(1);
    return Row(
      children: [
        CategoryBadge(category: slice.category, size: 36),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      slice.category.label,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Text(
                    '${money(slice.amount)} ($pct%)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: scheme.onSurface,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: ratio.clamp(0.0, 1.0),
                  minHeight: 7,
                  color: slice.category.color,
                  backgroundColor:
                      scheme.surfaceContainerHighest.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TopEntryRow extends StatelessWidget {
  const _TopEntryRow({required this.refItem});

  final _EntryRef refItem;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final e = refItem.entry;
    final color = e.isCredit ? creditGreen : debitRed;
    return Row(
      children: [
        CategoryBadge(category: e.category, size: 38),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                e.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              Text(
                '${refItem.mainTitle} • ${shortDateText(e.dateTime)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '${e.isCredit ? '+' : '-'}${money(e.amount)}',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13.5,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _CategoryBudgetsSheet extends StatefulWidget {
  const _CategoryBudgetsSheet({required this.initial});

  final Map<String, double> initial;

  @override
  State<_CategoryBudgetsSheet> createState() => _CategoryBudgetsSheetState();
}

class _CategoryBudgetsSheetState extends State<_CategoryBudgetsSheet> {
  late final Map<String, TextEditingController> _controllers = {
    for (final c in allCategories)
      c.id: TextEditingController(
        text: widget.initial[c.id] != null
            ? amountInput(widget.initial[c.id]!)
            : '',
      ),
  };

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: mq.size.height * 0.85),
      child: Padding(
        padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Monthly Category Budgets',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Leave blank to remove a category limit',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                shrinkWrap: true,
                itemCount: allCategories.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final cat = allCategories[i];
                  final ctrl = _controllers[cat.id]!;
                  return Row(
                    children: [
                      CategoryBadge(category: cat, size: 38),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 88,
                        child: Text(
                          cat.label,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          controller: ctrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            isDense: true,
                            prefixText: '₹ ',
                            hintText: 'No limit',
                            suffixIcon: ctrl.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Clear ${cat.label}',
                                    icon: const Icon(Icons.close, size: 16),
                                    onPressed: () =>
                                        setState(() => ctrl.clear()),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  onPressed: () {
                    final next = <String, double>{};
                    for (final e in _controllers.entries) {
                      final v = double.tryParse(e.value.text.trim());
                      if (v != null && v > 0) {
                        next[e.key] = v;
                      }
                    }
                    Navigator.pop(context, next);
                  },
                  child: const Text('Save'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
