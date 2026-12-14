import PhotoCraftCore
import SwiftUI

@MainActor
struct ArbitraryRotationSheet: View {
  @Bindable var store: EditorStore
  @State private var source: CraftDocument?
  @State private var angle = "0"
  @State private var clockwise = true
  @State private var error: String?
  @FocusState private var angleFocused: Bool

  private var request: ArbitraryCanvasRotation? {
    guard let value = Double(angle.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
    return ArbitraryCanvasRotation(degrees: clockwise ? value : -value, background: store.backgroundColor)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Rotate Canvas").font(.headline)
      LabeledContent("Angle") {
        HStack(spacing: 6) {
          TextField("Angle in degrees", text: $angle)
            .labelsHidden().textFieldStyle(.roundedBorder).focused($angleFocused)
            .frame(width: 90)
          Text("°").accessibilityHidden(true)
        }
      }
      Picker("Direction", selection: $clockwise) {
        Text("Clockwise").tag(true)
        Text("Counterclockwise").tag(false)
      }
      if let source, let frame = try? request?.plan(width: source.width, height: source.height) {
        LabeledContent("Canvas after rotation", value: "\(frame.width) × \(frame.height) pixels")
          .foregroundStyle(.secondary)
      }
      if let error { Text(error).foregroundStyle(.secondary).textSelection(.enabled) }
      HStack {
        Spacer()
        Button("Cancel") { store.geometrySheet = nil }.keyboardShortcut(.cancelAction)
        Button("OK", action: apply).keyboardShortcut(.defaultAction)
      }
    }
    .padding(20)
    .frame(minWidth: 340)
    .onAppear { source = store.document; angleFocused = true }
  }

  private func apply() {
    do {
      guard let source, store.document == source else {
        throw CraftError.invalid("The document changed. Reopen Rotate Canvas.")
      }
      guard let request else { throw CraftError.invalid("Enter an angle in degrees.") }
      _ = try request.plan(width: source.width, height: source.height)
      store.preserveCurrentZoom()
      store.geometrySheet = nil
      store.performGeometry(label: "Image Rotation", allowAuxiliary: true,
        prepare: { _ in .rotateCanvasAngle(request) })
    } catch {
      self.error = error.localizedDescription
      angleFocused = true
    }
  }
}
