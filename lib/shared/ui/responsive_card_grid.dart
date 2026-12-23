import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/platform/foldable_display.dart';
import '../../core/presentation/foldable_display_scope.dart';
import '../../core/presentation/television_grid_focus.dart';
import '../../core/presentation/television_scope.dart';
import '../../domain/responsive_layout_settings.dart';
import 'paged_scroll_viewport.dart';
import 'sliver_cached_extent_list.dart';
import 'text_measurement_cache.dart';
import 'responsive_layout_scope.dart';

const _desktopSpacing = 20.0;

({
  int columns,
  double width,
  double spacing,
  double runSpacing,
  double centerGutter,
})
_layout(BuildContext context, double extent) {
  final compact = extent < 600;
  final spacing = compact ? 6.0 : _desktopSpacing;
  final textScaler = MediaQuery.textScalerOf(context);
  // Sample the 15px card title. Android's nonlinear font scaling leaves large
  // reference sizes unchanged, so scaling a card width misses enlarged text.
  final titleScale = textScaler.scale(15) / 15;
  if (TelevisionScope.active(context)) {
    const gap = 16.0;
    final scale = titleScale.clamp(1.0, 2.5);
    final columns = ((extent + gap) / (244 * scale + gap)).floor().clamp(
      extent >= 520 && scale <= 1.2
          ? 3
          : extent >= 360
          ? 2
          : 1,
      5,
    );
    return (
      columns: columns,
      width: (extent - (columns - 1) * gap) / columns,
      spacing: gap,
      runSpacing: CardCoverScope.groupOf(context) == CardCoverGroup.videoDynamic
          ? 12.0
          : 20.0,
      centerGutter: gap,
    );
  }
  final minimum = (260 * titleScale).clamp(260, 450);
  // Two cards remain readable on phones; tablet rows can use three smaller
  // cards before the regular desktop minimum permits additional columns.
  final compactMinimum = (140 * titleScale).clamp(140, 210);
  final threeCardMinimum = (160 * titleScale).clamp(160, 240);
  final minimumColumns = extent >= threeCardMinimum * 3 + spacing * 2
      ? 3
      : extent >= compactMinimum * 2 + _desktopSpacing
      ? 2
      : 1;
  var columns = ((extent + _desktopSpacing) / (minimum + _desktopSpacing))
      .floor()
      .clamp(minimumColumns, 12);
  final customWidths = ResponsiveLayoutScope.of(context).videoGridMinWidths;
  if (customWidths != null) {
    // Custom thresholds refer to default title size; enlarged text still
    // receives more horizontal space. Smaller text never adds extra columns.
    final scale = titleScale < 1 ? 1.0 : titleScale;
    columns = 1;
    for (final threshold in customWidths) {
      if (extent < threshold * scale) break;
      columns++;
    }
  }
  var centerGutter = spacing;
  final verticalHinge = FoldableDisplayScope.of(context).verticalDivision;
  // On foldable inner screens with a vertical crease (such as iPhone Duo
  // 626 × 890 pt portrait), keep column counts even and place a wider gutter
  // across the center fold so no video thumbnail bends across the hinge.
  if (customWidths == null && verticalHinge != null && extent >= 480) {
    if (columns.isOdd && columns >= 3) {
      columns = columns == 3 && extent < 760 ? 2 : columns - 1;
    }
    if (columns.isEven && columns >= 2) {
      centerGutter = math.max(
        spacing,
        math.max(
          verticalHinge.paddedRect.width + 8,
          FoldableDisplayState.minimumHingeGap + 8,
        ),
      );
    }
  }
  final totalSpacing = columns <= 1
      ? 0.0
      : (columns - 2) * spacing + (columns.isEven ? centerGutter : spacing);
  return (
    columns: columns,
    width: (extent - totalSpacing) / columns,
    spacing: spacing,
    runSpacing: compact ? 16.0 : 24.0,
    centerGutter: centerGutter,
  );
}

double cardGridHorizontalInset(double width, {double desktopInset = 20}) =>
    width < 600 ? 4 : desktopInset;

/// Shared list insets measured before padding, including resizable windows.
final class SliverCardGridPadding extends StatelessWidget {
  const SliverCardGridPadding({
    super.key,
    required this.sliver,
    this.top = 8,
    this.bottom = 24,
    this.desktopInset = 20,
  });

  final Widget sliver;
  final double top, bottom, desktopInset;

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, constraints) {
      final inset = cardGridHorizontalInset(
        constraints.crossAxisExtent,
        desktopInset: desktopInset,
      );
      return SliverPadding(
        padding: EdgeInsets.fromLTRB(inset, top, inset, bottom),
        sliver: sliver,
      );
    },
  );
}

/// Fill the available width with equal cards, including the final partial row.
final class ResponsiveCardGrid extends StatelessWidget {
  const ResponsiveCardGrid({
    super.key,
    required this.children,
    this.identityAt,
  });
  final Object Function(int index)? identityAt;

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => TextMeasurementCacheScope(
    child: LayoutBuilder(
      builder: (context, constraints) {
        final layout = _layout(context, constraints.maxWidth);
        final tv = TelevisionScope.active(context);
        final useHingeRows =
            layout.columns.isEven && layout.centerGutter > layout.spacing;
        final grid = useHingeRows
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (
                    var row = 0;
                    row < (children.length / layout.columns).ceil();
                    row++
                  )
                    Padding(
                      padding: EdgeInsets.only(
                        bottom:
                            row + 1 < (children.length / layout.columns).ceil()
                            ? layout.runSpacing
                            : 0,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (
                            var column = 0;
                            column < layout.columns;
                            column++
                          )
                            if (row * layout.columns + column <
                                children.length) ...[
                              if (column > 0)
                                SizedBox(
                                  width: column == layout.columns ~/ 2
                                      ? layout.centerGutter
                                      : layout.spacing,
                                ),
                              SizedBox(
                                width: layout.width,
                                child: RepaintBoundary(
                                  child: tv
                                      ? TelevisionGridCell(
                                          key: ValueKey(
                                            row * layout.columns + column,
                                          ),
                                          index: row * layout.columns + column,
                                          child:
                                              children[row * layout.columns +
                                                  column],
                                        )
                                      : children[row * layout.columns + column],
                                ),
                              ),
                            ],
                        ],
                      ),
                    ),
                ],
              )
            : Wrap(
                spacing: layout.spacing,
                runSpacing: layout.runSpacing,
                children: [
                  for (final (index, child) in children.indexed)
                    SizedBox(
                      width: layout.width,
                      child: RepaintBoundary(
                        child: tv
                            ? TelevisionGridCell(
                                key: ValueKey(index),
                                index: index,
                                child: child,
                              )
                            : child,
                      ),
                    ),
                ],
              );
        return tv
            ? TelevisionGridRegion(
                columns: layout.columns,
                itemCount: children.length,
                identityAt: identityAt,
                loadMore: () => PagedScrollViewport.requestMore(context),
                child: grid,
              )
            : grid;
      },
    ),
  );
}

/// Lazily build rows with natural heights for cards and enlarged text.
final class SliverResponsiveCardGrid extends StatefulWidget {
  const SliverResponsiveCardGrid({
    super.key,
    required this.itemCount,
    this.identityAt,
    required IndexedWidgetBuilder this.itemBuilder,
  }) : positionedBuilder = null;

  const SliverResponsiveCardGrid.withColumns({
    super.key,
    required this.itemCount,
    this.identityAt,
    required Widget Function(BuildContext, int index, int columns)
    this.positionedBuilder,
  }) : itemBuilder = null;

  final int itemCount;
  final Object Function(int index)? identityAt;
  final IndexedWidgetBuilder? itemBuilder;
  final Widget Function(BuildContext, int index, int columns)?
  positionedBuilder;

  @override
  State<SliverResponsiveCardGrid> createState() =>
      _SliverResponsiveCardGridState();
}

final class _SliverResponsiveCardGridState
    extends State<SliverResponsiveCardGrid> {
  ({
    int columns,
    double width,
    double spacing,
    double runSpacing,
    double centerGutter,
  })?
  _previousLayout;
  Object? _previousEnvironment;
  Widget? _rows;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_invalidateMeasurements);
  }

  void _invalidateMeasurements() => setState(() => _rows = null);

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(
      _invalidateMeasurements,
    );
    super.dispose();
  }

  @override
  void didUpdateWidget(SliverResponsiveCardGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemCount != widget.itemCount ||
        oldWidget.identityAt != widget.identityAt ||
        oldWidget.itemBuilder != widget.itemBuilder ||
        oldWidget.positionedBuilder != widget.positionedBuilder) {
      _rows = null;
    }
  }

  @override
  Widget build(BuildContext context) => TextMeasurementCacheScope(
    child: SliverLayoutBuilder(
      builder: (context, constraints) {
        final layout = _layout(context, constraints.crossAxisExtent);
        // Offscreen rows can depend on typography even when the currently
        // mounted rows do not. Invalidate their sizes on ambient layout changes.
        final tv = TelevisionScope.active(context);
        final environment = (
          tv,
          Theme.of(context),
          DefaultTextStyle.of(context),
          MediaQuery.textScalerOf(context),
          MediaQuery.boldTextOf(context),
          Localizations.maybeLocaleOf(context),
          Directionality.of(context),
          CardCoverScope.ratioOf(context),
        );
        // Sliver constraints also change on every scroll frame. Reusing the rows
        // keeps a scroll offset change from replacing the delegate and rebuilding
        // all visible cards; cross-axis layout and content changes still update it.
        if (_rows case final rows?
            when layout == _previousLayout &&
                environment == _previousEnvironment) {
          return rows;
        }
        _previousLayout = layout;
        _previousEnvironment = environment;
        Widget item(BuildContext context, int index) {
          final child =
              widget.positionedBuilder?.call(context, index, layout.columns) ??
              widget.itemBuilder!(context, index);
          return tv
              ? TelevisionGridCell(
                  key: ValueKey(index),
                  index: index,
                  child: child,
                )
              : child;
        }

        final rows = SliverCachedExtentList(
          delegate: SliverChildBuilderDelegate(
            (context, row) => Padding(
              padding: EdgeInsets.only(bottom: layout.runSpacing),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var column = 0; column < layout.columns; column++)
                    if (row * layout.columns + column < widget.itemCount) ...[
                      if (column > 0)
                        SizedBox(
                          width:
                              layout.columns.isEven &&
                                  column == layout.columns ~/ 2
                              ? layout.centerGutter
                              : layout.spacing,
                        ),
                      SizedBox(
                        width: layout.width,
                        // Hover/preview changes on one card must not repaint the
                        // other cards in this row's sliver repaint boundary.
                        child: RepaintBoundary(
                          child: item(context, row * layout.columns + column),
                        ),
                      ),
                    ],
                ],
              ),
            ),
            childCount: (widget.itemCount / layout.columns).ceil(),
          ),
        );
        return _rows = tv
            ? TelevisionGridRegion(
                columns: layout.columns,
                itemCount: widget.itemCount,
                identityAt: widget.identityAt,
                loadMore: () => PagedScrollViewport.requestMore(context),
                child: rows,
              )
            : rows;
      },
    ),
  );
}
