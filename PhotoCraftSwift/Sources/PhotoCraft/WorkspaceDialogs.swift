import SwiftUI

extension WorkspaceView {
  /// Attach sheets and errors to the window that owns the active canvas.
  func documentPresentations<Content: View>(_ content: Content) -> some View {
    content
      .modifier(DocumentOperationAlert(store: store,
        active: workspace == nil || DocumentPreviewPanels.Kind.current(in: store) == nil))
      .sheet(isPresented: $store.showAI) { aiSheet }
      .sheet(item: $store.generativeFillDraft, onDismiss: { store.cancelGenerativeFill() }) { draft in
        GenerativeFillSheet(store: store, draft: draft)
      }
      .sheet(item:$store.upscaleDraft,onDismiss:{if store.upscaleOperationID != nil {store.geometryTask?.cancel()}}) {GenerativeUpscaleSheet(store:store,draft:$0)}
      .sheet(item: $store.layerProtectionDraft) { draft in
        LayerProtectionSheet(store: store, draft: draft)
      }
      .sheet(item: $store.layerPanelOptionsDraft) { draft in
        LayerPanelOptionsSheet(store: store, draft: draft)
      }
      .sheet(item: $store.channelDialog) { draft in ChannelDialogSheet(store:store,draft:draft) }
      .sheet(item: $store.channelPanelOptionsDraft) { draft in
        ChannelPanelOptionsSheet(store: store, draft: draft)
      }
      .sheet(item:$store.backgroundLayerDraft){draft in BackgroundLayerSheet(store:store,draft:draft)}
      .sheet(item: $store.newLayerDraft) { draft in NewLayerSheet(store: store, draft: draft) }
      .sheet(item:$store.trimDraft){draft in TrimSheet(store:store,draft:draft)}
      .sheet(item: $store.documentDuplicateDraft) { draft in DocumentDuplicateSheet(store:store,draft:draft) }
      .sheet(item: $store.duplicateLayerDraft) { draft in
        DuplicateLayerSheet(store: store, draft: draft)
      }
      .sheet(item: $store.skyWorkspace) { SkySheet(store:store,model:$0) }
      .sheet(item: $store.vanishingWorkspace) { VanishingSheet(store:store,model:$0) }
      .sheet(item:$store.shapedTypeDraft,onDismiss:{store.cancelShapedType()}){ShapedTypeSheet(store:store,model:$0)}
      .sheet(item:$store.pathFillDraft){PathFillSheet(store:store,draft:$0)}
      .sheet(item:$store.shapeCreationDraft){ShapeCreationSheet(store:store,draft:$0)}
      .sheet(item: Binding(get: { workspace == nil || store.shapeDraft?.layerID == nil ? store.shapeDraft : nil }, set: { store.shapeDraft = $0 }),onDismiss:{store.shapePreview=nil;store.render()}) { ShapeSheet(store:store,draft:$0) }
      .sheet(item: $store.frameDraft) { FrameSheet(store: store, draft: $0) }
      .sheet(item: $store.layerFileDraft) { LayerFileSheet(store: store, draft: $0) }
      .sheet(item: $store.imageExportDraft) { ImageExportSheet(store: store, draft: $0) }
      .sheet(item: $store.colorLookupExportDraft) { ColorLookupExportSheet(store: store, draft: $0) }
      .sheet(item:$store.selectionModifyDraft){SelectionModifySheet(store:store,draft:$0)}
      .sheet(item: $store.colorRangeDraft) { ColorRangeSheet(store: store, model: $0) }
      .sheet(item:$store.textFindWorkspace,onDismiss:{store.closeTextFind()}) {workspace in TextFindSheet(store:store,workspace:workspace)}
      .sheet(item: $store.fileInfoDraft) { FileInfoSheet(store: store, draft: $0) }
      .sheet(item:$store.guideDraft) { GuideSheet(store:store,draft:$0) }
      .sheet(item: $store.artboardDraft) { ArtboardSheet(store: store, draft: $0) }
      .sheet(item: $store.newGroupDraft) { draft in NewGroupSheet(store: store, draft: draft) }
      .sheet(item: $store.gradientStopColorDraft, onDismiss: { store.render() }) { _ in
        GradientStopColorSheet(store: store)
      }
      .overlay(alignment: .topTrailing) {
        if store.gradientFillDraft != nil {
          GradientFillEditor(store: store).padding(.top, 50).padding(.trailing, 18)
        } else if store.patternFillDraft != nil {
          PatternFillEditor(store: store).padding(.top, 50).padding(.trailing, 18)
        }
      }
      .sheet(item: $store.patternNameDraft) { draft in PatternNameSheet(store: store, draft: draft) }
      .sheet(
        item: Binding(
          get: { store.gradientMapDraft == nil ? store.gradientNameDraft : nil },
          set: { store.gradientNameDraft = $0 })
      ) { draft in GradientNameSheet(store: store, draft: draft)
      }
      .sheet(isPresented: $store.showGaps) { gapSheet }
      .sheet(isPresented: $store.showFeatherSelection) { FeatherSelectionSheet(store: store) }
      .sheet(item: $store.geometrySheet) { kind in
        if kind == .fitImage {
          if let draft = store.fitImageDraft { FitImageSheet(store: store, draft: draft) }
        } else if kind == .arbitraryRotation {
          ArbitraryRotationSheet(store: store)
        } else { GeometrySheet(store: store, kind: kind) }
      }
      .sheet(item: standalone($store.levelsDraft), onDismiss: { store.render() }) { _ in LevelsSheet(store: store) }
      .sheet(item: standalone($store.curvesDraft), onDismiss: { store.render() }) { _ in CurvesSheet(store: store)
      }
      .sheet(item: standalone($store.gradientMapDraft), onDismiss: { store.render() }) { _ in
        GradientMapSheet(store: store)
      }
      .background {
        if workspace != nil {
          DocumentPreviewPanels(store: store, kind: .current(in: store))
        }
      }
      .sheet(item: standalone($store.layerStyleDraft), onDismiss: { store.render() }) { _ in LayerStyleSheet(store: store) }
      .sheet(item: Binding(
        get: { store.warpDraft.flatMap { $0.pathContext == nil ? $0 : nil } },
        set: { draft in if store.pathWarp == nil { store.warpDraft = draft } }
      )) { draft in WarpSheet(store:store,model:draft) }
      .sheet(item: $store.photoAlignDraft, onDismiss: { store.cancelPhotoAlign() }) { draft in PhotoAlignSheet(store:store,model:draft) }
      .sheet(item: $store.photoBlendDraft, onDismiss: { store.cancelPhotoBlend() }) { draft in PhotoBlendSheet(store:store,model:draft) }
      .sheet(item: $store.inkChannelOptions, onDismiss: { store.render() }) { draft in InkChannelOptionsSheet(store: store, draft: draft) }
      .sheet(item: $store.printWorkspace, onDismiss: { store.finishPrintSheet() }) { draft in PrintSheet(model: draft) }
      .sheet(item: $store.colorProfileWorkspace) { draft in ColorProfileSheet(store: store, model: draft) }
      .sheet(item: standalone($store.proofWorkspace)) { draft in ProofSheet(store: store, model: draft) }
      .sheet(item: $store.inkModeWorkspace, onDismiss: { store.render() }) { draft in InkModeSheet(store: store, model: draft) }
      .sheet(item: $store.restrictedModeWorkspace, onDismiss: { store.render() }) { draft in RestrictedModeSheet(store: store, model: draft) }
      .sheet(item: $store.documentModeWorkspace, onDismiss: { store.render() }) { draft in DocumentModeSheet(store: store, model: draft) }
      .sheet(item:$store.channelArithmeticWorkspace,onDismiss:{store.render()}) {draft in ChannelArithmeticSheet(store:store,model:draft)}
      .sheet(item:$store.classicToneWorkspace,onDismiss:{store.render()}) {draft in ClassicToneSheet(store:store,model:draft)}
      .sheet(item: $store.proceduralWorkspace, onDismiss: {store.render()}) {draft in ProceduralSheet(store:store,model:draft)}
      .sheet(item: $store.contentAwareDraft, onDismiss: { store.render() }) { draft in ContentAwareSheet(store:store,model:draft) }
      .sheet(item: $store.selectMaskDraft, onDismiss: { store.render() }) { draft in SelectMaskSheet(store: store, model: draft) }
      .sheet(item: standalone($store.filterDraft), onDismiss: { store.render() }) { _ in FilterSheet(store: store) }
      .sheet(item: standalone($store.tonalStepsDraft), onDismiss: { store.render() }) { _ in
        TonalStepsSheet(store: store)
      }
      .sheet(item: standalone($store.colorLookupDraft), onDismiss: { store.render() }) { _ in ColorLookupSheet(store: store) }
      .sheet(item: standalone($store.classicAdjustmentDraft), onDismiss: { store.render() }) { _ in
        ClassicAdjustmentSheet(store: store)
      }
      .sheet(item: standalone($store.colorBalanceDraft), onDismiss: { store.render() }) { _ in
        ColorBalanceSheet(store: store)
      }
      .sheet(item: standalone($store.hueSaturationDraft), onDismiss: { store.render() }) { _ in
        HueSaturationSheet(store: store)
      }
  }

  private func standalone<Draft>(_ draft: Binding<Draft?>) -> Binding<Draft?> {
    Binding(get: { workspace == nil ? draft.wrappedValue : nil },
      set: { if workspace == nil { draft.wrappedValue = $0 } })
  }
}

struct DocumentOperationAlert: ViewModifier {
  @Bindable var store: EditorStore
  let active: Bool

  func body(content: Content) -> some View {
    content.alert("Photato", isPresented: Binding(
      get: { active && message != nil },
      set: { if active && !$0 { clear() } }
    )) {
      Button("OK", action: clear)
    } message: {
      Text(message ?? "")
    }
  }

  private var isActiveDocument: Bool {
    guard let controller = store.documentController else { return true }
    return controller.documentWindows.activeDocument?.store === store
  }

  private var message: String? {
    store.error ?? (isActiveDocument ? store.workspaceLibrary.error : nil)
  }

  private func clear() {
    store.error = nil
    if isActiveDocument { store.workspaceLibrary.error = nil }
  }
}
