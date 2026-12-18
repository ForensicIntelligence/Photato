import AppKit
import PhotoCraftCore
import SwiftUI
import UniformTypeIdentifiers

struct ActionsPanel: View {
  @Bindable var store: EditorStore
  @State private var selected: UUID?
  @State private var stepID: UUID?
  @State private var name = "Action 1"
  @State private var set = "My Actions"
  @State private var message: String?
  var recording: RecordedAction? { store.session.actionRecording?.snapshot }
  var action: RecordedAction? { recording ?? store.actions.file.actions.first { $0.id == selected } }
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text(store.document.name).font(.caption).foregroundStyle(.secondary)
        Spacer()
        Menu {
          Button("Duplicate") { duplicateSelectedAction() }
            .disabled(action == nil || stepID != nil || !store.canDuplicateAction)
            .help("Duplicate the selected saved action. Command and set duplication are not available yet.")
          Divider()
          Toggle("Allow Tool Recording", isOn: Binding(
            get: { store.actions.allowToolRecording },
            set: { enabled in attempt { try store.setAllowToolRecording(enabled) } }
          ))
          .disabled(!store.canConfigureToolRecording)
        } label: { Image(systemName: "line.3.horizontal") }
          .menuStyle(.borderlessButton).fixedSize()
          .accessibilityLabel("Actions panel menu")
      }
      if let error = store.actions.loadError { Text(error).foregroundStyle(.red) }
      if recording == nil {
        Picker("Action", selection: $selected) {
          Text("Choose an action").tag(nil as UUID?)
          ForEach(store.actions.file.actions) { action in Text("\(action.set) / \(action.name)").tag(Optional(action.id)) }
        }
        HStack { TextField("Set", text: $set); TextField("Action name", text: $name) }
        HStack {
          Button("Record", systemImage: "record.circle") { attempt { try store.startRecordingAction(name: name, set: set) } }.disabled(!store.canStartRecordingAction)
          Button("Play", systemImage: "play.fill") { if let action { store.playAction(action) } }.disabled(!store.canPlayAction(action))
          Button("Rename") { attempt { if var action { action.name = name; action.set = set; try store.actions.save(action) } } }.disabled(action == nil)
        }
      } else {
        Label("Recording: \(recording!.name)", systemImage: "record.circle.fill").foregroundStyle(.red)
        if store.session.actionRecording?.allowsTools == false {
          Text("Tool recording is off. Menu and dialog steps can still be recorded.")
            .font(.caption).foregroundStyle(.secondary)
        }
        HStack {
          Button("Stop", systemImage: "stop.fill") { attempt { selected = try store.stopRecordingAction().id } }.disabled(!store.canStopRecordingAction)
          Button("Discard Recording") { attempt { _ = try store.stopRecordingAction(save: false) } }.disabled(!store.canStopRecordingAction)
        }
      }
      List(selection: $stepID) {
        ForEach(action?.steps ?? []) { step in
          HStack(alignment: .top) {
            Toggle("Enabled", isOn: Binding(get: { step.enabled }, set: { enabled in editStep(step.id) { $0.enabled = enabled } })).labelsHidden().disabled(recording != nil)
            VStack(alignment: .leading) {
              Text(step.name)
              if let reason = step.operation.unsupportedReason { Text(reason).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
            }
          }.tag(step.id)
        }
      }.frame(minHeight: 160)
      HStack {
        Button("↑") { moveStep(-1) }.help("Move step up")
        Button("↓") { moveStep(1) }.help("Move step down")
        Button("Delete Step") { attempt { if var action, let stepID { action.steps.removeAll { $0.id == stepID }; try store.actions.save(action) } } }
      }.disabled(recording != nil || stepID == nil)
      HStack {
        Button("Load…") { importActions() }
        Button("Play .atn…") { playAdobeATN() }
        Button("Save…") { exportAction() }.disabled(action == nil)
        Spacer()
        Button("Delete Action", role: .destructive) { attempt { if let selected { try store.actions.remove(selected); self.selected = nil } } }.disabled(selected == nil)
      }.disabled(recording != nil)
      if store.geometryBusy {
        HStack { ProgressView().controlSize(.small); Text(store.status); Button("Cancel") { store.geometryTask?.cancel() } }
      }
      if let message { Text(message).font(.caption).foregroundStyle(.red) }
      Text("Pixel coordinates and dimensions are absolute. Layer references follow the active layer or a recorded layer name.").font(.caption).foregroundStyle(.secondary)
    }.padding(12).frame(minWidth: 340, minHeight: 380)
    .onChange(of: selected) { _, _ in stepID = nil; if let action { name = action.name; set = action.set } }
  }
  func attempt(_ operation: () throws -> Void) { do { try operation(); message = nil } catch { message = error.localizedDescription } }
  func duplicateSelectedAction() {
    guard recording == nil, stepID == nil, let selected else { return }
    attempt { self.selected = try store.duplicateAction(selected).id }
  }
  func editStep(_ id: UUID, _ edit: (inout RecordedActionStep) -> Void) { attempt { if var action, let index = action.steps.firstIndex(where: { $0.id == id }) { edit(&action.steps[index]); try store.actions.save(action) } } }
  func moveStep(_ delta: Int) { attempt { if var action, let index = action.steps.firstIndex(where: { $0.id == stepID }), action.steps.indices.contains(index + delta) { action.steps.swapAt(index, index + delta); try store.actions.save(action) } } }
  func importActions() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [
      UTType(filenameExtension: "photatoactions") ?? .json,
      UTType(filenameExtension: "atn") ?? .data
    ]
    panel.allowsMultipleSelection = false
    panel.begin { result in
      guard result == .OK, let url = panel.url else { return }
      if url.pathExtension.lowercased() == "atn" {
        runAdobeATN(url: url)
      } else {
        attempt { try store.actions.importFile(ActionLibrary.read(url)) }
      }
    }
  }
  func playAdobeATN() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [UTType(filenameExtension: "atn") ?? .data]
    panel.allowsMultipleSelection = false
    panel.begin { result in
      if result == .OK, let url = panel.url { runAdobeATN(url: url) }
    }
  }
  func runAdobeATN(url: URL) {
    attempt {
      let data = try Data(contentsOf: url)
      let atnSet = try AdobeATNSet.parse(data)
      guard let firstAction = atnSet.actions.first else {
        throw CraftError.invalid("The .atn file contains no actions.")
      }
      let original = store.document
      var updated = original
      let report = AdobeATNPlayer.play(firstAction, on: &updated)
      let prepared = try PreparedEdit(restoring: updated, over: original)
      try store.executeCompositePreparedEdit(prepared, allowAuxiliary: false)
      store.selectedLayerIDs = Set(store.document.activeLayerID.map { [$0] } ?? [])
      store.status = "Played Adobe .atn '\(report.actionName)' (\(report.executedSteps)/\(report.totalSteps) steps)"
      if !report.warnings.isEmpty {
        message = "\(report.warnings.count) step warning(s): \(report.warnings[0])"
      }
    }
  }
  func exportAction() {
    guard let action else { return }
    let panel = NSSavePanel(); panel.nameFieldStringValue = action.name + ".photatoactions"
    panel.allowedContentTypes = [UTType(filenameExtension: "photatoactions") ?? .json]
    panel.begin { result in if result == .OK, let url = panel.url { attempt { try store.actions.exportFile(action.id).write(to: url, options: .atomic) } } }
  }
}

struct ActionsPanelRoot: View {
  @Bindable var documents: DocumentWindows
  var body: some View {
    if let document = documents.activeDocument { ActionsPanel(store: document.store).id(ObjectIdentifier(document.store)) }
    else { Text("Open an image to record or play actions.").padding(30) }
  }
}
@MainActor extension AppDelegate {
  @objc func showActions() {
    if actionsWindow == nil {
      let panel = FloatingPanelWindow(contentRect: NSRect(x: 150, y: 150, width: 400, height: 500), styleMask: [.titled, .closable, .resizable, .utilityWindow], backing: .buffered, defer: false)
      panel.title = "Actions"; panel.isReleasedWhenClosed = false; panel.isFloatingPanel = true
      panel.hidesOnDeactivate = true; panel.documents = controller.documentWindows
      panel.contentView = NSHostingView(rootView: ActionsPanelRoot(documents: controller.documentWindows))
      panel.appearance = NSAppearance(named: .darkAqua); panel.tabbingMode = .disallowed
      actionsWindow = NSWindowController(window: panel)
    }
    actionsWindow?.showWindow(nil)
  }
}
