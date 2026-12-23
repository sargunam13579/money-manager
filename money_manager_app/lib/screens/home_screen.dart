import 'package:flutter/material.dart';

import '../common.dart';
import '../models.dart';
import '../store.dart';
import 'detail_screen.dart';
import 'forms.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.store});

  final TransactionStore store;

  Future<void> _add(BuildContext context) async {
    final result = await Navigator.push<MainTransaction>(
      context,
      MaterialPageRoute(builder: (_) => const MainTransactionForm()),
    );
    if (result != null && context.mounted) {
      await runSafely(context, () => store.addMain(result));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Money Manager'), centerTitle: true),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final items = store.items;
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
            children: [
              _SummaryCard(store: store),
              const SizedBox(height: 8),
              if (items.isEmpty)
                const EmptyState(
                  icon: Icons.savings_outlined,
                  title: 'No transactions yet',
                  subtitle: 'Tap + to add your first transaction',
                )
              else
                for (final t in items) _MainCard(store: store, tx: t),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add transaction',
        onPressed: () => _add(context),
        child: const Icon(Icons.add, size: 32),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.store});

  final TransactionStore store;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Total Balance', style: TextStyle(color: Colors.black54)),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                money(store.totalBalance),
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.bold,
                  color: balanceColor(store.totalBalance),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: StatTile(label: 'Credit', value: money(store.totalCredit), color: creditGreen)),
                Expanded(child: StatTile(label: 'Debit', value: money(store.totalDebit), color: debitRed)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MainCard extends StatelessWidget {
  const _MainCard({required this.store, required this.tx});

  final TransactionStore store;
  final MainTransaction tx;

  Future<void> _onMenu(BuildContext context, String action) async {
    if (action == 'edit') {
      final result = await Navigator.push<MainTransaction>(
        context,
        MaterialPageRoute(builder: (_) => MainTransactionForm(initial: tx)),
      );
      if (result != null && context.mounted) {
        await runSafely(context, () => store.updateMain(result));
      }
    } else if (action == 'delete') {
      if (await confirmDelete(context, tx.title) && context.mounted) {
        await runSafely(context, () => store.deleteMain(tx.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final balance = tx.balance;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => DetailScreen(store: store, mainId: tx.id)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 4, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      dateTimeText(tx.dateTime),
                      style: const TextStyle(fontSize: 12, color: Colors.black54, fontWeight: FontWeight.w600),
                    ),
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
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tx.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                          ),
                          if (tx.note.isNotEmpty)
                            Text(tx.note,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13, color: Colors.black54)),
                          const SizedBox(height: 6),
                          Text('Amt: ${money(tx.amount)}',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 2),
                          Wrap(
                            spacing: 12,
                            children: [
                              Text('Cr: ${money(tx.credit)}',
                                  style: const TextStyle(fontSize: 13, color: creditGreen, fontWeight: FontWeight.w600)),
                              Text('Dr: ${money(tx.debit)}',
                                  style: const TextStyle(fontSize: 13, color: debitRed, fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 110, maxWidth: 150),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF5F5F5),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            money(balance),
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: balanceColor(balance),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
