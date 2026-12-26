import 'package:material_ui/material_ui.dart';

import '../common.dart';
import '../models.dart';
import '../store.dart';

/// Opens a bottom sheet letting the user pick any MainTransaction or nested
/// SubTransaction at any depth. Returns `null` if dismissed.
Future<TreeNodeLocation?> showTreeNodePicker(
  BuildContext context,
  TransactionStore store, {
  required String title,
  TreeNodeLocation? exclude,
}) {
  return showModalBottomSheet<TreeNodeLocation>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _TreeNodePickerSheet(
      store: store,
      title: title,
      exclude: exclude,
    ),
  );
}

class _TreeNodePickerSheet extends StatefulWidget {
  const _TreeNodePickerSheet({
    required this.store,
    required this.title,
    this.exclude,
  });

  final TransactionStore store;
  final String title;
  final TreeNodeLocation? exclude;

  @override
  State<_TreeNodePickerSheet> createState() => _TreeNodePickerSheetState();
}

class _TreeNodePickerSheetState extends State<_TreeNodePickerSheet> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  /// Null means we are at the root (list of MainTransactions).
  String? _mainId;

  /// Entry ids drilled into below [_mainId].
  List<String> _path = const [];

  /// Row currently highlighted by tapping (before pressing Select).
  TreeNodeLocation? _selectedNode;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _drillRoot() => setState(() {
        _mainId = null;
        _path = const [];
        _selectedNode = null;
        _searchCtrl.clear();
        _query = '';
      });

  void _drillMain(String mainId) => setState(() {
        _mainId = mainId;
        _path = const [];
        _selectedNode = null;
        _searchCtrl.clear();
        _query = '';
      });

  void _drillTo(int pathLen) => setState(() {
        _path = _path.sublist(0, pathLen);
        _selectedNode = null;
        _searchCtrl.clear();
        _query = '';
      });

  void _drillEntry(String entryId) => setState(() {
        _path = [..._path, entryId];
        _selectedNode = null;
        _searchCtrl.clear();
        _query = '';
      });

  void _createAtCurrentLevel(
    MainTransaction? mainTx,
    List<SubTransaction> chain,
  ) {
    if (mainTx == null) {
      Navigator.pop(
        context,
        const TreeNodeLocation(mainId: '', label: '', isNewNode: true),
      );
      return;
    }
    Navigator.pop(
      context,
      TreeNodeLocation(
        mainId: mainTx.id,
        parentPath: _path,
        label: [mainTx.title, ...chain.map((e) => e.title)].join(' › '),
        isNewNode: true,
      ),
    );
  }

  void _toggleRowSelection(TreeNodeLocation loc) {
    setState(() {
      if (_selectedNode != null && _selectedNode!.sameAs(loc)) {
        _selectedNode = null;
      } else {
        _selectedNode = loc;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final maxHeight = MediaQuery.of(context).size.height * 0.78;
        final q = _query.trim().toLowerCase();

        final mainTx = _mainId == null ? null : widget.store.byId(_mainId!);
    final chain = mainTx == null
        ? const <SubTransaction>[]
        : (resolveChain(mainTx.items, _path) ?? const <SubTransaction>[]);

    final crumbs = <_PickerCrumb>[
      _PickerCrumb(label: 'Accounts', onTap: mainTx == null ? null : _drillRoot),
      if (mainTx != null)
        _PickerCrumb(
          label: mainTx.title,
          onTap: chain.isEmpty ? null : () => _drillMain(mainTx.id),
        ),
      for (var i = 0; i < chain.length; i++)
        _PickerCrumb(
          label: chain[i].title,
          onTap: i == chain.length - 1 ? null : () => _drillTo(i + 1),
        ),
    ];

    Widget content;
    if (mainTx == null) {
      final list = widget.store.items
          .where((tx) => q.isEmpty || tx.title.toLowerCase().contains(q))
          .toList();
      if (list.isEmpty) {
        content = Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'No accounts found',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
        );
      } else {
        content = ListView.builder(
          shrinkWrap: true,
          itemCount: list.length,
          itemBuilder: (_, idx) {
            final tx = list[idx];
            final loc = TreeNodeLocation(mainId: tx.id, label: tx.title);
            final isExcluded =
                widget.exclude != null && widget.exclude!.sameAs(loc);
            final isSelected =
                _selectedNode != null && _selectedNode!.sameAs(loc);
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              child: Material(
                color: isSelected
                    ? scheme.primary.withValues(alpha: 0.09)
                    : Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: isSelected ? scheme.primary : Colors.transparent,
                    width: 2,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: CategoryBadge(category: tx.category, size: 40),
                  title: Text(
                    tx.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${money(tx.balance)} • ${tx.descendantCount} entries',
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isExcluded) _CurrentPill(color: scheme.outline),
                      IconButton(
                        tooltip: 'Open ${tx.title}',
                        icon: const Icon(Icons.chevron_right_rounded),
                        onPressed: () => _drillMain(tx.id),
                      ),
                    ],
                  ),
                  onTap: isExcluded ? null : () => _toggleRowSelection(loc),
                ),
              ),
            );
          },
        );
      }
    } else {
      final currentList = chain.isEmpty ? mainTx.items : chain.last.children;
      final list = currentList
          .where((e) => q.isEmpty || e.title.toLowerCase().contains(q))
          .toList();
      final prefixTitles = [mainTx.title, ...chain.map((e) => e.title)];
      if (list.isEmpty) {
        content = Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'No entries inside',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
        );
      } else {
        content = ListView.builder(
          shrinkWrap: true,
          itemCount: list.length,
          itemBuilder: (_, idx) {
            final e = list[idx];
            final loc = TreeNodeLocation(
              mainId: mainTx.id,
              parentPath: [..._path, e.id],
              label: [...prefixTitles, e.title].join(' › '),
            );
            final isExcluded =
                widget.exclude != null && widget.exclude!.sameAs(loc);
            final isSelected =
                _selectedNode != null && _selectedNode!.sameAs(loc);
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              child: Material(
                color: isSelected
                    ? scheme.primary.withValues(alpha: 0.09)
                    : Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: isSelected ? scheme.primary : Colors.transparent,
                    width: 2,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: CategoryBadge(category: e.category, size: 40),
                  title: Text(
                    e.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${money(e.effectiveAmount)}${e.hasChildren ? ' • ${e.descendantCount} inside' : ''}',
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isExcluded) _CurrentPill(color: scheme.outline),
                      IconButton(
                        tooltip: 'Open ${e.title}',
                        icon: const Icon(Icons.chevron_right_rounded),
                        onPressed: () => _drillEntry(e.id),
                      ),
                    ],
                  ),
                  onTap: isExcluded ? null : () => _toggleRowSelection(loc),
                ),
              ),
            );
          },
        );
      }
    }

    final currentLocation = mainTx == null
        ? null
        : TreeNodeLocation(
            mainId: mainTx.id,
            parentPath: _path,
            label: [mainTx.title, ...chain.map((e) => e.title)].join(' › '),
          );
    final currentExcluded = currentLocation != null &&
        widget.exclude != null &&
        widget.exclude!.sameAs(currentLocation);
    final effectiveSelection =
        _selectedNode ?? (currentExcluded ? null : currentLocation);

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom + 8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ),
                  if (effectiveSelection != null) ...[
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        textStyle: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onPressed: () =>
                          Navigator.pop(context, effectiveSelection),
                      icon: const Icon(Icons.check_rounded, size: 17),
                      label: const Text('Select'),
                    ),
                    const SizedBox(width: 6),
                  ],
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      textStyle: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    onPressed: () => _createAtCurrentLevel(mainTx, chain),
                    icon: const Icon(Icons.add, size: 17),
                    label: Text(
                      mainTx == null ? 'Add New Transaction' : 'Add New Entry',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            // Breadcrumbs inside picker
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  for (var i = 0; i < crumbs.length; i++) ...[
                    if (i > 0)
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: scheme.onSurfaceVariant,
                      ),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: crumbs[i].onTap,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Text(
                          crumbs[i].label,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: crumbs[i].onTap == null
                                ? FontWeight.bold
                                : FontWeight.w600,
                            color: crumbs[i].onTap == null
                                ? scheme.onSurface
                                : scheme.primary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Filter current level...',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  isDense: true,
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                ),
              ),
            ),
            const Divider(height: 1),
            Flexible(child: content),
          ],
        ),
      ),
    );
      },
    );
  }
}

class _PickerCrumb {
  const _PickerCrumb({required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;
}

class _CurrentPill extends StatelessWidget {
  const _CurrentPill({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        'Current',
        style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}
