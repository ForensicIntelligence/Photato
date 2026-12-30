import AppKit
import Observation
import SwiftUI

struct ArtworkPlacementSettings: Equatable, Sendable {
  var resizeImageDuringPlace = true
  var skipTransformWhenPlacing = false
  var alwaysCreateSmartObjectsWhenPlacing = true
}

@MainActor @Observable final class ArtworkPlacementPreferences {
  private static let key = "Photato.ArtworkPlacement.v1"
  private let defaults: UserDefaults?
  private(set) var revision = UUID()
  var settings: ArtworkPlacementSettings {
    didSet {
      guard settings != oldValue else { return }
      defaults?.set([
        "resizeImageDuringPlace": settings.resizeImageDuringPlace,
        "skipTransformWhenPlacing": settings.skipTransformWhenPlacing,
        "alwaysCreateSmartObjectsWhenPlacing": settings.alwaysCreateSmartObjectsWhenPlacing,
      ], forKey: Self.key)
      revision = UUID()
    }
  }

  init(defaults: UserDefaults? = nil) {
    self.defaults = defaults
    let saved = defaults?.dictionary(forKey: Self.key)
    settings = ArtworkPlacementSettings(
      resizeImageDuringPlace: saved?["resizeImageDuringPlace"] as? Bool ?? true,
      skipTransformWhenPlacing: saved?["skipTransformWhenPlacing"] as? Bool ?? false,
      alwaysCreateSmartObjectsWhenPlacing: saved?["alwaysCreateSmartObjectsWhenPlacing"] as? Bool ?? true)
  }
}

struct GeneralPlacementPreferencesView: View {
  @Bindable var preferences: ArtworkPlacementPreferences
  @Bindable var documentWindows: DocumentWindows
  @Bindable var updates: PhotatoUpdates

  var body: some View {
    Form {
      Section("Documents") {
        Toggle("Open Documents as Tabs", isOn: $documentWindows.opensAsTabs)
          .help("Group newly opened documents inside the Photato workspace.")
      }
      .toggleStyle(.checkbox)
      Section("Measurements") {
        Picker("Default units", selection: $documentWindows.dimensionUnit) {
          ForEach(DimensionUnit.absoluteUnits, id: \.self) { unit in
            Text(unit.rawValue).tag(unit)
          }
        }.help("Used by rulers, New Document, Image Size, and Canvas Size.")
      }
      if PhotatoUpdates.usesGitHub {
        Section("Software Updates (GitHub Releases)") {
          Toggle("Automatically check for updates on launch", isOn: $updates.automaticallyChecks)
            .help("Query GitHub Releases in the background when Photato starts.")
          Toggle("Automatically download and install updates", isOn: $updates.automaticallyInstalls)
            .disabled(!updates.automaticallyChecks)
            .help("Download, verify, install, and relaunch automatically when a newer GitHub Release is published.")
          Toggle("Include pre-release (RC) builds", isOn: $updates.includePrereleases)
            .help("Receive release candidate builds in addition to final stable releases.")
          HStack(spacing: 10) {
            Button(updates.checking ? "Checking…" : "Check Now") {
              updates.check(manual: true)
            }
            .disabled(updates.checking || updates.installing)
            if let rel = updates.availableRelease {
              Button(updates.installing ? "Installing…" : "Install \(rel.tagName) & Relaunch") {
                updates.installAvailableUpdate()
              }
              .disabled(updates.installing)
            }
          }
          if let message = updates.message {
            Text(message)
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }
        .toggleStyle(.checkbox)
      }
      Section("Placing Artwork") {
        Toggle("Resize Image During Place", isOn: $preferences.settings.resizeImageDuringPlace)
          .help("Scale oversized artwork down to fit the document when placing it.")
        Toggle("Skip Transform when Placing", isOn: $preferences.settings.skipTransformWhenPlacing)
          .help("Commit the new layer after any PDF or Camera Raw choices.")
        Toggle("Always Create Smart Objects when Placing", isOn: $preferences.settings.alwaysCreateSmartObjectsWhenPlacing)
          .help("Keep embedded artwork editable as a Smart Object. Place Linked and frame artwork keep their Smart Objects.")
      }
      .toggleStyle(.checkbox)
    }
    .formStyle(.grouped)
    .frame(width: 480, height: 470)
  }
}

@MainActor extension AppDelegate {
  @objc func generalPlacementPreferences() {
    if generalPlacementPreferencesWindow == nil {
      let window = PhotatoWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 470),
        styleMask: [.titled, .closable], backing: .buffered, defer: false)
      window.title = "Settings — General"
      window.isReleasedWhenClosed = false
      window.contentViewController = NSHostingController(rootView: GeneralPlacementPreferencesView(
        preferences: controller.artworkPlacementPreferences, documentWindows: controller.documentWindows, updates: updates))
      window.center()
      generalPlacementPreferencesWindow = NSWindowController(window: window)
    }
    generalPlacementPreferencesWindow?.window?.makeKeyAndOrderFront(nil)
  }
}
