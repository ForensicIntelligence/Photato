import AppKit
import Foundation
import Metal
import SwiftUI

/// Local source-repository metadata for the free and open-source release.
struct ProjectLinks: Decodable, Equatable {
  var repositoryURL: URL?
  static let upstreamURL = URL(string: "https://github.com/storytold/photocraft")!

  init(repositoryURL: String? = nil) throws {
    self.repositoryURL = try Self.webURL(repositoryURL)
  }
  init(from decoder: Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    try self.init(
      repositoryURL: values.decodeIfPresent(String.self, forKey: .repositoryURL))
  }
  private enum CodingKeys: String, CodingKey { case repositoryURL }
  private static func webURL(_ value: String?) throws -> URL? {
    guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      return nil
    }
    guard let url = URL(string: value), url.scheme?.lowercased() == "https",
      let host = url.host, !host.isEmpty, url.user == nil, url.password == nil
    else {
      throw CocoaError(.fileReadCorruptFile)
    }
    return url
  }
  static func bundled(in bundle: Bundle = .main) -> Self {
    guard let file = bundle.url(forResource: "ProjectLinks", withExtension: "json"),
      let data = try? Data(contentsOf: file),
      let links = try? JSONDecoder().decode(Self.self, from: data)
    else {
      return try! Self()
    }
    return links
  }
}

// MARK: - Splash & About Shared Assets & Window Chrome

enum PhotatoSplashAssets {
  static let artworkWidth: CGFloat = 672
  static let artworkHeight: CGFloat = 378
  static let cardWidth: CGFloat = 712

  static func loadSplashArtwork() -> NSImage? {
    loadNamedArtwork("PhotatoSplashArtwork")
  }

  static func loadTourArtwork() -> NSImage? {
    loadNamedArtwork("PhotatoTourArtwork") ?? loadSplashArtwork()
  }

  private static func loadNamedArtwork(_ baseName: String) -> NSImage? {
    for ext in ["jpg", "png"] {
      if let url = Bundle.main.url(forResource: baseName, withExtension: ext),
        let img = NSImage(contentsOf: url)
      {
        return img
      }
    }
    // Development fallback when running directly via `swift run` without an .app bundle.
    let sourceURL = URL(fileURLWithPath: #filePath)
    let packageRoot = sourceURL
      .deletingLastPathComponent()  // PhotoCraft
      .deletingLastPathComponent()  // Sources
      .deletingLastPathComponent()  // PhotoCraftSwift
    for ext in ["jpg", "png"] {
      let devAsset = packageRoot.appendingPathComponent("Assets/\(baseName).\(ext)")
      if let img = NSImage(contentsOf: devAsset) {
        return img
      }
    }
    return nil
  }

  static func releaseDisplayString(installed: PhotatoBuildIdentity?) -> String {
    if let installed {
      return installed.displayName
    }
    let info = Bundle.main.infoDictionary ?? [:]
    let short = (info["CFBundleShortVersionString"] as? String) ?? "1.0.0-rc4"
    let build = (info["CFBundleVersion"] as? String) ?? "1106"
    return "Version \(short) (Build \(build))"
  }

  static func compactHardwareLabel() -> String {
    if let gpu = MTLCreateSystemDefaultDevice()?.name {
      return gpu
    }
    #if arch(arm64)
      return "Apple Silicon · Metal"
    #else
      return "Intel x86_64 · Metal"
    #endif
  }

  static func hardwareSummary() -> String {
    #if arch(arm64)
      let arch = "Apple Silicon"
    #else
      let arch = "Intel x86_64"
    #endif
    let gpu = MTLCreateSystemDefaultDevice()?.name ?? "Metal GPU"
    return "\(arch) · \(gpu)"
  }
}

/// Borderless floating Photoshop-style Spectrum card window supporting drag-to-move, Esc dismissal, and sheets.
@MainActor final class PhotatoSplashCardWindow: PhotatoWindow {
  var onDismiss: (() -> Void)?
  var dismissOnResignKey: Bool = false
  var isSplash: Bool = false
  private var pendingDragDownEvent: NSEvent?

  init(contentViewController: NSViewController, level: NSWindow.Level = .floating) {
    super.init(
      contentRect: .zero,
      styleMask: [.borderless],
      backing: .buffered,
      defer: false
    )
    self.contentViewController = contentViewController
    self.isOpaque = false
    self.backgroundColor = .clear
    self.hasShadow = true
    self.isMovable = true
    self.isMovableByWindowBackground = true
    self.isReleasedWhenClosed = false
    self.level = level
    self.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
  }

  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }

  override func resignKey() {
    super.resignKey()
    if dismissOnResignKey && attachedSheet == nil && isVisible {
      onDismiss?()
    }
  }

  override func sendEvent(_ event: NSEvent) {
    if isSplash {
      switch event.type {
      case .leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown, .pressure, .directTouch:
        onDismiss?()
        return
      default:
        break
      }
    }
    if attachedSheet == nil {
      switch event.type {
      case .leftMouseDown:
        pendingDragDownEvent = event
      case .leftMouseDragged:
        if let down = pendingDragDownEvent {
          let dx = event.locationInWindow.x - down.locationInWindow.x
          let dy = event.locationInWindow.y - down.locationInWindow.y
          if hypot(dx, dy) >= 3.0 {
            pendingDragDownEvent = nil
            performDrag(with: down)
            return
          }
        }
      case .leftMouseUp:
        pendingDragDownEvent = nil
      default:
        break
      }
    } else {
      pendingDragDownEvent = nil
    }
    super.sendEvent(event)
  }

  override func cancelOperation(_ sender: Any?) {
    onDismiss?()
  }

  override func keyDown(with event: NSEvent) {
    if isSplash || event.keyCode == 53 {  // Any key on splash; Escape on About
      onDismiss?()
      return
    }
    super.keyDown(with: event)
  }
}

/// Drives smooth Adobe-style startup progress stages on the launch splash screen.
@MainActor @Observable final class PhotatoSplashModel {
  var statusMessage: String = "Initializing Metal GPU shaders…"
  var progress: Double = 0.14
  let releaseLabel: String
  let hardwareLabel: String

  init(installed: PhotatoBuildIdentity?) {
    self.releaseLabel = PhotatoSplashAssets.releaseDisplayString(installed: installed)
    self.hardwareLabel = PhotatoSplashAssets.hardwareSummary()
  }

  func advance(to progress: Double, message: String) {
    self.progress = min(max(progress, 0), 1)
    self.statusMessage = message
  }
}

// MARK: - Shared Photoshop-2026-Style Spectrum Components

private struct PhotatoMonogramTile: View {
  var size: CGFloat = 30
  var body: some View {
    ZStack {
      RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
        .fill(
          LinearGradient(
            colors: [Color(red: 0.00, green: 0.13, blue: 0.24), Color(red: 0.00, green: 0.09, blue: 0.18)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          )
        )
      RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
        .strokeBorder(Color(red: 0.19, green: 0.66, blue: 1.00).opacity(0.45), lineWidth: 1)
      Text("Pt")
        .font(.system(size: size * 0.52, weight: .bold, design: .rounded))
        .foregroundStyle(Color(red: 0.19, green: 0.66, blue: 1.00))
        .offset(y: -0.5)
    }
    .frame(width: size, height: size)
  }
}

private struct PhotatoSpectrumHeader: View {
  let releaseLabel: String
  let onClose: (() -> Void)?

  var body: some View {
    HStack(alignment: .center, spacing: 10) {
      PhotatoMonogramTile(size: 30)
      HStack(alignment: .firstTextBaseline, spacing: 7) {
        Text("Photato")
          .font(.system(size: 18, weight: .semibold, design: .default))
          .tracking(-0.2)
          .foregroundStyle(Color(red: 0.11, green: 0.11, blue: 0.12))
        Text("2026")
          .font(.system(size: 13, weight: .regular))
          .foregroundStyle(Color(red: 0.42, green: 0.42, blue: 0.45))
      }
      Spacer()
      Text(releaseLabel)
        .font(.system(size: 11, weight: .regular))
        .monospacedDigit()
        .foregroundStyle(Color(red: 0.42, green: 0.42, blue: 0.45))
      if let onClose {
        Button(action: onClose) {
          Image(systemName: "xmark")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Color(red: 0.38, green: 0.38, blue: 0.42))
            .frame(width: 22, height: 22)
            .background(Color.black.opacity(0.06), in: Circle())
        }
        .buttonStyle(.plain)
        .help("Close About Photato (Esc)")
        .accessibilityLabel("Close About Photato")
      }
    }
  }
}

private struct PhotatoFramedArtwork: View {
  let artwork: NSImage?
  let clickableToDismiss: Bool
  let onArtworkTap: (() -> Void)?

  var body: some View {
    ZStack {
      if let artwork {
        Image(nsImage: artwork)
          .resizable()
          .interpolation(.high)
          .scaledToFill()
          .frame(width: PhotatoSplashAssets.artworkWidth, height: PhotatoSplashAssets.artworkHeight)
          .clipped()
      } else {
        LinearGradient(
          colors: [
            Color(red: 0.03, green: 0.08, blue: 0.18),
            Color(red: 0.06, green: 0.16, blue: 0.34),
            Color(red: 0.13, green: 0.25, blue: 0.50),
          ],
          startPoint: .topLeading,
          endPoint: .bottomTrailing
        )
        .overlay {
          Image(nsImage: NSApp.applicationIconImage)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: 190, height: 190)
        }
      }

      // Subtle bottom scrim for Adobe-style artist credit legibility
      VStack {
        HStack {
          Spacer()
          Text("FI")
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .tracking(0.8)
            .foregroundStyle(Color.white.opacity(0.74))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(
              RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.75)
            )
            .padding(11)
        }
        Spacer()
        HStack {
          Text("Artwork: “Photato Man — Chromatic Atelier” · Forensic Intelligence")
            .font(.system(size: 9.5, weight: .medium))
            .foregroundStyle(Color.white.opacity(0.82))
            .shadow(color: .black.opacity(0.55), radius: 2, y: 1)
          Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
          LinearGradient(
            colors: [.clear, Color.black.opacity(0.46)],
            startPoint: .top,
            endPoint: .bottom
          )
        )
      }
    }
    .frame(width: PhotatoSplashAssets.artworkWidth, height: PhotatoSplashAssets.artworkHeight)
    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 6, style: .continuous)
        .strokeBorder(Color.black.opacity(0.10), lineWidth: 0.75)
    )
    .contentShape(Rectangle())
    .simultaneousGesture(
      TapGesture().onEnded {
        if clickableToDismiss {
          onArtworkTap?()
        }
      },
      including: clickableToDismiss ? .all : .none
    )
    .help(clickableToDismiss ? "Click artwork or press Esc to close" : "Click to close · Drag to move · Esc to close")
  }
}

/// Adobe Photoshop-style smooth scrolling credits block (pauses automatically on hover).
private struct PhotatoScrollingCredits: View {
  private let lines: [(role: String, names: String)] = [
    ("Created & Engineered By", "John Czlonka · FI Forensic Intelligence, Ltd."),
    ("Metal GPU & PS 27.2.0 Oracle Engine", "Forensic Intelligence Engineering"),
    ("Upstream Foundation", "ArtCraft Team & PhotoCraft Contributors (storytold/photocraft)"),
    ("Special Thanks", "plugsnpixels · Open-Source Community · Testers & Artists"),
    ("Core Technologies", "Swift 6 · AppKit · SwiftUI · Metal · CoreML · GuernikaKit"),
    ("Cloud AI & Local APIs", "Photato /v1 · Adobe-Compatible /v2 · OpenRouter · OpenUncensored"),
    ("Cross-Platform Sister Project", "Russet — Photato on Rust (Metal · Vulkan · DirectX 12 · CUDA/ROCm/Level Zero)"),
    ("Licensing", "Free & Open Source · Dual-Licensed MIT OR Apache-2.0"),
  ]

  @State private var scrollOffset: CGFloat = 0
  @State private var isHovering = false
  @State private var singlePassHeight: CGFloat = 176

  private let viewportHeight: CGFloat = 46

  var body: some View {
    ZStack(alignment: .topLeading) {
      VStack(alignment: .leading, spacing: 5) {
        creditBlock
        creditBlock
      }
      .offset(y: -scrollOffset)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .frame(height: viewportHeight, alignment: .top)
    .clipped()
    .mask(
      LinearGradient(
        stops: [
          .init(color: .clear, location: 0.0),
          .init(color: .black, location: 0.16),
          .init(color: .black, location: 0.84),
          .init(color: .clear, location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
      )
    )
    .onHover { hovering in
      isHovering = hovering
    }
    .task {
      while !Task.isCancelled {
        do {
          try await Task.sleep(for: .milliseconds(33))
        } catch {
          return
        }
        guard !Task.isCancelled else { return }
        if !isHovering, NSApp.isActive, singlePassHeight > 0 {
          scrollOffset += 0.42
          if scrollOffset >= singlePassHeight {
            scrollOffset -= singlePassHeight
          }
        }
      }
    }
  }

  private var creditBlock: some View {
    VStack(alignment: .leading, spacing: 5) {
      ForEach(Array(lines.enumerated()), id: \.offset) { _, entry in
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          Text(entry.role + ":")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Color(red: 0.24, green: 0.24, blue: 0.27))
          Text(entry.names)
            .font(.system(size: 10, weight: .regular))
            .foregroundStyle(Color(red: 0.42, green: 0.42, blue: 0.46))
            .lineLimit(1)
            .truncationMode(.tail)
        }
      }
    }
    .padding(.bottom, 10)
    .background(
      GeometryReader { geo in
        Color.clear.onAppear {
          if geo.size.height > 20 {
            singlePassHeight = geo.size.height
          }
        }
      }
    )
  }
}

// MARK: - Launch Splash Screen View

struct PhotatoSplashView: View {
  @Bindable var model: PhotatoSplashModel
  let onDismiss: () -> Void

  private let artwork = PhotatoSplashAssets.loadSplashArtwork()

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      PhotatoSpectrumHeader(releaseLabel: model.releaseLabel, onClose: nil)
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 12)

      PhotatoFramedArtwork(artwork: artwork, clickableToDismiss: true, onArtworkTap: onDismiss)
        .padding(.horizontal, 20)

      VStack(alignment: .leading, spacing: 7) {
        HStack(alignment: .firstTextBaseline) {
          Text(model.statusMessage)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Color(red: 0.16, green: 0.16, blue: 0.18))
            .lineLimit(1)
          Spacer()
          Text(model.hardwareLabel)
            .font(.system(size: 10, weight: .regular))
            .foregroundStyle(Color(red: 0.45, green: 0.45, blue: 0.49))
        }

        // Crisp Adobe-style thin progress indicator
        GeometryReader { geo in
          ZStack(alignment: .leading) {
            Capsule(style: .continuous)
              .fill(Color.black.opacity(0.09))
            Capsule(style: .continuous)
              .fill(Color(red: 0.19, green: 0.66, blue: 1.00))
              .frame(width: max(12, geo.size.width * model.progress))
              .animation(.easeOut(duration: 0.22), value: model.progress)
          }
        }
        .frame(height: 2.5)

        Text(
          "© 2025–2026 FI Forensic Intelligence, Ltd. · MIT OR Apache-2.0 · Independent macOS app; not affiliated with Adobe."
        )
        .font(.system(size: 9.5, weight: .regular))
        .foregroundStyle(Color(red: 0.47, green: 0.47, blue: 0.50))
        .lineLimit(1)
      }
      .padding(.horizontal, 20)
      .padding(.top, 12)
      .padding(.bottom, 15)
    }
    .frame(width: PhotatoSplashAssets.cardWidth)
    .background(Color.white)
    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .strokeBorder(Color.black.opacity(0.10), lineWidth: 0.75)
    )
    .contentShape(Rectangle())
    .onTapGesture {
      onDismiss()
    }
    .environment(\.colorScheme, .light)
  }
}

// MARK: - About Photato View (Photoshop-2026 Spectrum Card + Scrolling Credits)

struct ProjectInfoView: View {
  let links: ProjectLinks
  @Bindable var updates: PhotatoUpdates
  var onDismiss: (() -> Void)? = nil

  private let artwork = PhotatoSplashAssets.loadSplashArtwork()
  private let compactHardware = PhotatoSplashAssets.compactHardwareLabel()
  @State private var showLicenses = false

  private var releaseLabel: String {
    PhotatoSplashAssets.releaseDisplayString(installed: updates.installed)
  }

  private var compactVersionLabel: String {
    releaseLabel.replacingOccurrences(of: "Version ", with: "v")
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      PhotatoSpectrumHeader(releaseLabel: releaseLabel, onClose: onDismiss)
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 12)

      PhotatoFramedArtwork(artwork: artwork, clickableToDismiss: false, onArtworkTap: nil)
        .padding(.horizontal, 20)

      VStack(alignment: .leading, spacing: 10) {
        HStack(alignment: .center, spacing: 8) {
          VStack(alignment: .leading, spacing: 2) {
            Text("Photato \(compactVersionLabel) · \(compactHardware)")
              .font(.system(size: 11, weight: .semibold))
              .foregroundStyle(Color(red: 0.14, green: 0.14, blue: 0.16))
              .lineLimit(1)
            Text("Native Swift + Metal · 410/415 PS 27.2.0 oracle parity")
              .font(.system(size: 10, weight: .regular))
              .foregroundStyle(Color(red: 0.44, green: 0.44, blue: 0.48))
              .lineLimit(1)
          }
          Spacer(minLength: 8)
          HStack(spacing: 6) {
            if let url = links.repositoryURL {
              aboutPillLink("GitHub", destination: url)
            }
            aboutPillButton("Licenses & Credits") { showLicenses = true }
            aboutPillButton(updates.checking ? "Checking…" : "Check for Updates…") {
              updates.check(manual: true)
            }
            .disabled(updates.checking)
          }
        }

        if updates.checking || updates.message != nil || updates.available != nil {
          HStack(spacing: 8) {
            if updates.checking {
              ProgressView().controlSize(.mini)
            }
            if let message = updates.message {
              Text(message)
                .font(.system(size: 10.5))
                .foregroundStyle(Color(red: 0.30, green: 0.30, blue: 0.34))
            }
            if let rel = updates.availableRelease {
              aboutPillButton(updates.installing ? "Installing…" : "Install \(rel.tagName) & Relaunch") {
                updates.installAvailableUpdate()
              }
              .disabled(updates.installing)
              Link("Release Notes", destination: rel.htmlURL)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Color(red: 0.08, green: 0.45, blue: 0.88))
            } else if updates.available != nil {
              Link("Download Universal Build", destination: PhotatoUpdates.downloadURL)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Color(red: 0.08, green: 0.45, blue: 0.88))
            }
            Spacer()
          }
        }

        Rectangle()
          .fill(Color.black.opacity(0.08))
          .frame(height: 0.75)

        PhotatoScrollingCredits()

        HStack(alignment: .firstTextBaseline) {
          Text(
            "© 2025–2026 FI Forensic Intelligence, Ltd. · MIT OR Apache-2.0 · Independent macOS app; not affiliated with Adobe."
          )
          .font(.system(size: 9.5))
          .foregroundStyle(Color(red: 0.47, green: 0.47, blue: 0.50))
          .lineLimit(1)
          Spacer(minLength: 8)
          Text("Esc to close")
            .font(.system(size: 9.5, weight: .medium))
            .foregroundStyle(Color(red: 0.55, green: 0.55, blue: 0.59))
        }
      }
      .padding(.horizontal, 20)
      .padding(.top, 12)
      .padding(.bottom, 15)
    }
    .frame(width: PhotatoSplashAssets.cardWidth)
    .background(Color.white)
    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .strokeBorder(Color.black.opacity(0.10), lineWidth: 0.75)
    )
    .contentShape(Rectangle())
    .onTapGesture {
      onDismiss?()
    }
    .environment(\.colorScheme, .light)
    .sheet(isPresented: $showLicenses) {
      VStack(alignment: .leading, spacing: 12) {
        HStack {
          Text("Licenses & Credits").font(.title2.weight(.semibold))
          Spacer()
          Link("Upstream PhotoCraft", destination: ProjectLinks.upstreamURL)
            .font(.callout)
        }
        ScrollView {
          Text(licenseText)
            .font(.system(size: 11, design: .monospaced))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        HStack {
          Spacer()
          Button("Done") { showLicenses = false }
            .keyboardShortcut(.defaultAction)
        }
      }
      .padding(20)
      .frame(width: 620, height: 490)
    }
  }

  private func aboutPillButton(_ title: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .font(.system(size: 10.5, weight: .medium))
        .foregroundStyle(Color(red: 0.16, green: 0.16, blue: 0.18))
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Color.black.opacity(0.05), in: Capsule(style: .continuous))
        .overlay(
          Capsule(style: .continuous)
            .strokeBorder(Color.black.opacity(0.14), lineWidth: 0.75)
        )
    }
    .buttonStyle(.plain)
  }

  private func aboutPillLink(_ title: String, destination: URL) -> some View {
    Link(destination: destination) {
      Text(title)
        .font(.system(size: 10.5, weight: .medium))
        .foregroundStyle(Color(red: 0.08, green: 0.45, blue: 0.88))
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Color(red: 0.19, green: 0.66, blue: 1.00).opacity(0.10), in: Capsule(style: .continuous))
        .overlay(
          Capsule(style: .continuous)
            .strokeBorder(Color(red: 0.19, green: 0.66, blue: 1.00).opacity(0.32), lineWidth: 0.75)
        )
    }
  }

  private var licenseText: String {
    let text = ["ATTRIBUTION.md", "NOTICE", "LICENSE-MIT", "LICENSE-APACHE", "LICENSE-psd-tools"]
      .compactMap { name in
        guard let url = Bundle.main.resourceURL?.appendingPathComponent(name),
          let text = try? String(contentsOf: url, encoding: .utf8)
        else { return nil }
        return name + "\n\n" + text
      }.joined(separator: "\n\n────────────────────────────────\n\n")
    return text.isEmpty
      ? "License texts are included in packaged builds and in the repository’s LICENSE-MIT, LICENSE-APACHE, NOTICE and ATTRIBUTION.md files."
      : text
  }
}
