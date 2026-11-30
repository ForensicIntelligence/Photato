import AppKit
import Observation
import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI

enum ChannelThumbnailSize: String, Codable, CaseIterable, Sendable {
  case none, small, medium, large
  var title: String { rawValue.capitalized }
  var edge: CGFloat {
    switch self {
    case .none: 0
    case .small: 32
    case .medium: 57
    case .large: 82
    }
  }
  var rowHeight: CGFloat { self == .none ? 22 : edge + 5 }
}

struct ChannelPanelOptions: Codable, Equatable, Sendable {
  var thumbnailSize = ChannelThumbnailSize.small
}

@MainActor @Observable final class ChannelPanelOptionsDraft: Identifiable {
  let id = UUID()
  let libraryID: UUID
  let generation: UUID
  let original: ChannelPanelOptions
  var options: ChannelPanelOptions
  var error: String?
  init(store: EditorStore) {
    libraryID = store.workspaceLibrary.identity
    generation = store.layerPanelGeneration
    original = store.workspaceLibrary.channelPanelOptions
    options = original
  }
}

extension EditorStore {
  func beginChannelPanelOptions() {
    finishNumericField()
    finishLayerName()
    guard canBeginLayerCreation else { return }
    channelPanelOptionsDraft = ChannelPanelOptionsDraft(store: self)
  }
  func cancelChannelPanelOptions() { channelPanelOptionsDraft = nil }
  func commitChannelPanelOptions(_ draft: ChannelPanelOptionsDraft) {
    guard channelPanelOptionsDraft === draft else { return }
    guard workspaceLibrary.identity == draft.libraryID,
      layerPanelGeneration == draft.generation,
      workspaceLibrary.channelPanelOptions == draft.original
    else {
      draft.error = "The panel settings changed. Cancel and reopen Panel Options."
      return
    }
    do {
      try workspaceLibrary.setChannelPanelOptions(draft.options)
      channelPanelOptionsDraft = nil
    } catch { draft.error = error.localizedDescription }
  }

  func previewChannel(_ channel: RGBChannelPreview) {
    finishNumericField()
    finishLayerName()
    guard !geometryBusy, !hasToneDraft, transformDraft == nil else { return }
    clearMaskView()
    temporaryMaskChannelVisibility=nil
    maskEditingLayerID = nil
    if document.inkMode != nil { if channel == .composite { try? selectInkChannels([]) }; return }
    showColorChannelsKeepingAlphas()
    if usesModeChannels { modeComponentVisibility = channel == .composite ? nil : [channel.rawValue - 1]; render() } else { channelView.selectPreview(channel) }
  }

  var canChangeChannelVisibility: Bool {
    canSelectComponentTarget(excludingChannelDialog:false,excludingChannelVisibilitySweep:true) && historyOperation==nil
  }
  @discardableResult func setChannelVisibility(_ channel:RGBChannelPreview,visible:Bool)->Bool {
    guard canChangeChannelVisibility else{return false}
    do {try setChannelEye(.rgb(channel),visible:visible);return true}
    catch {return false}
  }

}

struct ChannelPanelOptionsSheet: View {
  @Bindable var store: EditorStore
  @Bindable var draft: ChannelPanelOptionsDraft
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Channels Panel Options").font(.headline)
      HStack(alignment: .top, spacing: 16) {
        GroupBox("Thumbnail Size") {
          Picker("Thumbnail Size", selection: $draft.options.thumbnailSize) {
            ForEach(ChannelThumbnailSize.allCases, id: \.self) { size in
              HStack {
                if size == .none {
                  Text("None")
                } else {
                  // Reuse our original illustration in grayscale, not Adobe's artwork.
                  ThumbnailSizeExample().saturation(0).frame(
                    width: size.edge + 1, height: size.edge + 1
                  )
                  .accessibilityLabel(size.title)
                }
              }.tag(size)
            }
          }.pickerStyle(.radioGroup).labelsHidden()
            .accessibilityIdentifier("channelPanelOptions.size").padding(6)
        }
        VStack(spacing: 8) {
          Button("OK") { store.commitChannelPanelOptions(draft) }.keyboardShortcut(.defaultAction)
          Button("Cancel") { store.cancelChannelPanelOptions() }.keyboardShortcut(.cancelAction)
        }.frame(width: 72)
      }
      if let error = draft.error {
        Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
      }
    }.padding(20).fixedSize()
  }
}

enum ChannelPanelAction: String, CaseIterable {
  case newChannel, duplicate, delete, newSpot, mergeSpot, options, split, merge, panelOptions

  var title: String {
    switch self {
    case .newChannel: "New Channel…"
    case .duplicate: "Duplicate Channel…"
    case .delete: "Delete Channels"
    case .newSpot: "New Spot Channel…"
    case .mergeSpot: "Merge Spot Channel"
    case .options: "Channel Options…"
    case .split: "Split Channels"
    case .merge: "Merge Channels…"
    case .panelOptions: "Panel Options…"
    }
  }
}

extension EditorStore {
  func canPerformChannelPanel(_ action: ChannelPanelAction) -> Bool {
    switch action {
    case .newChannel: canEditChannels
    case .duplicate: canDuplicateChannel(selectedDuplicateChannel)
    case .delete: canDeleteSelectedChannel
    case .newSpot: canEditChannels && !document.colorMode.isRestricted && document.colorMode != .duotone
    case .mergeSpot: canMergeSpotChannel(alphaEditingID)
    case .options: canEditChannels && editingChannel != nil
    case .split: canSplitChannels
    case .merge: canMergeChannels
    case .panelOptions: canBeginLayerCreation
    }
  }

  func performChannelPanel(_ action: ChannelPanelAction) {
    guard canPerformChannelPanel(action) else { return }
    switch action {
    case .newChannel: newAlphaChannel()
    case .duplicate: beginDuplicateChannel(selectedDuplicateChannel)
    case .delete: deleteSelectedChannel()
    case .newSpot:
      if document.colorMode == .multichannel { beginInkChannelOptions() }
      else { beginChannelDialog(.newSpot) }
    case .mergeSpot: requestSpotChannelMerge(alphaEditingID)
    case .options: beginChannelDialog(.options)
    case .split: splitChannels()
    case .merge: beginMergeChannels()
    case .panelOptions: beginChannelPanelOptions()
    }
  }
}

struct ChannelsMenu: View {
  @Bindable var store: EditorStore

  func button(_ action: ChannelPanelAction) -> some View {
    Button(store.panelMenuTitle(action.title, shortcut: .channel(action))) { store.performChannelPanel(action) }
      .disabled(!store.canPerformChannelPanel(action))
  }

  var body: some View {
    button(.newChannel)
    button(.duplicate)
    button(.delete)
    Divider()
    button(.newSpot)
    button(.mergeSpot)
    Divider()
    button(.options)
    button(.split)
    button(.merge)
    Divider()
    button(.panelOptions)
  }
}
