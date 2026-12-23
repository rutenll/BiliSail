import 'package:bilisail/app/theme.dart';
import 'package:bilisail/core/platform/foldable_display.dart';
import 'package:bilisail/core/presentation/foldable_display_scope.dart';
import 'package:bilisail/domain/app_material_style.dart';
import 'package:bilisail/domain/responsive_layout_settings.dart';
import 'package:bilisail/shared/ui/liquid_glass.dart';
import 'package:bilisail/shared/ui/playback_page_layout.dart';
import 'package:bilisail/shared/ui/responsive_card_grid.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('LiquidGlassScope & LiquidGlassSurface', () {
    test(
      'automatic material style activates only on iOS 26+ capable devices',
      () {
        expect(
          LiquidGlassScope.shouldEnable(
            preference: AppMaterialStyle.automatic,
            supportsNativeLiquidGlass: true,
            platform: TargetPlatform.iOS,
          ),
          isTrue,
        );
        expect(
          LiquidGlassScope.shouldEnable(
            preference: AppMaterialStyle.automatic,
            supportsNativeLiquidGlass: false,
            platform: TargetPlatform.iOS,
          ),
          isFalse,
        );
        expect(
          LiquidGlassScope.shouldEnable(
            preference: AppMaterialStyle.automatic,
            supportsNativeLiquidGlass: true,
            platform: TargetPlatform.android,
          ),
          isFalse,
        );
        expect(
          LiquidGlassScope.shouldEnable(
            preference: AppMaterialStyle.liquidGlass,
            supportsNativeLiquidGlass: false,
            platform: TargetPlatform.windows,
          ),
          isTrue,
        );
        expect(
          LiquidGlassScope.shouldEnable(
            preference: AppMaterialStyle.standard,
            supportsNativeLiquidGlass: true,
            platform: TargetPlatform.iOS,
          ),
          isFalse,
        );
      },
    );

    testWidgets(
      'renders cleanly in standard, glass, and reduce-transparency modes',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: BiliTheme.light(),
            home: const LiquidGlassScope(
              enabled: true,
              nativeBackingAvailable: false,
              reduceTransparency: false,
              child: Scaffold(
                body: Center(
                  child: LiquidGlassSurface(
                    capsule: true,
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('Liquid Glass'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(find.text('Liquid Glass'), findsOneWidget);
        expect(find.byType(BackdropFilter), findsOneWidget);

        await tester.pumpWidget(
          MaterialApp(
            theme: BiliTheme.dark(),
            home: const LiquidGlassScope(
              enabled: true,
              nativeBackingAvailable: false,
              reduceTransparency: true,
              child: Scaffold(
                body: Center(
                  child: LiquidGlassSurface(
                    capsule: true,
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('Accessible Surface'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(find.text('Accessible Surface'), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);
      },
    );
  });

  group('iPhone Duo foldable layouts', () {
    testWidgets(
      'hinge-aligned grid avoids placing a third column across Duo crease',
      (tester) async {
        tester.view.physicalSize = const Size(626, 890);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        const duoPortrait = FoldableDisplayState(
          viewSize: Size(626, 890),
          divisions: [
            ReservedDisplayRegion(
              rect: Rect.fromLTWH(307, 0, 12, 890),
              margins: EdgeInsets.symmetric(horizontal: 4),
              active: false,
              axis: FoldDivisionAxis.vertical,
            ),
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: BiliTheme.light(),
            home: MediaQuery(
              data: const MediaQueryData(size: Size(626, 890)),
              child: FoldableDisplayScope(
                state: duoPortrait,
                child: Scaffold(
                  body: SizedBox(
                    width: 618,
                    child: ResponsiveCardGrid(
                      children: [
                        for (var i = 0; i < 4; i++)
                          SizedBox(key: ValueKey('card-$i'), height: 120),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        final card0 = tester.getRect(find.byKey(const ValueKey('card-0')));
        final card1 = tester.getRect(find.byKey(const ValueKey('card-1')));
        final card2 = tester.getRect(find.byKey(const ValueKey('card-2')));

        // Row 0 contains card-0 and card-1; card-2 wraps onto row 1 (2 columns).
        expect(card0.top, card1.top);
        expect(card2.top, greaterThan(card0.bottom));
        // Center gutter between card-0 and card-1 clears the physical fold.
        expect(card1.left - card0.right, greaterThanOrEqualTo(28.0));
      },
    );

    testWidgets(
      'PlaybackPageLayout enters tabletop split on active horizontal fold',
      (tester) async {
        tester.view.physicalSize = const Size(890, 626);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        const tabletopState = FoldableDisplayState(
          viewSize: Size(890, 626),
          divisions: [
            ReservedDisplayRegion(
              rect: Rect.fromLTWH(0, 305, 890, 16),
              active: true,
              axis: FoldDivisionAxis.horizontal,
            ),
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: BiliTheme.dark(),
            home: MediaQuery(
              data: const MediaQueryData(size: Size(890, 626)),
              child: FoldableDisplayScope(
                state: tabletopState,
                child: Scaffold(
                  body: SizedBox(
                    width: 890,
                    height: 626,
                    child: PlaybackPageLayout(
                      splitPage: PlaybackSplitPage.video,
                      wide: true,
                      showInfo: true,
                      listening: false,
                      dimensions: null,
                      collapsedHeight: 300,
                      contentKey: 'BV1duo',
                      player: const SizedBox.expand(
                        key: ValueKey('tabletop-player'),
                      ),
                      info: const SizedBox.expand(
                        key: ValueKey('tabletop-info'),
                      ),
                      toggleInfo: () {},
                      toggleTooltip: '收起视频信息',
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        expect(
          find.byKey(const ValueKey('playback-tabletop-layout')),
          findsOneWidget,
        );
        final playerRect = tester.getRect(
          find.byKey(const ValueKey('tabletop-player')),
        );
        final infoRect = tester.getRect(
          find.byKey(const ValueKey('tabletop-info')),
        );
        expect(playerRect.bottom, lessThanOrEqualTo(305.0));
        expect(infoRect.top, greaterThanOrEqualTo(321.0));
      },
    );
  });
}
