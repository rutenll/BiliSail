import 'dart:math' as math;

import '../../core/presentation/motion_preferences.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import 'liquid_glass.dart';
import 'retained_tab_view.dart';
import 'tab_paging_motion.dart';

/// The indicator and horizontal strip follow the content pages' progress.
final class PagingTabStrip<T extends Object> extends StatefulWidget {
  const PagingTabStrip({
    super.key,
    required this.tabs,
    required this.value,
    required this.onSelected,
    required this.labelBuilder,
    required this.buttonStyle,
    this.progress,
    this.progressTabs,
    this.itemKey,
    this.focusNodeFor,
    this.spacing = 3,
    this.fullWidthIndicator = false,
    this.filledSelection = false,
    this.indicatorHeight = 2,
    this.unselectedColor,
  });

  final List<T> tabs;
  final T? value;
  final ValueChanged<T> onSelected;
  final Widget Function(BuildContext, T) labelBuilder;
  final ButtonStyle buttonStyle;
  final TabPagingProgress? progress;

  /// Full pager order when this strip shows only one navigation group.
  final List<T>? progressTabs;
  final Key Function(T)? itemKey;
  final FocusNode? Function(BuildContext, T)? focusNodeFor;
  final double spacing, indicatorHeight;
  final bool fullWidthIndicator;
  final bool filledSelection;
  final Color? unselectedColor;

  @override
  State<PagingTabStrip<T>> createState() => _PagingTabStripState<T>();
}

final class _PagingTabStripState<T extends Object>
    extends State<PagingTabStrip<T>>
    with SingleTickerProviderStateMixin {
  final _rowKey = GlobalKey();
  final _itemKeys = <T, GlobalKey>{};
  bool _scrollPending = false;
  ({double start, int target, List<double> weights})? _selectionFade;
  int _indexOf(T? value) => value == null
      ? 0
      : widget.tabs.indexOf(value).clamp(0, widget.tabs.length - 1);
  late final _fallback = AnimationController.unbounded(
    vsync: this,
    value: _indexOf(widget.value).toDouble(),
  );

  double get _position {
    if (widget.progress?.isAttached != true) return _fallback.value;
    final value = widget.progress?.value ?? _fallback.value;
    final order = widget.progressTabs;
    if (order == null) return value;
    final start = value.floor().clamp(0, order.length - 1);
    final end = value.ceil().clamp(0, order.length - 1);
    final from = widget.tabs.indexOf(order[start]);
    final to = widget.tabs.indexOf(order[end]);
    // Crossing a navigation group must not sweep through unrelated labels.
    if (from < 0 || to < 0) return _indexOf(widget.value).toDouble();
    return from + (to - from) * (value - start);
  }

  double _weight(int index, double position) {
    final fade = _selectionFade;
    if (fade == null) return (1 - (position - index).abs()).clamp(0, 1);
    final t = ((position - fade.start) / (fade.target - fade.start)).clamp(
      0.0,
      1.0,
    );
    return fade.weights[index] * (1 - t) + (index == fade.target ? t : 0);
  }

  void _fadeTo(int target) {
    final start = _position;
    if (start == target || shouldReduceMotion(context)) {
      _selectionFade = null;
      return;
    }
    // Keep scrolling with the pager, but crossfade directly between pills.
    // Retarget from the current blend if another tap interrupts the transition.
    _selectionFade = (
      start: start,
      target: target,
      weights: List.generate(widget.tabs.length, (i) => _weight(i, start)),
    );
  }

  @override
  void initState() {
    super.initState();
    _fallback.addListener(_onProgressChanged);
    widget.progress?.addListener(_onProgressChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Invalidate on window/font changes; offsets use the strip's own viewport.
    MediaQuery.sizeOf(context);
    MediaQuery.textScalerOf(context);
    _followProgress();
  }

  void _onProgressChanged() {
    if (_selectionFade case final fade? when _position == fade.target) {
      _selectionFade = null;
    }
    if (WidgetsBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      _followProgress();
    } else {
      _scrollToProgress();
    }
  }

  void _followProgress() {
    if (_scrollPending) return;
    _scrollPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollPending = false;
      _scrollToProgress();
    });
  }

  void _scrollToProgress() {
    if (!mounted || widget.value == null || widget.tabs.isEmpty) return;
    final value = _position.clamp(0, widget.tabs.length - 1).toDouble();
    final itemContext = _itemKeys[widget.tabs[value.floor()]]?.currentContext;
    final item = itemContext?.findRenderObject();
    final next = _itemKeys[widget.tabs[value.ceil()]]?.currentContext
        ?.findRenderObject();
    if (itemContext == null ||
        item is! RenderBox ||
        !item.hasSize ||
        next is! RenderBox ||
        !next.hasSize) {
      return;
    }
    final scrollable = Scrollable.maybeOf(itemContext);
    if (scrollable == null || scrollable.position.axis != Axis.horizontal) {
      return;
    }
    final position = scrollable.position;
    if (!position.hasContentDimensions ||
        position.maxScrollExtent <= position.minScrollExtent) {
      return;
    }
    final viewport = RenderAbstractViewport.of(item);
    final start = viewport.getOffsetToReveal(item, .5).offset;
    final end = viewport.getOffsetToReveal(next, .5).offset;
    final target = (start + (end - start) * (value - value.floor())).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    // Paging already supplies the animation, including rebound and reduced
    // motion. A second scroll animation would trail behind the finger.
    // Move only this strip, leaving the surrounding vertical header alone.
    if ((position.pixels - target).abs() > .01) position.jumpTo(target);
  }

  @override
  void didUpdateWidget(PagingTabStrip<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.progress, widget.progress)) {
      oldWidget.progress?.removeListener(_onProgressChanged);
      widget.progress?.addListener(_onProgressChanged);
    }
    if (!widget.filledSelection ||
        widget.value == null ||
        !identical(oldWidget.progress, widget.progress) ||
        !listEquals(oldWidget.tabs, widget.tabs) ||
        !listEquals(oldWidget.progressTabs, widget.progressTabs)) {
      _selectionFade = null;
    } else if (oldWidget.value != widget.value && oldWidget.value != null) {
      _fadeTo(_indexOf(widget.value));
    }
    if (oldWidget.value != widget.value && widget.value != null) {
      final target = _indexOf(widget.value).toDouble();
      if (widget.progress?.isAttached == true) {
        _fallback.value = target;
      } else {
        _fallback.animateTo(
          target,
          duration: shouldReduceMotion(context)
              ? Duration.zero
              : TabPagingMotion.duration,
          curve: Curves.ease,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_fallback, widget.progress]),
    builder: (context, _) {
      _followProgress();
      final colors = Theme.of(context).colorScheme;
      final position = _position;
      final inactive = widget.unselectedColor ?? colors.onSurface;
      double weight(int index) =>
          widget.value == null ? 0 : _weight(index, position);

      final glass = LiquidGlassScope.isEnabled(context);
      final dark = Theme.of(context).brightness == Brightness.dark;
      final glassTokens =
          Theme.of(context).extension<BiliGlassTheme>() ??
          BiliGlassTheme.forBrightness(Theme.of(context).brightness);
      Color fillColor(int index) {
        if (glass) return Colors.transparent;
        final opacity = weight(index);
        if (opacity == 0) return Colors.transparent;
        // Interpolating RGB toward transparent black darkens the pill mid-fade.
        final fill = colors.primaryContainer;
        return fill.withValues(alpha: fill.a * opacity);
      }

      final keys = [
        for (final tab in widget.tabs)
          _itemKeys.putIfAbsent(tab, GlobalKey.new),
      ];

      final activeForeground = glass
          ? (dark ? const Color(0xFF14161A) : colors.primary)
          : colors.primary;
      final inactiveForeground = glass
          ? (dark ? const Color(0xDDDCE2EC) : const Color(0xCC2C333D))
          : inactive;

      final strip = CustomPaint(
        painter: glass && widget.value != null
            ? _LiquidGlassTabPillPainter(
                rowKey: _rowKey,
                itemKeys: keys,
                position: position,
                primary: colors.primary,
                tokens: glassTokens,
                dark: dark,
              )
            : null,
        foregroundPainter: glass
            ? null
            : _PagingIndicatorPainter(
                rowKey: _rowKey,
                itemKeys: keys,
                position: position,
                color: colors.primary,
                height: widget.indicatorHeight,
                fullWidth: widget.fullWidthIndicator,
                visible: !widget.filledSelection && widget.value != null,
              ),
        child: Row(
          key: _rowKey,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (index, tab) in widget.tabs.indexed)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: widget.spacing),
                child: SizedBox(
                  key: _itemKeys[tab],
                  child: Semantics(
                    selected: widget.value == tab,
                    child: TextButton(
                      key: widget.itemKey?.call(tab),
                      focusNode: widget.focusNodeFor?.call(context, tab),
                      onPressed: () => widget.onSelected(tab),
                      style: widget.buttonStyle.copyWith(
                        animationDuration: Duration.zero,
                        backgroundColor: widget.filledSelection || glass
                            ? WidgetStatePropertyAll(fillColor(index))
                            : null,
                        foregroundColor: WidgetStatePropertyAll(
                          Color.lerp(
                            inactiveForeground,
                            activeForeground,
                            weight(index),
                          ),
                        ),
                      ),
                      child:
                          widget.fullWidthIndicator ||
                              widget.filledSelection ||
                              glass
                          ? widget.labelBuilder(context, tab)
                          : Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                widget.labelBuilder(context, tab),
                                const SizedBox(height: 6),
                              ],
                            ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
      if (!glass) return strip;
      return DecoratedBox(
        decoration: BoxDecoration(
          color: dark ? const Color(0x4D1E222B) : const Color(0x140E1726),
          borderRadius: const BorderRadius.all(Radius.circular(999)),
          border: Border.all(
            color: dark ? const Color(0x28FFFFFF) : const Color(0x99FFFFFF),
            width: 0.8,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
          child: strip,
        ),
      );
    },
  );

  @override
  void dispose() {
    widget.progress?.removeListener(_onProgressChanged);
    _fallback.dispose();
    super.dispose();
  }
}

final class _PagingIndicatorPainter extends CustomPainter {
  const _PagingIndicatorPainter({
    required this.rowKey,
    required this.itemKeys,
    required this.position,
    required this.color,
    required this.height,
    required this.fullWidth,
    required this.visible,
  });

  final GlobalKey rowKey;
  final List<GlobalKey> itemKeys;
  final double position, height;
  final Color color;
  final bool fullWidth, visible;

  Rect? _rect(int index) {
    final row = rowKey.currentContext?.findRenderObject();
    final item = itemKeys[index].currentContext?.findRenderObject();
    if (row is! RenderBox || item is! RenderBox || !item.hasSize) return null;
    final offset = item.localToGlobal(Offset.zero, ancestor: row);
    final width = fullWidth ? item.size.width : 20.0;
    return Rect.fromLTWH(
      offset.dx + (item.size.width - width) / 2,
      offset.dy + item.size.height - height - (fullWidth ? 0 : 8),
      width,
      height,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (!visible || itemKeys.isEmpty) return;
    final value = position.clamp(0, itemKeys.length - 1).toDouble();
    final source = _rect(value.floor());
    final target = _rect(value.ceil());
    if (source == null || target == null) return;
    final rect = Rect.lerp(source, target, value - value.floor());
    if (rect != null) canvas.drawRect(rect, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PagingIndicatorPainter oldDelegate) => true;
}

/// Fluid Apple Liquid Glass capsule indicator for [PagingTabStrip].
///
/// Tracks horizontal swipe progress continuously with asymmetric lead/trail
/// liquid stretching (`easeOut` leading edge + `easeIn` trailing edge),
/// subtle vertical squish mid-flight, translucent crystal sheen, and a sharp
/// top-left Fresnel specular rim.
final class _LiquidGlassTabPillPainter extends CustomPainter {
  const _LiquidGlassTabPillPainter({
    required this.rowKey,
    required this.itemKeys,
    required this.position,
    required this.primary,
    required this.tokens,
    required this.dark,
  });

  final GlobalKey rowKey;
  final List<GlobalKey> itemKeys;
  final double position;
  final Color primary;
  final BiliGlassTheme tokens;
  final bool dark;

  Rect? _itemRect(int index) {
    final row = rowKey.currentContext?.findRenderObject();
    final item = itemKeys[index].currentContext?.findRenderObject();
    if (row is! RenderBox || item is! RenderBox || !item.hasSize) return null;
    final offset = item.localToGlobal(Offset.zero, ancestor: row);
    final pillHeight = math.min(34.0, math.max(24.0, item.size.height - 6.0));
    final pillTop = offset.dy + (item.size.height - pillHeight) / 2;
    return Rect.fromLTWH(offset.dx, pillTop, item.size.width, pillHeight);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (itemKeys.isEmpty) return;
    final value = position.clamp(0.0, (itemKeys.length - 1).toDouble());
    final startIdx = value.floor();
    final endIdx = value.ceil();
    final source = _itemRect(startIdx);
    final target = _itemRect(endIdx);
    if (source == null || target == null) return;

    final fract = value - startIdx;
    // Asymmetric lead/trail curves make the glass pill stretch organically
    // between adjacent tabs as the user swipes left/right.
    final lead = Curves.easeOutCubic.transform(fract);
    final trail = Curves.easeInCubic.transform(fract);
    final stretchPulse = math.sin(math.pi * fract);

    final movingRight = target.left >= source.left;
    final left = movingRight
        ? source.left + (target.left - source.left) * trail
        : source.left + (target.left - source.left) * lead;
    final right = movingRight
        ? source.right + (target.right - source.right) * lead
        : source.right + (target.right - source.right) * trail;
    final top =
        source.top + (target.top - source.top) * fract + stretchPulse * 1.4;
    final bottom =
        source.bottom +
        (target.bottom - source.bottom) * fract -
        stretchPulse * 1.4;

    final rect = Rect.fromLTRB(
      math.min(left, right),
      math.min(top, bottom - 2.0),
      math.max(left, right),
      math.max(top + 2.0, bottom),
    );
    final radius = Radius.circular(rect.height / 2);
    final rrect = RRect.fromRectAndRadius(rect, radius);

    // Subtle lifted shadow underneath the sliding glass droplet.
    final shadowPaint = Paint()
      ..color = tokens.shadowColor.withValues(
        alpha: dark
            ? (0.36 + stretchPulse * 0.16)
            : (0.12 + stretchPulse * 0.08),
      )
      ..maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        4.0 + stretchPulse * 3.0,
      );
    canvas.drawRRect(rrect.shift(Offset(0, 1.5 + stretchPulse)), shadowPaint);

    // High-contrast crisp floating pill matching Apple iOS 26/27 segmented
    // glass headers in both Light and Dark themes.
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: dark
            ? const [Color(0xFAFFFFFF), Color(0xEBEEF2F8)]
            : const [Color(0xFFFFFFFF), Color(0xF5F8FBFF)],
      ).createShader(rect);
    canvas.drawRRect(rrect, fillPaint);

    // Crisp Fresnel specular rim highlighting top-left & bottom-right bevels.
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9 + stretchPulse * 0.25
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: dark
            ? [
                const Color(0xFFFFFFFF),
                const Color(0x66FFFFFF),
                const Color(0xAAFFFFFF),
              ]
            : [
                tokens.specularTop,
                primary.withValues(alpha: 0.14),
                tokens.specularBottom,
              ],
        stops: const [0.0, 0.50, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rrect.deflate(0.45), rimPaint);
  }

  @override
  bool shouldRepaint(_LiquidGlassTabPillPainter oldDelegate) => true;
}
