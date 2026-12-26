import Flutter
import StoreKit
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, SKStoreProductViewControllerDelegate {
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
      guard call.method == "takeExpired" else { return result(FlutterMethodNotImplemented) }
      // Whether iOS ended the grace before we came back (sockets may be dead).
      result(self?.graceExpired ?? false)
      self?.graceExpired = false
    }

    let store = FlutterMethodChannel(
      name: "app.getfarly.farly/store",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    store.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "isTestFlight":
        // TestFlight builds carry a sandbox receipt; App Store builds carry "receipt".
        result(Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt")
      case "appVersion":
        result(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
      case "requestReview":
        if let scene = self?.foregroundScene() {
          SKStoreReviewController.requestReview(in: scene)
        }
        result(nil)
      case "openStorePage":
        self?.presentStorePage(result)
      case "share":
        self?.presentShareSheet(call.arguments as? String ?? "", result)
      case "setChristmasIcon":
        let name = call.arguments as? Bool == true ? "AppIconChristmas" : nil
        // iOS shows an alert on every call, even one that changes nothing.
        guard UIApplication.shared.alternateIconName != name else { return result(nil) }
        UIApplication.shared.setAlternateIconName(name) { error in
          DispatchQueue.main.async {
            result(error.map {
              FlutterError(code: "icon_failed", message: $0.localizedDescription, details: nil)
            })
          }
        }
      case "wishNewYear":
        self?.wishNewYear(call.arguments as? Int, result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func wishNewYear(_ year: Int?, _ result: @escaping FlutterResult) {
    let center = UNUserNotificationCenter.current()
    guard let year = year else {
      center.removePendingNotificationRequests(withIdentifiers: ["new-year"])
      return result(nil)
    }
    center.requestAuthorization(options: [.alert]) { granted, _ in
      if granted {
        let content = UNMutableNotificationContent()
        content.title = "Happy New Year! 🎉"
        content.body = "Here's to \(year) and never losing the remote."
        // Wall-clock time, so it is midnight wherever the phone is. The calendar is
        // named because the phone's own may number years differently.
        let midnight = DateComponents(
          calendar: Calendar(identifier: .gregorian),
          year: year, month: 1, day: 1, hour: 0, minute: 0)
        center.add(UNNotificationRequest(
          identifier: "new-year", content: content,
          trigger: UNCalendarNotificationTrigger(dateMatching: midnight, repeats: false)))
      }
      DispatchQueue.main.async { result(nil) }
    }
  }

  private func foregroundScene() -> UIWindowScene? {
    UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .first { $0.activationState == .foregroundActive }
  }

  private func topViewController() -> UIViewController? {
    var top = foregroundScene()?.windows.first(where: { $0.isKeyWindow })?.rootViewController
    while let presented = top?.presentedViewController { top = presented }
    return top
  }

  private func presentShareSheet(_ text: String, _ result: @escaping FlutterResult) {
    guard let presenter = topViewController() else {
      return result(FlutterError(code: "no_presenter", message: "No view controller", details: nil))
    }
    let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
    // iPad shows the sheet as a popover and crashes without an anchor.
    sheet.popoverPresentationController?.sourceView = presenter.view
    sheet.popoverPresentationController?.sourceRect = CGRect(
      x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 0, height: 0)
    sheet.popoverPresentationController?.permittedArrowDirections = []
    presenter.present(sheet, animated: true) { result(nil) }
  }

  private func presentStorePage(_ result: @escaping FlutterResult) {
    guard let presenter = topViewController() else {
      return result(FlutterError(code: "no_presenter", message: "No view controller", details: nil))
    }
    let sheet = SKStoreProductViewController()
    sheet.delegate = self
    sheet.loadProduct(withParameters: [SKStoreProductParameterITunesItemIdentifier: 6820529147]) { loaded, error in
      guard loaded else {
        return result(FlutterError(code: "load_failed", message: error?.localizedDescription, details: nil))
      }
      presenter.present(sheet, animated: true) { result(nil) }
    }
  }

  func productViewControllerDidFinish(_ viewController: SKStoreProductViewController) {
    viewController.dismiss(animated: true)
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
