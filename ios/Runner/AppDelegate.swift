import Flutter
import StoreKit
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
  private var graceExpired = false

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Short grace period so a quick app switch keeps the TV socket; iOS caps it (~30 s).
    // Started natively so it begins before didEnterBackground returns.
    let center = NotificationCenter.default
    center.addObserver(
      self, selector: #selector(beginBackgroundGrace),
      name: UIApplication.didEnterBackgroundNotification, object: nil)
    center.addObserver(
      self, selector: #selector(endBackgroundGrace),
      name: UIApplication.willEnterForegroundNotification, object: nil)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "app.getfarly.farly/background",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    channel.setMethodCallHandler { [weak self] call, result in
      if call.method == "storefront" {
        return result(SKPaymentQueue.default().storefront?.countryCode)
      }
      guard call.method == "takeExpired" else { return result(FlutterMethodNotImplemented) }
      // Whether iOS ended the grace before we came back (sockets may be dead).
      result(self?.graceExpired ?? false)
      self?.graceExpired = false
    }
  }

  @objc private func beginBackgroundGrace() {
    guard backgroundTask == .invalid else { return }
    graceExpired = false
    backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "tv-socket") { [weak self] in
      self?.graceExpired = true
      self?.endBackgroundGrace()
    }
  }

  @objc private func endBackgroundGrace() {
    guard backgroundTask != .invalid else { return }
    UIApplication.shared.endBackgroundTask(backgroundTask)
    backgroundTask = .invalid
  }
}
