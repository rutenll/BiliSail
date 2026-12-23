import 'package:material_ui/material_ui.dart';

import 'liquid_glass.dart';

/// Compact, keyboard-accessible list actions that stay outside the scroll area.
final class ScrollFloatingActions extends StatelessWidget {
  const ScrollFloatingActions({
    super.key,
    required this.onRefresh,
    required this.refreshTooltip,
    this.onToTop,
  });

  final VoidCallback onRefresh;
  final String refreshTooltip;
  final VoidCallback? onToTop;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (LiquidGlassScope.isEnabled(context)) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LiquidGlassInteractivePill(
            tooltip: refreshTooltip,
            semanticLabel: refreshTooltip,
            onTap: onRefresh,
            variant: LiquidGlassVariant.regular,
            padding: EdgeInsets.zero,
            child: SizedBox.square(
              dimension: 48,
              child: Icon(
                Icons.refresh_rounded,
                size: 22,
                color: colors.onSurface,
              ),
            ),
          ),
          if (onToTop != null) ...[
            const SizedBox(height: 10),
            LiquidGlassInteractivePill(
              tooltip: '回到顶部',
              semanticLabel: '回到顶部',
              onTap: onToTop,
              variant: LiquidGlassVariant.regular,
              padding: EdgeInsets.zero,
              child: SizedBox.square(
                dimension: 48,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.arrow_upward_rounded,
                      size: 19,
                      color: colors.onSurface,
                    ),
                    Text(
                      '顶部',
                      textScaler: MediaQuery.textScalerOf(context)
                          .clamp(maxScaleFactor: 1.3),
                      style: TextStyle(
                        fontSize: 10,
                        height: 1.15,
                        color: colors.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      );
    }
    final style = ButtonStyle(
      fixedSize: const WidgetStatePropertyAll(Size.square(48)),
      minimumSize: const WidgetStatePropertyAll(Size.square(48)),
      maximumSize: const WidgetStatePropertyAll(Size.square(48)),
      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      backgroundColor: WidgetStatePropertyAll(colors.surface),
      foregroundColor: WidgetStatePropertyAll(colors.onSurfaceVariant),
      side: WidgetStatePropertyAll(BorderSide(color: colors.outlineVariant)),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      elevation: const WidgetStatePropertyAll(1),
      shadowColor: WidgetStatePropertyAll(
        colors.shadow.withValues(alpha: 0.15),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: refreshTooltip,
          onPressed: onRefresh,
          style: style,
          icon: const Icon(Icons.refresh_rounded, size: 22),
        ),
        if (onToTop != null) ...[
          const SizedBox(height: 8),
          Tooltip(
            message: '回到顶部',
            child: TextButton(
              onPressed: onToTop,
              style: style,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.arrow_upward_rounded, size: 20),
                  Text(
                    '顶部',
                    textScaler: MediaQuery.textScalerOf(context)
                        .clamp(maxScaleFactor: 1.3),
                    style: const TextStyle(fontSize: 10, height: 1.2),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
