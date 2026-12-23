import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../domain/responsive_layout_settings.dart';
import '../platform/foldable_display.dart';

/// Ambient foldable geometry and iOS 26/27 display capability scope.
final class FoldableDisplayScope extends InheritedWidget {
  const FoldableDisplayScope({
    super.key,
    required this.state,
    required super.child,
  });

  final FoldableDisplayState state;

  static FoldableDisplayState of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<FoldableDisplayScope>()
          ?.state ??
      FoldableDisplayState.none;

  static FoldableDisplayState? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FoldableDisplayScope>()?.state;

  /// Resolves the effective side-by-side playback width breakpoint.
  ///
  /// When the user has kept the default desktop threshold (1000 pt) and runs
  /// on an unfolded foldable display (such as iPhone Duo's 890 × 626 pt inner
  /// landscape screen or Book Mode), lowers the threshold to 720 pt so the
  /// player and info panel split cleanly side-by-side.
  static int effectivePlaybackSideBySideWidth(
    BuildContext context,
    int configuredWidth,
  ) {
    final foldable = of(context);
    if (configuredWidth !=
        const ResponsiveLayoutSettings.defaults().playbackSideBySideWidth) {
      return configuredWidth;
    }
    if (foldable.isUnfolded || foldable.isBookPose) {
      return FoldableDisplayState.foldablePlaybackSideBySideWidth;
    }
    return configuredWidth;
  }

  /// Resolves the automatic bottom-vs-sidebar navigation breakpoint.
  ///
  /// On an unfolded foldable inner portrait screen (e.g. iPhone Duo
  /// 626 × 890 pt), keeping the desktop 600 pt cutoff squeezes a sidebar rail
  /// and integrated header into a tall portrait canvas. Raising the automatic
  /// breakpoint to 700 pt gives inner portrait a spacious floating bottom bar
  /// while promoting inner landscape (890 × 626 pt) to the vertical side rail.
  static int effectiveNavigationBarBreakpoint(
    BuildContext context,
    int configuredBreakpoint,
  ) {
    final foldable = of(context);
    final size = MediaQuery.sizeOf(context);
    if (configuredBreakpoint ==
            const ResponsiveLayoutSettings.defaults().navigationBarBreakpoint &&
        foldable.isInnerPortrait(size)) {
      return FoldableDisplayState.innerPortraitNavigationBreakpoint.round();
    }
    return configuredBreakpoint;
  }

  @override
  bool updateShouldNotify(FoldableDisplayScope oldWidget) =>
      state != oldWidget.state;
}

/// Subscribes to native iOS foldable display updates and merges Android
/// [MediaQuery.displayFeaturesOf] into a single [FoldableDisplayScope].
final class FoldableDisplayHost extends StatefulWidget {
  const FoldableDisplayHost({
    super.key,
    this.service = const FoldableDisplayService(),
    required this.child,
  });

  final FoldableDisplayService service;
  final Widget child;

  @override
  State<FoldableDisplayHost> createState() => _FoldableDisplayHostState();
}

final class _FoldableDisplayHostState extends State<FoldableDisplayHost> {
  FoldableDisplayState _nativeState = FoldableDisplayState.none;
  StreamSubscription<FoldableDisplayState>? _subscription;

  @override
  void initState() {
    super.initState();
    _attach();
  }

  void _attach() {
    if (!widget.service.isSupported) return;
    unawaited(
      widget.service.read().then((state) {
        if (mounted && state != _nativeState) {
          setState(() => _nativeState = state);
        }
      }),
    );
    _subscription = widget.service.changes.listen(
      (state) {
        if (mounted && state != _nativeState) {
          setState(() => _nativeState = state);
        }
      },
      onError: (Object _) {
        // Unsupported/test hosts degrade gracefully without disrupting UI.
      },
    );
  }

  @override
  void didUpdateWidget(covariant FoldableDisplayHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.service, widget.service)) {
      unawaited(_subscription?.cancel());
      _subscription = null;
      _attach();
    }
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final features = MediaQuery.displayFeaturesOf(context);
    final size = MediaQuery.sizeOf(context);
    final merged = _nativeState.mergeWithDisplayFeatures(features, size);
    return FoldableDisplayScope(state: merged, child: widget.child);
  }
}
