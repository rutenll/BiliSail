/// Visual surface material style for floating navigation bars, headers,
/// dialogs, and player overlays.
enum AppMaterialStyle {
  /// Enables Liquid Glass automatically on iOS 26+ (including iPhone Duo) and
  /// retains the classic Material 3 surface elsewhere.
  automatic,

  /// Always uses classic opaque Material 3 surfaces.
  standard,

  /// Enables refractive Liquid Glass surfaces across platforms.
  liquidGlass,
}
