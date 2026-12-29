import AppKit
import Foundation
import Observation

struct PhotatoBuildIdentity: Equatable, Sendable {
  let version: String
  let build: UInt64

  init?(information: [String: Any]) {
    guard let version = information["CFBundleShortVersionString"] as? String,
      version.count <= 32,
      !version.isEmpty
    else { return nil }
    let parts = version.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
    let core = parts[0].split(separator: ".", omittingEmptySubsequences: false)
    guard core.count == 3, core.allSatisfy({ UInt64($0) != nil }) else { return nil }
    if parts.count == 2 {
      let pre = parts[1]
      guard !pre.isEmpty, pre.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == ".") }) else {
        return nil
      }
    }
    guard let number = information["CFBundleVersion"] as? String, let build = UInt64(number), build > 0
    else { return nil }
    self.version = version
    self.build = build
  }

  var displayName: String { "Version \(version) (build \(build))" }
}

@MainActor @Observable final class PhotatoUpdates {
  static let versionURL = URL(string: "https://raw.githubusercontent.com/ForensicIntelligence/Photato/main/PhotoCraftSwift/scripts/Info.plist")!
  static let downloadURL = URL(string: "https://github.com/ForensicIntelligence/Photato/blob/main/downloads/Photato-universal.zip?raw=1")!
  static let appStoreURL = URL(string: "macappstore://itunes.apple.com/app/id6820338369")!
  static var usesGitHub: Bool {
    #if PHOTATO_APP_STORE
    false
    #else
    true
    #endif
  }

  private static let preferenceKey = "Photato.CheckForUpdatesAtLaunch"
  private let defaults: UserDefaults?
  let installed: PhotatoBuildIdentity?
  var automaticallyChecks: Bool {
    didSet { defaults?.set(automaticallyChecks, forKey: Self.preferenceKey) }
  }
  private(set) var checking = false
  private(set) var message: String?
  private(set) var available: PhotatoBuildIdentity?

  init(defaults: UserDefaults?, information: [String: Any] = Bundle.main.infoDictionary ?? [:]) {
    self.defaults = defaults
    installed = PhotatoBuildIdentity(information: information)
    automaticallyChecks = defaults?.bool(forKey: Self.preferenceKey) ?? false
  }

  func check(manual: Bool) {
    if !Self.usesGitHub {
      if manual { NSWorkspace.shared.open(Self.appStoreURL) }
      return
    }
    guard !checking else { return }
    guard let installed else {
      if manual { message = "Open the packaged Photato app to check its build." }
      return
    }
    checking = true
    message = nil
    Task {
      defer { checking = false }
      do {
        let request = URLRequest(url: Self.versionURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        let (body, response) = try await URLSession.shared.bytes(for: request)
        guard let response = response as? HTTPURLResponse, response.statusCode == 200,
          response.url == Self.versionURL
        else { throw URLError(.badServerResponse) }
        var data = Data()
        for try await byte in body {
          guard data.count < 65_536 else { throw URLError(.dataLengthExceedsMaximum) }
          data.append(byte)
        }
        available = try Self.latestBuild(from: data, installed: installed)
        if let available { message = "\(available.displayName) is available." }
        else if manual { message = "You’re using the current build." }
      } catch {
        if manual { message = "Couldn’t check for updates. Try again in a moment." }
      }
    }
  }

  static func latestBuild(from data: Data, installed: PhotatoBuildIdentity) throws -> PhotatoBuildIdentity? {
    guard data.count <= 65_536,
      let properties = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
      let current = PhotatoBuildIdentity(information: properties)
    else { throw URLError(.cannotParseResponse) }
    return current.build > installed.build ? current : nil
  }
}
