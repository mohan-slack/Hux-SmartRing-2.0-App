import ARKit
import Flutter
import HealthKit
import SceneKit
import UIKit
import UserNotifications

// UIScene lifecycle (required when built with the iOS 27 SDK): plugins are
// registered on the implicit engine, not in didFinishLaunching.
// See https://docs.flutter.dev/release/breaking-changes/uiscenedelegate
@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // flutter_local_notifications: lets HUX nudges show and be tapped.
    // Must be set before launch finishes, so it stays here.
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    // hux/storage: a database folder that is EXCLUDED from iCloud
    // backup (health data must not go to iCloud — App Store 5.1.3).
    // Used by lib/core/storage/db_location.dart.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "HuxStorage") {
      let channel = FlutterMethodChannel(name: "hux/storage", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { call, result in
        guard call.method == "privateDbDir" else {
          result(FlutterMethodNotImplemented)
          return
        }
        do {
          let base = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
          var dir = base.appendingPathComponent("hux-db", isDirectory: true)
          try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
          var values = URLResourceValues()
          values.isExcludedFromBackup = true
          try dir.setResourceValues(values)
          result(dir.path)
        } catch {
          result(FlutterError(code: "dir", message: error.localizedDescription, details: nil))
        }
      }
    }

    // hux/face3d: face swelling with the TrueDepth camera (Face3DCapture.swift).
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "HuxHealthChanges") {
      HealthChangesChannel.register(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "HuxFace3D") {
      Face3DChannel.register(messenger: registrar.messenger())
    }

    // hux/incoming: PDFs and photos opened in HUX from WhatsApp, Files or Mail.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "HuxIncomingFiles") {
      IncomingFilesPlugin.register(with: registrar)
    }

    // hux/secure: Health Vault privacy shield (lib/screens/vault/vault_widgets.dart).
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "HuxSecure") {
      let channel = FlutterMethodChannel(name: "hux/secure", binaryMessenger: registrar.messenger())
      HuxPrivacyShield.shared.channel = channel
      channel.setMethodCallHandler { call, result in
        guard call.method == "setSecure" else {
          result(FlutterMethodNotImplemented)
          return
        }
        HuxPrivacyShield.shared.setEnabled(call.arguments as? Bool ?? false)
        result(nil)
      }
    }
  }
}

/// iOS has no FLAG_SECURE. While a Vault screen is open this:
/// - covers the app in the app switcher (and whenever it is inactive),
/// - covers it while the screen is being recorded or mirrored,
/// - tells Dart when a screenshot was taken, so HUX can say so.
final class HuxPrivacyShield {
  static let shared = HuxPrivacyShield()

  var channel: FlutterMethodChannel?
  private var enabled = false
  private var active = true
  private var cover: UIView?

  private init() {
    let nc = NotificationCenter.default
    nc.addObserver(forName: UIScene.willDeactivateNotification, object: nil, queue: .main) { [weak self] _ in
      self?.active = false
      self?.refresh()
    }
    nc.addObserver(forName: UIScene.didActivateNotification, object: nil, queue: .main) { [weak self] _ in
      self?.active = true
      self?.refresh()
    }
    nc.addObserver(forName: UIScreen.capturedDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
      self?.refresh()
    }
    nc.addObserver(forName: UIApplication.userDidTakeScreenshotNotification, object: nil, queue: .main) { [weak self] _ in
      guard let self, self.enabled else { return }
      self.channel?.invokeMethod("screenshotTaken", arguments: nil)
    }
  }

  func setEnabled(_ on: Bool) {
    enabled = on
    refresh()
  }

  private var window: UIWindow? {
    UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }
  }

  private func refresh() {
    guard let window else { return }
    let captured = window.windowScene?.screen.isCaptured ?? false
    let hide = enabled && (!active || captured)
    if hide {
      guard cover == nil else { return }
      let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemThickMaterial))
      blur.frame = window.bounds
      blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      let icon = UIImageView(image: UIImage(systemName: "lock.fill"))
      icon.tintColor = .secondaryLabel
      icon.translatesAutoresizingMaskIntoConstraints = false
      blur.contentView.addSubview(icon)
      NSLayoutConstraint.activate([
        icon.centerXAnchor.constraint(equalTo: blur.contentView.centerXAnchor),
        icon.centerYAnchor.constraint(equalTo: blur.contentView.centerYAnchor),
        icon.widthAnchor.constraint(equalToConstant: 44),
        icon.heightAnchor.constraint(equalToConstant: 52),
      ])
      window.addSubview(blur)
      cover = blur
    } else {
      cover?.removeFromSuperview()
      cover = nil
    }
  }
}

// ---- Face swelling capture (kept in this file so no Xcode project change is needed) ----


/// hux/face3d: a 3-second face capture with the TrueDepth camera.
/// Averages ARKit's 1,220-point face model (metres, face frame) over the
/// still frames and returns it to Dart (lib/core/vault/face3d.dart).
/// Nothing is saved or sent; only the averaged numbers leave this screen.
final class Face3DChannel {
  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "hux/face3d", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "isSupported":
        result(ARFaceTrackingConfiguration.isSupported)
      case "capture":
        guard ARFaceTrackingConfiguration.isSupported else {
          result(FlutterError(code: "unsupported", message: "Needs an iPhone with Face ID", details: nil))
          return
        }
        guard let root = Face3DChannel.topViewController() else {
          result(FlutterError(code: "no_view", message: nil, details: nil))
          return
        }
        // split: two back-to-back halves for Face check's repeat check.
        let split = (call.arguments as? [String: Any])?["split"] as? Bool ?? false
        let vc = Face3DCaptureViewController(split: split) { values in
          if let values {
            result(FlutterStandardTypedData(float32: values.withUnsafeBufferPointer { Data(buffer: $0) }))
          } else {
            result(nil)
          }
        }
        vc.modalPresentationStyle = .fullScreen
        root.present(vc, animated: true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  static func topViewController() -> UIViewController? {
    let window = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }
    var top = window?.rootViewController
    while let presented = top?.presentedViewController { top = presented }
    return top
  }
}

final class Face3DCaptureViewController: UIViewController, ARSCNViewDelegate {
  private let sceneView = ARSCNView()
  private let label = UILabel()
  private let done: ([Float]?) -> Void
  private var finished = false

  private var sums: [Float] = []
  private var sumsB: [Float] = []
  private var frames = 0
  private var lastNose: simd_float3?
  private let half = 45 // about 1.5 s of still frames at 30 fps
  private let split: Bool
  private var needed: Int { split ? half * 2 : half }

  init(split: Bool = false, done: @escaping ([Float]?) -> Void) {
    self.split = split
    self.done = done
    super.init(nibName: nil, bundle: nil)
  }

  required init?(coder: NSCoder) { fatalError("not used") }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .black
    sceneView.frame = view.bounds
    sceneView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    sceneView.delegate = self
    sceneView.automaticallyUpdatesLighting = true
    view.addSubview(sceneView)

    label.translatesAutoresizingMaskIntoConstraints = false
    label.textColor = .white
    label.font = .systemFont(ofSize: 18, weight: .semibold)
    label.textAlignment = .center
    label.numberOfLines = 0
    label.text = "Look straight at the phone and keep still"
    view.addSubview(label)

    let cancel = UIButton(type: .system)
    cancel.translatesAutoresizingMaskIntoConstraints = false
    cancel.setTitle("Cancel", for: .normal)
    cancel.setTitleColor(.white, for: .normal)
    cancel.addTarget(self, action: #selector(onCancel), for: .touchUpInside)
    view.addSubview(cancel)

    NSLayoutConstraint.activate([
      label.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
      label.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
      label.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -64),
      cancel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      cancel.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
    ])
  }

  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    let config = ARFaceTrackingConfiguration()
    config.isLightEstimationEnabled = true
    sceneView.session.run(config, options: [.resetTracking, .removeExistingAnchors])
  }

  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    sceneView.session.pause()
  }

  @objc private func onCancel() { finish(nil) }

  private func finish(_ values: [Float]?) {
    guard !finished else { return }
    finished = true
    dismiss(animated: true) { self.done(values) }
  }

  // Wireframe so the user sees the face is tracked.
  func renderer(_ renderer: SCNSceneRenderer, nodeFor anchor: ARAnchor) -> SCNNode? {
    guard anchor is ARFaceAnchor, let device = sceneView.device, let geo = ARSCNFaceGeometry(device: device) else { return nil }
    geo.firstMaterial?.fillMode = .lines
    geo.firstMaterial?.diffuse.contents = UIColor(red: 0.49, green: 0.88, blue: 0.64, alpha: 0.8)
    return SCNNode(geometry: geo)
  }

  func renderer(_ renderer: SCNSceneRenderer, didUpdate node: SCNNode, for anchor: ARAnchor) {
    guard let face = anchor as? ARFaceAnchor else { return }
    (node.geometry as? ARSCNFaceGeometry)?.update(from: face.geometry)
    guard face.isTracked, !finished else { return }

    // Facing the phone: the face's forward axis close to the camera's.
    let forward = simd_make_float3(face.transform.columns.2)
    let facing = abs(forward.x) < 0.2 && abs(forward.y) < 0.2
    // Still: the head moved less than 2 mm since the last frame.
    let pos = simd_make_float3(face.transform.columns.3)
    let still = lastNose.map { simd_distance($0, pos) < 0.002 } ?? false
    lastNose = pos

    // Relaxed face: a smile, open jaw or puffed cheeks change the shape.
    func shape(_ k: ARFaceAnchor.BlendShapeLocation) -> Float { face.blendShapes[k]?.floatValue ?? 0 }
    let relaxed = shape(.jawOpen) < 0.15 && shape(.mouthSmileLeft) < 0.25 && shape(.mouthSmileRight) < 0.25
      && shape(.cheekPuff) < 0.15

    let verts = face.geometry.vertices
    guard facing && still && relaxed else {
      frames = 0
      sums = []
      sumsB = []
      DispatchQueue.main.async {
        self.label.text = !facing ? "Look straight at the phone" : (!relaxed ? "Relax your face" : "Keep still")
      }
      return
    }
    if sums.isEmpty { sums = [Float](repeating: 0, count: verts.count * 3) }
    if split && sumsB.isEmpty { sumsB = [Float](repeating: 0, count: verts.count * 3) }
    let second = split && frames >= half
    for (i, v) in verts.enumerated() {
      if second {
        sumsB[i * 3] += v.x
        sumsB[i * 3 + 1] += v.y
        sumsB[i * 3 + 2] += v.z
      } else {
        sums[i * 3] += v.x
        sums[i * 3 + 1] += v.y
        sums[i * 3 + 2] += v.z
      }
    }
    frames += 1
    DispatchQueue.main.async {
      self.label.text = "Hold still… \(Int(Float(self.frames) / Float(self.needed) * 100))%"
    }
    if frames >= needed {
      let avg: [Float]
      if split {
        let n = Float(half)
        avg = sums.map { $0 / n } + sumsB.map { $0 / n }
      } else {
        let n = Float(frames)
        avg = sums.map { $0 / n }
      }
      DispatchQueue.main.async { self.finish(avg) }
    }
  }
}

// MARK: - Files opened in HUX (hux/incoming)

/// "Open in HUX" / "Copy to HUX" from WhatsApp, Files or Mail (the PDF and
/// image types are declared in Info.plist). Each file is copied into the
/// app's private caches folder; Dart takes the paths (incoming_files.dart),
/// reads them on the phone and deletes the copies. Non-file URLs (sign-in
/// callbacks) are left for other plugins.
final class IncomingFilesPlugin: NSObject, FlutterPlugin, FlutterSceneLifeCycleDelegate {
  private var channel: FlutterMethodChannel?
  private var pending: [String] = []
  private static let maxBytes = 25 * 1024 * 1024

  static func register(with registrar: FlutterPluginRegistrar) {
    let instance = IncomingFilesPlugin()
    let channel = FlutterMethodChannel(name: "hux/incoming", binaryMessenger: registrar.messenger())
    instance.channel = channel
    registrar.addMethodCallDelegate(instance, channel: channel)
    registrar.addApplicationDelegate(instance)
    registrar.addSceneDelegate(instance)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "take":
      result(pending)
      pending = []
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // Cold launch from "Open in HUX".
  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    let files = (connectionOptions?.urlContexts ?? []).map(\.url).filter(\.isFileURL)
    if files.isEmpty { return false }
    accept(files)
    return true
  }

  // App already running.
  func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) -> Bool {
    let files = URLContexts.map(\.url).filter(\.isFileURL)
    if files.isEmpty { return false }
    accept(files)
    return true
  }

  // Before the UIScene lifecycle (kept for older setups).
  func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
    guard url.isFileURL else { return false }
    accept([url])
    return true
  }

  private func accept(_ urls: [URL]) {
    let fm = FileManager.default
    guard let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first else { return }
    let dir = caches.appendingPathComponent("hux-incoming", isDirectory: true)
    try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
    for url in urls {
      let scoped = url.startAccessingSecurityScopedResource()
      defer { if scoped { url.stopAccessingSecurityScopedResource() } }
      let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
      if size > IncomingFilesPlugin.maxBytes { continue }
      let ext = url.pathExtension.lowercased()
      let dest = dir.appendingPathComponent("\(UUID().uuidString).\(ext.isEmpty ? "bin" : ext)")
      do {
        try fm.copyItem(at: url, to: dest)
        pending.append(dest.path)
      } catch {
        continue
      }
      // Files handed over via "Copy to" land in Documents/Inbox: remove them.
      if url.path.contains("/Inbox/") { try? fm.removeItem(at: url) }
    }
    channel?.invokeMethod("arrived", arguments: nil)
  }
}

// MARK: - HealthKit change tracking (hux/health_changes)

/// Tells Dart what changed in Apple Health sleep since the last sync:
/// the earliest start date of new or edited sleep samples, and whether
/// any were deleted. Uses an anchored query so each call only sees what
/// changed since the previous one. The anchor is kept in UserDefaults.
/// First call (no anchor yet) only sets the anchor and returns
/// "first": true, so Dart reads as usual.
final class HealthChangesChannel {
  private static let store = HKHealthStore()
  private static let anchorKey = "hux_hk_sleep_anchor_v1"

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "hux/health_changes", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "sleepChanges":
        sleepChanges(result: result)
      case "reset":
        UserDefaults.standard.removeObject(forKey: anchorKey)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func loadAnchor() -> HKQueryAnchor? {
    guard let data = UserDefaults.standard.data(forKey: anchorKey) else { return nil }
    return try? NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: data)
  }

  private static func saveAnchor(_ anchor: HKQueryAnchor?) {
    guard let anchor = anchor,
          let data = try? NSKeyedArchiver.archivedData(withRootObject: anchor, requiringSecureCoding: true)
    else { return }
    UserDefaults.standard.set(data, forKey: anchorKey)
  }

  private static func sleepChanges(result: @escaping FlutterResult) {
    guard HKHealthStore.isHealthDataAvailable(),
          let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis)
    else {
      result(nil)
      return
    }
    let previous = loadAnchor()
    // Only the last 29 days matter (and keep the first call small).
    let since = Date().addingTimeInterval(-29 * 24 * 3600)
    let predicate = HKQuery.predicateForSamples(withStart: since, end: nil, options: [])
    let query = HKAnchoredObjectQuery(
      type: type, predicate: predicate, anchor: previous, limit: HKObjectQueryNoLimit
    ) { _, added, deleted, newAnchor, error in
      DispatchQueue.main.async {
        if error != nil {
          result(nil)
          return
        }
        saveAnchor(newAnchor)
        if previous == nil {
          result(["first": true])
          return
        }
        let earliest = (added ?? []).map { $0.startDate }.min()
        let gone = (deleted ?? []).prefix(500).map { $0.uuid.uuidString }
        var reply: [String: Any] = ["first": false, "deleted": !gone.isEmpty, "deletedIds": Array(gone)]
        if let e = earliest {
          reply["earliestMs"] = Int64(e.timeIntervalSince1970 * 1000)
        }
        result(reply)
      }
    }
    store.execute(query)
  }
}

