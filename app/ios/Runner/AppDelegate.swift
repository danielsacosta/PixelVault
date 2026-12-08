import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "IncomingFilesPlugin") {
      IncomingFilesPlugin.register(with: registrar)
    }
  }
}

/// Hands photos, audios and videos other apps send to PixelVault ("Open in", share sheet for
/// files) to Dart over `pixelvault/incoming`: `takeInitial` returns the file
/// that launched the app, `file` pushes files that arrive while it runs.
final class IncomingFilesPlugin: NSObject, FlutterPlugin, FlutterSceneLifeCycleDelegate {
  private let channel: FlutterMethodChannel
  private var pending: Data?
  private static let maxBytes = 256 * 1024 * 1024

  init(channel: FlutterMethodChannel) {
    self.channel = channel
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "pixelvault/incoming", binaryMessenger: registrar.messenger())
    let instance = IncomingFilesPlugin(channel: channel)
    registrar.addMethodCallDelegate(instance, channel: channel)
    registrar.addApplicationDelegate(instance)
    registrar.addSceneDelegate(instance)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "takeInitial" else { return result(FlutterMethodNotImplemented) }
    result(pending.map { FlutterStandardTypedData(bytes: $0) })
    pending = nil
  }

  // Cold start from a shared file.
  func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions?) -> Bool {
    guard let url = connectionOptions?.urlContexts.first?.url, let data = Self.read(url) else { return false }
    pending = data
    return true
  }

  // A file arrives while the app runs.
  func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) -> Bool {
    var handled = false
    for context in URLContexts {
      if let data = Self.read(context.url) {
        deliver(data)
        handled = true
      }
    }
    return handled
  }

  // Same, for launches that do not go through a scene.
  func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
    guard let data = Self.read(url) else { return false }
    deliver(data)
    return true
  }

  private func deliver(_ data: Data) {
    pending = data
    channel.invokeMethod("file", arguments: FlutterStandardTypedData(bytes: data))
    pending = nil
  }

  private static func read(_ url: URL) -> Data? {
    guard url.isFileURL else { return nil }
    let scoped = url.startAccessingSecurityScopedResource()
    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
    guard let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size <= maxBytes else { return nil }
    return try? Data(contentsOf: url)
  }
}
