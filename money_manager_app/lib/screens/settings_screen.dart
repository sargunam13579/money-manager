import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../common.dart';
import '../models.dart';
import '../services/export_service.dart';
import '../services/reminder_service.dart';
import '../store.dart';
import 'categories_screen.dart';
import 'lock_screen.dart';
import 'recurring_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.store});

  final TransactionStore store;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;

  Future<void> _runBusy(Future<void> Function() task) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await task();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: debitRed),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportPdf() => _runBusy(() async {
        final bytes = await buildPdfBytes(
          widget.store.items,
          reportTitle: 'Full Account Statement',
        );
        final stamp = DateTime.now().toIso8601String().sliceSafe(10);
        await shareBytesAsFile(
          fileName: 'money_manager_$stamp.pdf',
          bytes: bytes,
          subject: 'Money Manager — PDF Statement',
        );
      });

  Future<void> _exportCsv() => _runBusy(() async {
        final csv = buildCsv(widget.store.items);
        final stamp = DateTime.now().toIso8601String().sliceSafe(10);
        await shareBytesAsFile(
          fileName: 'money_manager_$stamp.csv',
          bytes: utf8.encode(csv),
          subject: 'Money Manager — CSV Export',
        );
      });

  Future<void> _exportJsonBackup() => _runBusy(() async {
        final json = await widget.store.exportBackupJson();
        final stamp = DateTime.now().toIso8601String().sliceSafe(10);
        await shareBytesAsFile(
          fileName: 'money_manager_backup_$stamp.json',
          bytes: utf8.encode(json),
          subject: 'Money Manager — Backup',
        );
      });

  Future<void> _restoreJsonBackup() => _runBusy(() async {
        final picked = await FilePicker.pickFile(
          dialogTitle: 'Select backup JSON file',
          type: FileType.any,
        );
        if (picked == null || !mounted) return;

        final bytes = await picked.readAsBytes();
        final rawJson = utf8.decode(bytes);
        if (!mounted) return;

        final choice = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Restore Backup'),
            content: Text(
              'Selected: ${picked.name}\n\n'
              'Choose whether to merge new transactions or replace all current data.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Merge'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: debitRed,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 42),
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Replace All'),
              ),
            ],
          ),
        );
        if (choice == null || !mounted) return;

        final count = await widget.store.importBackupJson(
          rawJson,
          replaceAll: choice,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                choice
                    ? 'Restored $count transaction(s) (replaced all).'
                    : 'Merged $count new transaction(s).',
              ),
              backgroundColor: creditGreen,
            ),
          );
        }
      });

  Future<void> _toggleAppLock(bool enable) async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    if (enable) {
      final pin = await Navigator.push<String>(
        context,
        MaterialPageRoute(builder: (_) => const PinSetupScreen()),
      );
      if (pin != null && mounted) {
        await runSafely(context, () => widget.store.setAppPin(pin));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('App Lock enabled'),
              backgroundColor: creditGreen,
            ),
          );
        }
      }
      return;
    }

    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PinVerifyScreen(
          store: widget.store,
          title: 'Disable App Lock',
          subtitle: 'Enter your current 4-digit PIN to turn off App Lock',
        ),
      ),
    );
    if (ok == true && mounted) {
      await runSafely(context, () => widget.store.disableAppLock());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('App Lock disabled')),
        );
      }
    }
  }

  Future<void> _changePin() async {
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PinVerifyScreen(
          store: widget.store,
          title: 'Verify Current PIN',
          subtitle: 'Enter your current 4-digit PIN',
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final nextPin = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const PinSetupScreen(isChange: true)),
    );
    if (nextPin != null && mounted) {
      await runSafely(context, () => widget.store.setAppPin(nextPin));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('App PIN updated'),
            backgroundColor: creditGreen,
          ),
        );
      }
    }
  }

  Future<void> _toggleBiometric(bool enable) async {
    if (!enable) {
      await runSafely(context, () => widget.store.setBiometricEnabled(false));
      return;
    }
    var supported = false;
    try {
      final auth = LocalAuthentication();
      supported = await auth.isDeviceSupported() || await auth.canCheckBiometrics;
    } catch (_) {
      supported = false;
    }
    if (!mounted) return;
    if (!supported) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Biometric / Fingerprint is not available on this device.'),
          backgroundColor: debitRed,
        ),
      );
      return;
    }
    await runSafely(context, () => widget.store.setBiometricEnabled(true));
  }

  String _formatReminderTime(BuildContext context, int hour, int minute) =>
      TimeOfDay(hour: hour, minute: minute).format(context);

  Future<void> _toggleDailyReminder(bool enable) async {
    if (enable && !widget.store.inMemory) {
      final granted = await ReminderService.requestPermission();
      if (!mounted) return;
      if (!granted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Notification permission is required for reminders.'),
            backgroundColor: debitRed,
          ),
        );
        return;
      }
    }
    await runSafely(
      context,
      () => widget.store.setDailyReminder(enabled: enable),
    );
  }

  Future<void> _pickReminderTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: widget.store.dailyReminderHour,
        minute: widget.store.dailyReminderMinute,
      ),
    );
    if (picked == null || !mounted) return;
    await runSafely(
      context,
      () => widget.store.setDailyReminder(
        enabled: true,
        hour: picked.hour,
        minute: picked.minute,
      ),
    );
  }

  Future<void> _editCategoryBudgets() async {
    final saved = await showModalBottomSheet<Map<String, double>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) =>
          _CategoryBudgetsSheet(initial: widget.store.categoryBudgets),
    );
    if (saved != null && mounted) {
      await runSafely(
        context,
        () => widget.store.setCategoryBudgets(saved),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
          children: [
            if (_busy) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 10),
            ],

            // Appearance
            const _SectionHeader(title: 'Appearance'),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Theme Mode',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<ThemeMode>(
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.system,
                            label: Text('System'),
                            icon: Icon(Icons.brightness_auto_outlined),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            label: Text('Light'),
                            icon: Icon(Icons.light_mode_outlined),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            label: Text('Dark'),
                            icon: Icon(Icons.dark_mode_outlined),
                          ),
                        ],
                        selected: {widget.store.themeMode},
                        onSelectionChanged: (s) => runSafely(
                          context,
                          () => widget.store.setThemeMode(s.first),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Categories
            const _SectionHeader(title: 'Categories'),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: const _IconBox(
                  icon: Icons.category_outlined,
                  color: Color(0xFFF97316),
                ),
                title: const Text('Manage Categories'),
                subtitle: Text(
                  '${widget.store.customCategories.length} custom • ${widget.store.categories.length} total',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ManageCategoriesScreen(store: widget.store),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Monthly Budgets
            const _SectionHeader(title: 'Monthly Budgets'),
            Builder(
              builder: (context) {
                final now = DateTime.now();
                final catBudgets = widget.store.categoryBudgets;
                final monthDebits = widget.store.monthlyCategoryDebits(now);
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

                return Card(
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
                                      fontSize: 15.5,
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
                                budgetedCategories.isEmpty
                                    ? 'Set Limits'
                                    : 'Edit',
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
                          for (var i = 0;
                              i < budgetedCategories.length;
                              i++) ...[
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
                );
              },
            ),
            const SizedBox(height: 16),

            // Automation & Templates
            const _SectionHeader(title: 'Automation & Templates'),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    leading: const _IconBox(
                      icon: Icons.repeat_rounded,
                      color: Color(0xFF0EA5E9),
                    ),
                    title: const Text('Recurring Entries & Reminders'),
                    subtitle: Text(
                      '${widget.store.recurringRules.length} rule(s) configured',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => RecurringScreen(store: widget.store),
                      ),
                    ),
                  ),
                  const Divider(height: 1, indent: 64),
                  ListTile(
                    leading: const _IconBox(
                      icon: Icons.bolt_rounded,
                      color: Color(0xFFF59E0B),
                    ),
                    title: const Text('Quick Templates'),
                    subtitle: Text(
                      '${widget.store.templates.length} saved template(s)',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => TemplatesScreen(store: widget.store),
                      ),
                    ),
                  ),
                  const Divider(height: 1, indent: 64),
                  SwitchListTile(
                    secondary: const _IconBox(
                      icon: Icons.notifications_active_outlined,
                      color: Color(0xFF10B981),
                    ),
                    title: const Text('Daily Reminder'),
                    subtitle: Text(
                      widget.store.dailyReminderEnabled
                          ? 'Every day at ${_formatReminderTime(context, widget.store.dailyReminderHour, widget.store.dailyReminderMinute)}'
                          : 'Remind me daily to log expenses',
                    ),
                    value: widget.store.dailyReminderEnabled,
                    onChanged: _busy ? null : _toggleDailyReminder,
                  ),
                  if (widget.store.dailyReminderEnabled) ...[
                    const Divider(height: 1, indent: 64),
                    ListTile(
                      leading: const _IconBox(
                        icon: Icons.schedule_rounded,
                        color: Color(0xFF6C2BD9),
                      ),
                      title: const Text('Reminder Time'),
                      subtitle: Text(
                        _formatReminderTime(
                          context,
                          widget.store.dailyReminderHour,
                          widget.store.dailyReminderMinute,
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _busy ? null : _pickReminderTime,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Security
            const _SectionHeader(title: 'Security'),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: const _IconBox(
                      icon: Icons.lock_outline_rounded,
                      color: brandPrimary,
                    ),
                    title: const Text('App Lock (PIN)'),
                    subtitle: Text(
                      widget.store.isAppLockEnabled
                          ? '4-digit PIN active'
                          : 'Protect app with a 4-digit PIN',
                    ),
                    value: widget.store.isAppLockEnabled,
                    onChanged: _busy ? null : _toggleAppLock,
                  ),
                  if (widget.store.isAppLockEnabled) ...[
                    const Divider(height: 1, indent: 64),
                    ListTile(
                      leading: const _IconBox(
                        icon: Icons.pin_outlined,
                        color: Color(0xFF0EA5E9),
                      ),
                      title: const Text('Change PIN'),
                      subtitle: const Text('Update your 4-digit unlock PIN'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _busy ? null : _changePin,
                    ),
                    const Divider(height: 1, indent: 64),
                    SwitchListTile(
                      secondary: const _IconBox(
                        icon: Icons.fingerprint_rounded,
                        color: creditGreen,
                      ),
                      title: const Text('Fingerprint / Biometric'),
                      subtitle: const Text('Unlock with fingerprint or face'),
                      value: widget.store.biometricEnabled,
                      onChanged: _busy ? null : _toggleBiometric,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Export Reports
            const _SectionHeader(title: 'Export Reports'),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    leading: const _IconBox(
                      icon: Icons.picture_as_pdf_outlined,
                      color: debitRed,
                    ),
                    title: const Text('Export Full PDF Statement'),
                    subtitle: const Text('Share formatted A4 report via WhatsApp/Email'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _busy ? null : _exportPdf,
                  ),
                  const Divider(height: 1, indent: 64),
                  ListTile(
                    leading: const _IconBox(
                      icon: Icons.table_chart_outlined,
                      color: creditGreen,
                    ),
                    title: const Text('Export All as CSV (Excel)'),
                    subtitle: const Text('Spreadsheet-ready UTF-8 file'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _busy ? null : _exportCsv,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Backup & Restore
            const _SectionHeader(title: 'Backup & Restore'),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    leading: const _IconBox(
                      icon: Icons.cloud_upload_outlined,
                      color: brandPrimary,
                    ),
                    title: const Text('Export JSON Backup'),
                    subtitle: const Text('Includes all transactions & attached photos'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _busy ? null : _exportJsonBackup,
                  ),
                  const Divider(height: 1, indent: 64),
                  ListTile(
                    leading: const _IconBox(
                      icon: Icons.restore_rounded,
                      color: Color(0xFF0EA5E9),
                    ),
                    title: const Text('Restore from JSON Backup'),
                    subtitle: const Text('Merge or replace from a saved backup file'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _busy ? null : _restoreJsonBackup,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Stats & About
            const _SectionHeader(title: 'Stats & About'),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: StatTile(
                            label: 'Transactions',
                            value: '${widget.store.items.length}',
                          ),
                        ),
                        Expanded(
                          child: StatTile(
                            label: 'Total Entries',
                            value: '${widget.store.totalEntries}',
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 24),
                    Row(
                      children: [
                        Icon(
                          Icons.lock_outline_rounded,
                          size: 16,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'All data stays offline on your phone.',
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.7,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

class _IconBox extends StatelessWidget {
  const _IconBox({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: color, size: 22),
    );
  }
}

extension on String {
  String sliceSafe(int len) => length <= len ? this : substring(0, len);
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
