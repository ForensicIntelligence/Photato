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
    let short = (info["CFBundleShortVersionString"] as? String) ?? "1.2.0"
    let build = (info["CFBundleVersion"] as? String) ?? "1111"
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
        versionTitle: "Photato v1.2.0 (Build 1111)",
        subtitle: "Axon Compiled Algorithmic Workflow Steps, Multi-Axon Pipelines & Live Algorithm Previews",
        isCurrent: true,
        bullets: [
          "Axon Compiled Algorithmic Workflow Steps (Window > Workflow Flowchart…): Request visual transformations beyond standard Action steps (e.g. 'Make this look like Van Gogh', 'Make this look like Van Gogh on LSD', or 'Van Gogh and Giger'). Click Create Axon to derive compiled pixel-processing kernel code ONCE using your app AI Settings (or Local AI Compiler), inspect the live Preview and compiled Axon Kernel DSL, and insert it as a standalone workflow element.",
          "Compiled Algorithm Only (Zero Prompts Stored · 0 AI Calls on Run): An Axon object stores ONLY the derived algorithmic kernel code and deterministic bytecode, never your original prompt. Every preview tweak, strength adjustment, and workflow execution runs natively across all CPU cores with zero AI API calls.",
          "Multiple Axon Steps per Workflow: Chain two or more independent compiled Axon nodes inside a single flowchart alongside standard Filters, Adjustments, and live Variables, with full single-undo (⌘Z) execution and live preview on selection.",
          "100% Per-Commit Parity with Russet v1.2.0: Identical Axon Kernel DSL compiler, doubled-angle structure-tensor flow-field impasto & spectral interference VM, live preview studio, and Developer ID signed releases."
        ]
      ),
      WhatsNewSection(
        id: "previous",
        badge: "PREVIOUS BUILD",
        versionTitle: "Photato v1.1.0 (Build 1110)",
        subtitle: "Optional AI Workflow Builder (Real-Time Text + Lazy Voice Mic) & Visual Flowchart",
        isCurrent: false,
        bullets: [
          "Optional AI Workflow Builder (Real-Time Typing + App AI Settings): Type a plain-English workflow description to build connected nodes and live Variables in real time, optionally refine with your configured AI provider, or toggle AI Builder off.",
          "Hands-Free Voice Microphone (Strict Lazy Permissions): Click Voice for live dictation and commands ('run workflow', 'clear workflow', 'export script'). Permissions are never requested until you click Voice.",
          "Visual Workflow Flowchart Builder + Top-3 Smart Path Suggestions + First-Time Animated Walkthrough + 100% parity with Russet v1.1.0."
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
