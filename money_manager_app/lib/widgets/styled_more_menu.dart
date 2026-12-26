import 'package:material_ui/material_ui.dart';

class MoreMenuItem<T> {
  const MoreMenuItem({
    required this.value,
    required this.icon,
    required this.color,
    required this.label,
    this.isDestructive = false,
  });

  final T value;
  final IconData icon;
  final Color color;
  final String label;
  final bool isDestructive;
}

/// Non-blocking 3-dot popup menu using [OverlayPortal].
/// Because there is no modal barrier, dragging/scrolling the parent list
/// still works immediately and dismisses the menu via [closeSignal].
class StyledMoreMenu<T> extends StatefulWidget {
  const StyledMoreMenu({
    super.key,
    required this.items,
    required this.onSelected,
    this.closeSignal,
    this.tooltip = 'More',
    this.icon = Icons.more_vert_rounded,
    this.plainIcon = false,
    this.selectedValue,
    this.trigger,
    this.alignLeft = false,
  });

  final List<MoreMenuItem<T>> items;
  final ValueChanged<T> onSelected;
  final Listenable? closeSignal;
  final String tooltip;
  final IconData icon;
  final bool plainIcon;
  final T? selectedValue;
  final Widget? trigger;
  final bool alignLeft;

  @override
  State<StyledMoreMenu<T>> createState() => _StyledMoreMenuState<T>();
}

class _StyledMoreMenuState<T> extends State<StyledMoreMenu<T>> {
  final _controller = OverlayPortalController();
  final _link = LayerLink();
  final _groupId = Object();

  @override
  void initState() {
    super.initState();
    widget.closeSignal?.addListener(_hideIfShown);
  }

  @override
  void didUpdateWidget(covariant StyledMoreMenu<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.closeSignal != widget.closeSignal) {
      oldWidget.closeSignal?.removeListener(_hideIfShown);
      widget.closeSignal?.addListener(_hideIfShown);
    }
  }

  @override
  void dispose() {
    widget.closeSignal?.removeListener(_hideIfShown);
    super.dispose();
  }

  void _hideIfShown() {
    if (_controller.isShowing && mounted) {
      _controller.hide();
    }
  }

  void _toggle() {
    if (_controller.isShowing) {
      _controller.hide();
    } else {
      _controller.show();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _controller,
        overlayChildBuilder: (overlayCtx) => Positioned.fill(
          child: Align(
            alignment: Alignment.topLeft,
            child: CompositedTransformFollower(
              link: _link,
              targetAnchor:
                  widget.alignLeft ? Alignment.bottomLeft : Alignment.bottomRight,
              followerAnchor:
                  widget.alignLeft ? Alignment.topLeft : Alignment.topRight,
              offset: const Offset(0, 4),
              child: TapRegion(
                groupId: _groupId,
                onTapOutside: (_) => _hideIfShown(),
                child: Material(
                  elevation: 8,
                  color: isDark ? const Color(0xFF1A253A) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(16),
                  shadowColor: Colors.black38,
                  child: Container(
                    width: 210,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: scheme.primary.withValues(alpha: 0.28),
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < widget.items.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 1,
                              color: scheme.outlineVariant.withValues(alpha: 0.28),
                            ),
                          Builder(
                            builder: (_) {
                              final item = widget.items[i];
                              final isSelected = widget.selectedValue != null &&
                                  widget.selectedValue == item.value;
                              return InkWell(
                                onTap: () {
                                  _controller.hide();
                                  widget.onSelected(item.value);
                                },
                                child: Container(
                                  color: item.color.withValues(
                                    alpha: isSelected
                                        ? 0.18
                                        : (isDark ? 0.11 : 0.06),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 11,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 30,
                                        height: 30,
                                        decoration: BoxDecoration(
                                          color: item.color.withValues(alpha: 0.20),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Icon(
                                          item.icon,
                                          size: 17,
                                          color: item.color,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          item.label,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: isSelected
                                                ? FontWeight.bold
                                                : FontWeight.w600,
                                            color: item.color,
                                          ),
                                        ),
                                      ),
                                      if (isSelected)
                                        Icon(
                                          Icons.check_rounded,
                                          size: 18,
                                          color: item.color,
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        child: TapRegion(
          groupId: _groupId,
          child: widget.trigger != null
              ? InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _toggle,
                  child: widget.trigger,
                )
              : widget.plainIcon
                  ? IconButton(
                      tooltip: widget.tooltip,
                      icon: Icon(widget.icon),
                      onPressed: _toggle,
                    )
                  : Tooltip(
                  message: widget.tooltip,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: _toggle,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(
                          alpha: isDark ? 0.22 : 0.12,
                        ),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: scheme.primary.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Icon(
                        widget.icon,
                        size: 17,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
