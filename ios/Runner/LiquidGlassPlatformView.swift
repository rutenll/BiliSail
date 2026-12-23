import Flutter
import UIKit

/// Native iOS 26+ `UIGlassEffect` platform view backing layer.
///
/// Used above native `CAMetalLayer` video surfaces (`bilisail/hdr_video`), where
/// Flutter's `BackdropFilter` cannot sample pixels from the underlying Metal
/// swapchain. Falls back to `UIBlurEffect` on iOS 15–25 and honors the system
/// Reduce Transparency accessibility setting.
final class LiquidGlassPlatformViewFactory: NSObject, FlutterPlatformViewFactory {
  static let viewType = "bilisail/liquid_glass_surface"

  static func register(registrar: FlutterPluginRegistrar) {
    let factory = LiquidGlassPlatformViewFactory()
    registrar.register(factory, withId: viewType)
  }

  func createArgsCodec() -> (FlutterMessageCodec & NSObjectProtocol) {
    return FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    return LiquidGlassPlatformView(
      frame: frame,
      arguments: args as? [String: Any] ?? [:]
    )
  }
}

private final class LiquidGlassPlatformView: NSObject, FlutterPlatformView {
  private let container: GlassBackingContainerView
  private let effectView: UIVisualEffectView
  private let styleName: String
  private let capsule: Bool
  private let cornerRadius: CGFloat
  private let interactive: Bool
  private let dark: Bool
  private let tintColor: UIColor?
  private var accessibilityObserver: NSObjectProtocol?

  init(frame: CGRect, arguments: [String: Any]) {
    self.styleName = arguments["style"] as? String ?? "clear"
    self.capsule = arguments["capsule"] as? Bool ?? false
    self.cornerRadius = CGFloat((arguments["cornerRadius"] as? NSNumber)?.doubleValue ?? 16.0)
    self.interactive = arguments["interactive"] as? Bool ?? false
    self.dark = arguments["dark"] as? Bool ?? true
    if let tintArgb = (arguments["tint"] as? NSNumber)?.uint32Value {
      let a = CGFloat((tintArgb >> 24) & 0xff) / 255.0
      let r = CGFloat((tintArgb >> 16) & 0xff) / 255.0
      let g = CGFloat((tintArgb >> 8) & 0xff) / 255.0
      let b = CGFloat(tintArgb & 0xff) / 255.0
      self.tintColor = UIColor(red: r, green: g, blue: b, alpha: a)
    } else {
      self.tintColor = nil
    }

    self.container = GlassBackingContainerView(frame: frame)
    self.effectView = UIVisualEffectView(effect: nil)
    super.init()

    container.isOpaque = false
    container.backgroundColor = .clear
    // Backing-only view: never intercept Flutter gestures layered above it.
    container.isUserInteractionEnabled = false
    container.onLayout = { [weak self] in
      self?.refreshFallbackCornerRadius()
    }

    effectView.frame = container.bounds
    effectView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    effectView.isUserInteractionEnabled = false
    // Keep alpha at 1.0 so iOS 26+ UIGlassEffect refraction math stays intact.
    effectView.alpha = 1.0
    container.addSubview(effectView)

    applyAppearance()

    accessibilityObserver = NotificationCenter.default.addObserver(
      forName: UIAccessibility.reduceTransparencyStatusDidChangeNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.applyAppearance()
    }
  }

  deinit {
    if let accessibilityObserver {
      NotificationCenter.default.removeObserver(accessibilityObserver)
    }
  }

  func view() -> UIView {
    return container
  }

  private func applyAppearance() {
    if UIAccessibility.isReduceTransparencyEnabled {
      effectView.effect = nil
      effectView.backgroundColor = dark
        ? UIColor(white: 0.12, alpha: 0.88)
        : UIColor(white: 0.96, alpha: 0.92)
      applyFallbackCorners()
      return
    }

    effectView.backgroundColor = .clear
    if #available(iOS 26.0, *) {
      let glass = UIGlassEffect(style: styleName == "regular" ? .regular : .clear)
      glass.isInteractive = interactive
      if let tintColor {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        if tintColor.getRed(&r, green: &g, blue: &b, alpha: &a), a > 0.01 {
          glass.tintColor = UIColor(red: r, green: g, blue: b, alpha: min(a, 0.16))
        }
      }
      effectView.effect = glass
      // Always use cornerConfiguration on iOS 26+ instead of CALayer.cornerRadius
      // so specular rim highlights and refraction bevels render accurately.
      if capsule {
        effectView.cornerConfiguration = .capsule()
      } else {
        effectView.cornerConfiguration = .corners(radius: .fixed(cornerRadius))
      }
    } else {
      let blurStyle: UIBlurEffect.Style = dark
        ? .systemUltraThinMaterialDark
        : .systemUltraThinMaterialLight
      effectView.effect = UIBlurEffect(style: blurStyle)
      applyFallbackCorners()
    }
  }

  private func applyFallbackCorners() {
    effectView.clipsToBounds = true
    effectView.layer.cornerCurve = .continuous
    refreshFallbackCornerRadius()
    effectView.layer.borderWidth = 0.5
    effectView.layer.borderColor = (
      dark
        ? UIColor.white.withAlphaComponent(0.20)
        : UIColor.white.withAlphaComponent(0.55)
    ).cgColor
  }

  private func refreshFallbackCornerRadius() {
    if #available(iOS 26.0, *), !UIAccessibility.isReduceTransparencyEnabled {
      return
    }
    let halfMin = min(effectView.bounds.width, effectView.bounds.height) / 2.0
    effectView.layer.cornerRadius = capsule && halfMin > 0 ? halfMin : cornerRadius
  }
}

private final class GlassBackingContainerView: UIView {
  var onLayout: (() -> Void)?

  override func layoutSubviews() {
    super.layoutSubviews()
    onLayout?()
  }
}
