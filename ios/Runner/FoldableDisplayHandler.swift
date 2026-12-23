import Flutter
import UIKit

/// Bridges iOS 27.1+ foldable geometry (`UIView.ReservedRegion`), size classes,
/// and Liquid Glass runtime capability into Flutter without modifying
/// `SceneDelegate.swift`.
final class FoldableDisplayHandler: NSObject, FlutterStreamHandler {
  private let methodChannel: FlutterMethodChannel
  private let eventChannel: FlutterEventChannel
  private let onDisplayTransition: (() -> Void)?

  private var sink: FlutterEventSink?
  private var observers: [NSObjectProtocol] = []
  private weak var observerView: FoldableObserverView?
  private var lastPayload: Snapshot?
  private var lastScreenCanonicalSize: CGSize?
  private var pendingEmission: DispatchWorkItem?

  init(
    messenger: FlutterBinaryMessenger,
    onDisplayTransition: (() -> Void)? = nil
  ) {
    self.methodChannel = FlutterMethodChannel(
      name: "bilisail/foldable_display",
      binaryMessenger: messenger
    )
    self.eventChannel = FlutterEventChannel(
      name: "bilisail/foldable_display_events",
      binaryMessenger: messenger
    )
    self.onDisplayTransition = onDisplayTransition
    super.init()

    methodChannel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterMethodNotImplemented)
        return
      }
      switch call.method {
      case "read":
        self.ensureAttached()
        result(self.captureSnapshot().toDictionary())
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    eventChannel.setStreamHandler(self)
  }

  deinit {
    detachObservers()
    pendingEmission?.cancel()
    observerView?.removeFromSuperview()
  }

  func onListen(
    withArguments arguments: Any?,
    eventSink events: @escaping FlutterEventSink
  ) -> FlutterError? {
    sink = events
    attachObservers()
    ensureAttached()
    scheduleEmit(force: true)
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    pendingEmission?.cancel()
    pendingEmission = nil
    detachObservers()
    sink = nil
    return nil
  }

  private func attachObservers() {
    guard observers.isEmpty else { return }
    let center = NotificationCenter.default
    observers = [
      center.addObserver(
        forName: UIApplication.didBecomeActiveNotification,
        object: nil,
        queue: .main
      ) { [weak self] _ in
        self?.ensureAttached()
        self?.scheduleEmit(force: false)
      },
      center.addObserver(
        forName: UIScene.didActivateNotification,
        object: nil,
        queue: .main
      ) { [weak self] _ in
        self?.ensureAttached()
        self?.scheduleEmit(force: false)
      },
      center.addObserver(
        forName: UIAccessibility.reduceTransparencyStatusDidChangeNotification,
        object: nil,
        queue: .main
      ) { [weak self] _ in
        self?.scheduleEmit(force: true)
      },
    ]
  }

  private func detachObservers() {
    observers.forEach { NotificationCenter.default.removeObserver($0) }
    observers.removeAll()
  }

  private func activeWindowScene() -> UIWindowScene? {
    let scenes = UIApplication.shared.connectedScenes.compactMap {
      $0 as? UIWindowScene
    }
    return scenes.first(where: { $0.activationState == .foregroundActive })
      ?? scenes.first(where: { $0.activationState == .foregroundInactive })
      ?? scenes.first
  }

  private func activeHostView() -> UIView? {
    guard let scene = activeWindowScene() else { return nil }
    let window = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first
    return window?.rootViewController?.view ?? window
  }

  private func ensureAttached() {
    guard let host = activeHostView() else { return }
    if let existing = observerView, existing.superview === host {
      return
    }
    observerView?.removeFromSuperview()
    let view = FoldableObserverView(frame: host.bounds) { [weak self] in
      self?.handleObserverLayout()
    }
    view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    host.insertSubview(view, at: 0)
    observerView = view
  }

  private func handleObserverLayout() {
    if let screen = observerView?.window?.windowScene?.screen {
      let size = screen.bounds.size
      let canonical = CGSize(
        width: min(size.width, size.height).rounded(),
        height: max(size.width, size.height).rounded()
      )
      if let previous = lastScreenCanonicalSize, previous != canonical {
        onDisplayTransition?()
      }
      lastScreenCanonicalSize = canonical
    }
    scheduleEmit(force: false)
  }

  private func scheduleEmit(force: Bool) {
    pendingEmission?.cancel()
    let work = DispatchWorkItem { [weak self] in
      guard let self, let sink = self.sink else { return }
      self.ensureAttached()
      let snapshot = self.captureSnapshot()
      if force || snapshot != self.lastPayload {
        self.lastPayload = snapshot
        sink(snapshot.toDictionary())
      }
    }
    pendingEmission = work
    DispatchQueue.main.async(execute: work)
  }

  private func captureSnapshot() -> Snapshot {
    let os = ProcessInfo.processInfo.operatingSystemVersion
    let supportsLiquidGlass: Bool
    if #available(iOS 26.0, *) {
      supportsLiquidGlass = true
    } else {
      supportsLiquidGlass = false
    }

    let supportsReservedRegions: Bool
    #if compiler(>=6.3)
    if #available(iOS 27.1, *) {
      supportsReservedRegions = true
    } else {
      supportsReservedRegions = false
    }
    #else
    supportsReservedRegions = false
    #endif

    let view = observerView ?? activeHostView()
    let bounds = view?.bounds ?? .zero
    let traits = view?.traitCollection
    let screenSize = view?.window?.windowScene?.screen.bounds.size ?? bounds.size

    var divisions: [RegionRecord] = []
    var occlusions: [RegionRecord] = []

    #if compiler(>=6.3)
    if #available(iOS 27.1, *), let target = view {
      let rawDivisions = target.reservedRegions(
        kind: .division,
        options: [.includeInactive]
      )
      divisions = rawDivisions.map { region in
        let rect = region.frame
        let isVertical: Bool
        if rect.height != rect.width {
          isVertical = rect.height > rect.width
        } else {
          isVertical = rect.midX > bounds.width * 0.25 && rect.midX < bounds.width * 0.75
        }
        return RegionRecord(
          left: Double(rect.origin.x),
          top: Double(rect.origin.y),
          width: Double(rect.size.width),
          height: Double(rect.size.height),
          marginLeft: Double(region.margins.left),
          marginTop: Double(region.margins.top),
          marginRight: Double(region.margins.right),
          marginBottom: Double(region.margins.bottom),
          active: region.isActive,
          axis: isVertical ? "vertical" : "horizontal"
        )
      }

      let rawOcclusions = target.reservedRegions(kind: .occlusion)
      occlusions = rawOcclusions.map { region in
        let rect = region.frame
        return RegionRecord(
          left: Double(rect.origin.x),
          top: Double(rect.origin.y),
          width: Double(rect.size.width),
          height: Double(rect.size.height),
          marginLeft: Double(region.margins.left),
          marginTop: Double(region.margins.top),
          marginRight: Double(region.margins.right),
          marginBottom: Double(region.margins.bottom),
          active: region.isActive,
          axis: "none"
        )
      }
    }
    #endif

    return Snapshot(
      iosMajorVersion: os.majorVersion,
      iosMinorVersion: os.minorVersion,
      supportsLiquidGlass: supportsLiquidGlass,
      supportsReservedRegions: supportsReservedRegions,
      reduceTransparency: UIAccessibility.isReduceTransparencyEnabled,
      viewWidth: Double(bounds.width),
      viewHeight: Double(bounds.height),
      screenWidth: Double(screenSize.width),
      screenHeight: Double(screenSize.height),
      horizontalSizeClass: sizeClassName(traits?.horizontalSizeClass),
      verticalSizeClass: sizeClassName(traits?.verticalSizeClass),
      divisions: divisions,
      occlusions: occlusions
    )
  }

  private func sizeClassName(_ value: UIUserInterfaceSizeClass?) -> String {
    switch value {
    case .compact: return "compact"
    case .regular: return "regular"
    default: return "unspecified"
    }
  }
}

private struct RegionRecord: Equatable {
  let left: Double
  let top: Double
  let width: Double
  let height: Double
  let marginLeft: Double
  let marginTop: Double
  let marginRight: Double
  let marginBottom: Double
  let active: Bool
  let axis: String

  func toDictionary() -> [String: Any] {
    return [
      "left": left,
      "top": top,
      "width": width,
      "height": height,
      "marginLeft": marginLeft,
      "marginTop": marginTop,
      "marginRight": marginRight,
      "marginBottom": marginBottom,
      "active": active,
      "axis": axis,
    ]
  }
}

private struct Snapshot: Equatable {
  let iosMajorVersion: Int
  let iosMinorVersion: Int
  let supportsLiquidGlass: Bool
  let supportsReservedRegions: Bool
  let reduceTransparency: Bool
  let viewWidth: Double
  let viewHeight: Double
  let screenWidth: Double
  let screenHeight: Double
  let horizontalSizeClass: String
  let verticalSizeClass: String
  let divisions: [RegionRecord]
  let occlusions: [RegionRecord]

  func toDictionary() -> [String: Any] {
    return [
      "iosMajorVersion": iosMajorVersion,
      "iosMinorVersion": iosMinorVersion,
      "supportsLiquidGlass": supportsLiquidGlass,
      "supportsReservedRegions": supportsReservedRegions,
      "reduceTransparency": reduceTransparency,
      "viewWidth": viewWidth,
      "viewHeight": viewHeight,
      "screenWidth": screenWidth,
      "screenHeight": screenHeight,
      "horizontalSizeClass": horizontalSizeClass,
      "verticalSizeClass": verticalSizeClass,
      "divisions": divisions.map { $0.toDictionary() },
      "occlusions": occlusions.map { $0.toDictionary() },
    ]
  }
}

/// Transparent zero-hit-test view embedded inside the root Flutter view so
/// UIKit automatically notifies us on layout, trait, and reservedRegion updates.
private final class FoldableObserverView: UIView {
  private let onChange: () -> Void

  init(frame: CGRect, onChange: @escaping () -> Void) {
    self.onChange = onChange
    super.init(frame: frame)
    isUserInteractionEnabled = false
    isOpaque = false
    backgroundColor = .clear
    accessibilityElementsHidden = true
    if #available(iOS 17.0, *) {
      registerForTraitChanges([
        UITraitHorizontalSizeClass.self,
        UITraitVerticalSizeClass.self,
      ]) { (observer: FoldableObserverView, _) in
        observer.onChange()
      }
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) is unavailable")
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    onChange()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    // Reading reservedRegions inside layoutSubviews registers automatic UIKit
    // invalidation when hinge posture or occlusion regions change on iOS 27.1+.
    #if compiler(>=6.3)
    if #available(iOS 27.1, *) {
      _ = reservedRegions(kind: .division, options: [.includeInactive])
      _ = reservedRegions(kind: .occlusion)
    }
    #endif
    onChange()
  }

  override func safeAreaInsetsDidChange() {
    super.safeAreaInsetsDidChange()
    onChange()
  }

  override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
    super.traitCollectionDidChange(previousTraitCollection)
    if previousTraitCollection?.horizontalSizeClass != traitCollection.horizontalSizeClass
      || previousTraitCollection?.verticalSizeClass != traitCollection.verticalSizeClass
    {
      onChange()
    }
  }
}
