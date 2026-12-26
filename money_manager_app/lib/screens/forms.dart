import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../common.dart';
import '../models.dart';
import '../store.dart';
import '../widgets/amount_calculator.dart';
import '../widgets/node_picker.dart';
import 'categories_screen.dart';

final _amountFormatter =
    FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'));

const _quickAmounts = [100, 500, 1000, 5000];

String? _validateTitle(String? v) =>
    (v == null || v.trim().isEmpty) ? 'Please enter a title' : null;

String? _validateAmount(String? v) {
  final n = double.tryParse(v ?? '');
  if (n == null) return 'Please enter a valid amount';
  return null;
}

String? _validatePositiveAmount(String? v) {
  final n = double.tryParse(v ?? '');
  if (n == null || n <= 0) return 'Please enter an amount greater than 0';
  return null;
}

String? _validateOptionalBudget(String? v) {
  final raw = (v ?? '').trim();
  if (raw.isEmpty) return null;
  final n = double.tryParse(raw);
  if (n == null || n <= 0) return 'Budget limit must be greater than 0';
  return null;
}

class _DateTimeField extends StatelessWidget {
  const _DateTimeField({required this.value, required this.onChanged});

  final DateTime value;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () async {
        final picked = await pickDateTime(context, value);
        if (picked != null) onChanged(picked);
      },
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Date & time',
          prefixIcon: Icon(Icons.event_outlined),
        ),
        child: Text(dateTimeText(value)),
      ),
    );
  }
}

Widget _calculatorSuffix(
  BuildContext context,
  TextEditingController controller,
) =>
    IconButton(
      tooltip: 'Calculator',
      icon: const Icon(Icons.calculate_outlined),
      onPressed: () async {
        final result = await showAmountCalculator(
          context,
          initialText: controller.text,
        );
        if (result != null) {
          controller.text = result;
          controller.selection = TextSelection.collapsed(offset: result.length);
        }
      },
    );

class _QuickAmountRow extends StatelessWidget {
  const _QuickAmountRow({required this.controller});

  final TextEditingController controller;

  void _add(int delta) {
    final current = double.tryParse(controller.text.trim()) ?? 0;
    final next = current + delta;
    controller.text = amountInput(next);
    controller.selection = TextSelection.collapsed(offset: controller.text.length);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        for (var i = 0; i < _quickAmounts.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _add(_quickAmounts[i]),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.65),
                  ),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '+₹${_quickAmounts[i]}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _CategoryDropdown extends StatelessWidget {
  const _CategoryDropdown({
    required this.store,
    required this.selectedId,
    required this.onChanged,
  });

  final TransactionStore store;
  final String selectedId;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final cats = allCategories;
        final safeValue =
            cats.any((c) => c.id == selectedId) ? selectedId : kCategories.first.id;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                key: ValueKey('cat_dd_${cats.length}_$safeValue'),
                initialValue: safeValue,
                isExpanded: true,
                itemHeight: 52,
                menuMaxHeight: 380,
                borderRadius: BorderRadius.circular(16),
                decoration: const InputDecoration(
                  labelText: 'Category',
                  prefixIcon: Icon(Icons.category_outlined),
                ),
                selectedItemBuilder: (context) => [
                  for (final cat in cats)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Row(
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: cat.color.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Icon(cat.icon, size: 14, color: cat.color),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              cat.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: cat.color,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                items: [
                  for (final cat in cats)
                    DropdownMenuItem(
                      value: cat.id,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: cat.color.withValues(
                            alpha: cat.id == safeValue ? 0.16 : 0.07,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: cat.color.withValues(
                              alpha: cat.id == safeValue ? 0.6 : 0.22,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: cat.color.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(cat.icon, size: 16, color: cat.color),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                cat.label,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                  color: cat.color,
                                ),
                              ),
                            ),
                            if (cat.id == safeValue)
                              Icon(
                                Icons.check_circle_rounded,
                                size: 17,
                                color: cat.color,
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
                onChanged: (id) {
                  if (id != null) onChanged(id);
                },
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'Add category',
              icon: const Icon(Icons.add),
              onPressed: () async {
                final created = await showCategoryEditorSheet(context, store);
                if (created != null) onChanged(created.id);
              },
            ),
          ],
        );
      },
    );
  }
}

class _PaymentModeRow extends StatelessWidget {
  const _PaymentModeRow({
    required this.selected,
    required this.onChanged,
  });

  final PaymentMode selected;
  final ValueChanged<PaymentMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Payment Mode',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var i = 0; i < PaymentMode.values.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: _PaymentModeChip(
                  mode: PaymentMode.values[i],
                  selected: selected == PaymentMode.values[i],
                  scheme: scheme,
                  onTap: () => onChanged(PaymentMode.values[i]),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _PaymentModeChip extends StatelessWidget {
  const _PaymentModeChip({
    required this.mode,
    required this.selected,
    required this.scheme,
    required this.onTap,
  });

  final PaymentMode mode;
  final bool selected;
  final ColorScheme scheme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = mode.color;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.16)
              : accent.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? accent : accent.withValues(alpha: 0.28),
            width: selected ? 1.6 : 1,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                mode.icon,
                size: 16,
                color: selected ? accent : accent.withValues(alpha: 0.8),
              ),
              const SizedBox(width: 4),
              Text(
                mode.label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                  color: selected ? accent : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<TreeNodeLocation> _resolveTargetNode(
  TransactionStore store,
  TreeNodeLocation loc, {
  required String title,
  required DateTime dateTime,
  required String categoryId,
}) async {
  if (!loc.isNewNode) return loc;
  final id = newId();
  if (loc.mainId.isEmpty) {
    await store.addMain(
      MainTransaction(
        id: id,
        title: title,
        amount: 0,
        dateTime: dateTime,
        categoryId: categoryId,
      ),
    );
    return TreeNodeLocation(mainId: id, label: title);
  }
  await store.addSub(
    loc.mainId,
    SubTransaction(
      id: id,
      title: title,
      amount: 0,
      dateTime: dateTime,
      type: EntryType.debit,
      categoryId: categoryId,
    ),
    parentId: loc.parentId,
  );
  return TreeNodeLocation(
    mainId: loc.mainId,
    parentPath: [...loc.parentPath, id],
    label: '${loc.label} › $title',
  );
}

class _NodeSelectorTile extends StatelessWidget {
  const _NodeSelectorTile({
    required this.label,
    required this.placeholder,
    required this.value,
    required this.icon,
    required this.accentColor,
    required this.onTap,
    this.liveTitle = '',
    this.errorText,
  });

  final String label;
  final String placeholder;
  final TreeNodeLocation? value;
  final IconData icon;
  final Color accentColor;
  final VoidCallback onTap;
  final String liveTitle;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = value?.displayLabel(liveTitle) ?? placeholder;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: label,
              errorText: errorText,
              prefixIcon: Icon(icon, color: accentColor),
              suffixIcon: const Icon(Icons.chevron_right_rounded),
            ),
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: value == null
                    ? scheme.onSurfaceVariant
                    : (value!.isNewNode ? accentColor : scheme.onSurface),
                fontWeight: value == null ? FontWeight.normal : FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

enum _EntryFormMode {
  debit('Debit', Icons.arrow_upward_rounded, debitRed),
  credit('Credit', Icons.arrow_downward_rounded, creditGreen),
  send('Send', Icons.call_made_rounded, brandPrimary),
  receive('Receive', Icons.call_received_rounded, Color(0xFF0EA5E9));

  const _EntryFormMode(this.label, this.icon, this.color);
  final String label;
  final IconData icon;
  final Color color;

  bool get isTransferMode => this == send || this == receive;
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final _EntryFormMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = mode.color;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            color: selected
                ? color.withValues(alpha: 0.16)
                : scheme.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? color : scheme.outlineVariant.withValues(alpha: 0.6),
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                mode.icon,
                size: 19,
                color: selected ? color : scheme.onSurfaceVariant,
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  mode.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                    color: selected ? color : scheme.onSurfaceVariant,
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

Future<String?> _pickCompressedImage(
  BuildContext context,
  ImageSource source,
) async {
  try {
    final file = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 75,
    );
    return file?.path;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not pick image: $e')),
      );
    }
    return null;
  }
}

class _ImageAttachmentSection extends StatelessWidget {
  const _ImageAttachmentSection({
    required this.imagePath,
    required this.onPickCamera,
    required this.onPickGallery,
    required this.onRemove,
  });

  final String? imagePath;
  final VoidCallback onPickCamera;
  final VoidCallback onPickGallery;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final path = imagePath;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (path != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              children: [
                Image.file(
                  File(path),
                  width: double.infinity,
                  height: 180,
                  fit: BoxFit.cover,
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: Material(
                    color: Colors.black54,
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: 'Remove image',
                      icon: const Icon(
                        Icons.delete_outline,
                        color: Colors.white,
                        size: 20,
                      ),
                      onPressed: onRemove,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onPickCamera,
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Camera'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onPickGallery,
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Gallery'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Add / edit a main transaction. Pops with a [MainTransaction] on save.
class MainTransactionForm extends StatefulWidget {
  const MainTransactionForm({super.key, required this.store, this.initial});

  final TransactionStore store;
  final MainTransaction? initial;

  @override
  State<MainTransactionForm> createState() => _MainTransactionFormState();
}

class _MainTransactionFormState extends State<MainTransactionForm> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.initial?.title ?? '');
  late final _amount = TextEditingController(
      text: widget.initial == null ? '' : amountInput(widget.initial!.amount));
  late final _note = TextEditingController(text: widget.initial?.note ?? '');
  late final _budget = TextEditingController(
    text: widget.initial?.budgetLimit == null
        ? ''
        : amountInput(widget.initial!.budgetLimit!),
  );
  late DateTime _dateTime = widget.initial?.dateTime ?? DateTime.now();
  late String _categoryId = widget.initial?.categoryId ?? 'general';
  late PaymentMode _paymentMode = widget.initial?.paymentMode ?? PaymentMode.upi;
  late String? _imagePath = widget.initial?.imagePath;
  bool _imageIsNew = false;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _note.dispose();
    _budget.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    final path = await _pickCompressedImage(context, source);
    if (path != null && mounted) {
      setState(() {
        _imagePath = path;
        _imageIsNew = true;
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      var imagePath = _imagePath;
      if (imagePath != null && _imageIsNew) {
        imagePath = await widget.store.saveImage(imagePath);
      }
      final initial = widget.initial;
      final budgetRaw = _budget.text.trim();
      final result = MainTransaction(
        id: initial?.id ?? newId(),
        title: _title.text.trim(),
        amount: double.parse(_amount.text),
        note: _note.text.trim(),
        dateTime: _dateTime,
        categoryId: _categoryId,
        paymentMode: _paymentMode,
        budgetLimit: budgetRaw.isEmpty ? null : double.parse(budgetRaw),
        isPinned: initial?.isPinned ?? false,
        isArchived: initial?.isArchived ?? false,
        imagePath: imagePath,
        items: initial?.items ?? const [],
      );
      if (mounted) Navigator.pop(context, result);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save image: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.initial == null;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          isNew ? 'Add New Transaction' : 'Edit Transaction',
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            TextFormField(
              controller: _title,
              autofocus: isNew,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Title',
                prefixIcon: Icon(Icons.title),
              ),
              validator: _validateTitle,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amount,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [_amountFormatter],
              decoration: InputDecoration(
                labelText: 'Amount',
                prefixText: '₹ ',
                prefixIcon: const Icon(Icons.currency_rupee),
                suffixIcon: _calculatorSuffix(context, _amount),
              ),
              validator: _validateAmount,
            ),
            const SizedBox(height: 8),
            _QuickAmountRow(controller: _amount),
            if (isNew) ...[
              const SizedBox(height: 16),
              _PaymentModeRow(
                selected: _paymentMode,
                onChanged: (mode) => setState(() => _paymentMode = mode),
              ),
            ],
            const SizedBox(height: 16),
            TextFormField(
              controller: _note,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                prefixIcon: Icon(Icons.notes),
              ),
            ),
            const SizedBox(height: 16),
            _CategoryDropdown(
              store: widget.store,
              selectedId: _categoryId,
              onChanged: (id) => setState(() => _categoryId = id),
            ),
            const SizedBox(height: 16),
            _DateTimeField(
              value: _dateTime,
              onChanged: (d) => setState(() => _dateTime = d),
            ),
            const SizedBox(height: 16),
            _ImageAttachmentSection(
              imagePath: _imagePath,
              onPickCamera: () => _pickImage(ImageSource.camera),
              onPickGallery: () => _pickImage(ImageSource.gallery),
              onRemove: () => setState(() {
                _imagePath = null;
                _imageIsNew = false;
              }),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _budget,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [_amountFormatter],
              decoration: InputDecoration(
                labelText: 'Target / Budget Limit (optional)',
                hintText: 'e.g. 50000',
                prefixText: '₹ ',
                prefixIcon: const Icon(Icons.track_changes_rounded),
                helperText: 'Shows progress bar & alerts at 80% and 100%',
                suffixIcon: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _budget,
                  builder: (_, val, _) => val.text.isEmpty
                      ? const SizedBox.shrink()
                      : IconButton(
                          tooltip: 'Clear budget limit',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => _budget.clear(),
                        ),
                ),
              ),
              validator: _validateOptionalBudget,
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check),
            label: const Text('Save'),
          ),
        ),
      ),
    );
  }
}

/// Add / edit a credit/debit entry, or create a Send/Receive transfer directly
/// when adding inside a [currentLocation].
class SubTransactionForm extends StatefulWidget {
  const SubTransactionForm({
    super.key,
    required this.store,
    this.initial,
    this.prefill,
    this.currentLocation,
  });

  final TransactionStore store;
  final SubTransaction? initial;

  /// Optional preset values (e.g. from Duplicate Entry) when adding a new entry.
  final SubTransaction? prefill;

  /// Current transaction/entry location when adding a new entry. Enables the
  /// inline `Send` and `Receive` transfer modes.
  final TreeNodeLocation? currentLocation;

  @override
  State<SubTransactionForm> createState() => _SubTransactionFormState();
}

class _SubTransactionFormState extends State<SubTransactionForm> {
  final _formKey = GlobalKey<FormState>();
  SubTransaction? get _seed => widget.initial ?? widget.prefill;
  late final _title = TextEditingController(text: _seed?.title ?? '');
  late final _amount = TextEditingController(
    text: widget.initial != null
        ? amountInput(widget.initial!.amount)
        : (widget.prefill != null
            ? amountInput(widget.prefill!.effectiveAmount)
            : ''),
  );
  late final _note = TextEditingController(text: _seed?.note ?? '');
  late DateTime _dateTime = widget.initial?.dateTime ?? DateTime.now();
  late _EntryFormMode _mode = _seed?.isCredit == true
      ? _EntryFormMode.credit
      : _EntryFormMode.debit;
  late String _categoryId = _seed?.categoryId ?? 'general';
  late PaymentMode _paymentMode = _seed?.paymentMode ?? PaymentMode.upi;

  TreeNodeLocation? _targetLocation;
  String? _targetError;

  /// Currently shown image: existing stored path or a newly picked temp path.
  late String? _imagePath = widget.initial?.imagePath;
  bool _imageIsNew = false;
  bool _saving = false;

  /// When the entry has nested entries, its amount is calculated automatically.
  bool get _autoAmount => widget.initial?.hasChildren ?? false;
  bool get _isEditingTransfer => widget.initial?.isTransfer ?? false;
  bool get _canInlineTransfer =>
      widget.initial == null && widget.currentLocation != null;

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    final path = await _pickCompressedImage(context, source);
    if (path != null && mounted) {
      setState(() {
        _imagePath = path;
        _imageIsNew = true;
      });
    }
  }

  Future<void> _pickTarget() async {
    final picked = await showTreeNodePicker(
      context,
      widget.store,
      title: _mode == _EntryFormMode.send ? 'Send To' : 'Receive From',
      exclude: widget.currentLocation,
    );
    if (picked != null && mounted) {
      setState(() {
        _targetLocation = picked;
        _targetError = null;
      });
    }
  }

  Future<void> _save() async {
    if (_mode.isTransferMode && _targetLocation == null) {
      setState(() {
        _targetError = _mode == _EntryFormMode.send
            ? 'Please choose a destination'
            : 'Please choose a source';
      });
    }
    if (!_formKey.currentState!.validate()) return;
    if (_mode.isTransferMode && _targetLocation == null) return;

    setState(() => _saving = true);
    try {
      var imagePath = _imagePath;
      if (imagePath != null && _imageIsNew) {
        imagePath = await widget.store.saveImage(imagePath);
      }

      if (_mode.isTransferMode && _canInlineTransfer) {
        final cur = widget.currentLocation!;
        final target = await _resolveTargetNode(
          widget.store,
          _targetLocation!,
          title: _title.text.trim(),
          dateTime: _dateTime,
          categoryId: _categoryId,
        );
        final from = _mode == _EntryFormMode.send ? cur : target;
        final to = _mode == _EntryFormMode.send ? target : cur;
        await widget.store.addTransfer(
          from: from,
          to: to,
          amount: double.parse(_amount.text),
          title: _title.text.trim(),
          note: _note.text.trim(),
          dateTime: _dateTime,
          categoryId: _categoryId,
          paymentMode: _paymentMode,
          imagePath: imagePath,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                _mode == _EntryFormMode.send
                    ? 'Sent ${money(double.parse(_amount.text))} to ${target.label}'
                    : 'Received ${money(double.parse(_amount.text))} from ${target.label}',
              ),
              backgroundColor: creditGreen,
            ),
          );
          Navigator.pop(context);
        }
        return;
      }

      final type = _mode == _EntryFormMode.credit
          ? EntryType.credit
          : EntryType.debit;
      final result = SubTransaction(
        id: widget.initial?.id ?? newId(),
        title: _title.text.trim(),
        amount: _autoAmount ? widget.initial!.amount : double.parse(_amount.text),
        note: _note.text.trim(),
        dateTime: _dateTime,
        type: _isEditingTransfer ? widget.initial!.type : type,
        categoryId: _categoryId,
        paymentMode: _paymentMode,
        imagePath: imagePath,
        transferId: widget.initial?.transferId,
        transferPeerLabel: widget.initial?.transferPeerLabel,
      );
      if (mounted) Navigator.pop(context, result);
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
    final isNew = widget.initial == null;

    return Scaffold(
      appBar: AppBar(
        title: Text(isNew ? 'Add New Entry' : 'Edit Entry'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            if (_isEditingTransfer)
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: brandPrimary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: brandPrimary.withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.swap_horiz_rounded, color: scheme.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Transfer entry • Changes sync to both sides (${widget.initial!.isCredit ? 'From' : 'To'} ${widget.initial!.transferPeerLabel ?? ''})',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else if (_canInlineTransfer)
              Row(
                children: [
                  _ModeButton(
                    mode: _EntryFormMode.debit,
                    selected: _mode == _EntryFormMode.debit,
                    onTap: () => setState(() {
                      _mode = _EntryFormMode.debit;
                      _targetError = null;
                    }),
                  ),
                  const SizedBox(width: 8),
                  _ModeButton(
                    mode: _EntryFormMode.credit,
                    selected: _mode == _EntryFormMode.credit,
                    onTap: () => setState(() {
                      _mode = _EntryFormMode.credit;
                      _targetError = null;
                    }),
                  ),
                  const SizedBox(width: 8),
                  _ModeButton(
                    mode: _EntryFormMode.send,
                    selected: _mode == _EntryFormMode.send,
                    onTap: () => setState(() {
                      _mode = _EntryFormMode.send;
                      _targetError = null;
                    }),
                  ),
                  const SizedBox(width: 8),
                  _ModeButton(
                    mode: _EntryFormMode.receive,
                    selected: _mode == _EntryFormMode.receive,
                    onTap: () => setState(() {
                      _mode = _EntryFormMode.receive;
                      _targetError = null;
                    }),
                  ),
                ],
              )
            else
              Row(
                children: [
                  _ModeButton(
                    mode: _EntryFormMode.debit,
                    selected: _mode == _EntryFormMode.debit,
                    onTap: () => setState(() => _mode = _EntryFormMode.debit),
                  ),
                  const SizedBox(width: 12),
                  _ModeButton(
                    mode: _EntryFormMode.credit,
                    selected: _mode == _EntryFormMode.credit,
                    onTap: () => setState(() => _mode = _EntryFormMode.credit),
                  ),
                ],
              ),
            if (_mode.isTransferMode && _canInlineTransfer) ...[
              const SizedBox(height: 16),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _title,
                builder: (_, val, _) => _NodeSelectorTile(
                  label:
                      _mode == _EntryFormMode.send ? 'Send To' : 'Receive From',
                  placeholder: 'Select transaction or nested entry',
                  value: _targetLocation,
                  liveTitle: val.text,
                  icon: _mode == _EntryFormMode.send
                      ? Icons.call_made_rounded
                      : Icons.call_received_rounded,
                  accentColor: _mode.color,
                  errorText: _targetError,
                  onTap: _pickTarget,
                ),
              ),
            ],
            const SizedBox(height: 18),
            TextFormField(
              controller: _title,
              autofocus: isNew && !_mode.isTransferMode,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: (_mode.isTransferMode &&
                        !(_targetLocation?.isNewNode ?? false))
                    ? 'Title (optional)'
                    : 'Title',
                hintText: (_mode.isTransferMode &&
                        !(_targetLocation?.isNewNode ?? false))
                    ? (_mode == _EntryFormMode.send
                        ? 'Auto: To ${_targetLocation?.label ?? '...'}'
                        : 'Auto: From ${_targetLocation?.label ?? '...'}')
                    : null,
                prefixIcon: const Icon(Icons.title),
              ),
              validator: (_mode.isTransferMode &&
                      !(_targetLocation?.isNewNode ?? false))
                  ? null
                  : _validateTitle,
            ),
            const SizedBox(height: 16),
            if (_autoAmount)
              InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Amount (auto)',
                  prefixIcon: Icon(Icons.lock_outline),
                ),
                child: Text(
                  '${money(widget.initial!.effectiveAmount)}  •  from ${widget.initial!.descendantCount} nested entries',
                ),
              )
            else ...[
              TextFormField(
                controller: _amount,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [_amountFormatter],
                decoration: InputDecoration(
                  labelText: 'Amount',
                  prefixText: '₹ ',
                  prefixIcon: const Icon(Icons.currency_rupee),
                  suffixIcon: _calculatorSuffix(context, _amount),
                ),
                validator: _mode.isTransferMode
                    ? _validatePositiveAmount
                    : _validateAmount,
              ),
              const SizedBox(height: 8),
              _QuickAmountRow(controller: _amount),
            ],
            if (isNew) ...[
              const SizedBox(height: 16),
              _PaymentModeRow(
                selected: _paymentMode,
                onChanged: (mode) => setState(() => _paymentMode = mode),
              ),
            ],
            const SizedBox(height: 16),
            TextFormField(
              controller: _note,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                prefixIcon: Icon(Icons.notes),
              ),
            ),
            const SizedBox(height: 16),
            _CategoryDropdown(
              store: widget.store,
              selectedId: _categoryId,
              onChanged: (id) => setState(() => _categoryId = id),
            ),
            const SizedBox(height: 16),
            _DateTimeField(
              value: _dateTime,
              onChanged: (d) => setState(() => _dateTime = d),
            ),
            const SizedBox(height: 16),
            _ImageAttachmentSection(
              imagePath: _imagePath,
              onPickCamera: () => _pickImage(ImageSource.camera),
              onPickGallery: () => _pickImage(ImageSource.gallery),
              onRemove: () => setState(() {
                _imagePath = null;
                _imageIsNew = false;
              }),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    _mode.isTransferMode
                        ? Icons.swap_horiz_rounded
                        : Icons.check,
                  ),
            label: Text(
              _mode == _EntryFormMode.send
                  ? 'Send Transfer'
                  : _mode == _EntryFormMode.receive
                      ? 'Receive Transfer'
                      : 'Save',
            ),
          ),
        ),
      ),
    );
  }
}

/// Standalone screen to transfer money between any two transactions or nested
/// entries in the store.
class TransferForm extends StatefulWidget {
  const TransferForm({
    super.key,
    required this.store,
    this.initialFrom,
    this.initialTo,
  });

  final TransactionStore store;
  final TreeNodeLocation? initialFrom;
  final TreeNodeLocation? initialTo;

  @override
  State<TransferForm> createState() => _TransferFormState();
}

class _TransferFormState extends State<TransferForm> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late TreeNodeLocation? _from = widget.initialFrom;
  late TreeNodeLocation? _to = widget.initialTo;
  DateTime _dateTime = DateTime.now();
  String _categoryId = 'general';
  String? _imagePath;
  String? _fromError;
  String? _toError;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    final path = await _pickCompressedImage(context, source);
    if (path != null && mounted) {
      setState(() => _imagePath = path);
    }
  }

  Future<void> _pickFrom() async {
    final picked = await showTreeNodePicker(
      context,
      widget.store,
      title: 'Transfer From (Debit)',
      exclude: _to,
    );
    if (picked != null && mounted) {
      setState(() {
        _from = picked;
        _fromError = null;
      });
    }
  }

  Future<void> _pickTo() async {
    final picked = await showTreeNodePicker(
      context,
      widget.store,
      title: 'Transfer To (Credit)',
      exclude: _from,
    );
    if (picked != null && mounted) {
      setState(() {
        _to = picked;
        _toError = null;
      });
    }
  }

  void _swap() {
    setState(() {
      final tmp = _from;
      _from = _to;
      _to = tmp;
      _fromError = null;
      _toError = null;
    });
  }

  Future<void> _submit() async {
    var hasErr = false;
    if (_from == null) {
      _fromError = 'Please select source';
      hasErr = true;
    }
    if (_to == null) {
      _toError = 'Please select destination';
      hasErr = true;
    }
    if (_from != null && _to != null && _from!.sameAs(_to!)) {
      _toError = 'Destination must be different from source';
      hasErr = true;
    }
    setState(() {});
    if (!_formKey.currentState!.validate() || hasErr) return;

    setState(() => _saving = true);
    try {
      String? savedImagePath;
      if (_imagePath != null) {
        savedImagePath = await widget.store.saveImage(_imagePath!);
      }
      final amt = double.parse(_amount.text);
      final titleText = _title.text.trim();
      final resolvedFrom = await _resolveTargetNode(
        widget.store,
        _from!,
        title: titleText,
        dateTime: _dateTime,
        categoryId: _categoryId,
      );
      final resolvedTo = await _resolveTargetNode(
        widget.store,
        _to!,
        title: titleText,
        dateTime: _dateTime,
        categoryId: _categoryId,
      );
      await widget.store.addTransfer(
        from: resolvedFrom,
        to: resolvedTo,
        amount: amt,
        title: titleText,
        note: _note.text.trim(),
        dateTime: _dateTime,
        categoryId: _categoryId,
        imagePath: savedImagePath,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Transferred ${money(amt)}: ${resolvedFrom.label} → ${resolvedTo.label}',
            ),
            backgroundColor: creditGreen,
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Transfer failed: $e'), backgroundColor: debitRed),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Transfer')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _title,
              builder: (_, val, _) => _NodeSelectorTile(
                label: 'From (Debit)',
                placeholder: 'Select source transaction or entry',
                value: _from,
                liveTitle: val.text,
                icon: Icons.call_made_rounded,
                accentColor: debitRed,
                errorText: _fromError,
                onTap: _pickFrom,
              ),
            ),
            const SizedBox(height: 6),
            Center(
              child: IconButton.filledTonal(
                tooltip: 'Swap',
                icon: const Icon(Icons.swap_vert_rounded),
                onPressed: _swap,
              ),
            ),
            const SizedBox(height: 6),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _title,
              builder: (_, val, _) => _NodeSelectorTile(
                label: 'To (Credit)',
                placeholder: 'Select destination transaction or entry',
                value: _to,
                liveTitle: val.text,
                icon: Icons.call_received_rounded,
                accentColor: creditGreen,
                errorText: _toError,
                onTap: _pickTo,
              ),
            ),
            const SizedBox(height: 18),
            TextFormField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Title',
                prefixIcon: Icon(Icons.title),
              ),
              validator: _validateTitle,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amount,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [_amountFormatter],
              decoration: InputDecoration(
                labelText: 'Amount',
                prefixText: '₹ ',
                prefixIcon: const Icon(Icons.currency_rupee),
                suffixIcon: _calculatorSuffix(context, _amount),
              ),
              validator: _validatePositiveAmount,
            ),
            const SizedBox(height: 8),
            _QuickAmountRow(controller: _amount),
            const SizedBox(height: 16),
            TextFormField(
              controller: _note,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                prefixIcon: Icon(Icons.notes),
              ),
            ),
            const SizedBox(height: 16),
            _CategoryDropdown(
              store: widget.store,
              selectedId: _categoryId,
              onChanged: (id) => setState(() => _categoryId = id),
            ),
            const SizedBox(height: 16),
            _DateTimeField(
              value: _dateTime,
              onChanged: (d) => setState(() => _dateTime = d),
            ),
            const SizedBox(height: 16),
            _ImageAttachmentSection(
              imagePath: _imagePath,
              onPickCamera: () => _pickImage(ImageSource.camera),
              onPickGallery: () => _pickImage(ImageSource.gallery),
              onRemove: () => setState(() => _imagePath = null),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _saving ? null : _submit,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.swap_horiz_rounded),
            label: const Text('Transfer'),
          ),
        ),
      ),
    );
  }
}
