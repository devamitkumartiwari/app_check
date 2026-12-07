import Foundation

#if os(iOS)
  import Flutter
  import UIKit
#elseif os(macOS)
  import AppKit
  import FlutterMacOS
#endif

/// appcheck_kit entry point for iOS 16+ and macOS 13+.
///
/// Google Play updates and app listing are Android concepts: those
/// methods throw `UNSUPPORTED`, which Dart maps to `PlatformUnsupportedFailure`.
public final class AppCheckPlugin: NSObject, FlutterPlugin, AppCheckHostApi {
  public static func register(with registrar: FlutterPluginRegistrar) {
    #if os(iOS)
      let messenger = registrar.messenger()
    #else
      let messenger = registrar.messenger
    #endif
    AppCheckHostApiSetup.setUp(binaryMessenger: messenger, api: AppCheckPlugin())
  }

  // MARK: - App info

  func readAppInfo() throws -> AppInfoMsg {
    let bundle = Bundle.main
    let info = bundle.infoDictionary ?? [:]
    let name = (info["CFBundleDisplayName"] as? String) ?? (info["CFBundleName"] as? String) ?? ""
    let os = ProcessInfo.processInfo.operatingSystemVersion
    let osVersion = os.patchVersion == 0
      ? "\(os.majorVersion).\(os.minorVersion)"
      : "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
    return AppInfoMsg(
      appId: bundle.bundleIdentifier ?? "",
      appName: name,
      version: (info["CFBundleShortVersionString"] as? String) ?? "",
      buildNumber: (info["CFBundleVersion"] as? String) ?? "",
      osVersion: osVersion
    )
  }

  func readInstallOrigin() throws -> InstallOriginMsg {
    InstallOriginMsg(appleEnvironment: ReceiptEnvironment.current.rawValue)
  }

  // MARK: - Other apps (URL schemes)

  func findApp(id: String) throws -> DeviceAppMsg? {
    guard let url = Self.schemeURL(id) else {
      throw PigeonError(code: "INVALID_ARGUMENT", message: "Not a URL or scheme: \(id)", details: nil)
    }
    return canOpen(url) ? DeviceAppMsg(id: id) : nil
  }

  func listApps(withIcons: Bool, includeSystemApps: Bool) async throws -> [DeviceAppMsg] {
    throw Self.unsupported("listApps")
  }

  func openApp(id: String) async throws -> Bool {
    guard let url = Self.schemeURL(id) else { return false }
    return await open(url)
  }

  func openUrl(url: String) async throws -> Bool {
    guard let target = URL(string: url), target.scheme != nil else { return false }
    return await open(target)
  }

  func declaredUrlSchemes() throws -> [String] {
    (Bundle.main.object(forInfoDictionaryKey: "LSApplicationQueriesSchemes") as? [String]) ?? []
  }

  // MARK: - Google Play (Android only)

  func playCheckForUpdate() async throws -> PlayUpdateMsg { throw Self.unsupported("playCheckForUpdate") }
  func playUpdateNow() async throws -> PlayFlowResultMsg { throw Self.unsupported("playUpdateNow") }
  func playDownloadInBackground() async throws -> PlayFlowResultMsg { throw Self.unsupported("playDownloadInBackground") }
  func playInstallDownloaded() async throws { throw Self.unsupported("playInstallDownloaded") }
  func playSimulate(simulation: PlaySimulationMsg?) throws { throw Self.unsupported("playSimulate") }

  // Huawei AppGallery is Android only.
  func appGalleryIsAvailable() throws -> Bool { false }
  func appGalleryCheckForUpdate() async throws -> AppGalleryUpdateMsg {
    throw Self.unsupported("appGalleryCheckForUpdate")
  }
  func appGalleryShowUpdateDialog(requireUpdate: Bool) async throws -> Bool {
    throw Self.unsupported("appGalleryShowUpdateDialog")
  }

  // MARK: - Helpers

  /// Accepts `fb`, `fb:`, `fb://` or a full URL.
  static func schemeURL(_ uri: String) -> URL? {
    let trimmed = uri.trimmingCharacters(in: .whitespaces)
    guard !trimmed.isEmpty else { return nil }
    if trimmed.contains(":") { return URL(string: trimmed.hasSuffix(":") ? trimmed + "//" : trimmed) }
    return URL(string: trimmed + "://")
  }

  static func unsupported(_ method: String) -> PigeonError {
    PigeonError(code: "UNSUPPORTED", message: "\(method) is only available on Android", details: nil)
  }

  private func canOpen(_ url: URL) -> Bool {
    #if os(iOS)
      return UIApplication.shared.canOpenURL(url)
    #else
      return NSWorkspace.shared.urlForApplication(toOpen: url) != nil
    #endif
  }

  @MainActor
  private func open(_ url: URL) async -> Bool {
    #if os(iOS)
      guard UIApplication.shared.canOpenURL(url) || url.scheme == "https" || url.scheme == "http" else { return false }
      return await UIApplication.shared.open(url)
    #else
      return NSWorkspace.shared.open(url)
    #endif
  }
}

/// Where the running build came from, derived without network or StoreKit prompts.
enum ReceiptEnvironment: String {
  case appStore
  case testFlight
  case simulator
  case debug

  static var current: ReceiptEnvironment {
    #if targetEnvironment(simulator)
      return .simulator
    #else
      return detect(
        receiptName: Bundle.main.appStoreReceiptURL?.lastPathComponent,
        receiptExists: Bundle.main.appStoreReceiptURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false,
        hasProvisioningProfile: Bundle.main.path(forResource: "embedded", ofType: "mobileprovision") != nil
      )
    #endif
  }

  /// Pure logic, unit-testable without a device.
  static func detect(receiptName: String?, receiptExists: Bool, hasProvisioningProfile: Bool) -> ReceiptEnvironment {
    if receiptName == "sandboxReceipt" { return hasProvisioningProfile ? .debug : .testFlight }
    if hasProvisioningProfile { return .debug }
    #if os(macOS)
      return receiptExists ? .appStore : .debug
    #else
      return .appStore
    #endif
  }
}
