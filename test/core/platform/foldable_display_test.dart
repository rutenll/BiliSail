import 'dart:ui' as ui;

import 'package:bilisail/core/platform/foldable_display.dart';
import 'package:bilisail/core/presentation/foldable_display_scope.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FoldableDisplayState', () {
    test('parses iPhone Duo inner portrait snapshot with vertical crease', () {
      final state = FoldableDisplayState.fromNativeMap(<String, Object?>{
        'iosMajorVersion': 27,
        'iosMinorVersion': 1,
        'supportsLiquidGlass': true,
        'supportsReservedRegions': true,
        'reduceTransparency': false,
        'viewWidth': 626.0,
        'viewHeight': 890.0,
        'screenWidth': 626.0,
        'screenHeight': 890.0,
        'horizontalSizeClass': 'regular',
        'verticalSizeClass': 'regular',
        'divisions': [
          {
            'left': 307.0,
            'top': 0.0,
            'width': 12.0,
            'height': 890.0,
            'marginLeft': 4.0,
            'marginTop': 0.0,
            'marginRight': 4.0,
            'marginBottom': 0.0,
            'active': false,
            'axis': 'vertical',
          },
        ],
        'occlusions': [
          {
            'left': 540.0,
            'top': 12.0,
            'width': 32.0,
            'height': 32.0,
            'marginLeft': 0.0,
            'marginTop': 0.0,
            'marginRight': 0.0,
            'marginBottom': 0.0,
            'active': true,
            'axis': 'none',
          },
        ],
      });

      expect(state.supportsLiquidGlass, isTrue);
      expect(state.supportsReservedRegions, isTrue);
      expect(state.isUnfolded, isTrue);
      expect(state.isBookPose, isFalse);
      expect(state.isTabletopPose, isFalse);
      expect(state.isInnerPortrait(const Size(626, 890)), isTrue);
      expect(state.isInnerLandscape(const Size(626, 890)), isFalse);
      expect(state.verticalDivision?.paddedRect.left, 303.0);
      expect(state.verticalDivision?.paddedRect.right, 323.0);
      expect(
        state.occlusionPaddingFor(const Size(626, 890)),
        const EdgeInsets.only(top: 44.0),
      );
    });

    test('recognizes tabletop half-folded pose and book pose', () {
      const tabletop = FoldableDisplayState(
        viewSize: Size(890, 626),
        divisions: [
          ReservedDisplayRegion(
            rect: Rect.fromLTWH(0, 305, 890, 16),
            active: true,
            axis: FoldDivisionAxis.horizontal,
          ),
        ],
      );
      expect(tabletop.isUnfolded, isTrue);
      expect(tabletop.isTabletopPose, isTrue);
      expect(tabletop.isBookPose, isFalse);
      expect(tabletop.isInnerLandscape(const Size(890, 626)), isTrue);

      const book = FoldableDisplayState(
        viewSize: Size(890, 626),
        divisions: [
          ReservedDisplayRegion(
            rect: Rect.fromLTWH(437, 0, 16, 626),
            active: true,
            axis: FoldDivisionAxis.vertical,
          ),
        ],
      );
      expect(book.isUnfolded, isTrue);
      expect(book.isBookPose, isTrue);
      expect(book.isTabletopPose, isFalse);
    });

    test(
      'merges Android DisplayFeature hinge fallback when iOS regions are empty',
      () {
        final merged = FoldableDisplayState.none.mergeWithDisplayFeatures(
          const [
            ui.DisplayFeature(
              bounds: Rect.fromLTWH(0, 300, 800, 20),
              type: ui.DisplayFeatureType.hinge,
              state: ui.DisplayFeatureState.postureHalfOpened,
            ),
          ],
          const Size(800, 620),
        );
        expect(merged.isUnfolded, isTrue);
        expect(merged.isTabletopPose, isTrue);
        expect(
          merged.horizontalDivision?.rect,
          const Rect.fromLTWH(0, 300, 800, 20),
        );
      },
    );

    testWidgets(
      'adapts Duo navigation and playback split breakpoints cleanly',
      (tester) async {
        late int portraitNavBreakpoint;
        late int landscapeSideBySide;
        late int customSideBySide;

        const duoPortrait = FoldableDisplayState(
          viewSize: Size(626, 890),
          horizontalSizeClass: DisplaySizeClass.regular,
          verticalSizeClass: DisplaySizeClass.regular,
          divisions: [
            ReservedDisplayRegion(
              rect: Rect.fromLTWH(307, 0, 12, 890),
              active: false,
              axis: FoldDivisionAxis.vertical,
            ),
          ],
        );

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(size: Size(626, 890)),
            child: FoldableDisplayScope(
              state: duoPortrait,
              child: Builder(
                builder: (context) {
                  portraitNavBreakpoint =
                      FoldableDisplayScope.effectiveNavigationBarBreakpoint(
                        context,
                        600,
                      );
                  landscapeSideBySide =
                      FoldableDisplayScope.effectivePlaybackSideBySideWidth(
                        context,
                        1000,
                      );
                  customSideBySide =
                      FoldableDisplayScope.effectivePlaybackSideBySideWidth(
                        context,
                        1200,
                      );
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        );

        expect(portraitNavBreakpoint, 700);
        expect(landscapeSideBySide, 720);
        expect(customSideBySide, 1200);
      },
    );
  });
}
