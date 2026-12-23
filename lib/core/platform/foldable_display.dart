import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// UIKit-style size class reported by iOS or inferred from display geometry.
enum DisplaySizeClass { unspecified, compact, regular }

/// Orientation of a physical fold or hinge dividing the display.
enum FoldDivisionAxis { none, vertical, horizontal }

/// A hardware-reserved area such as a foldable hinge (`.division`) or
/// camera/Dynamic Island obstruction (`.occlusion`).
final class ReservedDisplayRegion {
  const ReservedDisplayRegion({
    required this.rect,
    this.margins = EdgeInsets.zero,
    this.active = false,
    this.axis = FoldDivisionAxis.none,
  });

  final Rect rect;
  final EdgeInsets margins;
  final bool active;
  final FoldDivisionAxis axis;

  /// Effective bounding rectangle including platform-recommended gutter margins.
  Rect get paddedRect => Rect.fromLTRB(
    rect.left - margins.left,
    rect.top - margins.top,
    rect.right + margins.right,
    rect.bottom + margins.bottom,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReservedDisplayRegion &&
          rect == other.rect &&
          margins == other.margins &&
          active == other.active &&
          axis == other.axis;

  @override
  int get hashCode => Object.hash(rect, margins, active, axis);
}

/// Live hardware display geometry for foldable devices (including iPhone Duo
/// on iOS 27.1+ and Android foldables via [MediaQuery.displayFeaturesOf]).
final class FoldableDisplayState {
  const FoldableDisplayState({
    this.iosMajorVersion = 0,
    this.iosMinorVersion = 0,
    this.supportsLiquidGlass = false,
    this.supportsReservedRegions = false,
    this.reduceTransparency = false,
    this.viewSize = Size.zero,
    this.screenSize = Size.zero,
    this.horizontalSizeClass = DisplaySizeClass.unspecified,
    this.verticalSizeClass = DisplaySizeClass.unspecified,
    this.divisions = const [],
    this.occlusions = const [],
  });

  static const none = FoldableDisplayState();

  /// Minimum logical width where an unfolded Duo inner screen switches from
  /// floating bottom capsule navigation to a floating vertical side rail.
  static const double innerPortraitNavigationBreakpoint = 700.0;

  /// Effective side-by-side playback split threshold on unfolded foldable
  /// displays when the user keeps the desktop 1000 pt default.
  static const int foldablePlaybackSideBySideWidth = 720;

  /// Minimum protective deadzone across a physical hinge or crease.
  static const double minimumHingeGap = 12.0;

  final int iosMajorVersion;
  final int iosMinorVersion;
  final bool supportsLiquidGlass;
  final bool supportsReservedRegions;
  final bool reduceTransparency;
  final Size viewSize;
  final Size screenSize;
  final DisplaySizeClass horizontalSizeClass;
  final DisplaySizeClass verticalSizeClass;
  final List<ReservedDisplayRegion> divisions;
  final List<ReservedDisplayRegion> occlusions;

  /// Primary fold/hinge division intersecting the viewport, if present.
  ReservedDisplayRegion? get primaryDivision =>
      divisions.isEmpty ? null : divisions.first;

  /// A vertical hinge dividing the display into left and right halves
  /// (e.g. iPhone Duo inner portrait or landscape book mode).
  ReservedDisplayRegion? get verticalDivision {
    for (final region in divisions) {
      if (region.axis == FoldDivisionAxis.vertical) return region;
    }
    return null;
  }

  /// A horizontal hinge dividing the display into top and bottom halves
  /// (e.g. iPhone Duo tabletop / half-folded viewing pose).
  ReservedDisplayRegion? get horizontalDivision {
    for (final region in divisions) {
      if (region.axis == FoldDivisionAxis.horizontal) return region;
    }
    return null;
  }

  bool get hasDivision => divisions.isNotEmpty;

  /// True when the foldable is unfolded onto its inner main display.
  ///
  /// Detects iPhone Duo via iOS 27.1+ `.division` reserved regions (including
  /// inactive flat crease) as well as Regular × Regular near-square inner
  /// geometry (e.g. 626 × 890 pt) when running on iOS 27+.
  bool get isUnfolded {
    if (hasDivision) return true;
    final size = !viewSize.isEmpty ? viewSize : screenSize;
    if (size.isEmpty) return false;
    final shortest = size.shortestSide;
    final longest = size.longestSide;
    final ratio = longest / shortest;
    if (horizontalSizeClass == DisplaySizeClass.regular &&
        verticalSizeClass == DisplaySizeClass.regular &&
        shortest >= 580 &&
        shortest <= 720 &&
        ratio <= 1.55) {
      return true;
    }
    return false;
  }

  /// True when the device is half-folded horizontally (top video, bottom info).
  bool get isTabletopPose {
    final division = horizontalDivision;
    return division != null && division.active;
  }

  /// True when the device is half-folded vertically like a book.
  bool get isBookPose {
    final division = verticalDivision;
    return division != null && division.active;
  }

  /// True when an unfolded inner screen is held in portrait orientation
  /// (e.g. iPhone Duo 626 × 890 pt).
  bool isInnerPortrait(Size currentSize) {
    final size = !currentSize.isEmpty ? currentSize : viewSize;
    return isUnfolded && size.height > size.width && size.width < 740;
  }

  /// True when an unfolded inner screen is held in landscape orientation
  /// (e.g. iPhone Duo 890 × 626 pt).
  bool isInnerLandscape(Size currentSize) {
    final size = !currentSize.isEmpty ? currentSize : viewSize;
    return isUnfolded && size.width >= size.height && size.width >= 720;
  }

  /// Computes additional edge padding required to keep fullscreen player
  /// controls clear of hardware camera/Dynamic Island occlusions.
  EdgeInsets occlusionPaddingFor(Size viewport) {
    if (occlusions.isEmpty || viewport.isEmpty) return EdgeInsets.zero;
    var left = 0.0;
    var top = 0.0;
    var right = 0.0;
    var bottom = 0.0;
    for (final region in occlusions) {
      final r = region.paddedRect;
      if (r.isEmpty) continue;
      if (r.top <= viewport.height * 0.18 && r.bottom < viewport.height * 0.3) {
        top = math.max(top, r.bottom);
      } else if (r.bottom >= viewport.height * 0.82 &&
          r.top > viewport.height * 0.7) {
        bottom = math.max(bottom, viewport.height - r.top);
      } else if (r.left <= viewport.width * 0.15 &&
          r.right < viewport.width * 0.28) {
        left = math.max(left, r.right);
      } else if (r.right >= viewport.width * 0.85 &&
          r.left > viewport.width * 0.72) {
        right = math.max(right, viewport.width - r.left);
      }
    }
    return EdgeInsets.fromLTRB(left, top, right, bottom);
  }

  /// Merges Flutter's Android [ui.DisplayFeature] list into this state when
  /// native iOS reserved regions are not present.
  FoldableDisplayState mergeWithDisplayFeatures(
    List<ui.DisplayFeature> features,
    Size logicalViewSize,
  ) {
    final effectiveView = viewSize.isEmpty ? logicalViewSize : viewSize;
    if (divisions.isNotEmpty || features.isEmpty) {
      return effectiveView == viewSize
          ? this
          : copyWith(viewSize: effectiveView);
    }
    final mappedDivisions = <ReservedDisplayRegion>[];
    final mappedOcclusions = <ReservedDisplayRegion>[...occlusions];
    for (final feature in features) {
      if (feature.type == ui.DisplayFeatureType.fold ||
          feature.type == ui.DisplayFeatureType.hinge) {
        final bounds = feature.bounds;
        final isVertical = bounds.height >= bounds.width;
        mappedDivisions.add(
          ReservedDisplayRegion(
            rect: bounds,
            active: feature.state == ui.DisplayFeatureState.postureHalfOpened,
            axis: isVertical
                ? FoldDivisionAxis.vertical
                : FoldDivisionAxis.horizontal,
          ),
        );
      } else if (feature.type == ui.DisplayFeatureType.cutout) {
        mappedOcclusions.add(
          ReservedDisplayRegion(rect: feature.bounds, active: true),
        );
      }
    }
    return copyWith(
      viewSize: effectiveView,
      divisions: List.unmodifiable(mappedDivisions),
      occlusions: List.unmodifiable(mappedOcclusions),
    );
  }

  FoldableDisplayState copyWith({
    int? iosMajorVersion,
    int? iosMinorVersion,
    bool? supportsLiquidGlass,
    bool? supportsReservedRegions,
    bool? reduceTransparency,
    Size? viewSize,
    Size? screenSize,
    DisplaySizeClass? horizontalSizeClass,
    DisplaySizeClass? verticalSizeClass,
    List<ReservedDisplayRegion>? divisions,
    List<ReservedDisplayRegion>? occlusions,
  }) => FoldableDisplayState(
    iosMajorVersion: iosMajorVersion ?? this.iosMajorVersion,
    iosMinorVersion: iosMinorVersion ?? this.iosMinorVersion,
    supportsLiquidGlass: supportsLiquidGlass ?? this.supportsLiquidGlass,
    supportsReservedRegions:
        supportsReservedRegions ?? this.supportsReservedRegions,
    reduceTransparency: reduceTransparency ?? this.reduceTransparency,
    viewSize: viewSize ?? this.viewSize,
    screenSize: screenSize ?? this.screenSize,
    horizontalSizeClass: horizontalSizeClass ?? this.horizontalSizeClass,
    verticalSizeClass: verticalSizeClass ?? this.verticalSizeClass,
    divisions: divisions ?? this.divisions,
    occlusions: occlusions ?? this.occlusions,
  );

  static FoldableDisplayState fromNativeMap(Map<Object?, Object?> map) {
    double numVal(Object? v) => v is num && v.isFinite ? v.toDouble() : 0.0;
    int intVal(Object? v) => v is num ? v.toInt() : 0;
    DisplaySizeClass parseSizeClass(Object? value) => switch (value) {
      'compact' => DisplaySizeClass.compact,
      'regular' => DisplaySizeClass.regular,
      _ => DisplaySizeClass.unspecified,
    };
    List<ReservedDisplayRegion> parseRegions(Object? raw) {
      if (raw is! List<Object?>) return const [];
      final result = <ReservedDisplayRegion>[];
      for (final item in raw) {
        if (item is! Map<Object?, Object?>) continue;
        final rect = Rect.fromLTWH(
          numVal(item['left']),
          numVal(item['top']),
          math.max(0.0, numVal(item['width'])),
          math.max(0.0, numVal(item['height'])),
        );
        final margins = EdgeInsets.fromLTRB(
          math.max(0.0, numVal(item['marginLeft'])),
          math.max(0.0, numVal(item['marginTop'])),
          math.max(0.0, numVal(item['marginRight'])),
          math.max(0.0, numVal(item['marginBottom'])),
        );
        final axis = switch (item['axis']) {
          'vertical' => FoldDivisionAxis.vertical,
          'horizontal' => FoldDivisionAxis.horizontal,
          _ => FoldDivisionAxis.none,
        };
        result.add(
          ReservedDisplayRegion(
            rect: rect,
            margins: margins,
            active: item['active'] == true,
            axis: axis,
          ),
        );
      }
      return List.unmodifiable(result);
    }

    return FoldableDisplayState(
      iosMajorVersion: intVal(map['iosMajorVersion']),
      iosMinorVersion: intVal(map['iosMinorVersion']),
      supportsLiquidGlass: map['supportsLiquidGlass'] == true,
      supportsReservedRegions: map['supportsReservedRegions'] == true,
      reduceTransparency: map['reduceTransparency'] == true,
      viewSize: Size(
        math.max(0.0, numVal(map['viewWidth'])),
        math.max(0.0, numVal(map['viewHeight'])),
      ),
      screenSize: Size(
        math.max(0.0, numVal(map['screenWidth'])),
        math.max(0.0, numVal(map['screenHeight'])),
      ),
      horizontalSizeClass: parseSizeClass(map['horizontalSizeClass']),
      verticalSizeClass: parseSizeClass(map['verticalSizeClass']),
      divisions: parseRegions(map['divisions']),
      occlusions: parseRegions(map['occlusions']),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! FoldableDisplayState) return false;
    if (iosMajorVersion != other.iosMajorVersion ||
        iosMinorVersion != other.iosMinorVersion ||
        supportsLiquidGlass != other.supportsLiquidGlass ||
        supportsReservedRegions != other.supportsReservedRegions ||
        reduceTransparency != other.reduceTransparency ||
        viewSize != other.viewSize ||
        screenSize != other.screenSize ||
        horizontalSizeClass != other.horizontalSizeClass ||
        verticalSizeClass != other.verticalSizeClass ||
        divisions.length != other.divisions.length ||
        occlusions.length != other.occlusions.length) {
      return false;
    }
    for (var i = 0; i < divisions.length; i++) {
      if (divisions[i] != other.divisions[i]) return false;
    }
    for (var i = 0; i < occlusions.length; i++) {
      if (occlusions[i] != other.occlusions[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    iosMajorVersion,
    iosMinorVersion,
    supportsLiquidGlass,
    supportsReservedRegions,
    reduceTransparency,
    viewSize,
    screenSize,
    horizontalSizeClass,
    verticalSizeClass,
    Object.hashAll(divisions),
    Object.hashAll(occlusions),
  );
}

/// Platform channel adapter reading iOS foldable & Liquid Glass capabilities.
class FoldableDisplayService {
  const FoldableDisplayService();

  static const _methodChannel = MethodChannel('bilisail/foldable_display');
  static const _eventChannel = EventChannel('bilisail/foldable_display_events');

  bool get isSupported => Platform.isIOS;

  Future<FoldableDisplayState> read() async {
    if (!isSupported) return FoldableDisplayState.none;
    try {
      final raw = await _methodChannel
          .invokeMethod<Object?>('read')
          .timeout(const Duration(seconds: 2));
      if (raw is Map<Object?, Object?>) {
        return FoldableDisplayState.fromNativeMap(raw);
      }
    } on MissingPluginException {
      return FoldableDisplayState.none;
    } on PlatformException {
      return FoldableDisplayState.none;
    } on TimeoutException {
      return FoldableDisplayState.none;
    }
    return FoldableDisplayState.none;
  }

  Stream<FoldableDisplayState> get changes {
    if (!isSupported) return const Stream.empty();
    return _eventChannel
        .receiveBroadcastStream()
        .where((event) => event is Map<Object?, Object?>)
        .map(
          (event) => FoldableDisplayState.fromNativeMap(
            event as Map<Object?, Object?>,
          ),
        );
  }
}
