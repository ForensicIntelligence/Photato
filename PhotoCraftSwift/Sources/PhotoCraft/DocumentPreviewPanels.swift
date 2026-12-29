import AppKit
import SwiftUI

/// Preview controls live in a movable child panel so the document stays visible.
struct DocumentPreviewPanels: NSViewRepresentable {
  let store: EditorStore
  let kind: Kind?

  func makeNSView(context: Context) -> NSView { NSView() }
  func makeCoordinator() -> Coordinator { Coordinator() }

  func updateNSView(_ view: NSView, context: Context) {
    let coordinator = context.coordinator
    coordinator.update(kind, store: store, anchor: view)
  }

  static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
    coordinator.close()
  }

  enum Kind: Equatable {
    enum Adjustment: String {
      case levels = "Levels"
      case curves = "Curves"
      case gradientMap = "Gradient Map"
      case tonalSteps = "Tonal Steps"
      case colorLookup = "Color Lookup"
      case classic = "Adjustments"
      case colorBalance = "Color Balance"
      case hueSaturation = "Hue/Saturation"
      case proof = "Customize Proof Condition"
      case shape = "Live Shape Properties"
    }

    case style(UUID), filter(UUID), adjustment(Adjustment, UUID)

    @MainActor static func current(in store: EditorStore) -> Self? {
      if let draft = store.layerStyleDraft { return .style(draft.sessionID) }
      if let draft = store.filterDraft { return .filter(draft.id) }
      if let draft = store.levelsDraft { return .adjustment(.levels, draft.id) }
      if let draft = store.curvesDraft { return .adjustment(.curves, draft.id) }
      if let draft = store.gradientMapDraft { return .adjustment(.gradientMap, draft.sessionID) }
      if let draft = store.tonalStepsDraft { return .adjustment(.tonalSteps, draft.id) }
      if let draft = store.colorLookupDraft { return .adjustment(.colorLookup, draft.id) }
      if let draft = store.classicAdjustmentDraft { return .adjustment(.classic, draft.id) }
      if let draft = store.colorBalanceDraft { return .adjustment(.colorBalance, draft.id) }
      if let draft = store.hueSaturationDraft { return .adjustment(.hueSaturation, draft.id) }
      if let draft = store.proofWorkspace { return .adjustment(.proof, draft.id) }
      if let draft = store.shapeDraft, draft.layerID != nil { return .adjustment(.shape, draft.id) }
      return nil
    }

    @MainActor func title(in store: EditorStore) -> String {
      switch self {
      case .style: store.layerStyleDraft?.globalLightOnly == true ? "Global Light" : "Layer Style"
      case .filter: store.filterDraft?.filter.kind.title ?? "Filter"
      case .adjustment(.classic, _): store.classicAdjustmentDraft?.adjustment.kind.title ?? Adjustment.classic.rawValue
      case .adjustment(.tonalSteps, _): store.tonalStepsDraft?.adjustment.kind.rawValue ?? Adjustment.tonalSteps.rawValue
      case .adjustment(let adjustment, _): adjustment.rawValue
      }
    }

    @MainActor @ViewBuilder func content(in store: EditorStore) -> some View {
      switch self {
      case .style: LayerStyleSheet(store: store)
      case .filter: FilterSheet(store: store)
      case .adjustment(.levels, _): LevelsSheet(store: store)
      case .adjustment(.curves, _): CurvesSheet(store: store)
      case .adjustment(.gradientMap, _): GradientMapSheet(store: store)
      case .adjustment(.tonalSteps, _): TonalStepsSheet(store: store)
      case .adjustment(.colorLookup, _): ColorLookupSheet(store: store)
      case .adjustment(.classic, _): ClassicAdjustmentSheet(store: store)
      case .adjustment(.colorBalance, _): ColorBalanceSheet(store: store)
      case .adjustment(.hueSaturation, _): HueSaturationSheet(store: store)
      case .adjustment(.proof, _): if let model = store.proofWorkspace { ProofSheet(store: store, model: model) }
      case .adjustment(.shape, _): if let draft = store.shapeDraft { ShapeSheet(store: store, draft: draft) }
      }
    }

    @MainActor func cancel(in store: EditorStore) {
      switch self {
      case .style: store.cancelLayerStyle()
      case .filter: store.cancelFilter()
      case .adjustment(.levels, _): store.cancelLevels()
      case .adjustment(.curves, _): store.cancelCurves()
      case .adjustment(.gradientMap, _): store.cancelGradientMap()
      case .adjustment(.tonalSteps, _): store.cancelTonalSteps()
      case .adjustment(.colorLookup, _): store.cancelColorLookup()
      case .adjustment(.classic, _): store.cancelClassicAdjustment()
      case .adjustment(.colorBalance, _): store.cancelColorBalance()
      case .adjustment(.hueSaturation, _): store.cancelHueSaturation()
      case .adjustment(.proof, _): store.cancelProof()
      case .adjustment(.shape, _): store.cancelShapeProperties()
      }
    }
  }

  @MainActor final class Coordinator: NSObject, NSWindowDelegate {
    private weak var store: EditorStore?
    private var panel: NSPanel?
    private var presented: Kind?
    private var pending: Task<Void, Never>?

    func update(_ kind: Kind?, store: EditorStore, anchor: NSView) {
      pending?.cancel()
      pending = Task { [weak self, weak anchor] in
        guard !Task.isCancelled, let self else { return }
        guard let kind, let parent = anchor?.window else { close(); return }
        guard presented != kind || (panel?.parent != nil && panel?.parent !== parent) || self.store !== store else { return }
        closePanel()
        self.store = store
        presented = kind
        guard Kind.current(in: store) == kind else { return }
        let host = NSHostingController(rootView: kind.content(in: store)
          .modifier(DocumentOperationAlert(store: store, active: true)))
        let limit = parent.screen?.visibleFrame.size ?? CGSize(width: 1440, height: 900)
        let fitting = host.sizeThatFits(in: CGSize(width: min(1150, limit.width), height: 540))
        let size = CGSize(width: min(limit.width, max(420, fitting.width)),
          height: min(max(360, limit.height - 60), max(360, fitting.height)))
        host.preferredContentSize = size
        host.sizingOptions = []
        let window = PhotatoPanel(contentRect: CGRect(origin: .zero, size: size),
          styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.title = kind.title(in: store)
        window.appearance = parent.appearance
        window.contentViewController = host
        window.setContentSize(size)
        window.contentMinSize = CGSize(width: min(380, size.width), height: 280)
        window.contentMaxSize = CGSize(width: max(size.width, limit.width), height: max(size.height, limit.height))
        let isFloatingParent = (parent.windowController as? DocumentWorkspaceController)?.workspace.floating == true
        let anchorParent = isFloatingParent
          ? ((parent.windowController as? DocumentWorkspaceController)?.workspace.owner?.applicationFrame?.window ?? parent)
          : parent
        window.level = isFloatingParent ? .floating : .normal
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = isFloatingParent
        window.tabbingMode = .disallowed
        window.delegate = self
        panel = window
        position(window, near: parent)
        if !isFloatingParent {
          anchorParent.addChildWindow(window, ordered: .above)
        }
        window.makeKeyAndOrderFront(nil)
      }
    }

    private func position(_ panel: NSPanel, near parent: NSWindow) {
      guard let screen = parent.screen?.visibleFrame else { panel.center(); return }
      let size = panel.frame.size
      // Place over the right-canvas margin beside the dock (matching Photoshop 27.2.0 & Russet)
      let preferredX = parent.frame.maxX - size.width - 330
      let x = max(screen.minX, min(preferredX, screen.maxX - size.width))
      let y = max(screen.minY, min(parent.frame.midY - size.height / 2, screen.maxY - size.height))
      panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func closePanel() {
      let owner = panel?.parent?.windowController as? DocumentWorkspaceController
      if let panel {
        panel.parent?.removeChildWindow(panel)
        panel.delegate = nil
        panel.close()
      }
      panel = nil
      presented = nil
      if let owner { owner.workspace.owner?.sheetStateDidChange(in: owner) }
    }

    func close() {
      pending?.cancel()
      pending = nil
      closePanel()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
      if let store, Kind.current(in: store) == presented {
        presented?.cancel(in: store)
      }
      close()
      return false
    }
  }
}
