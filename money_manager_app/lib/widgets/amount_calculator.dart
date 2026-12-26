import 'package:material_ui/material_ui.dart';

import '../common.dart';

/// Evaluates a basic arithmetic expression containing +, -, *, /, ×, ÷.
/// Returns `null` if the expression is empty, malformed, or divides by zero.
double? evaluateAmountExpression(String raw) {
  final expr = raw
      .replaceAll(' ', '')
      .replaceAll('×', '*')
      .replaceAll('÷', '/');
  if (expr.isEmpty) return null;
  final parser = _ExprParser(expr);
  final result = parser.parse();
  if (result == null || !result.isFinite || parser.pos != expr.length) {
    return null;
  }
  return (result * 100).round() / 100;
}

class _ExprParser {
  _ExprParser(this.s);
  final String s;
  int pos = 0;

  double? parse() => _parseAddSub();

  double? _parseAddSub() {
    final first = _parseMulDiv();
    if (first == null) return null;
    var left = first;
    while (pos < s.length && (s[pos] == '+' || s[pos] == '-')) {
      final op = s[pos++];
      final right = _parseMulDiv();
      if (right == null) return null;
      left = op == '+' ? left + right : left - right;
    }
    return left;
  }

  double? _parseMulDiv() {
    final first = _parsePrimary();
    if (first == null) return null;
    var left = first;
    while (pos < s.length && (s[pos] == '*' || s[pos] == '/')) {
      final op = s[pos++];
      final right = _parsePrimary();
      if (right == null) return null;
      if (op == '/') {
        if (right == 0) return null;
        left = left / right;
      } else {
        left = left * right;
      }
    }
    return left;
  }

  double? _parsePrimary() {
    if (pos >= s.length) return null;
    var sign = 1.0;
    if (s[pos] == '-') {
      sign = -1.0;
      pos++;
    } else if (s[pos] == '+') {
      pos++;
    }
    final start = pos;
    var seenDot = false;
    while (pos < s.length) {
      final ch = s[pos];
      if (ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57) {
        pos++;
      } else if (ch == '.' && !seenDot) {
        seenDot = true;
        pos++;
      } else {
        break;
      }
    }
    if (pos == start) return null;
    final numStr = s.substring(start, pos);
    final val = double.tryParse(numStr);
    if (val == null) return null;
    return sign * val;
  }
}

/// Opens a built-in calculator modal sheet and returns the computed amount
/// string (e.g. `"250"` or `"125.5"`), or `null` if dismissed.
Future<String?> showAmountCalculator(
  BuildContext context, {
  String initialText = '',
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _AmountCalculatorSheet(initialText: initialText),
  );
}

class _AmountCalculatorSheet extends StatefulWidget {
  const _AmountCalculatorSheet({required this.initialText});

  final String initialText;

  @override
  State<_AmountCalculatorSheet> createState() => _AmountCalculatorSheetState();
}

class _AmountCalculatorSheetState extends State<_AmountCalculatorSheet> {
  late String _expr = _sanitizeInitial(widget.initialText);
  String? _error;

  static String _sanitizeInitial(String raw) {
    final trimmed = raw.trim();
    final n = double.tryParse(trimmed);
    if (n == null || n < 0) return '';
    return amountInput(n);
  }

  static const _ops = {'+', '-', '×', '÷'};

  double? get _previewValue {
    if (_expr.isEmpty) return null;
    var candidate = _expr;
    if (_ops.contains(candidate[candidate.length - 1])) {
      candidate = candidate.substring(0, candidate.length - 1);
    }
    return evaluateAmountExpression(candidate);
  }

  void _appendDigit(String d) {
    setState(() {
      _error = null;
      _expr += d;
    });
  }

  void _appendDot() {
    // Only allow one dot in the current number segment.
    var i = _expr.length - 1;
    while (i >= 0 && !_ops.contains(_expr[i])) {
      if (_expr[i] == '.') return;
      i--;
    }
    setState(() {
      _error = null;
      if (_expr.isEmpty || _ops.contains(_expr[_expr.length - 1])) {
        _expr += '0.';
      } else {
        _expr += '.';
      }
    });
  }

  void _appendOp(String op) {
    if (_expr.isEmpty) {
      if (op == '-') {
        setState(() {
          _error = null;
          _expr = '-';
        });
      }
      return;
    }
    setState(() {
      _error = null;
      final last = _expr[_expr.length - 1];
      if (_ops.contains(last)) {
        _expr = '${_expr.substring(0, _expr.length - 1)}$op';
      } else {
        _expr += op;
      }
    });
  }

  void _clear() => setState(() {
        _expr = '';
        _error = null;
      });

  void _backspace() {
    if (_expr.isEmpty) return;
    setState(() {
      _error = null;
      _expr = _expr.substring(0, _expr.length - 1);
    });
  }

  void _evaluateInPlace() {
    final val = evaluateAmountExpression(_expr);
    if (val == null) {
      setState(() => _error = 'Invalid expression');
      return;
    }
    setState(() {
      _error = null;
      _expr = amountInput(val);
    });
  }

  void _apply() {
    final val = _expr.isEmpty ? 0.0 : evaluateAmountExpression(_expr);
    if (val == null || val < 0) {
      setState(() => _error = 'Enter a valid non-negative amount');
      return;
    }
    Navigator.pop(context, amountInput(val));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final preview = _previewValue;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF1E293B)
                    : scheme.surfaceContainerHighest.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: Text(
                      _expr.isEmpty ? '0' : _expr,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _error ??
                        (preview != null ? '= ${money(preview)}' : ' '),
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: _error != null ? debitRed : scheme.primary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _CalcBtn(
                  label: 'C',
                  color: debitRed,
                  onTap: _clear,
                ),
                const SizedBox(width: 8),
                _CalcBtn(
                  icon: Icons.backspace_outlined,
                  color: scheme.onSurfaceVariant,
                  onTap: _backspace,
                ),
                const SizedBox(width: 8),
                _CalcBtn(
                  label: '÷',
                  color: scheme.primary,
                  isOperator: true,
                  onTap: () => _appendOp('÷'),
                ),
                const SizedBox(width: 8),
                _CalcBtn(
                  label: '×',
                  color: scheme.primary,
                  isOperator: true,
                  onTap: () => _appendOp('×'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final row in const [
              ['7', '8', '9', '-'],
              ['4', '5', '6', '+'],
            ]) ...[
              Row(
                children: [
                  for (var i = 0; i < row.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    _CalcBtn(
                      label: row[i],
                      color: i == 3 ? scheme.primary : null,
                      isOperator: i == 3,
                      onTap: () => i == 3
                          ? _appendOp(row[i])
                          : _appendDigit(row[i]),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                for (final d in const ['1', '2', '3']) ...[
                  _CalcBtn(label: d, onTap: () => _appendDigit(d)),
                  const SizedBox(width: 8),
                ],
                _CalcBtn(
                  label: '=',
                  color: brandPrimary,
                  isOperator: true,
                  onTap: _evaluateInPlace,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _CalcBtn(label: '00', onTap: () => _appendDigit('00')),
                const SizedBox(width: 8),
                _CalcBtn(label: '0', onTap: () => _appendDigit('0')),
                const SizedBox(width: 8),
                _CalcBtn(label: '.', onTap: _appendDot),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 46),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _apply,
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Use'),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CalcBtn extends StatelessWidget {
  const _CalcBtn({
    this.label,
    this.icon,
    this.color,
    this.isOperator = false,
    required this.onTap,
  });

  final String? label;
  final IconData? icon;
  final Color? color;
  final bool isOperator;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isOperator
        ? (color ?? scheme.primary).withValues(alpha: isDark ? 0.22 : 0.13)
        : (isDark
            ? const Color(0xFF1E293B)
            : scheme.surfaceContainerHighest.withValues(alpha: 0.55));
    return Expanded(
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 46,
            child: Center(
              child: icon != null
                  ? Icon(icon, size: 20, color: color ?? scheme.onSurface)
                  : Text(
                      label ?? '',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: color ?? scheme.onSurface,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
