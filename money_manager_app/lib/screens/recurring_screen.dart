import 'package:material_ui/material_ui.dart';

import '../common.dart';
import '../models.dart';
import '../store.dart';
import '../widgets/amount_calculator.dart';
import '../widgets/node_picker.dart';
import 'categories_screen.dart';

/// Manage recurring / auto-repeat entry rules and reminders.
class RecurringScreen extends StatelessWidget {
  const RecurringScreen({super.key, required this.store});

  final TransactionStore store;

  Future<void> _openEditor(
    BuildContext context, {
    RecurringRule? initial,
  }) async {
    if (store.items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Create at least one transaction before adding a recurring rule.'),
        ),
      );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _RecurringRuleSheet(store: store, initial: initial),
    );
  }

  Future<void> _delete(BuildContext context, RecurringRule rule) async {
    if (await confirmDelete(context, rule.title) && context.mounted) {
      await runSafely(context, () => store.deleteRecurringRule(rule.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(title: const Text('Recurring Entries')),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final rules = store.recurringRules;
          if (rules.isEmpty) {
            return const EmptyState(
              icon: Icons.repeat_rounded,
              title: 'No recurring entries',
              subtitle:
                  'Tap + to automate monthly Rent, EMI, Salary, or get due reminders.',
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 96),
            itemCount: rules.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, i) {
              final r = rules[i];
              final color = r.isCredit ? creditGreen : debitRed;
              final due = r.isDueOn(now);
              return Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CategoryBadge(category: r.category, size: 42),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  r.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  r.targetLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: scheme.primary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: r.enabled,
                            onChanged: (v) => runSafely(
                              context,
                              () => store.updateRecurringRule(
                                r.copyWith(enabled: v),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _TagPill(
                            label: '${r.isCredit ? '+' : '-'}${money(r.amount)}',
                            color: color,
                          ),
                          _TagPill(
                            label: r.frequency.label,
                            color: brandPrimary,
                          ),
                          _TagPill(
                            label: r.autoAdd ? 'Auto-add' : 'Reminder',
                            color: r.autoAdd
                                ? const Color(0xFF0EA5E9)
                                : budgetWarnAmber,
                          ),
                          _TagPill(
                            label: 'Next: ${shortDateText(r.nextDueDate)}',
                            color: due ? debitRed : scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (due && !r.autoAdd)
                            TextButton.icon(
                              onPressed: () => runSafely(
                                context,
                                () => store.applyDueReminder(r.id),
                              ),
                              icon: const Icon(Icons.check_circle_outline, size: 18),
                              label: const Text('Add Now'),
                            ),
                          TextButton.icon(
                            onPressed: () => _openEditor(context, initial: r),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: const Text('Edit'),
                          ),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor: debitRed,
                            ),
                            onPressed: () => _delete(context, r),
                            icon: const Icon(Icons.delete_outline, size: 18),
                            label: const Text('Delete'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(context),
        icon: const Icon(Icons.add),
        label: const Text('Add Recurring'),
      ),
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _RecurringRuleSheet extends StatefulWidget {
  const _RecurringRuleSheet({required this.store, this.initial});

  final TransactionStore store;
  final RecurringRule? initial;

  @override
  State<_RecurringRuleSheet> createState() => _RecurringRuleSheetState();
}

class _RecurringRuleSheetState extends State<_RecurringRuleSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.initial?.title ?? '');
  late final _amount = TextEditingController(
    text: widget.initial == null ? '' : amountInput(widget.initial!.amount),
  );
  late final _note = TextEditingController(text: widget.initial?.note ?? '');
  late EntryType _type = widget.initial?.type ?? EntryType.debit;
  late String _categoryId = widget.initial?.categoryId ?? 'general';
  late PaymentMode _paymentMode = widget.initial?.paymentMode ?? PaymentMode.upi;
  late RepeatFrequency _frequency =
      widget.initial?.frequency ?? RepeatFrequency.monthly;
  late DateTime _nextDueDate = widget.initial?.nextDueDate ?? DateTime.now();
  late bool _autoAdd = widget.initial?.autoAdd ?? true;
  late TreeNodeLocation? _target = widget.initial != null
      ? TreeNodeLocation(
          mainId: widget.initial!.targetMainId,
          parentPath: widget.initial!.targetParentPath,
          label: widget.initial!.targetLabel,
        )
      : (widget.store.items.isNotEmpty
          ? TreeNodeLocation(
              mainId: widget.store.items.first.id,
              label: widget.store.items.first.title,
            )
          : null);
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickTarget() async {
    final picked = await showTreeNodePicker(
      context,
      widget.store,
      title: 'Select Account / Entry',
    );
    if (picked != null && mounted) {
      setState(() => _target = picked);
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _nextDueDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(
        () => _nextDueDate = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _nextDueDate.hour,
          _nextDueDate.minute,
        ),
      );
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _target == null) return;
    setState(() => _saving = true);
    final rule = RecurringRule(
      id: widget.initial?.id ?? newId(),
      title: _title.text.trim(),
      amount: double.parse(_amount.text.trim()),
      note: _note.text.trim(),
      type: _type,
      categoryId: _categoryId,
      paymentMode: _paymentMode,
      targetMainId: _target!.mainId,
      targetParentPath: _target!.parentPath,
      targetLabel: _target!.label,
      frequency: _frequency,
      nextDueDate: _nextDueDate,
      autoAdd: _autoAdd,
      enabled: widget.initial?.enabled ?? true,
      lastRunAt: widget.initial?.lastRunAt,
    );
    try {
      if (widget.initial == null) {
        await widget.store.addRecurringRule(rule);
      } else {
        await widget.store.updateRecurringRule(rule);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: debitRed),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: mq.size.height * 0.9),
      child: Padding(
        padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  widget.initial == null
                      ? 'New Recurring Entry'
                      : 'Edit Recurring Entry',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  children: [
                    SegmentedButton<EntryType>(
                      segments: const [
                        ButtonSegment(
                          value: EntryType.debit,
                          label: Text('Debit'),
                          icon: Icon(Icons.arrow_upward_rounded),
                        ),
                        ButtonSegment(
                          value: EntryType.credit,
                          label: Text('Credit'),
                          icon: Icon(Icons.arrow_downward_rounded),
                        ),
                      ],
                      selected: {_type},
                      onSelectionChanged: (s) => setState(() => _type = s.first),
                    ),
                    const SizedBox(height: 12),
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: _pickTarget,
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Account / Entry',
                          prefixIcon: Icon(Icons.account_tree_outlined),
                        ),
                        child: Text(
                          _target?.label ?? 'Select account',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _title,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Title',
                        hintText: 'e.g. House Rent, Wi-Fi Bill, Salary',
                        prefixIcon: Icon(Icons.title),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Please enter a title'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _amount,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Amount',
                        prefixText: '₹ ',
                        prefixIcon: const Icon(Icons.currency_rupee),
                        suffixIcon: IconButton(
                          tooltip: 'Calculator',
                          icon: const Icon(Icons.calculate_outlined),
                          onPressed: () async {
                            final res = await showAmountCalculator(
                              context,
                              initialText: _amount.text,
                            );
                            if (res != null) {
                              _amount.text = res;
                            }
                          },
                        ),
                      ),
                      validator: (v) {
                        final n = double.tryParse(v ?? '');
                        if (n == null || n <= 0) {
                          return 'Please enter an amount greater than 0';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    ListenableBuilder(
                      listenable: widget.store,
                      builder: (context, _) {
                        final cats = allCategories;
                        final safeId = cats.any((c) => c.id == _categoryId)
                            ? _categoryId
                            : kCategories.first.id;
                        return Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                key: ValueKey('rec_cat_${cats.length}_$safeId'),
                                initialValue: safeId,
                                decoration: const InputDecoration(
                                  labelText: 'Category',
                                  prefixIcon: Icon(Icons.category_outlined),
                                ),
                                items: [
                                  for (final c in cats)
                                    DropdownMenuItem(
                                      value: c.id,
                                      child: Row(
                                        children: [
                                          Icon(c.icon, size: 18, color: c.color),
                                          const SizedBox(width: 8),
                                          Text(c.label),
                                        ],
                                      ),
                                    ),
                                ],
                                onChanged: (id) {
                                  if (id != null) {
                                    setState(() => _categoryId = id);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filledTonal(
                              tooltip: 'Add category',
                              icon: const Icon(Icons.add),
                              onPressed: () async {
                                final created = await showCategoryEditorSheet(
                                  context,
                                  widget.store,
                                );
                                if (created != null && mounted) {
                                  setState(() => _categoryId = created.id);
                                }
                              },
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final m in PaymentMode.values)
                          ChoiceChip(
                            label: Text(m.label),
                            selected: _paymentMode == m,
                            onSelected: (_) => setState(() => _paymentMode = m),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final f in RepeatFrequency.values)
                          ChoiceChip(
                            label: Text(f.label),
                            selected: _frequency == f,
                            onSelected: (_) => setState(() => _frequency = f),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: _pickDate,
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Next Due Date',
                          prefixIcon: Icon(Icons.event_repeat_outlined),
                        ),
                        child: Text(shortDateText(_nextDueDate)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Auto-add when due'),
                      subtitle: Text(
                        _autoAdd
                            ? 'Automatically adds entry on due date'
                            : 'Shows reminder banner on Home to confirm',
                        style: const TextStyle(fontSize: 12),
                      ),
                      value: _autoAdd,
                      onChanged: (v) => setState(() => _autoAdd = v),
                    ),
                    TextFormField(
                      controller: _note,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Note (optional)',
                        prefixIcon: Icon(Icons.notes),
                      ),
                    ),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: const Icon(Icons.check),
                    label: Text(widget.initial == null ? 'Create Rule' : 'Save'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Manage Quick Templates for 1-tap entry creation inside any account.
class TemplatesScreen extends StatelessWidget {
  const TemplatesScreen({super.key, required this.store});

  final TransactionStore store;

  Future<void> _openCreator(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _TemplateEditorSheet(store: store),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Quick Templates')),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final templates = store.templates;
          if (templates.isEmpty) {
            return const EmptyState(
              icon: Icons.bolt_rounded,
              title: 'No quick templates yet',
              subtitle:
                  'Tap + to save frequent entries (Tea, Petrol, Auto) or use "Save as Template" from any entry 3-dot menu.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 96),
            itemCount: templates.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final t = templates[i];
              final color = t.isCredit ? creditGreen : debitRed;
              return Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: CategoryBadge(category: t.category, size: 42),
                  title: Text(
                    t.title,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    '${t.category.label} • ${t.paymentMode.label}${t.note.isNotEmpty ? ' • ${t.note}' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${t.isCredit ? '+' : '-'}${money(t.amount)}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: color,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Delete ${t.title}',
                        icon: const Icon(
                          Icons.delete_outline,
                          color: debitRed,
                        ),
                        onPressed: () => runSafely(
                          context,
                          () => store.deleteTemplate(t.id),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openCreator(context),
        icon: const Icon(Icons.add),
        label: const Text('Add Template'),
      ),
    );
  }
}

class _TemplateEditorSheet extends StatefulWidget {
  const _TemplateEditorSheet({required this.store});

  final TransactionStore store;

  @override
  State<_TemplateEditorSheet> createState() => _TemplateEditorSheetState();
}

class _TemplateEditorSheetState extends State<_TemplateEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  EntryType _type = EntryType.debit;
  String _categoryId = 'general';
  PaymentMode _paymentMode = PaymentMode.upi;

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    await widget.store.addTemplate(
      EntryTemplate(
        id: newId(),
        title: _title.text.trim(),
        amount: double.parse(_amount.text.trim()),
        note: _note.text.trim(),
        type: _type,
        categoryId: _categoryId,
        paymentMode: _paymentMode,
      ),
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: mq.size.height * 0.85),
      child: Padding(
        padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  'New Quick Template',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  children: [
                    SegmentedButton<EntryType>(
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
                      selected: {_type},
                      onSelectionChanged: (s) => setState(() => _type = s.first),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _title,
                      autofocus: true,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Title',
                        hintText: 'e.g. Morning Tea, Petrol',
                        prefixIcon: Icon(Icons.title),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Please enter a title'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _amount,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Amount',
                        prefixText: '₹ ',
                        prefixIcon: const Icon(Icons.currency_rupee),
                        suffixIcon: IconButton(
                          tooltip: 'Calculator',
                          icon: const Icon(Icons.calculate_outlined),
                          onPressed: () async {
                            final res = await showAmountCalculator(
                              context,
                              initialText: _amount.text,
                            );
                            if (res != null) _amount.text = res;
                          },
                        ),
                      ),
                      validator: (v) {
                        final n = double.tryParse(v ?? '');
                        if (n == null || n < 0) {
                          return 'Please enter a valid amount';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _categoryId,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        prefixIcon: Icon(Icons.category_outlined),
                      ),
                      items: [
                        for (final c in allCategories)
                          DropdownMenuItem(
                            value: c.id,
                            child: Row(
                              children: [
                                Icon(c.icon, size: 18, color: c.color),
                                const SizedBox(width: 8),
                                Text(c.label),
                              ],
                            ),
                          ),
                      ],
                      onChanged: (id) {
                        if (id != null) setState(() => _categoryId = id);
                      },
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final m in PaymentMode.values)
                          ChoiceChip(
                            label: Text(m.label),
                            selected: _paymentMode == m,
                            onSelected: (_) => setState(() => _paymentMode = m),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _note,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Note (optional)',
                        prefixIcon: Icon(Icons.notes),
                      ),
                    ),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: FilledButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.check),
                    label: const Text('Save Template'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
