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

struct PhotatoGitHubRelease: Equatable, Sendable {
  let tagName: String
  let version: String
  let buildNumber: UInt64?
  let title: String
  let notes: String
  let prerelease: Bool
  let htmlURL: URL
  let zipAssetURL: URL?
  let zipAssetName: String?
}

@MainActor @Observable final class PhotatoUpdates {
  static let releasesAPIURL = URL(string: "https://api.github.com/repos/ForensicIntelligence/Photato/releases?per_page=15")!
  static let releasesPageURL = URL(string: "https://github.com/ForensicIntelligence/Photato/releases")!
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

  private static let checkPreferenceKey = "Photato.CheckForUpdatesAtLaunch"
  private static let autoInstallPreferenceKey = "Photato.AutoInstallUpdates"
  private static let prereleasePreferenceKey = "Photato.IncludePrereleaseUpdates"

  private let defaults: UserDefaults?
  let installed: PhotatoBuildIdentity?

  var automaticallyChecks: Bool {
    didSet { defaults?.set(automaticallyChecks, forKey: Self.checkPreferenceKey) }
  }
  var automaticallyInstalls: Bool {
    didSet { defaults?.set(automaticallyInstalls, forKey: Self.autoInstallPreferenceKey) }
  }
  var includePrereleases: Bool {
    didSet { defaults?.set(includePrereleases, forKey: Self.prereleasePreferenceKey) }
  }

  private(set) var checking = false
  private(set) var installing = false
  private(set) var message: String?
  private(set) var available: PhotatoBuildIdentity?
  private(set) var availableRelease: PhotatoGitHubRelease?

  init(defaults: UserDefaults?, information: [String: Any] = Bundle.main.infoDictionary ?? [:]) {
    self.defaults = defaults
    let identity = PhotatoBuildIdentity(information: information)
    installed = identity
    if let defaults, defaults.object(forKey: Self.checkPreferenceKey) != nil {
      automaticallyChecks = defaults.bool(forKey: Self.checkPreferenceKey)
    } else {
      automaticallyChecks = true
    }
    if let defaults, defaults.object(forKey: Self.autoInstallPreferenceKey) != nil {
      automaticallyInstalls = defaults.bool(forKey: Self.autoInstallPreferenceKey)
    } else {
      automaticallyInstalls = false
    }
    if let defaults, defaults.object(forKey: Self.prereleasePreferenceKey) != nil {
      includePrereleases = defaults.bool(forKey: Self.prereleasePreferenceKey)
    } else {
      includePrereleases = identity?.version.contains("-") ?? true
    }
  }

  func check(manual: Bool) {
    if !Self.usesGitHub {
      if manual { NSWorkspace.shared.open(Self.appStoreURL) }
      return
    }
    guard !checking, !installing else { return }
    guard let installed else {
      if manual { message = "Open the packaged Photato.app to check for GitHub Releases." }
      return
    }
    checking = true
    message = manual ? "Checking GitHub Releases…" : nil
    let allowPrerelease = includePrereleases
    Task {
      defer { checking = false }
      do {
        var request = URLRequest(url: Self.releasesAPIURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Photato/\(installed.version)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
          throw URLError(.badServerResponse)
        }
        if let release = try Self.latestGitHubRelease(
          from: data,
          installedVersion: installed.version,
          installedBuild: installed.build,
          includePrereleases: allowPrerelease
        ) {
          availableRelease = release
          available = PhotatoBuildIdentity(information: [
            "CFBundleShortVersionString": release.version,
            "CFBundleVersion": String(release.buildNumber ?? (installed.build + 1)),
          ])
          message = "Photato \(release.tagName) is available on GitHub Releases."
          if automaticallyInstalls && release.zipAssetURL != nil && Self.canSelfReplaceCurrentBundle() {
            installAvailableUpdate()
          } else if manual || (defaults != nil && NSApp?.modalWindow == nil) {
            presentUpdateAlert(for: release)
          }
        } else {
          availableRelease = nil
          available = nil
          if manual {
            message = "You're up to date (Photato v\(installed.version), build \(installed.build))."
          }
        }
      } catch {
        if manual {
          message = "Couldn't reach GitHub Releases. Check your network connection and try again."
        }
      }
    }
  }

  func installAvailableUpdate() {
    guard !installing, let release = availableRelease else { return }
    guard let zipURL = release.zipAssetURL else {
      NSWorkspace.shared.open(release.htmlURL)
      return
    }
    guard Self.canSelfReplaceCurrentBundle() else {
      message = "Opening GitHub Release \(release.tagName) in browser…"
      NSWorkspace.shared.open(release.htmlURL)
      return
    }
    installing = true
    message = "Downloading \(release.zipAssetName ?? release.tagName)…"
    let currentAppPath = Bundle.main.bundleURL.standardizedFileURL.path
    let currentPID = ProcessInfo.processInfo.processIdentifier
    Task {
      do {
        var req = URLRequest(url: zipURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 180)
        req.setValue("Photato/\(installed?.version ?? "1.0")", forHTTPHeaderField: "User-Agent")
        let (tempDownload, resp) = try await URLSession.shared.download(for: req)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
          throw URLError(.badServerResponse)
        }
        let stageDir = URL(fileURLWithPath: "/private/tmp/photato-update-\(currentPID)", isDirectory: true)
        try? FileManager.default.removeItem(at: stageDir)
        try FileManager.default.createDirectory(at: stageDir, withIntermediateDirectories: true)
        let stagedZip = stageDir.appendingPathComponent("update.zip")
        try FileManager.default.moveItem(at: tempDownload, to: stagedZip)

        message = "Verifying \(release.tagName) bundle…"
        let extractDir = stageDir.appendingPathComponent("extracted", isDirectory: true)
        try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)

        try await Task.detached(priority: .userInitiated) {
          let unzip = Process()
          unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
          unzip.arguments = ["-xk", stagedZip.path, extractDir.path]
          try unzip.run()
          unzip.waitUntilExit()
          guard unzip.terminationStatus == 0 else {
            throw NSError(domain: "PhotatoUpdates", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to unpack update archive."])
          }
        }.value

        guard let newApp = Self.findAppBundle(in: extractDir, named: "Photato.app") else {
          throw NSError(domain: "PhotatoUpdates", code: 2, userInfo: [NSLocalizedDescriptionKey: "No Photato.app found in release archive."])
        }

        // Verify code signature before replacing the installed app
        try await Task.detached(priority: .userInitiated) {
          let verify = Process()
          verify.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
          verify.arguments = ["--verify", "--deep", "--strict", newApp.path]
          try verify.run()
          verify.waitUntilExit()
          guard verify.terminationStatus == 0 else {
            throw NSError(domain: "PhotatoUpdates", code: 3, userInfo: [NSLocalizedDescriptionKey: "Downloaded update failed signature verification."])
          }
        }.value

        // Write detached atomic swap + relaunch script
        let scriptPath = stageDir.appendingPathComponent("apply_update.sh")
        let script = """
        #!/bin/sh
        PID=\(currentPID)
        DEST="\(currentAppPath.replacingOccurrences(of: "\"", with: "\\\""))"
        SRC="\(newApp.path.replacingOccurrences(of: "\"", with: "\\\""))"
        STAGE="\(stageDir.path.replacingOccurrences(of: "\"", with: "\\\""))"
        BACKUP="${DEST}.update-backup"
        while kill -0 "$PID" 2>/dev/null; do sleep 0.2; done
        rm -rf "$BACKUP"
        if mv "$DEST" "$BACKUP"; then
          if /usr/bin/ditto "$SRC" "$DEST"; then
            /usr/bin/xattr -dr com.apple.quarantine "$DEST" >/dev/null 2>&1 || true
            rm -rf "$BACKUP"
            /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST" >/dev/null 2>&1 || true
            /usr/bin/open -n "$DEST"
          else
            rm -rf "$DEST"
            mv "$BACKUP" "$DEST"
          fi
        fi
        rm -rf "$STAGE"
        """
        try script.write(to: scriptPath, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptPath.path)

        message = "Installing Photato \(release.tagName) and relaunching…"
        let launcher = Process()
        launcher.executableURL = URL(fileURLWithPath: "/bin/sh")
        launcher.arguments = ["-c", "nohup /bin/sh \"$1\" </dev/null >/dev/null 2>&1 &", "_", scriptPath.path]
        launcher.standardInput = FileHandle.nullDevice
        launcher.standardOutput = FileHandle.nullDevice
        launcher.standardError = FileHandle.nullDevice
        try launcher.run()
        launcher.waitUntilExit()
        NSApp.terminate(nil)
      } catch {
        installing = false
        message = "Update failed: \(error.localizedDescription)"
      }
    }
  }

  private func presentUpdateAlert(for release: PhotatoGitHubRelease) {
    let alert = NSAlert()
    alert.messageText = "Photato \(release.tagName) is Available"
    let snippet = release.notes.trimmingCharacters(in: .whitespacesAndNewlines).prefix(380)
    alert.informativeText = snippet.isEmpty
      ? "A newer GitHub Release of Photato is ready to install."
      : String(snippet)
    if release.zipAssetURL != nil && Self.canSelfReplaceCurrentBundle() {
      alert.addButton(withTitle: "Install & Relaunch")
      alert.addButton(withTitle: "View on GitHub")
      alert.addButton(withTitle: "Later")
      let resp = alert.runModal()
      if resp == .alertFirstButtonReturn {
        installAvailableUpdate()
      } else if resp == .alertSecondButtonReturn {
        NSWorkspace.shared.open(release.htmlURL)
      }
    } else {
      alert.addButton(withTitle: "Download from GitHub")
      alert.addButton(withTitle: "Later")
      if alert.runModal() == .alertFirstButtonReturn {
        NSWorkspace.shared.open(release.htmlURL)
      }
    }
  }

  private static func canSelfReplaceCurrentBundle() -> Bool {
    let url = Bundle.main.bundleURL.standardizedFileURL
    guard url.pathExtension.lowercased() == "app" else { return false }
    let parent = url.deletingLastPathComponent()
    return FileManager.default.isWritableFile(atPath: parent.path)
  }

  private static func findAppBundle(in dir: URL, named name: String) -> URL? {
    let direct = dir.appendingPathComponent(name)
    if FileManager.default.fileExists(atPath: direct.path) { return direct }
    if let enumerator = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil) {
      for case let item as URL in enumerator where item.lastPathComponent == name {
        return item
      }
    }
    return nil
  }

  static func latestBuild(from data: Data, installed: PhotatoBuildIdentity) throws -> PhotatoBuildIdentity? {
    guard data.count <= 65_536,
      let properties = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
      let current = PhotatoBuildIdentity(information: properties)
    else { throw URLError(.cannotParseResponse) }
    return current.build > installed.build ? current : nil
  }

  /// Extracts a numeric build identifier from a release tag (`+1108`), title (`Build 1107`),
  /// or release notes so same-semver builds (e.g. Build 1100 vs Build 1107) are always detected.
  static func parseBuildNumber(tag: String, title: String, notes: String) -> UInt64? {
    if let plus = tag.lastIndex(of: "+") {
      let digits = tag[tag.index(after: plus)...].prefix { $0.isNumber }
      if let n = UInt64(digits), n > 0 { return n }
    }
    for text in [title, notes] {
      let lower = text.lowercased()
      var searchStart = lower.startIndex
      while let range = lower.range(of: "build", range: searchStart..<lower.endIndex) {
        var cursor = range.upperBound
        while cursor < lower.endIndex && (lower[cursor] == " " || lower[cursor] == "#" || lower[cursor] == ":" || lower[cursor] == "-") {
          cursor = lower.index(after: cursor)
        }
        let digits = lower[cursor...].prefix { $0.isNumber }
        if let n = UInt64(digits), n > 0 { return n }
        searchStart = range.upperBound
      }
    }
    return nil
  }

  /// Compares `(version, buildNumber)` pairs: SemVer takes precedence, with `buildNumber`
  /// breaking ties cleanly when two builds share the same marketing version.
  static func isNewerRelease(
    version: String,
    buildNumber: UInt64?,
    thanVersion installedVersion: String,
    installedBuild: UInt64
  ) -> Bool {
    let cmp = compareSemVer(version, installedVersion)
    if cmp > 0 { return true }
    if cmp < 0 { return false }
    if let buildNumber, installedBuild > 0 {
      return buildNumber > installedBuild
    }
    return false
  }

  static func latestGitHubRelease(
    from jsonData: Data,
    installedVersion: String,
    installedBuild: UInt64 = 0,
    includePrereleases: Bool
  ) throws -> PhotatoGitHubRelease? {
    guard let array = try JSONSerialization.jsonObject(with: jsonData) as? [[String: Any]] else {
      throw URLError(.cannotParseResponse)
    }
    var best: PhotatoGitHubRelease?
    for item in array {
      if (item["draft"] as? Bool) == true { continue }
      let pre = (item["prerelease"] as? Bool) ?? false
      if pre && !includePrereleases { continue }
      guard let tag = item["tag_name"] as? String, !tag.isEmpty,
        let htmlStr = item["html_url"] as? String, let htmlURL = URL(string: htmlStr)
      else { continue }
      let rawVersion = tag.hasPrefix("v") || tag.hasPrefix("V") ? String(tag.dropFirst()) : tag
      let version = rawVersion.split(separator: "+", maxSplits: 1).first.map(String.init) ?? rawVersion
      let title = (item["name"] as? String) ?? tag
      let notes = (item["body"] as? String) ?? ""
      let buildNumber = parseBuildNumber(tag: tag, title: title, notes: notes)
      guard isNewerRelease(
        version: version,
        buildNumber: buildNumber,
        thanVersion: installedVersion,
        installedBuild: installedBuild
      ) else { continue }

      var zipURL: URL?
      var zipName: String?
      if let assets = item["assets"] as? [[String: Any]] {
        for asset in assets {
          guard let name = asset["name"] as? String,
            let dlStr = asset["browser_download_url"] as? String,
            let dlURL = URL(string: dlStr)
          else { continue }
          let lower = name.lowercased()
          if lower.hasSuffix(".zip") && lower.contains("macos") {
            zipURL = dlURL; zipName = name; break
          }
          if zipURL == nil && lower.hasSuffix(".zip") {
            zipURL = dlURL; zipName = name
          }
        }
      }
      let candidate = PhotatoGitHubRelease(
        tagName: tag,
        version: version,
        buildNumber: buildNumber,
        title: title,
        notes: notes,
        prerelease: pre,
        htmlURL: htmlURL,
        zipAssetURL: zipURL,
        zipAssetName: zipName
      )
      if let existing = best {
        if isNewerRelease(
          version: candidate.version,
          buildNumber: candidate.buildNumber,
          thanVersion: existing.version,
          installedBuild: existing.buildNumber ?? 0
        ) { best = candidate }
      } else {
        best = candidate
      }
    }
    return best
  }

  /// SemVer 2.0 comparison supporting prereleases (e.g. 1.0.0-rc4 < 1.0.0-rc5 < 1.0.0 < 1.0.1).
  static func compareSemVer(_ lhs: String, _ rhs: String) -> Int {
    func parse(_ raw: String) -> ([UInt64], String?) {
      let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
      let stripped = (cleaned.hasPrefix("v") || cleaned.hasPrefix("V")) ? String(cleaned.dropFirst()) : cleaned
      let parts = stripped.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
      let nums = parts[0].split(separator: ".").map { UInt64($0) ?? 0 }
      let pre = parts.count == 2 ? String(parts[1]) : nil
      return (nums, pre)
    }
    let (aNums, aPre) = parse(lhs)
    let (bNums, bPre) = parse(rhs)
    let n = max(aNums.count, bNums.count)
    for i in 0..<n {
      let a = i < aNums.count ? aNums[i] : 0
      let b = i < bNums.count ? bNums[i] : 0
      if a != b { return a < b ? -1 : 1 }
    }
    switch (aPre, bPre) {
    case (nil, nil): return 0
    case (nil, .some): return 1   // GA > prerelease
    case (.some, nil): return -1  // prerelease < GA
    case let (.some(a), .some(b)):
      let cmp = a.compare(b, options: [.numeric, .caseInsensitive])
      if cmp == .orderedAscending { return -1 }
      if cmp == .orderedDescending { return 1 }
      return 0
    }
  }
}
