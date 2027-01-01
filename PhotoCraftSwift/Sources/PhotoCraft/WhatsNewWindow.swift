import AppKit
import SwiftUI

struct WhatsNewSection: Identifiable, Sendable {
  let id: String
  let badge: String
  let versionTitle: String
  let subtitle: String
  let isCurrent: Bool
  let bullets: [String]
}

enum PhotatoWhatsNew {
  static let lastSeenBuildKey = "Photato.WhatsNew.LastSeenBuild"
  static let suppressKey = "Photato.WhatsNew.DontShowAgain"

  static func currentBuildKey(info: [String: Any] = Bundle.main.infoDictionary ?? [:]) -> String {
    let short = (info["CFBundleShortVersionString"] as? String) ?? "1.1.0"
    let build = (info["CFBundleVersion"] as? String) ?? "1110"
    return "\(short)-\(build)"
  }

  /// Shows automatically on a fresh install or whenever the installed build changes,
  /// unless the user explicitly enabled "Don't show this again" (default: false -> show).
  static func shouldShowAutomatically(
    currentBuildKey: String = currentBuildKey(),
    defaults: UserDefaults = .standard
  ) -> Bool {
    if defaults.bool(forKey: suppressKey) { return false }
    return defaults.string(forKey: lastSeenBuildKey) != currentBuildKey
  }

  static func markSeen(
    currentBuildKey: String = currentBuildKey(),
    defaults: UserDefaults = .standard
  ) {
    defaults.set(currentBuildKey, forKey: lastSeenBuildKey)
  }

  static func setSuppressed(_ suppressed: Bool, defaults: UserDefaults = .standard) {
    defaults.set(suppressed, forKey: suppressKey)
  }

  static var sections: [WhatsNewSection] {
    [
      WhatsNewSection(
        id: "current",
        badge: "LATEST BUILD",
        versionTitle: "Photato v1.1.0 (Build 1110)",
        subtitle: "AI Workflow Builder (Real-Time Text + On-Demand Voice Mic), Visual Flowchart & Strategic Suite",
        isCurrent: true,
        bullets: [
          "Optional AI Workflow Builder (Real-Time Typing + App AI Settings): Type a workflow in plain English inside Window > Workflow Flowchart… to construct connected nodes and live Variables in real time, optionally refine with your configured AI provider (OpenRouter / OpenUncensored / Custom), or toggle AI Builder off completely.",
          "Hands-Free Voice Microphone (Strict Lazy Permissions): Click the Voice button to dictate workflows and trigger live voice commands ('run workflow', 'clear workflow', 'export script', 'stop listening'). Microphone and Speech permissions are never requested until you click Voice.",
          "Visual Workflow Flowchart Builder + Top-3 Smart Path Suggestions: Manually build node graphs with draggable cards, Bezier wires, live Variable bindings, toggle-able Top-3 Smart Suggestions, and a First-Time Animated Walkthrough that runs a real variable-driven edit on your canvas.",
          "100% Per-Commit Parity with Russet v1.1.0: Shared .photato-kit cross-app sync, Live Macro .jsx/Python/curl export, Non-Destructive RAW/AI Smart Layers, 32 MP GPU Move Cache, Stylus Tilt/Rotation, Developer ID Signing & Verified Auto-Updater."
        ]
      ),
      WhatsNewSection(
        id: "previous",
        badge: "PREVIOUS BUILD",
        versionTitle: "Photato v1.0.2 (Build 1109)",
        subtitle: "Interactive Workflow Flowchart Builder, Top-3 Smart Path Suggestions & Live Walkthrough",
        isCurrent: false,
        bullets: [
          "Visual Workflow Flowchart Builder (Window > Workflow Flowchart…): Draggable nodes, smooth Bezier wires, live editable Variable nodes, and single-undo canvas execution.",
          "Toggle-able Top-3 Smart Path Suggestions: Selecting any Output or Input port surfaces the 3 most likely next/upstream paths with confidence scores.",
          "First-Time Animated Walkthrough: Prompts on first open to animate a full workflow with Variable contrast_boost = +42 and run it live on your canvas.",
          "Hardened GitHub Releases Auto-Updater: Verified live (SemVer, Build) upgrade path with strict Apple Developer ID signature checks."
        ]
      ),
    ]
  }
}

struct PhotatoWhatsNewView: View {
  let sections: [WhatsNewSection]
  @State private var dontShowAgain: Bool
  let onToggleSuppress: (Bool) -> Void
  let onContinue: () -> Void

  init(
    sections: [WhatsNewSection] = PhotatoWhatsNew.sections,
    initialDontShowAgain: Bool = UserDefaults.standard.bool(forKey: PhotatoWhatsNew.suppressKey),
    onToggleSuppress: @escaping (Bool) -> Void,
    onContinue: @escaping () -> Void
  ) {
    self.sections = sections
    _dontShowAgain = State(initialValue: initialDontShowAgain)
    self.onToggleSuppress = onToggleSuppress
    self.onContinue = onContinue
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        Image(systemName: "sparkles.rectangle.stack.fill")
          .font(.system(size: 28))
          .foregroundStyle(Color.accentColor)
        VStack(alignment: .leading, spacing: 2) {
          Text("What's New in Photato")
            .font(.system(size: 18, weight: .bold))
          Text("Recent release highlights and previous build changes")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
        }
        Spacer()
      }
      .padding(.horizontal, 20)
      .padding(.vertical, 16)

      Divider()

      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          ForEach(sections) { section in
            VStack(alignment: .leading, spacing: 10) {
              HStack(spacing: 8) {
                Text(section.badge)
                  .font(.system(size: 10, weight: .bold))
                  .padding(.horizontal, 8)
                  .padding(.vertical, 3)
                  .background(
                    Capsule().fill(section.isCurrent ? Color.accentColor : Color.secondary.opacity(0.28))
                  )
                  .foregroundStyle(section.isCurrent ? Color.white : Color.primary)
                Text(section.versionTitle)
                  .font(.system(size: 14, weight: .semibold))
                Spacer()
              }
              Text(section.subtitle)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
              VStack(alignment: .leading, spacing: 7) {
                ForEach(section.bullets, id: \.self) { bullet in
                  HStack(alignment: .top, spacing: 8) {
                    Text("•")
                      .font(.system(size: 12, weight: .bold))
                      .foregroundStyle(section.isCurrent ? Color.accentColor : .secondary)
                    Text(bullet)
                      .font(.system(size: 12))
                      .fixedSize(horizontal: false, vertical: true)
                  }
                }
              }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
              RoundedRectangle(cornerRadius: 10)
                .fill(section.isCurrent ? Color.accentColor.opacity(0.08) : Color.primary.opacity(0.04))
            )
            .overlay(
              RoundedRectangle(cornerRadius: 10)
                .strokeBorder(
                  section.isCurrent ? Color.accentColor.opacity(0.35) : Color.primary.opacity(0.10),
                  lineWidth: 1
                )
            )
          }
        }
        .padding(18)
      }

      Divider()

      HStack {
        Toggle("Don't show this again", isOn: $dontShowAgain)
          .toggleStyle(.checkbox)
          .font(.system(size: 12))
          .onChange(of: dontShowAgain) { _, newValue in
            onToggleSuppress(newValue)
          }
        Spacer()
        Button("Continue") {
          onContinue()
        }
        .keyboardShortcut(.defaultAction)
        .buttonStyle(.borderedProminent)
      }
      .padding(.horizontal, 20)
      .padding(.vertical, 12)
    }
    .frame(width: 600, height: 520)
  }
}

@MainActor extension AppDelegate {
  func showWhatsNewIfNeeded() {
    if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return }
    if CommandLine.arguments.contains("--no-whats-new") || CommandLine.arguments.contains("--show-about") {
      return
    }
    let key = PhotatoWhatsNew.currentBuildKey()
    guard PhotatoWhatsNew.shouldShowAutomatically(currentBuildKey: key) else { return }
    PhotatoWhatsNew.markSeen(currentBuildKey: key)
    Task { @MainActor [weak self] in
      // Wait for the 3-second launch splash to clear cleanly before presenting What's New.
      try? await Task.sleep(for: .milliseconds(3200))
      self?.presentWhatsNewWindow()
    }
  }

  func presentWhatsNewWindow() {
    if let existing = whatsNewWindow {
      existing.makeKeyAndOrderFront(nil)
      return
    }
    let key = PhotatoWhatsNew.currentBuildKey()
    PhotatoWhatsNew.markSeen(currentBuildKey: key)
    let win = NSPanel(
      contentRect: NSRect(x: 0, y: 0, width: 600, height: 520),
      styleMask: [.titled, .closable],
      backing: .buffered,
      defer: false
    )
    win.title = "What's New in Photato"
    win.isReleasedWhenClosed = false
    win.center()
    let host = NSHostingController(
      rootView: PhotatoWhatsNewView(
        onToggleSuppress: { PhotatoWhatsNew.setSuppressed($0) },
        onContinue: { [weak win] in win?.close() }
      )
    )
    win.contentViewController = host
    whatsNewWindow = win
    win.makeKeyAndOrderFront(nil)
  }
}
