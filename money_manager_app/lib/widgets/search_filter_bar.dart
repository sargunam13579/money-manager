import 'package:material_ui/material_ui.dart';

import '../common.dart';

class FilterOption {
  const FilterOption({
    required this.id,
    required this.label,
    this.icon,
    this.color,
  });

  final String id;
  final String label;
  final IconData? icon;
  final Color? color;
}

class FilterGroup {
  const FilterGroup({
    required this.key,
    required this.title,
    required this.options,
    required this.selectedIds,
    this.multiSelect = true,
  });

  final String key;
  final String title;
  final List<FilterOption> options;
  final Set<String> selectedIds;

  /// When true, 0, 1, or many options can be selected simultaneously.
  /// When false, exactly 1 option is selected (e.g., Sort).
  final bool multiSelect;
}

/// Opens a scrollable multi-select filter bottom sheet. Returns the updated
/// selections keyed by [FilterGroup.key], or `null` if dismissed.
Future<Map<String, Set<String>>?> showFilterDropdownSheet(
  BuildContext context, {
  required List<FilterGroup> groups,
}) {
  return showModalBottomSheet<Map<String, Set<String>>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _FilterSheet(groups: groups),
  );
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.groups});

  final List<FilterGroup> groups;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late final Map<String, Set<String>> _draft = {
    for (final g in widget.groups) g.key: {...g.selectedIds},
  };

  void _reset() {
    setState(() {
      for (final g in widget.groups) {
        if (g.multiSelect) {
          _draft[g.key] = <String>{};
        } else if (g.options.isNotEmpty) {
          _draft[g.key] = <String>{g.options.first.id};
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final maxHeight = MediaQuery.of(context).size.height * 0.8;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
            child: Row(
              children: [
                Icon(Icons.tune_rounded, size: 20, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Filters',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
                TextButton(
                  onPressed: _reset,
                  child: const Text('Reset'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var gi = 0; gi < widget.groups.length; gi++) ...[
                    if (gi > 0) const SizedBox(height: 16),
                    _buildGroup(context, widget.groups[gi]),
                  ],
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: FilledButton(
                onPressed: () => Navigator.pop(context, _draft),
                child: const Text('Apply'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroup(BuildContext context, FilterGroup group) {
    final scheme = Theme.of(context).colorScheme;
    final selected = _draft[group.key] ?? <String>{};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                group.title,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ),
            if (group.multiSelect && selected.isNotEmpty)
              Text(
                '${selected.length} selected',
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final opt in group.options)
              if (group.multiSelect)
                Builder(
                  builder: (context) {
                    final accent = opt.color ?? scheme.primary;
                    final isSel = selected.contains(opt.id);
                    return FilterChip(
                      showCheckmark: false,
                      avatar: opt.icon != null
                          ? Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: accent.withValues(
                                  alpha: isSel ? 0.22 : 0.13,
                                ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Icon(opt.icon, size: 14, color: accent),
                            )
                          : null,
                      label: Text(
                        opt.label,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: isSel ? accent : scheme.onSurface,
                        ),
                      ),
                      selected: isSel,
                      selectedColor: accent.withValues(alpha: 0.16),
                      backgroundColor: opt.color != null
                          ? accent.withValues(alpha: 0.05)
                          : null,
                      side: BorderSide(
                        color: isSel
                            ? accent
                            : (opt.color != null
                                ? accent.withValues(alpha: 0.28)
                                : scheme.outlineVariant),
                        width: isSel ? 1.5 : 1,
                      ),
                      onSelected: (isSelected) {
                        setState(() {
                          final next = {...selected};
                          if (isSelected) {
                            next.add(opt.id);
                          } else {
                            next.remove(opt.id);
                          }
                          _draft[group.key] = next;
                        });
                      },
                    );
                  },
                )
              else
                Builder(
                  builder: (context) {
                    final accent = opt.color ?? scheme.primary;
                    final isSel = selected.contains(opt.id);
                    return ChoiceChip(
                      showCheckmark: false,
                      avatar: opt.icon != null
                          ? Icon(opt.icon, size: 16, color: accent)
                          : null,
                      label: Text(
                        opt.label,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: isSel ? accent : scheme.onSurface,
                        ),
                      ),
                      selected: isSel,
                      selectedColor: accent.withValues(alpha: 0.16),
                      side: BorderSide(
                        color: isSel ? accent : scheme.outlineVariant,
                        width: 1.3,
                      ),
                      onSelected: (_) {
                        setState(() {
                          _draft[group.key] = {opt.id};
                        });
                      },
                    );
                  },
                ),
          ],
        ),
      ],
    );
  }
}

/// Single-line row combining a search [TextField] and a compact dropdown-style
/// Filters button with an optional active-count badge.
class SearchFilterBar extends StatelessWidget {
  const SearchFilterBar({
    super.key,
    required this.controller,
    required this.query,
    required this.hintText,
    required this.onQueryChanged,
    required this.onClearQuery,
    required this.activeFilterCount,
    required this.onFilterTap,
  });

  final TextEditingController controller;
  final String query;
  final String hintText;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onClearQuery;
  final int activeFilterCount;
  final VoidCallback onFilterTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasFilters = activeFilterCount > 0;
    final btnBg = hasFilters
        ? scheme.primary.withValues(alpha: isDark ? 0.24 : 0.12)
        : (isDark ? const Color(0xFF1E293B) : Colors.white);
    final btnBorder = hasFilters
        ? scheme.primary
        : (isDark ? const Color(0xFF26334D) : const Color(0xFFE5EAF2));

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            onChanged: onQueryChanged,
            decoration: InputDecoration(
              hintText: hintText,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              prefixIcon: const Icon(Icons.search, size: 20),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 40,
                minHeight: 40,
              ),
              suffixIcon: query.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: onClearQuery,
                    )
                  : null,
              suffixIconConstraints: const BoxConstraints(
                minWidth: 36,
                minHeight: 36,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Tooltip(
          message: 'Filters',
          child: Material(
            color: btnBg,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onFilterTap,
              child: Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: btnBorder,
                    width: hasFilters ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      size: 19,
                      color: hasFilters
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                    if (hasFilters) ...[
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: brandPrimary,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$activeFilterCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                    Icon(
                      Icons.arrow_drop_down_rounded,
                      size: 20,
                      color: hasFilters
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
