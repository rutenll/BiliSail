import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/presentation/motion_preferences.dart';
import 'liquid_glass.dart';

/// Descriptor for a single destination inside [LiquidGlassTabBar] and
/// [LiquidGlassVerticalTabBar].
final class LiquidGlassTabItem<T extends Object> {
  const LiquidGlassTabItem({
    required this.value,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    this.key,
  });

  final T value;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Key? key;
}

/// Apple iOS 26/27 style floating horizontal Liquid Glass tab bar backed by
/// native `UIGlassEffect` on iOS 26+ (crystal clear on both pure white and dark
/// backgrounds), with a fluid finger-draggable magnifying droplet and a live
/// floating Liquid Glass label callout above the thumb while sliding.
final class LiquidGlassTabBar<T extends Object> extends StatefulWidget {
  const LiquidGlassTabBar({
    super.key,
    required this.items,
    required this.selected,
    required this.atSelectedDestination,
    required this.onSelected,
    this.iconSize = 19.0,
    this.labelStyle,
    this.barHeight = 58.0,
    this.maxWidth = 420.0,
  });

  final List<LiquidGlassTabItem<T>> items;
  final T? selected;
  final bool atSelectedDestination;
  final ValueChanged<T> onSelected;
  final double iconSize;
  final TextStyle? labelStyle;
  final double barHeight;
  final double maxWidth;

  @override
  State<LiquidGlassTabBar<T>> createState() => _LiquidGlassTabBarState<T>();
}

final class _LiquidGlassTabBarState<T extends Object>
    extends State<LiquidGlassTabBar<T>>
    with TickerProviderStateMixin {
  static const _spring = SpringDescription(
    mass: 1.0,
    stiffness: 380.0,
    damping: 25.0,
  );

  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: _selectedIndex().toDouble(),
  );
  late final AnimationController _lift = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
    reverseDuration: const Duration(milliseconds: 240),
  );

  bool _dragging = false;
  int? _lastHapticIndex;
  double _smoothedDragVelocity = 0.0;
  double _lastDragX = 0.0;
  Duration? _lastDragTime;

  int _selectedIndex() {
    final selected = widget.selected;
    if (selected == null || widget.items.isEmpty) return 0;
    final idx = widget.items.indexWhere((item) => item.value == selected);
    return idx < 0 ? 0 : idx;
  }

  bool get _hasSelection =>
      widget.selected != null &&
      widget.items.any((item) => item.value == widget.selected);

  @override
  void didUpdateWidget(covariant LiquidGlassTabBar<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_dragging || widget.items.isEmpty) return;
    final target = _selectedIndex().toDouble();
    final maxIdx = (widget.items.length - 1).toDouble();
    if (_position.value > maxIdx) {
      _position.value = target;
      return;
    }
    if (oldWidget.selected != widget.selected && _hasSelection) {
      _animateToIndex(target);
    }
  }

  @override
  void dispose() {
    _position.dispose();
    _lift.dispose();
    super.dispose();
  }

  void _animateToIndex(double target, {double velocity = 0.0}) {
    if (shouldReduceMotion(context)) {
      _position.value = target;
      return;
    }
    _position.animateWith(
      SpringSimulation(_spring, _position.value, target, velocity),
    );
  }

  double _rubberBand(double value, double min, double max) {
    if (value < min) return min - (min - value) * 0.28;
    if (value > max) return max + (value - max) * 0.28;
    return value;
  }

  void _handleDragStart(DragStartDetails details, double trackWidth) {
    if (widget.items.length < 2 || trackWidth <= 0) return;
    final count = widget.items.length;
    final slotWidth = trackWidth / count;
    final raw = ((details.localPosition.dx - slotWidth * 0.5) / slotWidth)
        .clamp(0.0, (count - 1).toDouble());
    _position.stop();
    setState(() {
      _dragging = true;
      _smoothedDragVelocity = 0.0;
      _lastDragX = details.localPosition.dx;
      _lastDragTime = details.sourceTimeStamp;
      _lastHapticIndex = raw.round().clamp(0, count - 1);
    });
    _position.value = raw;
    if (!shouldReduceMotion(context)) {
      _lift.animateTo(1.0, curve: Curves.easeOutBack);
    }
    HapticFeedback.selectionClick();
  }

  void _handleDragUpdate(DragUpdateDetails details, double trackWidth) {
    if (!_dragging || widget.items.length < 2 || trackWidth <= 0) return;
    final count = widget.items.length;
    final slotWidth = trackWidth / count;
    final raw = (details.localPosition.dx - slotWidth * 0.5) / slotWidth;
    final damped = _rubberBand(raw, 0.0, (count - 1).toDouble());

    final now = details.sourceTimeStamp;
    final dx = details.localPosition.dx - _lastDragX;
    final dtMs = (_lastDragTime != null && now != null)
        ? math.max(4, (now - _lastDragTime!).inMilliseconds)
        : 16;
    final instSlotVel = (dx / slotWidth) / (dtMs / 1000.0);
    _smoothedDragVelocity = _smoothedDragVelocity * 0.62 + instSlotVel * 0.38;
    _lastDragX = details.localPosition.dx;
    _lastDragTime = now;

    _position.value = damped;

    final nearest = damped.round().clamp(0, count - 1);
    if (_lastHapticIndex != nearest) {
      _lastHapticIndex = nearest;
      HapticFeedback.selectionClick();
    }
  }

  void _handleDragEnd(DragEndDetails details, double trackWidth) {
    if (!_dragging) return;
    final count = widget.items.length;
    final slotWidth = trackWidth > 0 ? trackWidth / count : 80.0;
    final releaseVel = details.velocity.pixelsPerSecond.dx / slotWidth;
    final projected = (_position.value + releaseVel * 0.09).round().clamp(
      0,
      count - 1,
    );

    setState(() {
      _dragging = false;
      _smoothedDragVelocity = 0.0;
      _lastHapticIndex = null;
    });
    _lift.reverse();
    _animateToIndex(projected.toDouble(), velocity: releaseVel.clamp(-14, 14));

    final chosen = widget.items[projected].value;
    if (chosen != widget.selected || !widget.atSelectedDestination) {
      widget.onSelected(chosen);
    }
  }

  void _handleDragCancel() {
    if (!_dragging) return;
    setState(() {
      _dragging = false;
      _smoothedDragVelocity = 0.0;
      _lastHapticIndex = null;
    });
    _lift.reverse();
    _animateToIndex(_selectedIndex().toDouble());
  }

  void _handleTap(int index) {
    final item = widget.items[index];
    final target = index.toDouble();
    final distance = (target - _position.value).abs();
    if (!shouldReduceMotion(context) && distance > 0.2) {
      _lift.forward(from: 0.0).then((_) {
        if (mounted && !_dragging) _lift.reverse();
      });
    }
    _animateToIndex(target);
    HapticFeedback.selectionClick();
    if (item.value != widget.selected || !widget.atSelectedDestination) {
      widget.onSelected(item.value);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final glassTokens =
        theme.extension<BiliGlassTheme>() ??
        BiliGlassTheme.forBrightness(theme.brightness);
    final reduceMotion = shouldReduceMotion(context);
    final count = widget.items.length;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          6,
          16,
          math.max(10.0, bottomInset > 0 ? bottomInset * 0.45 + 4.0 : 10.0),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: widget.maxWidth),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final dockWidth = constraints.maxWidth;
              const innerHorizontalPadding = 5.0;
              const innerVerticalPadding = 4.0;
              final trackWidth = math.max(
                1.0,
                dockWidth - innerHorizontalPadding * 2,
              );
              final slotWidth = trackWidth / count;

              return GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragStart: (d) => _handleDragStart(d, trackWidth),
                onHorizontalDragUpdate: (d) => _handleDragUpdate(d, trackWidth),
                onHorizontalDragEnd: (d) => _handleDragEnd(d, trackWidth),
                onHorizontalDragCancel: _handleDragCancel,
                child: AnimatedBuilder(
                  animation: Listenable.merge([_position, _lift]),
                  builder: (context, _) {
                    final pos = _position.value;
                    final lift = reduceMotion
                        ? 0.0
                        : _lift.value.clamp(0.0, 1.0);
                    final activeVelocity = _dragging
                        ? _smoothedDragVelocity.abs()
                        : _position.velocity.abs();

                    final stretchX = reduceMotion
                        ? 1.0
                        : 1.0 +
                              (activeVelocity * 0.036).clamp(0.0, 0.24) +
                              lift * 0.08;
                    final squashY = reduceMotion
                        ? 1.0
                        : (1.0 -
                                  (activeVelocity * 0.015).clamp(0.0, 0.08) +
                                  lift * 0.12)
                              .clamp(0.88, 1.16);

                    final showDroplet = _hasSelection || _dragging;
                    final dropletLeft =
                        innerHorizontalPadding + pos * slotWidth;
                    final dropletHeight =
                        widget.barHeight - innerVerticalPadding * 2;
                    final hoveredIndex = pos.round().clamp(0, count - 1);
                    final hoveredItem = widget.items[hoveredIndex];
                    final calloutCenterX = (dropletLeft + slotWidth * 0.5)
                        .clamp(56.0, math.max(56.0, dockWidth - 56.0));

                    return Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        // Outer native Apple UIGlassEffect (on iOS 26+) or
                        // crystal-clear Impeller glass dock (no grey tint!).
                        LiquidGlassSurface(
                          capsule: true,
                          variant: LiquidGlassVariant.regular,
                          interactive: true,
                          blurSigma: 6.0,
                          refractionStrength: 0.72,
                          magnification: 0.02,
                          child: SizedBox(
                            width: dockWidth,
                            height: widget.barHeight,
                          ),
                        ),
                        if (showDroplet)
                          Positioned(
                            left: dropletLeft,
                            top: innerVerticalPadding,
                            width: slotWidth,
                            height: dropletHeight,
                            child: IgnorePointer(
                              child: Transform.scale(
                                scaleX: stretchX,
                                scaleY: squashY,
                                child: _LiquidDropletLens(
                                  lift: lift,
                                  dragging: _dragging,
                                  dark: dark,
                                  tokens: glassTokens,
                                  primary: colors.primary,
                                ),
                              ),
                            ),
                          ),
                        SizedBox(
                          width: dockWidth,
                          height: widget.barHeight,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: innerHorizontalPadding,
                              vertical: innerVerticalPadding,
                            ),
                            child: Row(
                              children: [
                                for (var i = 0; i < count; i++)
                                  Expanded(
                                    child: _buildTabItem(
                                      context: context,
                                      index: i,
                                      item: widget.items[i],
                                      dropletPosition: pos,
                                      lift: lift,
                                      showDroplet: showDroplet,
                                      dark: dark,
                                      colors: colors,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        // Floating glass callout directly above the user's
                        // thumb while dragging horizontally so they always
                        // know which tab they are hovering over.
                        if (_dragging)
                          Positioned(
                            left: calloutCenterX - 54,
                            width: 108,
                            bottom: widget.barHeight + 14,
                            child: IgnorePointer(
                              child: Center(
                                child: _SlideCalloutPill(
                                  icon: hoveredItem.selectedIcon,
                                  label: hoveredItem.label,
                                  primary: colors.primary,
                                  dark: dark,
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildTabItem({
    required BuildContext context,
    required int index,
    required LiquidGlassTabItem<T> item,
    required double dropletPosition,
    required double lift,
    required bool showDroplet,
    required bool dark,
    required ColorScheme colors,
  }) {
    final isSelected = item.value == widget.selected;
    final proximity = showDroplet
        ? (1.0 - (index - dropletPosition).abs()).clamp(0.0, 1.0)
        : 0.0;
    final inactiveColor = dark
        ? const Color(0xD6FFFFFF)
        : const Color(0xCC1A1D22);
    final iconColor = Color.lerp(inactiveColor, colors.primary, proximity)!;
    final itemScale = 1.0 + proximity * (0.04 + lift * 0.08);

    return Tooltip(
      message: item.label,
      child: Semantics(
        selected: isSelected,
        button: true,
        label: item.label,
        child: InkWell(
          key: item.key,
          borderRadius: BorderRadius.circular(999),
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          onTap: () => _handleTap(index),
          child: Center(
            child: ExcludeSemantics(
              child: Transform.scale(
                scale: itemScale,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      proximity > 0.5 ? item.selectedIcon : item.icon,
                      size: widget.iconSize,
                      color: iconColor,
                    ),
                    const SizedBox(height: 1),
                    MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.3,
                      child: Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            (widget.labelStyle ?? const TextStyle(fontSize: 11))
                                .copyWith(
                                  fontWeight: proximity > 0.5
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: iconColor,
                                ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Vertical floating Liquid Glass dock designed for iPhone Duo's right-edge
/// status-strip layout (sits cleanly underneath the top-right clock/5G
/// cluster, eliminating wasted right-edge whitespace in both Light and Dark
/// themes).
///
/// Always displays crisp icon + short label on every slot, and pops a floating
/// Liquid Glass callout pill to the left of the active slot while sliding so
/// the user's thumb never hides which destination is highlighted.
final class LiquidGlassVerticalTabBar<T extends Object> extends StatefulWidget {
  const LiquidGlassVerticalTabBar({
    super.key,
    required this.items,
    required this.selected,
    required this.atSelectedDestination,
    required this.onSelected,
    this.dockWidth = 64.0,
    this.slotHeight = 52.0,
    this.iconSize = 20.0,
  });

  final List<LiquidGlassTabItem<T>> items;
  final T? selected;
  final bool atSelectedDestination;
  final ValueChanged<T> onSelected;
  final double dockWidth;
  final double slotHeight;
  final double iconSize;

  @override
  State<LiquidGlassVerticalTabBar<T>> createState() =>
      _LiquidGlassVerticalTabBarState<T>();
}

final class _LiquidGlassVerticalTabBarState<T extends Object>
    extends State<LiquidGlassVerticalTabBar<T>>
    with TickerProviderStateMixin {
  static const _spring = SpringDescription(
    mass: 1.0,
    stiffness: 380.0,
    damping: 25.0,
  );

  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: _selectedIndex().toDouble(),
  );
  late final AnimationController _lift = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
    reverseDuration: const Duration(milliseconds: 240),
  );

  bool _dragging = false;
  int? _lastHapticIndex;
  double _smoothedDragVelocity = 0.0;
  double _lastDragY = 0.0;
  Duration? _lastDragTime;

  int _selectedIndex() {
    final selected = widget.selected;
    if (selected == null || widget.items.isEmpty) return 0;
    final idx = widget.items.indexWhere((item) => item.value == selected);
    return idx < 0 ? 0 : idx;
  }

  bool get _hasSelection =>
      widget.selected != null &&
      widget.items.any((item) => item.value == widget.selected);

  @override
  void didUpdateWidget(covariant LiquidGlassVerticalTabBar<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_dragging || widget.items.isEmpty) return;
    final target = _selectedIndex().toDouble();
    final maxIdx = (widget.items.length - 1).toDouble();
    if (_position.value > maxIdx) {
      _position.value = target;
      return;
    }
    if (oldWidget.selected != widget.selected && _hasSelection) {
      _animateToIndex(target);
    }
  }

  @override
  void dispose() {
    _position.dispose();
    _lift.dispose();
    super.dispose();
  }

  void _animateToIndex(double target, {double velocity = 0.0}) {
    if (shouldReduceMotion(context)) {
      _position.value = target;
      return;
    }
    _position.animateWith(
      SpringSimulation(_spring, _position.value, target, velocity),
    );
  }

  double _rubberBand(double value, double min, double max) {
    if (value < min) return min - (min - value) * 0.28;
    if (value > max) return max + (value - max) * 0.28;
    return value;
  }

  void _handleDragStart(DragStartDetails details, double slotHeight) {
    if (widget.items.length < 2 || slotHeight <= 0) return;
    final count = widget.items.length;
    final raw = ((details.localPosition.dy - slotHeight * 0.5) / slotHeight)
        .clamp(0.0, (count - 1).toDouble());
    _position.stop();
    setState(() {
      _dragging = true;
      _smoothedDragVelocity = 0.0;
      _lastDragY = details.localPosition.dy;
      _lastDragTime = details.sourceTimeStamp;
      _lastHapticIndex = raw.round().clamp(0, count - 1);
    });
    _position.value = raw;
    if (!shouldReduceMotion(context)) {
      _lift.animateTo(1.0, curve: Curves.easeOutBack);
    }
    HapticFeedback.selectionClick();
  }

  void _handleDragUpdate(DragUpdateDetails details, double slotHeight) {
    if (!_dragging || widget.items.length < 2 || slotHeight <= 0) return;
    final count = widget.items.length;
    final raw = (details.localPosition.dy - slotHeight * 0.5) / slotHeight;
    final damped = _rubberBand(raw, 0.0, (count - 1).toDouble());

    final now = details.sourceTimeStamp;
    final dy = details.localPosition.dy - _lastDragY;
    final dtMs = (_lastDragTime != null && now != null)
        ? math.max(4, (now - _lastDragTime!).inMilliseconds)
        : 16;
    final instSlotVel = (dy / slotHeight) / (dtMs / 1000.0);
    _smoothedDragVelocity = _smoothedDragVelocity * 0.62 + instSlotVel * 0.38;
    _lastDragY = details.localPosition.dy;
    _lastDragTime = now;

    _position.value = damped;

    final nearest = damped.round().clamp(0, count - 1);
    if (_lastHapticIndex != nearest) {
      _lastHapticIndex = nearest;
      HapticFeedback.selectionClick();
    }
  }

  void _handleDragEnd(DragEndDetails details, double slotHeight) {
    if (!_dragging) return;
    final count = widget.items.length;
    final releaseVel = details.velocity.pixelsPerSecond.dy / slotHeight;
    final projected = (_position.value + releaseVel * 0.09).round().clamp(
      0,
      count - 1,
    );

    setState(() {
      _dragging = false;
      _smoothedDragVelocity = 0.0;
      _lastHapticIndex = null;
    });
    _lift.reverse();
    _animateToIndex(projected.toDouble(), velocity: releaseVel.clamp(-14, 14));

    final chosen = widget.items[projected].value;
    if (chosen != widget.selected || !widget.atSelectedDestination) {
      widget.onSelected(chosen);
    }
  }

  void _handleDragCancel() {
    if (!_dragging) return;
    setState(() {
      _dragging = false;
      _smoothedDragVelocity = 0.0;
      _lastHapticIndex = null;
    });
    _lift.reverse();
    _animateToIndex(_selectedIndex().toDouble());
  }

  void _handleTap(int index) {
    final item = widget.items[index];
    final target = index.toDouble();
    final distance = (target - _position.value).abs();
    if (!shouldReduceMotion(context) && distance > 0.2) {
      _lift.forward(from: 0.0).then((_) {
        if (mounted && !_dragging) _lift.reverse();
      });
    }
    _animateToIndex(target);
    HapticFeedback.selectionClick();
    if (item.value != widget.selected || !widget.atSelectedDestination) {
      widget.onSelected(item.value);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final glassTokens =
        theme.extension<BiliGlassTheme>() ??
        BiliGlassTheme.forBrightness(theme.brightness);
    final reduceMotion = shouldReduceMotion(context);
    final count = widget.items.length;

    return LayoutBuilder(
      builder: (context, constraints) {
        const innerPad = 5.0;
        final availableHeight = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : count * widget.slotHeight + innerPad * 2;
        final slotHeight = math.min(
          widget.slotHeight,
          math.max(40.0, (availableHeight - innerPad * 2) / count),
        );
        final showInlineLabels = slotHeight >= 44.0;
        final dockHeight = slotHeight * count + innerPad * 2;
        final dropletWidth = widget.dockWidth - innerPad * 2;

        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onVerticalDragStart: (d) => _handleDragStart(d, slotHeight),
          onVerticalDragUpdate: (d) => _handleDragUpdate(d, slotHeight),
          onVerticalDragEnd: (d) => _handleDragEnd(d, slotHeight),
          onVerticalDragCancel: _handleDragCancel,
          child: AnimatedBuilder(
            animation: Listenable.merge([_position, _lift]),
            builder: (context, _) {
              final pos = _position.value;
              final lift = reduceMotion ? 0.0 : _lift.value.clamp(0.0, 1.0);
              final activeVelocity = _dragging
                  ? _smoothedDragVelocity.abs()
                  : _position.velocity.abs();

              final stretchY = reduceMotion
                  ? 1.0
                  : 1.0 +
                        (activeVelocity * 0.036).clamp(0.0, 0.24) +
                        lift * 0.08;
              final squashX = reduceMotion
                  ? 1.0
                  : (1.0 -
                            (activeVelocity * 0.015).clamp(0.0, 0.08) +
                            lift * 0.12)
                        .clamp(0.88, 1.16);

              final showDroplet = _hasSelection || _dragging;
              final dropletTop = innerPad + pos * slotHeight;
              final hoveredIndex = pos.round().clamp(0, count - 1);
              final hoveredItem = widget.items[hoveredIndex];
              final calloutTop = (dropletTop + (slotHeight - 38) * 0.5)
                  .clamp(0.0, math.max(0.0, dockHeight - 38))
                  .toDouble();

              return Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  LiquidGlassSurface(
                    capsule: true,
                    variant: LiquidGlassVariant.regular,
                    interactive: true,
                    blurSigma: 6.0,
                    refractionStrength: 0.72,
                    magnification: 0.02,
                    child: SizedBox(
                      width: widget.dockWidth,
                      height: dockHeight,
                    ),
                  ),
                  if (showDroplet)
                    Positioned(
                      left: innerPad,
                      top: dropletTop,
                      width: dropletWidth,
                      height: slotHeight,
                      child: IgnorePointer(
                        child: Transform.scale(
                          scaleX: squashX,
                          scaleY: stretchY,
                          child: _LiquidDropletLens(
                            lift: lift,
                            dragging: _dragging,
                            dark: dark,
                            tokens: glassTokens,
                            primary: colors.primary,
                          ),
                        ),
                      ),
                    ),
                  SizedBox(
                    width: widget.dockWidth,
                    height: dockHeight,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: innerPad),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < count; i++)
                            SizedBox(
                              width: widget.dockWidth,
                              height: slotHeight,
                              child: _buildVerticalItem(
                                context: context,
                                index: i,
                                item: widget.items[i],
                                dropletPosition: pos,
                                lift: lift,
                                showDroplet: showDroplet,
                                showInlineLabel: showInlineLabels,
                                dark: dark,
                                colors: colors,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  // Floating glass callout to the LEFT of the right-edge dock
                  // while scrubbing vertically so the user's thumb never
                  // conceals the active icon's name.
                  if (_dragging)
                    Positioned(
                      right: widget.dockWidth + 12,
                      top: calloutTop,
                      child: IgnorePointer(
                        child: _SlideCalloutPill(
                          icon: hoveredItem.selectedIcon,
                          label: hoveredItem.label,
                          primary: colors.primary,
                          dark: dark,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildVerticalItem({
    required BuildContext context,
    required int index,
    required LiquidGlassTabItem<T> item,
    required double dropletPosition,
    required double lift,
    required bool showDroplet,
    required bool showInlineLabel,
    required bool dark,
    required ColorScheme colors,
  }) {
    final isSelected = item.value == widget.selected;
    final proximity = showDroplet
        ? (1.0 - (index - dropletPosition).abs()).clamp(0.0, 1.0)
        : 0.0;
    final inactiveColor = dark
        ? const Color(0xDEFFFFFF)
        : const Color(0xCC1A1D22);
    final iconColor = Color.lerp(inactiveColor, colors.primary, proximity)!;
    final scale = 1.0 + proximity * (0.04 + lift * 0.08);

    return Tooltip(
      message: item.label,
      child: Semantics(
        selected: isSelected,
        button: true,
        label: item.label,
        child: InkWell(
          key: item.key,
          borderRadius: BorderRadius.circular(999),
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          onTap: () => _handleTap(index),
          child: Center(
            child: ExcludeSemantics(
              child: Transform.scale(
                scale: scale,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      proximity > 0.5 ? item.selectedIcon : item.icon,
                      size: widget.iconSize,
                      color: iconColor,
                    ),
                    if (showInlineLabel) ...[
                      const SizedBox(height: 1),
                      MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.2,
                        child: Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            height: 1.15,
                            fontWeight: proximity > 0.5
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: iconColor,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Floating Liquid Glass destination callout shown while finger-scrubbing so
/// the user always knows which icon/destination they are hovering over.
final class _SlideCalloutPill extends StatelessWidget {
  const _SlideCalloutPill({
    required this.icon,
    required this.label,
    required this.primary,
    required this.dark,
  });

  final IconData icon;
  final String label;
  final Color primary;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return LiquidGlassSurface(
      capsule: true,
      variant: LiquidGlassVariant.prominent,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: primary),
          const SizedBox(width: 6),
          Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: dark ? Colors.white : const Color(0xFF14161A),
            ),
          ),
        ],
      ),
    );
  }
}

/// The active optical glass bubble inside [LiquidGlassTabBar] and
/// [LiquidGlassVerticalTabBar].
///
/// Uses `BlurStyle.outer` shadows exclusively so Light Mode stays pure luminous
/// crystal white (never grey!). While dragged or gliding, activates the
/// Impeller convex magnifying optical glass lens (`preferNativeGlass: false`).
final class _LiquidDropletLens extends StatelessWidget {
  const _LiquidDropletLens({
    required this.lift,
    required this.dragging,
    required this.dark,
    required this.tokens,
    required this.primary,
  });

  final double lift;
  final bool dragging;
  final bool dark;
  final BiliGlassTheme tokens;
  final Color primary;

  @override
  Widget build(BuildContext context) {
    final activeOptical = dragging || lift > 0.08;
    final baseFill = dark
        ? Color.lerp(const Color(0x46FFFFFF), const Color(0x1CFFFFFF), lift)!
        : Color.lerp(const Color(0xE8FFFFFF), const Color(0x48FFFFFF), lift)!;
    final borderColor = dark
        ? Color.lerp(const Color(0x44FFFFFF), const Color(0xAAFFFFFF), lift)!
        : Color.lerp(const Color(0xF5FFFFFF), const Color(0xFFFFFFFF), lift)!;

    final innerPill = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(Radius.circular(999)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [
                  Color.lerp(baseFill, primary.withValues(alpha: 0.24), 0.22)!,
                  const Color(0x20FFFFFF),
                ]
              : [
                  const Color(0xF2FFFFFF),
                  Color.lerp(
                    const Color(0xDCFFFFFF),
                    primary.withValues(alpha: 0.08),
                    0.25,
                  )!,
                ],
        ),
        border: Border.all(color: borderColor, width: 0.9 + lift * 0.35),
        boxShadow: [
          BoxShadow(
            color: tokens.shadowColor.withValues(
              alpha: dark ? (0.34 + lift * 0.22) : (0.14 + lift * 0.12),
            ),
            blurRadius: 10 + lift * 12,
            offset: Offset(0, 2 + lift * 3),
            blurStyle: BlurStyle.outer,
          ),
        ],
      ),
      child: const SizedBox.expand(),
    );

    if (!activeOptical) return innerPill;

    return LiquidGlassSurface(
      capsule: true,
      variant: LiquidGlassVariant.clear,
      preferNativeGlass: false,
      blurSigma: 1.4,
      refractionStrength: 0.94,
      magnification: 0.09 + lift * 0.04,
      tint: dark ? const Color(0x1EFFFFFF) : const Color(0x28FFFFFF),
      shadows: [
        BoxShadow(
          color: tokens.shadowColor.withValues(alpha: dark ? 0.46 : 0.18),
          blurRadius: 14 + lift * 8,
          offset: Offset(0, 3 + lift * 3),
          blurStyle: BlurStyle.outer,
        ),
      ],
      child: const SizedBox.expand(),
    );
  }
}
