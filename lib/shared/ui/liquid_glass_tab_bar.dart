import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/presentation/motion_preferences.dart';
import 'liquid_glass.dart';

/// Descriptor for a single destination inside [LiquidGlassTabBar].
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

/// Apple iOS 26/27 style floating Liquid Glass tab bar with a continuous,
/// finger-draggable magnifying glass droplet, velocity-driven liquid squash
/// and stretch, spring physics, and haptic tab-crossing feedback.
final class LiquidGlassTabBar<T extends Object> extends StatefulWidget {
  const LiquidGlassTabBar({
    super.key,
    required this.items,
    required this.selected,
    required this.atSelectedDestination,
    required this.onSelected,
    this.iconSize = 19.0,
    this.labelStyle,
    this.barHeight = 56.0,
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
      // Brief liquid lift impulse while gliding between tabs on tap.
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

                    // Volume-preserving liquid jelly squash & stretch driven by
                    // instantaneous horizontal motion across the dock.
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
                        // Outer crystal-clear floating Liquid Glass dock.
                        LiquidGlassSurface(
                          capsule: true,
                          variant: LiquidGlassVariant.regular,
                          blurSigma: 5.5,
                          refractionStrength: 0.78,
                          magnification: 0.02,
                          child: SizedBox(
                            width: dockWidth,
                            height: widget.barHeight,
                          ),
                        ),
                        // Resting subtle glass highlight or lifted magnifying
                        // optical glass droplet sliding smoothly across tabs.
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
                        // Tab icons & labels floating cleanly over the dock.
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
    required ColorScheme colors,
  }) {
    final isSelected = item.value == widget.selected;
    final proximity = showDroplet
        ? (1.0 - (index - dropletPosition).abs()).clamp(0.0, 1.0)
        : 0.0;
    final iconColor = Color.lerp(
      colors.onSurfaceVariant,
      colors.primary,
      proximity,
    )!;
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
                                      : FontWeight.w400,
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

/// The active glass pill inside [LiquidGlassTabBar].
///
/// At rest, renders a crisp specular crystal pill. While dragged or gliding,
/// transitions into an ultra-clear optical magnifying lens (`LiquidGlassSurface`
/// with high meniscus refraction + convex magnification) like Apple's iOS 26/27
/// Liquid Glass tab indicator.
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
        ? Color.lerp(const Color(0x38FFFFFF), const Color(0x18FFFFFF), lift)!
        : Color.lerp(const Color(0x78FFFFFF), const Color(0x28FFFFFF), lift)!;
    final borderColor = dark
        ? Color.lerp(const Color(0x52FFFFFF), const Color(0xB8FFFFFF), lift)!
        : Color.lerp(const Color(0xCCFFFFFF), const Color(0xFFFFFFFF), lift)!;

    final innerPill = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(Radius.circular(999)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            baseFill,
            Color.lerp(
              baseFill,
              primary.withValues(alpha: dark ? 0.14 : 0.10),
              0.35,
            )!,
          ],
        ),
        border: Border.all(color: borderColor, width: 0.9 + lift * 0.4),
        boxShadow: [
          BoxShadow(
            color: tokens.shadowColor.withValues(
              alpha: dark ? (0.28 + lift * 0.25) : (0.12 + lift * 0.14),
            ),
            blurRadius: 8 + lift * 14,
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
      magnification: 0.085 + lift * 0.04,
      tint: dark ? const Color(0x16FFFFFF) : const Color(0x1CFFFFFF),
      shadows: [
        BoxShadow(
          color: tokens.shadowColor.withValues(alpha: dark ? 0.48 : 0.22),
          blurRadius: 16 + lift * 10,
          offset: Offset(0, 4 + lift * 4),
        ),
      ],
      child: const SizedBox.expand(),
    );
  }
}
