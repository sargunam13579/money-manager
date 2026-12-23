import 'dart:io';

import 'package:flutter/material.dart';

import '../common.dart';
import '../models.dart';
import '../store.dart';
import 'forms.dart';

class DetailScreen extends StatelessWidget {
  const DetailScreen({super.key, required this.store, required this.mainId});

  final TransactionStore store;
  final String mainId;

  Future<void> _addEntry(BuildContext context) async {
    final result = await Navigator.push<SubTransaction>(
      context,
      MaterialPageRoute(builder: (_) => SubTransactionForm(store: store)),
    );
    if (result != null && context.mounted) {
      await runSafely(context, () => store.addSub(mainId, result));
    }
  }

  Future<void> _editMain(BuildContext context, MainTransaction tx) async {
    final result = await Navigator.push<MainTransaction>(
      context,
      MaterialPageRoute(builder: (_) => MainTransactionForm(initial: tx)),
    );
    if (result != null && context.mounted) {
      await runSafely(context, () => store.updateMain(result));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final tx = store.byId(mainId);
        if (tx == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('Transaction not found')),
          );
        }
        final entries = [...tx.items]..sort((a, b) => b.dateTime.compareTo(a.dateTime));
        return Scaffold(
          appBar: AppBar(
            title: Text(tx.title, overflow: TextOverflow.ellipsis),
            actions: [
              IconButton(
                tooltip: 'Edit',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _editMain(context, tx),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
            children: [
              _HeaderCard(tx: tx),
              const SizedBox(height: 8),
              if (entries.isEmpty)
                const EmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: 'No entries yet',
                  subtitle: 'Tap + to add a credit or debit',
                )
              else
                for (final e in entries) _EntryCard(store: store, mainId: mainId, entry: e),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            tooltip: 'Add entry',
            onPressed: () => _addEntry(context),
            child: const Icon(Icons.add, size: 32),
          ),
        );
      },
    );
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.tx});

  final MainTransaction tx;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (tx.note.isNotEmpty) ...[
              Text(tx.note, style: const TextStyle(color: Colors.black54)),
              const SizedBox(height: 4),
            ],
            Text(dateTimeText(tx.dateTime), style: const TextStyle(fontSize: 12, color: Colors.black54)),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: StatTile(label: 'Amount', value: money(tx.amount))),
                Expanded(child: StatTile(label: 'Balance', value: money(tx.balance), color: balanceColor(tx.balance))),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: StatTile(label: 'Credit', value: money(tx.credit), color: creditGreen)),
                Expanded(child: StatTile(label: 'Debit', value: money(tx.debit), color: debitRed)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({required this.store, required this.mainId, required this.entry});

  final TransactionStore store;
  final String mainId;
  final SubTransaction entry;

  Future<void> _onMenu(BuildContext context, String action) async {
    if (action == 'edit') {
      final result = await Navigator.push<SubTransaction>(
        context,
        MaterialPageRoute(builder: (_) => SubTransactionForm(store: store, initial: entry)),
      );
      if (result != null && context.mounted) {
        await runSafely(context, () => store.updateSub(mainId, result));
      }
    } else if (action == 'delete') {
      if (await confirmDelete(context, entry.title) && context.mounted) {
        await runSafely(context, () => store.deleteSub(mainId, entry.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = entry.isCredit ? creditGreen : debitRed;
    final image = entry.imagePath;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(border: Border(left: BorderSide(color: color, width: 5))),
        padding: const EdgeInsets.fromLTRB(12, 10, 0, 10),
        child: Row(
          children: [
            if (image != null && File(image).existsSync()) ...[
              GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ImageViewer(path: image, title: entry.title)),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.file(File(image), width: 56, height: 56, fit: BoxFit.cover, cacheWidth: 168),
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(entry.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  if (entry.note.isNotEmpty)
                    Text(entry.note,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, color: Colors.black54)),
                  const SizedBox(height: 4),
                  Text(dateTimeText(entry.dateTime), style: const TextStyle(fontSize: 12, color: Colors.black54)),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${entry.isCredit ? '+' : '-'} ${money(entry.amount)}',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: color),
                ),
                Text(entry.isCredit ? 'Credit' : 'Debit', style: TextStyle(fontSize: 12, color: color)),
              ],
            ),
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (a) => _onMenu(context, a),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
          ],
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
