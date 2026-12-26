import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'models.dart';

const brandPrimary = Color(0xFF6C2BD9);
const brandAccent = Color(0xFFEC4899);
const creditGreen = Color(0xFF10B981);
const debitRed = Color(0xFFEF4444);
const budgetWarnAmber = Color(0xFFF59E0B);

final _money = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);
final _dateTime = DateFormat('dd/MM/yyyy  hh:mm a');
final _shortDate = DateFormat('dd MMM yyyy');
final _monthShort = DateFormat('MMM');
final _monthYear = DateFormat('MMM yyyy');

String money(double v) => _money.format(v);
String maskedMoney(double v, {bool hide = false}) =>
    hide ? '₹ •••••' : money(v);
String dateTimeText(DateTime d) => _dateTime.format(d);
String shortDateText(DateTime d) => _shortDate.format(d);
String monthShortText(DateTime d) => _monthShort.format(d);
String monthYearText(DateTime d) => _monthYear.format(d);

Color balanceColor(double v) => v >= 0 ? creditGreen : debitRed;

Color budgetStatusColor(double ratio) {
  if (ratio >= 1.0) return debitRed;
  if (ratio >= 0.8) return budgetWarnAmber;
  return creditGreen;
}

String budgetStatusText(double spent, double limit) {
  if (spent > limit) return 'Over by ${money(spent - limit)}';
  if ((spent - limit).abs() < 0.005) return 'Limit reached';
  return 'Left ${money(limit - spent)}';
}

/// Colour-coded budget usage progress bar + remaining/exceeded status.
class BudgetProgressSection extends StatelessWidget {
  const BudgetProgressSection({
    super.key,
    required this.spent,
    required this.limit,
    this.title = 'Budget',
    this.compact = false,
    this.hideAmounts = false,
  });

  final double spent;
  final double limit;
  final String title;
  final bool compact;
  final bool hideAmounts;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ratio = limit > 0 ? (spent / limit) : 0.0;
    final pct = (ratio * 100).round();
    final statusColor = budgetStatusColor(ratio);
    final badgeText = ratio >= 1.0
        ? '$pct% • Over'
        : (ratio >= 0.8 ? '$pct% • Near limit' : '$pct%');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              ratio >= 1.0
                  ? Icons.warning_amber_rounded
                  : Icons.track_changes_rounded,
              size: compact ? 13 : 15,
              color: statusColor,
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                '$title: ${maskedMoney(spent, hide: hideAmounts)} / ${maskedMoney(limit, hide: hideAmounts)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: compact ? 11.5 : 12.5,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 6 : 8,
                vertical: 2,
              ),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: isDark ? 0.22 : 0.13),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: statusColor.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                badgeText,
                style: TextStyle(
                  fontSize: compact ? 10 : 11,
                  fontWeight: FontWeight.bold,
                  color: statusColor,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: compact ? 5 : 7),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: ratio.clamp(0.0, 1.0),
            minHeight: compact ? 6 : 8,
            color: statusColor,
            backgroundColor:
                scheme.surfaceContainerHighest.withValues(alpha: 0.7),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          hideAmounts ? '•••••' : budgetStatusText(spent, limit),
          style: TextStyle(
            fontSize: compact ? 10.5 : 11.5,
            fontWeight: FontWeight.w600,
            color: statusColor,
          ),
        ),
      ],
    );
  }
}

/// Compact ₹ text for chart axes.
String compactMoney(double v) {
  final abs = v.abs();
  final sign = v < 0 ? '-' : '';
  if (abs >= 100000) return '$sign₹${(abs / 100000).toStringAsFixed(1)}L';
  if (abs >= 1000) return '$sign₹${(abs / 1000).toStringAsFixed(abs >= 10000 ? 0 : 1)}k';
  return '$sign₹${abs.toStringAsFixed(0)}';
}

/// Amount text for a form field without a useless ".0".
String amountInput(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toString();

Future<DateTime?> pickDateTime(BuildContext context, DateTime initial) async {
  final date = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(2000),
    lastDate: DateTime(2100),
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(initial),
  );
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

Future<bool> confirmDelete(BuildContext context, String what, {String? extra}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Delete?'),
      content: Text(
        'Delete "$what"? ${extra == null ? '' : '$extra '}This cannot be undone.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: debitRed,
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 42),
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Runs a store operation and shows a SnackBar if it fails.
Future<void> runSafely(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Something went wrong: $e'),
          backgroundColor: debitRed,
        ),
      );
    }
  }
}

class CategoryBadge extends StatelessWidget {
  const CategoryBadge({
    super.key,
    required this.category,
    this.size = 44,
  });

  final TxCategory category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: category.color.withValues(alpha: isDark ? 0.22 : 0.14),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(
        category.icon,
        color: category.color,
        size: size * 0.52,
      ),
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    this.color,
    this.valueSize = 16,
  });

  final String label;
  final String value;
  final Color? color;
  final double valueSize;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: valueSize,
              color: color ?? scheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 48, color: scheme.primary),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

/// Renders [text] with case-insensitive matches of [query] highlighted.
class HighlightedText extends StatelessWidget {
  const HighlightedText({
    super.key,
    required this.text,
    required this.query,
    this.style,
    this.maxLines,
    this.overflow,
  });

  final String text;
  final String query;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    final q = query.trim();
    if (q.isEmpty) {
      return Text(text, style: style, maxLines: maxLines, overflow: overflow);
    }
    final lowerText = text.toLowerCase();
    final lowerQuery = q.toLowerCase();
    if (!lowerText.contains(lowerQuery)) {
      return Text(text, style: style, maxLines: maxLines, overflow: overflow);
    }

    final scheme = Theme.of(context).colorScheme;
    final highlightStyle = (style ?? const TextStyle()).copyWith(
      backgroundColor: brandAccent.withValues(alpha: 0.22),
      color: scheme.primary,
      fontWeight: FontWeight.bold,
    );

    final spans = <TextSpan>[];
    var start = 0;
    while (true) {
      final idx = lowerText.indexOf(lowerQuery, start);
      if (idx == -1) {
        if (start < text.length) {
          spans.add(TextSpan(text: text.substring(start), style: style));
        }
        break;
      }
      if (idx > start) {
        spans.add(TextSpan(text: text.substring(start, idx), style: style));
      }
      spans.add(
        TextSpan(
          text: text.substring(idx, idx + q.length),
          style: highlightStyle,
        ),
      );
      start = idx + q.length;
    }

    return Text.rich(
      TextSpan(children: spans, style: style),
      maxLines: maxLines,
      overflow: overflow ?? TextOverflow.clip,
    );
  }
}

/// A search result pointing to an entry anywhere in a transaction tree.
class TreeSearchHit {
  const TreeSearchHit({
    required this.mainId,
    required this.parentPath,
    required this.crumbTitles,
    required this.entry,
  });

  final String mainId;

  /// Entry ids from the main transaction down to the entry's parent
  /// (empty if the entry is a direct child of the main transaction).
  final List<String> parentPath;

  /// Display breadcrumb titles leading to this entry's parent
  /// (e.g. `['Trip', 'Food', 'Lunch']`).
  final List<String> crumbTitles;

  final SubTransaction entry;
}

/// Compact clickable row representing a [TreeSearchHit].
class SearchHitTile extends StatelessWidget {
  const SearchHitTile({
    super.key,
    required this.hit,
    required this.query,
    required this.onTap,
  });

  final TreeSearchHit hit;
  final String query;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final entry = hit.entry;
    final color = entry.isCredit ? creditGreen : debitRed;
    final q = query.trim().toLowerCase();
    final noteMatched =
        q.isNotEmpty && entry.note.isNotEmpty && entry.note.toLowerCase().contains(q);

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              CategoryBadge(category: entry.category, size: 38),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HighlightedText(
                      text: entry.title,
                      query: query,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(
                          Icons.account_tree_outlined,
                          size: 11,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            hit.crumbTitles.join(' › '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: scheme.primary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (noteMatched) ...[
                      const SizedBox(height: 2),
                      HighlightedText(
                        text: entry.note,
                        query: query,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${entry.isCredit ? '+' : '-'}${money(entry.effectiveAmount)}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
