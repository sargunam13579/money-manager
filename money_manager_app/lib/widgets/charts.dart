import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../common.dart';
import '../models.dart';

class CategorySlice {
  const CategorySlice({required this.category, required this.amount});

  final TxCategory category;
  final double amount;
}

/// Interactive donut chart for category-wise totals.
class CategoryDonutChart extends StatefulWidget {
  const CategoryDonutChart({
    super.key,
    required this.slices,
    required this.centerLabel,
  });

  final List<CategorySlice> slices;
  final String centerLabel;

  @override
  State<CategoryDonutChart> createState() => _CategoryDonutChartState();
}

class _CategoryDonutChartState extends State<CategoryDonutChart> {
  String? _selectedId;

  double get _total => widget.slices.fold(0.0, (s, e) => s + e.amount);

  CategorySlice? get _selectedSlice {
    if (_selectedId == null) return null;
    for (final s in widget.slices) {
      if (s.category.id == _selectedId) return s;
    }
    return null;
  }

  void _handleTap(TapDownDetails details, Size size) {
    final total = _total;
    if (total <= 0) return;

    final center = Offset(size.width / 2, size.height / 2);
    final pos = details.localPosition - center;
    final dist = pos.distance;
    final outer = math.min(size.width, size.height) / 2;
    final inner = outer * 0.56;
    if (dist < inner - 8 || dist > outer + 8) {
      setState(() => _selectedId = null);
      return;
    }

    var angle = math.atan2(pos.dy, pos.dx) + math.pi / 2;
    if (angle < 0) angle += 2 * math.pi;

    var start = 0.0;
    for (final slice in widget.slices) {
      final sweep = (slice.amount / total) * 2 * math.pi;
      if (angle >= start && angle <= start + sweep) {
        setState(() {
          _selectedId =
              _selectedId == slice.category.id ? null : slice.category.id;
        });
        return;
      }
      start += sweep;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final total = _total;
    final selected = _selectedSlice;

    if (widget.slices.isEmpty || total <= 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: Text(
            'No data for this period',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ),
      );
    }

    const chartSize = Size(196, 196);
    final centerTitle = selected != null
        ? selected.category.label
        : widget.centerLabel;
    final centerAmount = selected != null ? selected.amount : total;
    final centerSub = selected != null
        ? '${(selected.amount / total * 100).toStringAsFixed(1)}%'
        : '${widget.slices.length} categories';

    return Column(
      children: [
        Center(
          child: GestureDetector(
            onTapDown: (d) => _handleTap(d, chartSize),
            child: SizedBox.fromSize(
              size: chartSize,
              child: CustomPaint(
                painter: _DonutPainter(
                  slices: widget.slices,
                  total: total,
                  selectedId: selected?.category.id,
                  trackColor: scheme.surfaceContainerHighest,
                ),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          centerTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            money(centerAmount),
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          centerSub,
                          style: TextStyle(
                            fontSize: 11,
                            color: selected?.category.color ??
                                scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (final slice in widget.slices)
              _LegendChip(
                slice: slice,
                percent: slice.amount / total * 100,
                selected: selected?.category.id == slice.category.id,
                onTap: () => setState(() {
                  _selectedId = _selectedId == slice.category.id
                      ? null
                      : slice.category.id;
                }),
              ),
          ],
        ),
      ],
    );
  }
}

class _LegendChip extends StatelessWidget {
  const _LegendChip({
    required this.slice,
    required this.percent,
    required this.selected,
    required this.onTap,
  });

  final CategorySlice slice;
  final double percent;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = slice.category.color;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.2)
              : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? color : Colors.transparent,
            width: 1.4,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text(
              '${slice.category.label} ${percent.toStringAsFixed(0)}%',
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                color: scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  const _DonutPainter({
    required this.slices,
    required this.total,
    required this.selectedId,
    required this.trackColor,
  });

  final List<CategorySlice> slices;
  final double total;
  final String? selectedId;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final baseStroke = size.width * 0.16;
    final radius = (math.min(size.width, size.height) - baseStroke - 10) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = baseStroke
      ..color = trackColor;
    canvas.drawCircle(center, radius, trackPaint);

    final gap = slices.length > 1 ? 0.035 : 0.0;
    var startAngle = -math.pi / 2;

    for (final slice in slices) {
      final rawSweep = (slice.amount / total) * 2 * math.pi;
      final sweep = math.max(0.01, rawSweep - gap);
      final isSelected = selectedId == slice.category.id;
      final dimmed = selectedId != null && !isSelected;

      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.butt
        ..strokeWidth = isSelected ? baseStroke + 6 : baseStroke
        ..color = slice.category.color.withValues(alpha: dimmed ? 0.35 : 1.0);

      canvas.drawArc(rect, startAngle + gap / 2, sweep, false, paint);
      startAngle += rawSweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.slices != slices || old.total != total || old.selectedId != selectedId;
}

class MonthTotal {
  const MonthTotal({
    required this.month,
    required this.credit,
    required this.debit,
  });

  final DateTime month;
  final double credit;
  final double debit;
}

/// Interactive bar chart showing Credit vs Debit for the last 6 months.
class MonthlyBarChart extends StatefulWidget {
  const MonthlyBarChart({super.key, required this.months});

  final List<MonthTotal> months;

  @override
  State<MonthlyBarChart> createState() => _MonthlyBarChartState();
}

class _MonthlyBarChartState extends State<MonthlyBarChart> {
  int? _selectedIndex;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final months = widget.months;
    if (months.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: Text(
            'No monthly data yet',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ),
      );
    }

    final maxVal = months.fold<double>(
      0,
      (m, e) => math.max(m, math.max(e.credit, e.debit)),
    );
    final selectedIdx = _selectedIndex != null && _selectedIndex! < months.length
        ? _selectedIndex!
        : months.length - 1;
    final selected = months[selectedIdx];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Legend
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            _BarDot(color: creditGreen, label: 'Credit'),
            const SizedBox(width: 14),
            _BarDot(color: debitRed, label: 'Debit'),
          ],
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            const height = 180.0;
            const leftPad = 48.0;
            final chartW = width - leftPad;
            return GestureDetector(
              onTapDown: (details) {
                final dx = details.localPosition.dx - leftPad;
                if (dx < 0 || chartW <= 0) return;
                final idx = (dx / (chartW / months.length))
                    .floor()
                    .clamp(0, months.length - 1);
                setState(() => _selectedIndex = idx);
              },
              child: SizedBox(
                width: width,
                height: height,
                child: CustomPaint(
                  painter: _MonthlyBarPainter(
                    months: months,
                    maxVal: maxVal <= 0 ? 1 : maxVal,
                    selectedIndex: selectedIdx,
                    labelColor: scheme.onSurfaceVariant,
                    gridColor: scheme.outlineVariant.withValues(alpha: 0.45),
                    highlightColor: scheme.primary.withValues(alpha: 0.08),
                    leftPad: leftPad,
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        // Selected month detail strip
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  monthYearText(selected.month),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ),
              Text(
                '+${compactMoney(selected.credit)}',
                style: const TextStyle(
                  color: creditGreen,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '-${compactMoney(selected.debit)}',
                style: const TextStyle(
                  color: debitRed,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BarDot extends StatelessWidget {
  const _BarDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _MonthlyBarPainter extends CustomPainter {
  const _MonthlyBarPainter({
    required this.months,
    required this.maxVal,
    required this.selectedIndex,
    required this.labelColor,
    required this.gridColor,
    required this.highlightColor,
    required this.leftPad,
  });

  final List<MonthTotal> months;
  final double maxVal;
  final int selectedIndex;
  final Color labelColor;
  final Color gridColor;
  final Color highlightColor;
  final double leftPad;

  @override
  void paint(Canvas canvas, Size size) {
    const topPad = 8.0;
    const bottomPad = 24.0;
    final chartH = size.height - topPad - bottomPad;
    final chartW = size.width - leftPad;
    if (chartW <= 0 || chartH <= 0) return;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    // Horizontal gridlines & Y-axis labels
    const steps = 3;
    for (var i = 0; i <= steps; i++) {
      final frac = i / steps;
      final y = topPad + chartH * (1 - frac);
      canvas.drawLine(Offset(leftPad, y), Offset(size.width, y), gridPaint);
      final val = maxVal * frac;
      final tp = TextPainter(
        text: TextSpan(
          text: i == 0 ? '₹0' : compactMoney(val),
          style: TextStyle(fontSize: 10, color: labelColor),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: leftPad - 4);
      tp.paint(canvas, Offset(leftPad - tp.width - 6, y - tp.height / 2));
    }

    final slotW = chartW / months.length;
    final barW = math.min(14.0, math.max(6.0, slotW * 0.28));
    const barGap = 4.0;
    final creditPaint = Paint()..color = creditGreen;
    final debitPaint = Paint()..color = debitRed;

    for (var i = 0; i < months.length; i++) {
      final m = months[i];
      final slotLeft = leftPad + i * slotW;
      final centerX = slotLeft + slotW / 2;

      if (i == selectedIndex) {
        final highlightRect = RRect.fromRectAndRadius(
          Rect.fromLTWH(slotLeft + 2, topPad - 2, slotW - 4, chartH + 4),
          const Radius.circular(8),
        );
        canvas.drawRRect(highlightRect, Paint()..color = highlightColor);
      }

      final creditH = (m.credit / maxVal) * chartH;
      final debitH = (m.debit / maxVal) * chartH;

      final creditRect = RRect.fromRectAndCorners(
        Rect.fromLTWH(
          centerX - barW - barGap / 2,
          topPad + chartH - math.max(creditH, m.credit > 0 ? 3 : 0),
          barW,
          math.max(creditH, m.credit > 0 ? 3 : 0),
        ),
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
      );
      final debitRect = RRect.fromRectAndCorners(
        Rect.fromLTWH(
          centerX + barGap / 2,
          topPad + chartH - math.max(debitH, m.debit > 0 ? 3 : 0),
          barW,
          math.max(debitH, m.debit > 0 ? 3 : 0),
        ),
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
      );

      if (m.credit > 0) canvas.drawRRect(creditRect, creditPaint);
      if (m.debit > 0) canvas.drawRRect(debitRect, debitPaint);

      final tp = TextPainter(
        text: TextSpan(
          text: monthShortText(m.month),
          style: TextStyle(
            fontSize: 11,
            fontWeight: i == selectedIndex ? FontWeight.bold : FontWeight.normal,
            color: labelColor,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(centerX - tp.width / 2, topPad + chartH + 6));
    }
  }

  @override
  bool shouldRepaint(covariant _MonthlyBarPainter old) =>
      old.months != months ||
      old.maxVal != maxVal ||
      old.selectedIndex != selectedIndex ||
      old.labelColor != labelColor;
}
