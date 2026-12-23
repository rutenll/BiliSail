# iPhone Duo 折叠屏与液态玻璃（Liquid Glass）适配说明

基于 [CKopoer/BiliSail](https://github.com/CKopoer/BiliSail) `v1.3.4+2` 改造，面向 **iPhone Duo（iOS 27 / 27.1）** 提供全套折叠屏布局与 **Liquid Glass（液态玻璃）** 渲染体系，同时完整兼容最低 iOS 15 及 Android / Windows / macOS / Linux 现有功能。

## 一、iPhone Duo 折叠屏适配

针对 iPhone Duo 的双屏尺寸（外屏 5.4" 约 `466×678 pt`；内屏 7.6" 竖屏 `626×890 pt` / 横屏 `890×626 pt`）及物理铰链 / 摄像头遮挡，新增与改造了以下链路：

1. **iOS 27.1 原生折叠与遮挡桥接**（[FoldableDisplayHandler.swift](../ios/Runner/FoldableDisplayHandler.swift)）
   - 通过零触摸拦截的透明观测视图挂载在根视图，自动响应 `layoutSubviews`、`safeAreaInsetsDidChange` 和 `UITraitHorizontalSizeClass` / `UITraitVerticalSizeClass` 变化。
   - 在 `@available(iOS 27.1, *)` 下实时读取 `UIView.reservedRegions(kind: .division, options: [.includeInactive])` 与 `reservedRegions(kind: .occlusion)`，向 Flutter 推送折痕方向（`vertical` / `horizontal`）、折痕矩形与边距、激活姿态（平展 / 书本 / 悬停）、摄像头遮挡区、系统版本与「降低透明度」状态。
   - 监听外屏 ↔ 内屏物理尺寸切换并调用 [DeviceOrientationHandler.swift](../ios/Runner/DeviceOrientationHandler.swift) 的 `resetBaseline()`，防止开合屏幕瞬间误触发横屏全屏跳转。
   - 保持 `SceneDelegate.swift` 与 `WindowBrightnessHandler` 完整不变，兼容仓库既有原生测试。

2. **Flutter 折叠几何感知与智能断点**（[foldable_display.dart](../lib/core/platform/foldable_display.dart)、[foldable_display_scope.dart](../lib/core/presentation/foldable_display_scope.dart)）
   - 统一合并 iOS 27.1 原生通道与 Android `MediaQuery.displayFeaturesOf`，供全应用响应式读取。
   - **导航栏断点优化**（[shell.dart](../lib/app/shell.dart)）：外屏（`466 pt`）与内屏竖屏（`626 pt < 700 pt`）采用居中悬浮底栏胶囊，避免内屏竖屏过早切入桌面侧栏导致顶栏拥挤；内屏横屏（`890 pt >= 700 pt`）自动切换为贴合 iOS 27.1 规范的悬浮竖向玻璃侧栏。
   - **开合无缝方向接管**（[window_service.dart](../lib/core/platform/window_service.dart)、[window_orientation_host.dart](../lib/core/presentation/window_orientation_host.dart)、[playback_panel.dart](../lib/features/playback/presentation/playback_panel.dart)）：展开态不强锁竖屏，开合瞬间自动重置旋转基准并保留播放会话、进度与草稿。

3. **折痕避让视频网格**（[responsive_card_grid.dart](../lib/shared/ui/responsive_card_grid.dart)）
   - 检测到竖直折痕（如 iPhone Duo 内屏竖屏 `626 pt`）且用户未覆写自定义列宽时，自动将奇数 3 列对齐为偶数 **2 列**（更宽屏对齐为 4 列等），并在左右两半列之间留出覆盖折痕及边距的中央间距，避免视频封面被折痕拦腰折弯。

4. **展开态双栏分屏 & 半折叠悬停（Tabletop）观影模式**（[playback_page_layout.dart](../lib/shared/ui/playback_page_layout.dart)、[video_screen.dart](../lib/features/video/presentation/video_screen.dart)、[pgc_screen.dart](../lib/features/pgc/presentation/pgc_screen.dart)、[live_screen.dart](../lib/features/live/presentation/live_screen.dart)、[offline_screen.dart](../lib/features/downloads/presentation/offline_screen.dart)）
   - **内屏横屏 / 书本双栏**：默认分栏阈值在展开态自动下调至 `720 pt`（保留用户手动配置优先），在 `890×626 pt` 下自动实现左屏播视频、右屏看评论/选集/直播聊天，并沿竖直折痕自动留白。
   - **半折叠悬停桌面模式（Tabletop Flex Mode）**：当水平折痕处于激活状态时，视频/番剧/离线/直播页自动将无遮挡视频固定在上半屏、避让中间折痕带、在下半屏展示简介/评论/选集/弹幕输入。
   - **摄像头遮挡避让**：全屏播放控件安全区内边距自动合并 `.occlusion` 区域，避免顶部标题、电量与按钮被内屏摄像头遮挡。

## 二、液态玻璃（Liquid Glass）混合渲染体系

为同时兼顾 **Flutter 浏览界面** 与 **原生 Metal HDR 播放画面** 的真实光学折射效果，采用混合渲染架构：

1. **Impeller 光学折射着色器（浏览与悬浮导航层）**
   - [shaders/liquid_glass.frag](../shaders/liquid_glass.frag) + [lib/shared/ui/liquid_glass.dart](../lib/shared/ui/liquid_glass.dart)：利用 Flutter 3.50+ Impeller 的 `ImageFilter.compose(outer: ImageFilter.shader, inner: ImageFilter.blur)`，通过圆角矩形 SDF 边缘法线实现实时透镜折射、边缘微妙色散、色彩鲜活度提升与左上主光 / 右下回光 Fresnel 镜面高光边。
   - 仅 3 次纹理采样，在 iPhone Duo 120Hz ProMotion 下保持流畅；在非 Impeller 环境或单元测试中自动安全降级为标准高斯磨砂，开启系统「降低透明度」或「高对比度」时自动切换为高可读不透明表面。
   - 已接入悬浮胶囊底栏（支持内容穿透滚动折射）、悬浮竖向玻璃侧栏、双标签返回播放胶囊、频道胶囊高亮、搜索框与热搜浮层、顶部折叠播放条、全局提示胶囊、视频卡片底部菜单以及播放器设置/弹幕/更多选项浮层。

2. **iOS 26+ 原生 `UIGlassEffect` 平台视图（HDR 播放浮层）**
   - [ios/Runner/LiquidGlassPlatformView.swift](../ios/Runner/LiquidGlassPlatformView.swift)：由于 BiliSail 在 iOS 上使用原生 `CAMetalLayer`（`bilisail/hdr_video`）承载 HDR/EDR 视频，Flutter 的 `BackdropFilter` 无法直接采样 Metal 层像素；播放器的全屏底部播控胶囊、侧边锁屏/截图按钮、倍速 HUD 以及精选/Story 视频流的操作栏与作者信息卡片在 iOS 26+ 下自动采用非交互式原生 `UIVisualEffectView(effect: UIGlassEffect(style: .clear))` + `cornerConfiguration` 垫底，实现穿透 HDR 视频画面的真原生液态玻璃折射，iOS 15–25 自动回落到 `UIBlurEffect`。

3. **外观设置与持久化**
   - 在「设置 → 外观 → 应用主题」新增 **界面材质**（`AppMaterialStyle`）：
     - `自动（iOS 26+ 液态玻璃）`（默认，iOS 26+ 自动启用，其他平台保持经典 Material 3，零破坏既有测试与体验）
     - `液态玻璃`（全平台手动开启）
     - `标准`（经典不透明表面）
   - 偏好快照版本由 `83` 升至 `84`，向下兼容旧版快照。

## 三、构建与安装（GitHub Actions Xcode 27.1）

当前仓库无需新增第三方 Pub 依赖（`pubspec.lock` 保持不变，可通过 `--enforce-lockfile` 严格校验）。若本机为 Windows，推荐：

1. 将改造后的代码推送到你自己的 GitHub Fork 仓库。
2. 在仓库 **Actions → CI** 中点击 **Run workflow**，勾选 `enable_ios: true`（可关闭其他平台以加快构建）。
3. 工作流会自动使用 `xcode-27` / **Xcode 27.1（iOS 27.1 SDK）** 完成 Flutter 编译、着色器预编译与打包，产出 `BiliSail-<version>-ios-arm64-unsigned.ipa`。
4. 下载未签名 IPA 后，使用个人 Apple 开发者证书或 Sideloadly / AltStore / SideStore 自签安装到 iPhone Duo。
