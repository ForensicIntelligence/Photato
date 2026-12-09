import SwiftUI

@MainActor extension EditorStore {
  var historyStateLabels: [String] {
    ["Earliest available state"] + session.undoStack.map(\.label)
      + session.redoStack.reversed().map(\.label)
  }

  var canNavigateHistory: Bool {
    !geometryBusy && !hasToneDraft && transformDraft == nil
  }

  @discardableResult func selectHistoryState(_ index: Int) -> Task<Void, Never> {
    let lifecycle = layerPanelGeneration
    let generation = sessionGeneration
    return Task { [weak self] in
      guard let self, layerPanelGeneration == lifecycle, sessionGeneration == generation,
        canNavigateHistory, historyStateLabels.indices.contains(index)
      else { return }
      let current = session.undoStack.count
      // Each transition is atomic. Cancellation retains any already completed transitions.
      if index < current {
        for _ in index..<current { if !(await undo()) { break } }
      } else if index > current {
        for _ in current..<index { if !(await redo()) { break } }
      }
    }
  }
}

struct HistoryPanel: View {
  @Bindable var store: EditorStore

  var body: some View {
    VStack(spacing: 0) {
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 1) {
            ForEach(Array(store.historyStateLabels.enumerated()), id: \.offset) { index, label in
              HStack(spacing: 4) {
                Button {
                  store.historyBrushSourceIndex = index
                  store.status = "History Brush source: \(label)"
                } label: {
                  Image(systemName: store.historyBrushSourceIndex == index ? "paintbrush.pointed.fill" : "circle")
                    .font(.system(size: 10))
                    .foregroundStyle(store.historyBrushSourceIndex == index ? Color.accentColor : Color.secondary.opacity(0.4))
                    .frame(width: 20, height: 24)
                }
                .buttonStyle(.plain)
                .help("Set as History Brush source")
                Button {
                  store.selectHistoryState(index)
                } label: {
                  HStack(spacing: 8) {
                    Image(systemName: index == 0 ? "doc" : "clock.arrow.circlepath")
                    Text(label).lineLimit(1)
                    Spacer(minLength: 0)
                  }.padding(.trailing, 10).frame(height: 28)
                    .contentShape(Rectangle())
                    .foregroundStyle(index > store.session.undoStack.count ? .secondary : .primary)
                }.buttonStyle(.plain).disabled(!store.canNavigateHistory)
                  .accessibilityLabel(label)
                  .accessibilityValue(index == store.session.undoStack.count ? "Current state" : "")
              }
              .padding(.leading, 4)
              .background(index == store.session.undoStack.count ? StudioTheme.selected : .clear)
              .id(index)
            }
          }
        }.onChange(of: store.session.undoStack.count) { _, index in proxy.scrollTo(index) }
      }
      HStack {
        Button("Undo") { store.requestHistory(redo: false) }
          .disabled(!store.canNavigateHistory || store.session.undoStack.isEmpty)
        Button("Redo") { store.requestHistory(redo: true) }
          .disabled(!store.canNavigateHistory || store.session.redoStack.isEmpty)
        Spacer()
      }.buttonStyle(.borderless).padding(8)
    }.background(StudioTheme.panel)
  }
}
