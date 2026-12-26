import 'package:material_ui/material_ui.dart';

import '../common.dart';
import '../models.dart';
import '../store.dart';

/// Opens a modal sheet to create or edit a custom [TxCategory].
/// Saves it directly to [store] and returns the saved category (or null).
Future<TxCategory?> showCategoryEditorSheet(
  BuildContext context,
  TransactionStore store, {
  TxCategory? initial,
}) async {
  return showModalBottomSheet<TxCategory>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _CategoryEditorSheet(store: store, initial: initial),
  );
}

class _CategoryEditorSheet extends StatefulWidget {
  const _CategoryEditorSheet({required this.store, this.initial});

  final TransactionStore store;
  final TxCategory? initial;

  @override
  State<_CategoryEditorSheet> createState() => _CategoryEditorSheetState();
}

class _CategoryEditorSheetState extends State<_CategoryEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _labelCtrl =
      TextEditingController(text: widget.initial?.label ?? '');
  late String _iconKey = widget.initial?.iconKey ?? 'category';
  late Color _color = widget.initial?.color ?? kCategoryColorChoices.first;
  bool _saving = false;

  @override
  void dispose() {
    _labelCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final cat = TxCategory(
      id: widget.initial?.id ?? 'custom_${newId()}',
      label: _labelCtrl.text.trim(),
      icon: kCategoryIconChoices[_iconKey] ?? Icons.category_outlined,
      color: _color,
      iconKey: _iconKey,
      isCustom: true,
    );
    try {
      if (widget.initial == null) {
        await widget.store.addCustomCategory(cat);
      } else {
        await widget.store.updateCustomCategory(cat);
      }
      if (mounted) Navigator.pop(context, cat);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save: $e'), backgroundColor: debitRed),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mq = MediaQuery.of(context);
    final preview = TxCategory(
      id: 'preview',
      label: _labelCtrl.text.trim().isEmpty ? 'Category' : _labelCtrl.text.trim(),
      icon: kCategoryIconChoices[_iconKey] ?? Icons.category_outlined,
      color: _color,
      iconKey: _iconKey,
      isCustom: true,
    );

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: mq.size.height * 0.88),
      child: Padding(
        padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Row(
                  children: [
                    CategoryBadge(category: preview, size: 46),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.initial == null
                                ? 'New Custom Category'
                                : 'Edit Category',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            preview.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: _color,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  children: [
                    TextFormField(
                      controller: _labelCtrl,
                      autofocus: widget.initial == null,
                      textCapitalization: TextCapitalization.words,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Category Name',
                        hintText: 'e.g. Petrol, Tuition, Groceries',
                        prefixIcon: Icon(Icons.label_outline),
                      ),
                      validator: (v) {
                        final t = (v ?? '').trim();
                        if (t.isEmpty) return 'Please enter a category name';
                        final dup = allCategories.any(
                          (c) =>
                              c.id != widget.initial?.id &&
                              c.label.toLowerCase() == t.toLowerCase(),
                        );
                        if (dup) return 'A category with this name already exists';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Color',
                      style: Theme.of(context)
                          .textTheme
                          .labelLarge
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final c in kCategoryColorChoices)
                          GestureDetector(
                            onTap: () => setState(() => _color = c),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: c,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: _color.toARGB32() == c.toARGB32()
                                      ? scheme.onSurface
                                      : Colors.transparent,
                                  width: 2.5,
                                ),
                              ),
                              child: _color.toARGB32() == c.toARGB32()
                                  ? const Icon(
                                      Icons.check,
                                      size: 18,
                                      color: Colors.white,
                                    )
                                  : null,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Icon',
                      style: Theme.of(context)
                          .textTheme
                          .labelLarge
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final entry in kCategoryIconChoices.entries)
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => setState(() => _iconKey = entry.key),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: _iconKey == entry.key
                                    ? _color.withValues(alpha: 0.16)
                                    : scheme.surfaceContainerHighest
                                        .withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: _iconKey == entry.key
                                      ? _color
                                      : scheme.outlineVariant
                                          .withValues(alpha: 0.5),
                                  width: _iconKey == entry.key ? 1.6 : 1,
                                ),
                              ),
                              child: Icon(
                                entry.value,
                                size: 22,
                                color: _iconKey == entry.key
                                    ? _color
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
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
                    label: Text(widget.initial == null ? 'Add Category' : 'Save'),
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

/// Lists custom and built-in categories with Add, Edit, and Delete controls.
class ManageCategoriesScreen extends StatelessWidget {
  const ManageCategoriesScreen({super.key, required this.store});

  final TransactionStore store;

  Future<void> _delete(BuildContext context, TxCategory cat) async {
    final ok = await confirmDelete(
      context,
      cat.label,
      extra: 'Existing items using it will display under General.',
    );
    if (ok && context.mounted) {
      await runSafely(context, () => store.deleteCustomCategory(cat.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Categories'),
        actions: [
          TextButton.icon(
            onPressed: () => showCategoryEditorSheet(context, store),
            icon: const Icon(Icons.add),
            label: const Text('Add'),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final custom = store.customCategories;
          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 96),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                child: Text(
                  'CUSTOM CATEGORIES (${custom.length})',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.7,
                    color: scheme.primary,
                  ),
                ),
              ),
              if (custom.isEmpty)
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'No custom categories yet. Tap + to create your own (e.g. Petrol, Tuition, Maintenance).',
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              else
                Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (var i = 0; i < custom.length; i++) ...[
                        ListTile(
                          leading: CategoryBadge(category: custom[i], size: 40),
                          title: Text(
                            custom[i].label,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Edit ${custom[i].label}',
                                icon: const Icon(Icons.edit_outlined, size: 20),
                                onPressed: () => showCategoryEditorSheet(
                                  context,
                                  store,
                                  initial: custom[i],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Delete ${custom[i].label}',
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 20,
                                  color: debitRed,
                                ),
                                onPressed: () => _delete(context, custom[i]),
                              ),
                            ],
                          ),
                        ),
                        if (i != custom.length - 1)
                          const Divider(height: 1, indent: 64),
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                child: Text(
                  'DEFAULT CATEGORIES (${kCategories.length})',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.7,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (var i = 0; i < kCategories.length; i++) ...[
                      ListTile(
                        leading: CategoryBadge(category: kCategories[i], size: 38),
                        title: Text(
                          kCategories[i].label,
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                      ),
                      if (i != kCategories.length - 1)
                        const Divider(height: 1, indent: 64),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showCategoryEditorSheet(context, store),
        icon: const Icon(Icons.add),
        label: const Text('Add Category'),
      ),
    );
  }
}
