import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../common.dart';
import '../models.dart';
import '../store.dart';

final _amountFormatter = FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'));

String? _validateTitle(String? v) => (v == null || v.trim().isEmpty) ? 'Please enter a title' : null;

String? _validateAmount(String? v) {
  final n = double.tryParse(v ?? '');
  if (n == null) return 'Please enter a valid amount';
  return null;
}

class _DateTimeField extends StatelessWidget {
  const _DateTimeField({required this.value, required this.onChanged});

  final DateTime value;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () async {
        final picked = await pickDateTime(context, value);
        if (picked != null) onChanged(picked);
      },
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Date & time',
          prefixIcon: Icon(Icons.event),
        ),
        child: Text(dateTimeText(value)),
      ),
    );
  }
}

/// Add / edit a main transaction. Pops with a [MainTransaction] on save.
class MainTransactionForm extends StatefulWidget {
  const MainTransactionForm({super.key, this.initial});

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
  late DateTime _dateTime = widget.initial?.dateTime ?? DateTime.now();

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final initial = widget.initial;
    final result = MainTransaction(
      id: initial?.id ?? newId(),
      title: _title.text.trim(),
      amount: double.parse(_amount.text),
      note: _note.text.trim(),
      dateTime: _dateTime,
      items: initial?.items ?? const [],
    );
    Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.initial == null ? 'New Transaction' : 'Edit Transaction')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _title,
              autofocus: widget.initial == null,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Title', prefixIcon: Icon(Icons.title)),
              validator: _validateTitle,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [_amountFormatter],
              decoration: const InputDecoration(labelText: 'Amount', prefixText: '₹ ', prefixIcon: Icon(Icons.currency_rupee)),
              validator: _validateAmount,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _note,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Note (optional)', prefixIcon: Icon(Icons.notes)),
            ),
            const SizedBox(height: 16),
            _DateTimeField(value: _dateTime, onChanged: (d) => setState(() => _dateTime = d)),
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.check),
              label: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Add / edit a credit/debit entry. Pops with a [SubTransaction] on save.
class SubTransactionForm extends StatefulWidget {
  const SubTransactionForm({super.key, required this.store, this.initial});

  final TransactionStore store;
  final SubTransaction? initial;

  @override
  State<SubTransactionForm> createState() => _SubTransactionFormState();
}

class _SubTransactionFormState extends State<SubTransactionForm> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.initial?.title ?? '');
  late final _amount = TextEditingController(
      text: widget.initial == null ? '' : amountInput(widget.initial!.amount));
  late final _note = TextEditingController(text: widget.initial?.note ?? '');
  late DateTime _dateTime = widget.initial?.dateTime ?? DateTime.now();
  late EntryType _type = widget.initial?.type ?? EntryType.debit;

  /// Currently shown image: existing stored path or a newly picked temp path.
  late String? _imagePath = widget.initial?.imagePath;
  bool _imageIsNew = false;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 75,
      );
      if (file != null) {
        setState(() {
          _imagePath = file.path;
          _imageIsNew = true;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not pick image: $e')));
      }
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
      final result = SubTransaction(
        id: widget.initial?.id ?? newId(),
        title: _title.text.trim(),
        amount: double.parse(_amount.text),
        note: _note.text.trim(),
        dateTime: _dateTime,
        type: _type,
        imagePath: imagePath,
      );
      if (mounted) Navigator.pop(context, result);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save image: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = _imagePath;
    return Scaffold(
      appBar: AppBar(title: Text(widget.initial == null ? 'New Entry' : 'Edit Entry')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SegmentedButton<EntryType>(
              segments: const [
                ButtonSegment(value: EntryType.debit, label: Text('Debit'), icon: Icon(Icons.arrow_upward)),
                ButtonSegment(value: EntryType.credit, label: Text('Credit'), icon: Icon(Icons.arrow_downward)),
              ],
              selected: {_type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
              style: ButtonStyle(
                backgroundColor: WidgetStateProperty.resolveWith((states) {
                  if (!states.contains(WidgetState.selected)) return null;
                  return (_type == EntryType.credit ? creditGreen : debitRed).withValues(alpha: 0.18);
                }),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _title,
              autofocus: widget.initial == null,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Title', prefixIcon: Icon(Icons.title)),
              validator: _validateTitle,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [_amountFormatter],
              decoration: const InputDecoration(labelText: 'Amount', prefixText: '₹ ', prefixIcon: Icon(Icons.currency_rupee)),
              validator: _validateAmount,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _note,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Note (optional)', prefixIcon: Icon(Icons.notes)),
            ),
            const SizedBox(height: 16),
            _DateTimeField(value: _dateTime, onChanged: (d) => setState(() => _dateTime = d)),
            const SizedBox(height: 16),
            if (image != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(File(image), height: 180, fit: BoxFit.cover),
              ),
              TextButton.icon(
                onPressed: () => setState(() {
                  _imagePath = null;
                  _imageIsNew = false;
                }),
                icon: const Icon(Icons.delete_outline, color: debitRed),
                label: const Text('Remove image', style: TextStyle(color: debitRed)),
              ),
            ],
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickImage(ImageSource.camera),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text('Camera'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Gallery'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.check),
              label: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
