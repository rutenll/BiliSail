import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/rendering.dart' show PlatformViewHitTestBehavior;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/presentation/foldable_display_scope.dart';
import '../../core/presentation/motion_preferences.dart';
import '../../domain/app_material_style.dart';

/// Color tokens for Liquid Glass floating chrome in light and dark modes.
final class BiliGlassTheme extends ThemeExtension<BiliGlassTheme> {
  const BiliGlassTheme({
    required this.regularTint,
    required this.clearTint,
    required this.prominentTint,
    required this.subtleTint,
    required this.activeIndicatorTint,
    required this.specularTop,
    required this.specularBottom,
    required this.shadowColor,
    required this.highContrastSurfaceLight,
    required this.highContrastSurfaceDark,
  });

  factory BiliGlassTheme.forBrightness(Brightness brightness) =>
      brightness == Brightness.dark ? darkTokens : lightTokens;

  static const lightTokens = BiliGlassTheme(
    regularTint: Color(0x36FFFFFF),
    clearTint: Color(0x18FFFFFF),
    prominentTint: Color(0x7AFFFFFF),
    subtleTint: Color(0x26FFFFFF),
    activeIndicatorTint: Color(0xCCFFFFFF),
    specularTop: Color(0xF5FFFFFF),
    specularBottom: Color(0x90DCE9F8),
    shadowColor: Color(0x180D1B2A),
    highContrastSurfaceLight: Color(0xF8FFFFFF),
    highContrastSurfaceDark: Color(0xF21C2530),
  );

  static const darkTokens = BiliGlassTheme(
    regularTint: Color(0x3A111924),
    clearTint: Color(0x1A0B1018),
    prominentTint: Color(0x6E17212E),
    subtleTint: Color(0x2615202D),
    activeIndicatorTint: Color(0x32FFFFFF),
    specularTop: Color(0x8EFFFFFF),
    specularBottom: Color(0x429CC2E8),
    shadowColor: Color(0x78000000),
    highContrastSurfaceLight: Color(0xF5F8FBFF),
    highContrastSurfaceDark: Color(0xF21C2530),
  );

  final Color regularTint;
  final Color clearTint;
  final Color prominentTint;
  final Color subtleTint;
  final Color activeIndicatorTint;
  final Color specularTop;
  final Color specularBottom;
  final Color shadowColor;
  final Color highContrastSurfaceLight;
  final Color highContrastSurfaceDark;

  @override
  BiliGlassTheme copyWith({
    Color? regularTint,
    Color? clearTint,
    Color? prominentTint,
    Color? subtleTint,
    Color? activeIndicatorTint,
    Color? specularTop,
    Color? specularBottom,
    Color? shadowColor,
    Color? highContrastSurfaceLight,
    Color? highContrastSurfaceDark,
  }) => BiliGlassTheme(
    regularTint: regularTint ?? this.regularTint,
    clearTint: clearTint ?? this.clearTint,
    prominentTint: prominentTint ?? this.prominentTint,
    subtleTint: subtleTint ?? this.subtleTint,
    activeIndicatorTint: activeIndicatorTint ?? this.activeIndicatorTint,
    specularTop: specularTop ?? this.specularTop,
    specularBottom: specularBottom ?? this.specularBottom,
    shadowColor: shadowColor ?? this.shadowColor,
    highContrastSurfaceLight:
        highContrastSurfaceLight ?? this.highContrastSurfaceLight,
    highContrastSurfaceDark:
        highContrastSurfaceDark ?? this.highContrastSurfaceDark,
  );

  @override
  BiliGlassTheme lerp(ThemeExtension<BiliGlassTheme>? other, double t) {
    if (other is! BiliGlassTheme) return this;
    return BiliGlassTheme(
      regularTint: Color.lerp(regularTint, other.regularTint, t)!,
      clearTint: Color.lerp(clearTint, other.clearTint, t)!,
      prominentTint: Color.lerp(prominentTint, other.prominentTint, t)!,
      subtleTint: Color.lerp(subtleTint, other.subtleTint, t)!,
      activeIndicatorTint: Color.lerp(
        activeIndicatorTint,
        other.activeIndicatorTint,
        t,
      )!,
      specularTop: Color.lerp(specularTop, other.specularTop, t)!,
      specularBottom: Color.lerp(specularBottom, other.specularBottom, t)!,
      shadowColor: Color.lerp(shadowColor, other.shadowColor, t)!,
      highContrastSurfaceLight: Color.lerp(
        highContrastSurfaceLight,
        other.highContrastSurfaceLight,
        t,
      )!,
      highContrastSurfaceDark: Color.lerp(
        highContrastSurfaceDark,
        other.highContrastSurfaceDark,
        t,
      )!,
    );
  }
}

/// Visual density variants mirroring Apple's Liquid Glass material hierarchy.
enum LiquidGlassVariant {
  /// Standard floating navigation chrome (floating tab bar, side rail, headers).
  regular,

  /// High-transparency glass designed for media-rich surfaces (player controls).
  clear,

  /// Elevated glass surface for popups, dialogs, and toast notices.
  prominent,

  /// Lightweight translucent pill for secondary chips and inline search fields.
  subtle,
}

/// Ambient Liquid Glass state provided at the app root.
final class LiquidGlassScope extends InheritedWidget {
  const LiquidGlassScope({
    super.key,
    required this.enabled,
    required this.nativeBackingAvailable,
    required this.reduceTransparency,
    this.program,
    required super.child,
  });

  final bool enabled;
  final bool nativeBackingAvailable;
  final bool reduceTransparency;
  final ui.FragmentProgram? program;

  static LiquidGlassScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LiquidGlassScope>();

  static bool isEnabled(BuildContext context) =>
      maybeOf(context)?.enabled ?? false;

  static bool shouldEnable({
    required AppMaterialStyle preference,
    required bool supportsNativeLiquidGlass,
    required TargetPlatform platform,
  }) => switch (preference) {
    AppMaterialStyle.liquidGlass => true,
    AppMaterialStyle.standard => false,
    AppMaterialStyle.automatic =>
      platform == TargetPlatform.iOS && supportsNativeLiquidGlass,
  };

  @override
  bool updateShouldNotify(LiquidGlassScope oldWidget) =>
      enabled != oldWidget.enabled ||
      nativeBackingAvailable != oldWidget.nativeBackingAvailable ||
      reduceTransparency != oldWidget.reduceTransparency ||
      !identical(program, oldWidget.program);
}

/// Loads the Impeller Liquid Glass shader once and publishes [LiquidGlassScope].
final class LiquidGlassHost extends StatefulWidget {
  const LiquidGlassHost({
    super.key,
    required this.materialStyle,
    required this.child,
  });

  final AppMaterialStyle materialStyle;
  final Widget child;

  @override
  State<LiquidGlassHost> createState() => _LiquidGlassHostState();
}

final class _LiquidGlassHostState extends State<LiquidGlassHost> {
  static Future<ui.FragmentProgram?>? _sharedProgramLoad;
  ui.FragmentProgram? _program;

  @override
  void initState() {
    super.initState();
    _loadShaderIfSupported();
  }

  void _loadShaderIfSupported() {
    if (!ui.ImageFilter.isShaderFilterSupported) return;
    _sharedProgramLoad ??= ui.FragmentProgram.fromAsset(
      'shaders/liquid_glass.frag',
    ).then<ui.FragmentProgram?>((value) => value, onError: (_) => null);
    unawaited(
      _sharedProgramLoad!.then((program) {
        if (mounted && program != null && !identical(_program, program)) {
          setState(() => _program = program);
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final foldable = FoldableDisplayScope.of(context);
    final platform = Theme.of(context).platform;
    final enabled = LiquidGlassScope.shouldEnable(
      preference: widget.materialStyle,
      supportsNativeLiquidGlass: foldable.supportsLiquidGlass,
      platform: platform,
    );
    final reduceTransparency =
        foldable.reduceTransparency || MediaQuery.highContrastOf(context);
    final nativeBackingAvailable =
        enabled &&
        !reduceTransparency &&
        platform == TargetPlatform.iOS &&
        defaultTargetPlatform == TargetPlatform.iOS &&
        foldable.supportsLiquidGlass;
    return LiquidGlassScope(
      enabled: enabled,
      nativeBackingAvailable: nativeBackingAvailable,
      reduceTransparency: reduceTransparency,
      program: _program,
      child: widget.child,
    );
  }
}

/// Renders a refractive Liquid Glass surface using:
/// 1. Native iOS 26+ `UIGlassEffect` PlatformView when [useNativeOverVideo] is
///    true over an HDR `CAMetalLayer` video surface,
/// 2. Impeller `ImageFilter.compose(shader, blur)` with real-time optical bevel
///    refraction, chromatic dispersion, vibrancy, and Fresnel specular rim,
/// 3. Clean frosted `ImageFilter.blur` fallback on non-Impeller renderers and
///    unit tests, or solid accessible high-contrast fill when Reduce
///    Transparency is enabled.
final class LiquidGlassSurface extends StatelessWidget {
  const LiquidGlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(22)),
    this.capsule = false,
    this.variant = LiquidGlassVariant.regular,
    this.useNativeOverVideo = false,
    this.preferNativeGlass = true,
    this.interactive = false,
    this.tint,
    this.padding,
    this.shadows,
    this.magnification,
    this.refractionStrength,
    this.blurSigma,
    this.forceEnable = false,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final bool capsule;
  final LiquidGlassVariant variant;

  /// When true on iOS 26+, backs the surface with a non-interactive native
  /// `UIVisualEffectView(effect: UIGlassEffect)` so it optically refracts
  /// native `CAMetalLayer` HDR video underneath.
  final bool useNativeOverVideo;

  /// When true on iOS 26+, uses Apple's native `UIGlassEffect` PlatformView
  /// for authentic system optical refraction, luminance adaptation, and zero
  /// muddy cast on pure white backgrounds. Set to false for dynamically
  /// stretching/magnifying droplets rendered by the Impeller shader.
  final bool preferNativeGlass;
  final bool interactive;
  final Color? tint;
  final EdgeInsetsGeometry? padding;
  final List<BoxShadow>? shadows;

  /// Optional interior convex lens magnification (e.g. 0.08–0.12 for the
  /// lifted sliding droplet in the Liquid Glass tab bar).
  final double? magnification;

  /// Optional override for perimeter meniscus refraction intensity.
  final double? refractionStrength;

  /// Optional override for backdrop blur sigma.
  final double? blurSigma;
  final bool forceEnable;

  @override
  Widget build(BuildContext context) {
    final scope = LiquidGlassScope.maybeOf(context);
    final enabled = forceEnable || (scope?.enabled ?? false);
    if (!enabled) {
      return padding == null ? child : Padding(padding: padding!, child: child);
    }

    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final tokens =
        theme.extension<BiliGlassTheme>() ??
        BiliGlassTheme.forBrightness(theme.brightness);
    final reduceTransparency =
        (scope?.reduceTransparency ?? false) ||
        MediaQuery.highContrastOf(context);
    final effectiveRadius = capsule
        ? const BorderRadius.all(Radius.circular(999))
        : borderRadius;
    final content = padding == null
        ? child
        : Padding(padding: padding!, child: child);

    final effectiveTint = tint ?? _defaultTint(tokens, dark);
    final boxShadows = shadows ?? _defaultShadows(tokens);

    if (reduceTransparency) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: dark
              ? tokens.highContrastSurfaceDark
              : tokens.highContrastSurfaceLight,
          borderRadius: effectiveRadius,
          border: Border.all(color: theme.colorScheme.outlineVariant, width: 1),
          boxShadow: boxShadows,
        ),
        child: ClipRRect(
          borderRadius: effectiveRadius,
          child: Material(type: MaterialType.transparency, child: content),
        ),
      );
    }

    final useNativeGlass =
        (useNativeOverVideo || preferNativeGlass) &&
        (scope?.nativeBackingAvailable ?? false);
    if (useNativeGlass) {
      return _NativeGlassContainer(
        borderRadius: effectiveRadius,
        capsule: capsule,
        style: variant == LiquidGlassVariant.clear ? 'clear' : 'regular',
        interactive: interactive,
        dark: dark,
        tint: tint,
        child: content,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final cornerPx =
            _resolveCornerRadius(effectiveRadius, constraints) * dpr;
        final filter = _buildImageFilter(
          program: scope?.program,
          cornerPx: cornerPx,
          dark: dark,
          tint: effectiveTint,
        );
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: effectiveRadius,
            boxShadow: boxShadows,
          ),
          child: ClipRRect(
            borderRadius: effectiveRadius,
            child: BackdropFilter(
              filter: filter,
              child: CustomPaint(
                foregroundPainter: _SpecularRimPainter(
                  borderRadius: effectiveRadius,
                  capsule: capsule,
                  topColor: tokens.specularTop,
                  bottomColor: tokens.specularBottom,
                  strokeWidth: variant == LiquidGlassVariant.clear ? 0.9 : 1.0,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: effectiveRadius,
                    gradient: _surfaceGradient(tokens, effectiveTint, dark),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: content,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Color _defaultTint(BiliGlassTheme tokens, bool dark) => switch (variant) {
    LiquidGlassVariant.regular => tokens.regularTint,
    LiquidGlassVariant.clear => tokens.clearTint,
    LiquidGlassVariant.prominent => tokens.prominentTint,
    LiquidGlassVariant.subtle => tokens.subtleTint,
  };

  List<BoxShadow> _defaultShadows(BiliGlassTheme tokens) => switch (variant) {
    // Always use BlurStyle.outer so shadows render ONLY outside the capsule
    // silhouette and NEVER paint a grey backdrop behind BackdropFilter / UIGlassEffect.
    LiquidGlassVariant.regular => [
      BoxShadow(
        color: tokens.shadowColor,
        blurRadius: 18,
        spreadRadius: 0,
        offset: const Offset(0, 6),
        blurStyle: BlurStyle.outer,
      ),
    ],
    LiquidGlassVariant.prominent => [
      BoxShadow(
        color: tokens.shadowColor,
        blurRadius: 24,
        spreadRadius: 0,
        offset: const Offset(0, 10),
        blurStyle: BlurStyle.outer,
      ),
    ],
    LiquidGlassVariant.clear => [
      BoxShadow(
        color: tokens.shadowColor.withValues(alpha: 0.20),
        blurRadius: 12,
        offset: const Offset(0, 4),
        blurStyle: BlurStyle.outer,
      ),
    ],
    LiquidGlassVariant.subtle => [
      BoxShadow(
        color: tokens.shadowColor.withValues(alpha: 0.12),
        blurRadius: 10,
        offset: const Offset(0, 3),
        blurStyle: BlurStyle.outer,
      ),
    ],
  };

  LinearGradient _surfaceGradient(
    BiliGlassTheme tokens,
    Color baseTint,
    bool dark,
  ) {
    // Keep the surface wash whisper-thin so live refracted colors shine
    // clearly through the glass instead of turning into frosted acrylic.
    final topOpacity = switch (variant) {
      LiquidGlassVariant.clear => dark ? 0.04 : 0.07,
      LiquidGlassVariant.subtle => dark ? 0.07 : 0.11,
      LiquidGlassVariant.regular => dark ? 0.10 : 0.15,
      LiquidGlassVariant.prominent => dark ? 0.20 : 0.28,
    };
    final bottomOpacity = (topOpacity * 0.45).clamp(0.02, 0.30);
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color.lerp(
          baseTint.withValues(alpha: topOpacity),
          tokens.specularTop,
          dark ? 0.14 : 0.28,
        )!,
        baseTint.withValues(alpha: bottomOpacity),
      ],
    );
  }

  double _resolveCornerRadius(BorderRadius radius, BoxConstraints constraints) {
    final maxAllowed =
        constraints.maxWidth.isFinite && constraints.maxHeight.isFinite
        ? math.min(constraints.maxWidth, constraints.maxHeight) / 2
        : 24.0;
    if (capsule) return math.max(1.0, maxAllowed);
    final r = radius.topLeft.x;
    return r.clamp(1.0, math.max(1.0, maxAllowed));
  }

  ui.ImageFilter _buildImageFilter({
    required ui.FragmentProgram? program,
    required double cornerPx,
    required bool dark,
    required Color tint,
  }) {
    final sigma =
        blurSigma ??
        switch (variant) {
          LiquidGlassVariant.clear => 1.8,
          LiquidGlassVariant.subtle => 4.0,
          LiquidGlassVariant.regular => 6.0,
          LiquidGlassVariant.prominent => 11.0,
        };
    final blur = ui.ImageFilter.blur(
      sigmaX: sigma,
      sigmaY: sigma,
      tileMode: TileMode.mirror,
    );
    if (program == null || !ui.ImageFilter.isShaderFilterSupported) {
      return blur;
    }
    final shader = program.fragmentShader();
    final refraction =
        refractionStrength ??
        switch (variant) {
          LiquidGlassVariant.clear => 0.88,
          LiquidGlassVariant.regular => 0.72,
          LiquidGlassVariant.prominent => 0.56,
          LiquidGlassVariant.subtle => 0.50,
        };
    final chromatic = switch (variant) {
      LiquidGlassVariant.clear => 0.015,
      LiquidGlassVariant.regular => 0.011,
      LiquidGlassVariant.prominent => 0.007,
      LiquidGlassVariant.subtle => 0.006,
    };
    final vibrancy = switch (variant) {
      LiquidGlassVariant.clear => 1.38,
      LiquidGlassVariant.regular => 1.32,
      LiquidGlassVariant.prominent => 1.24,
      LiquidGlassVariant.subtle => 1.22,
    };
    final magnify =
        magnification ??
        switch (variant) {
          LiquidGlassVariant.clear => 0.045,
          LiquidGlassVariant.regular => 0.025,
          LiquidGlassVariant.prominent => 0.015,
          LiquidGlassVariant.subtle => 0.018,
        };
    // Indices 0 & 1 are populated by Impeller with uSize.
    shader.setFloat(2, cornerPx);
    shader.setFloat(3, refraction);
    shader.setFloat(4, chromatic);
    shader.setFloat(5, vibrancy);
    shader.setFloat(6, dark ? 1.0 : 0.0);
    shader.setFloat(7, tint.r);
    shader.setFloat(8, tint.g);
    shader.setFloat(9, tint.b);
    shader.setFloat(10, (tint.a * 0.28).clamp(0.0, 0.22));
    shader.setFloat(11, magnify);
    return ui.ImageFilter.compose(
      outer: ui.ImageFilter.shader(shader),
      inner: blur,
    );
  }
}

/// Interactive tactile glass pill button with spring press physics.
final class LiquidGlassInteractivePill extends StatefulWidget {
  const LiquidGlassInteractivePill({
    super.key,
    required this.onTap,
    required this.child,
    this.tooltip,
    this.semanticLabel,
    this.borderRadius = const BorderRadius.all(Radius.circular(999)),
    this.capsule = true,
    this.variant = LiquidGlassVariant.regular,
    this.useNativeOverVideo = false,
    this.padding,
    this.tint,
  });

  final VoidCallback? onTap;
  final Widget child;
  final String? tooltip;
  final String? semanticLabel;
  final BorderRadius borderRadius;
  final bool capsule;
  final LiquidGlassVariant variant;
  final bool useNativeOverVideo;
  final EdgeInsetsGeometry? padding;
  final Color? tint;

  @override
  State<LiquidGlassInteractivePill> createState() =>
      _LiquidGlassInteractivePillState();
}

final class _LiquidGlassInteractivePillState
    extends State<LiquidGlassInteractivePill> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = shouldReduceMotion(context);
    final surface = LiquidGlassSurface(
      borderRadius: widget.borderRadius,
      capsule: widget.capsule,
      variant: widget.variant,
      useNativeOverVideo: widget.useNativeOverVideo,
      interactive: true,
      padding: widget.padding,
      tint: widget.tint,
      child: widget.child,
    );
    final scaled = AnimatedScale(
      scale: _pressed && !reduceMotion ? 0.95 : 1.0,
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
      child: surface,
    );
    final interactive = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => _setPressed(true),
      onTapUp: widget.onTap == null ? null : (_) => _setPressed(false),
      onTapCancel: widget.onTap == null ? null : () => _setPressed(false),
      onTap: widget.onTap,
      child: Semantics(
        button: true,
        enabled: widget.onTap != null,
        label: widget.semanticLabel ?? widget.tooltip,
        child: scaled,
      ),
    );
    final tooltip = widget.tooltip;
    return tooltip == null
        ? interactive
        : Tooltip(message: tooltip, child: interactive);
  }
}

final class _NativeGlassContainer extends StatelessWidget {
  const _NativeGlassContainer({
    required this.borderRadius,
    required this.capsule,
    required this.style,
    required this.interactive,
    required this.dark,
    required this.tint,
    required this.child,
  });

  final BorderRadius borderRadius;
  final bool capsule;
  final String style;
  final bool interactive;
  final bool dark;
  final Color? tint;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius.topLeft.x;
    final params = <String, Object>{
      'style': style,
      'capsule': capsule,
      'cornerRadius': radius,
      'interactive': interactive,
      'dark': dark,
      if (tint case final c?) 'tint': c.toARGB32(),
    };
    return Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: UiKitView(
              key: ValueKey(
                'native-glass-$style-$capsule-$radius-$interactive-$dark-${tint?.toARGB32()}',
              ),
              viewType: 'bilisail/liquid_glass_surface',
              hitTestBehavior: PlatformViewHitTestBehavior.transparent,
              creationParams: params,
              creationParamsCodec: const StandardMessageCodec(),
            ),
          ),
        ),
        ClipRRect(
          borderRadius: borderRadius,
          child: Material(type: MaterialType.transparency, child: child),
        ),
      ],
    );
  }
}

final class _SpecularRimPainter extends CustomPainter {
  const _SpecularRimPainter({
    required this.borderRadius,
    required this.capsule,
    required this.topColor,
    required this.bottomColor,
    required this.strokeWidth,
  });

  final BorderRadius borderRadius;
  final bool capsule;
  final Color topColor;
  final Color bottomColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final insetRect = rect.deflate(strokeWidth / 2);
    final rrect = capsule
        ? RRect.fromRectAndRadius(
            insetRect,
            Radius.circular(math.min(insetRect.width, insetRect.height) / 2),
          )
        : borderRadius.toRRect(insetRect);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          topColor,
          topColor.withValues(alpha: topColor.a * 0.18),
          bottomColor.withValues(alpha: bottomColor.a * 0.25),
          bottomColor,
        ],
        stops: const [0.0, 0.38, 0.72, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(_SpecularRimPainter oldDelegate) =>
      borderRadius != oldDelegate.borderRadius ||
      capsule != oldDelegate.capsule ||
      topColor != oldDelegate.topColor ||
      bottomColor != oldDelegate.bottomColor ||
      strokeWidth != oldDelegate.strokeWidth;
}
