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

/// Apple iOS 26/27 style floating horizontal Liquid Glass tab bar with a
/// continuous, finger-draggable magnifying glass droplet, velocity-driven
/// liquid squash and stretch, spring physics, and haptic tab-crossing feedback.
///
/// Tuned for both Light and Dark themes.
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
    duration: const Duration(milliseconds: 220),
    reverseDuration: const Duration(milliseconds: 260),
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
    final simulation = SpringSimulation(
      _spring,
      _position.value,
      target,
      velocity,
    );
    _position.animateWith(simulation);
  }

  double _rubberBand(double value, double min, double max) {
    if (value < min) {
      return min - (min - value) * 0.28;
    }
    if (value > max) {
      return max + (value - max) * 0.28;
    }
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

                    return Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        LiquidGlassSurface(
                          capsule: true,
                          variant: LiquidGlassVariant.regular,
                          blurSigma: 5.5,
                          refractionStrength: 0.78,
                          magnification: 0.02,
                          tint: dark
                              ? const Color(0x62161920)
                              : const Color(0x52FFFFFF),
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

/// Compact vertical floating Liquid Glass icon dock designed for iPhone Duo's
/// right-edge status-strip layout (sits cleanly underneath the top-right
/// clock/5G cluster, eliminating wasted right-edge whitespace in both Light
/// and Dark themes).
///
/// Supports direct vertical thumb-drag scrubbing with fluid liquid stretch,
/// magnifying glass lens lift, spring physics, and haptic ticks.
final class LiquidGlassVerticalTabBar<T extends Object> extends StatefulWidget {
  const LiquidGlassVerticalTabBar({
    super.key,
    required this.items,
    required this.selected,
    required this.atSelectedDestination,
    required this.onSelected,
    this.dockWidth = 56.0,
    this.slotHeight = 48.0,
    this.iconSize = 23.0,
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
    duration: const Duration(milliseconds: 220),
    reverseDuration: const Duration(milliseconds: 260),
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
          math.max(36.0, (availableHeight - innerPad * 2) / count),
        );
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

              // Vertical velocity stretch & horizontal slight compression.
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

              return Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  LiquidGlassSurface(
                    capsule: true,
                    variant: LiquidGlassVariant.regular,
                    blurSigma: 6.0,
                    refractionStrength: 0.78,
                    magnification: 0.02,
                    tint: dark
                        ? const Color(0x661A1D24)
                        : const Color(0x52FFFFFF),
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
                ],
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildVerticalItem({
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
        ? const Color(0xDEFFFFFF)
        : const Color(0xCC1A1D22);
    final iconColor = Color.lerp(inactiveColor, colors.primary, proximity)!;
    final scale = 1.0 + proximity * (0.06 + lift * 0.10);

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
                child: Icon(
                  proximity > 0.5 ? item.selectedIcon : item.icon,
                  size: widget.iconSize,
                  color: iconColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The active optical glass bubble inside [LiquidGlassTabBar] and
/// [LiquidGlassVerticalTabBar].
///
/// Styled for high visual clarity in both Light and Dark themes:
/// - Dark mode: deep translucent smoked glass bubble with crisp rim & accent glow
/// - Light mode: luminous bright crystal bubble with pure white specular rim
/// - While dragged or gliding: switches to an ultra-clear magnifying glass lens
///   (`blurSigma = 1.4`, high meniscus refraction + convex magnification).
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
        ? Color.lerp(const Color(0x780A0D12), const Color(0x28101620), lift)!
        : Color.lerp(const Color(0xD4FFFFFF), const Color(0x36FFFFFF), lift)!;
    final borderColor = dark
        ? Color.lerp(const Color(0x38FFFFFF), const Color(0xA8FFFFFF), lift)!
        : Color.lerp(const Color(0xE8FFFFFF), const Color(0xFFFFFFFF), lift)!;

    final innerPill = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(Radius.circular(999)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [
                  Color.lerp(baseFill, primary.withValues(alpha: 0.20), 0.22)!,
                  baseFill,
                ]
              : [
                  baseFill,
                  Color.lerp(baseFill, primary.withValues(alpha: 0.12), 0.20)!,
                ],
        ),
        border: Border.all(color: borderColor, width: 0.9 + lift * 0.4),
        boxShadow: [
          BoxShadow(
            color: tokens.shadowColor.withValues(
              alpha: dark ? (0.34 + lift * 0.24) : (0.14 + lift * 0.14),
            ),
            blurRadius: 10 + lift * 14,
            spreadRadius: lift * 0.5,
            offset: Offset(0, 2 + lift * 4),
          ),
        ],
      ),
      child: const SizedBox.expand(),
    );

    if (!activeOptical) return innerPill;

    return LiquidGlassSurface(
      capsule: true,
      variant: LiquidGlassVariant.clear,
      blurSigma: 1.4,
      refractionStrength: 0.96,
      magnification: 0.09 + lift * 0.04,
      tint: dark ? const Color(0x1E0D121A) : const Color(0x22FFFFFF),
      shadows: [
        BoxShadow(
          color: tokens.shadowColor.withValues(alpha: dark ? 0.52 : 0.24),
          blurRadius: 16 + lift * 10,
          offset: Offset(0, 4 + lift * 4),
        ),
      ],
      child: const SizedBox.expand(),
    );
  }
}
