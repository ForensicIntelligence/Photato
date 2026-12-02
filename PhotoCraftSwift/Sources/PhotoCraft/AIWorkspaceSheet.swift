import AppKit
import PhotoCraftAI
import SwiftUI

enum AIWorkspaceSection: String {
  case image, editPlan, openRouter
}

extension WorkspaceView {
  var aiSheet: some View {
    VStack(spacing: 0) {
      Picker("Workflow", selection: $store.aiWorkspaceSection) {
        Text("Create Image").tag(AIWorkspaceSection.image)
        Text("Edit Plan").tag(AIWorkspaceSection.editPlan)
        Text("OpenRouter").tag(AIWorkspaceSection.openRouter)
      }.pickerStyle(.segmented).accessibilityLabel("AI workflow")
        .disabled(store.aiBusy || store.editPlanBusy || store.geometryBusy).padding(.horizontal, 20).padding(.vertical, 12)
      Divider()
      if store.aiWorkspaceSection == .image {
        ScrollView { aiImageSheet }.frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if store.aiWorkspaceSection == .openRouter {
        ScrollView { OpenRouterActionsView(store: store) }.frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        EditPlanControls(store: store)
      }
    }.frame(width: 800, height: 660)
      .onDisappear { store.cancelReviewedEditPlan() }
  }
  var aiImageSheet: some View {
    let imageCapability = LocalAI.imageCapability, textCapability = LocalAI.textCapability
    return VStack(alignment: .leading, spacing: 18) {
      HStack {
        Image(systemName: "sparkles").font(.title2).foregroundStyle(StudioTheme.accent)
        Text("Create with Apple Intelligence").font(.title2.weight(.semibold))
        Spacer()
      }
      Text(
        store.imageGenerationIntent == .background
          ? "Create a background with Image Playground. Your selected masked layer stays unchanged above it."
          : store.imageGenerationTargetLayerID != nil ? "Create another variation for the selected generated layer." : "Create an image with Image Playground and add it as a new image layer."
      ).font(.callout).foregroundStyle(.secondary)
      Picker("Destination",selection:$store.imageGenerationIntent) {
        ForEach(ImageGenerationIntent.allCases,id:\.self) { Text($0.title).tag($0) }
      }.disabled(store.aiBusy)
      if store.imageGenerationIntent == .image,let layer=store.activeLayer,GeneratedVariations.canAppend(layer,in:store.document) {
        Picker("Result",selection:$store.imageGenerationTargetLayerID) {
          Text("New layer").tag(nil as UUID?)
          Text("Variation of selected layer").tag(Optional(layer.id))
        }.disabled(store.aiBusy).accessibilityIdentifier("generatedVariations.destination")
      }
      if store.imageGenerationIntent == .image {
        GroupBox("Reference image") {
          HStack(spacing: 12) {
            if let reference = store.imageReference {
              Image(nsImage: NSImage(cgImage: reference.image, size: .zero))
                .resizable().scaledToFit().frame(width: 64, height: 64)
                .accessibilityLabel("Selected visual reference")
              VStack(alignment: .leading, spacing: 4) {
                Text("\(reference.record.width) × \(reference.record.height) pixels").font(.caption)
                Button("Remove Reference") { store.removeImageReference() }
              }
            }
            Button(store.imageReference == nil ? "Choose Image…" : "Replace Image…") { store.chooseImageReference() }
            Spacer()
          }.frame(maxWidth: .infinity, alignment: .leading).disabled(store.aiBusy)
          HStack {
            Text("Use image as")
            ReferenceImageUseControl(selection:$store.imageReferenceUse,
              editAvailable:ImageReferenceUse.editingSupported && store.imageReference != nil,enabled:!store.aiBusy)
              .frame(width:190)
            Spacer()
          }
          Text(store.imageReferenceUse == .editExisting
            ? "Ask the model to edit the chosen image. The result is added as a new layer; the reference file is unchanged."
            : "Used as visual inspiration. The system may change the reference; exact identity, style and composition are not guaranteed.")
            .font(.caption).foregroundStyle(.secondary)
          if !ImageReferenceUse.editingSupported {
            Text("Editing a reference image requires macOS 27 or later on eligible Apple Silicon.")
              .font(.caption).foregroundStyle(.secondary)
          }
        }
      }
      if store.imageGenerationIntent == .background {
        Text("The masked subject is provided to Image Playground as a visual reference. The new background fills the canvas without changing its size.")
          .font(.caption).foregroundStyle(.secondary)
        if GeneratedBackground.foreground(in:store.document) == nil {
          Text("Select a visible pixel layer with an enabled mask outside a group. Use Remove Background first.")
            .font(.caption).foregroundStyle(.secondary)
        }
      }
      TextEditor(text: $store.prompt).font(.body).frame(height: 110).padding(8).background(
        .quaternary, in: RoundedRectangle(cornerRadius: 8))
      Label(imageCapability.message, systemImage: "photo").font(.caption)
        .foregroundStyle(.secondary)
      Label(textCapability.message, systemImage: "text.bubble").font(.caption)
        .foregroundStyle(.secondary)
      HStack {
        Button("Refine prompt") { store.refinePrompt() }.disabled(
          store.aiBusy || !textCapability.available || store.prompt.isEmpty)
        Button("Saved Results…") {NSApp.sendAction(#selector(AppDelegate.generatedResults),to:nil,from:nil)}
        Spacer()
        if store.aiBusy {
          ProgressView().controlSize(.small).accessibilityLabel(
            store.imageReferenceImportID != nil ? "Loading reference image" : store.imageGenerationJob?.phase == .preparingReference ? "Preparing subject reference" : "Creating image")
          Button("Cancel") { store.cancelAIWork() }
        } else {
          Button("Done") { store.showAI = false }
          Button("Generate") { store.beginImageCreation() }.buttonStyle(.borderedProminent)
            .disabled(!imageCapability.available || store.prompt.isEmpty || !store.canStartSelectedImageGeneration)
        }
      }
      if let layer=store.activeLayer,let record=try? GeneratedImageStorage.record(layer) {
        GroupBox("Selected generated layer") {
          VStack(alignment:.leading,spacing:6) {
            ScrollView {Text(record.initialPrompt).frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled)}.frame(height:64)
            Text(record.provider).font(.caption)
            Text("Model and seed have not been identified for this result.").font(.caption).foregroundStyle(.secondary)
          }.frame(maxWidth:.infinity,alignment:.leading)
        }
      }
      Text("Accepted originals and initial prompts are also kept locally in Generated Results.").font(.caption).foregroundStyle(.secondary)
      if let error = store.aiError {
        Label(error, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(
          .orange
        ).textSelection(.enabled)
      }
      Text(
        "Images use on-device models on macOS 26 and Apple's Private Cloud Compute on macOS 27 and later. Prompt refinement runs on-device."
      )
      .font(
        .caption2
      ).foregroundStyle(.tertiary)
    }.padding(26).frame(maxWidth: .infinity)
      .sheet(isPresented: $store.showImagePlayground) {
        if #available(macOS 26.0, *), imageCapability.available,let job=store.imageGenerationJob {
          SystemImagePlayground(store: store,job:job).frame(width: 700, height: 650)
        }
      }
      .onAppear {
        if let id=store.imageGenerationTargetLayerID,store.activeLayer?.id != id {store.imageGenerationTargetLayerID=nil}
      }
      .onChange(of:store.document.activeLayerID) { _,id in
        if !store.aiBusy,store.imageGenerationTargetLayerID != id {store.imageGenerationTargetLayerID=nil}
      }
      .onChange(of:store.imageGenerationIntent) { _,intent in if intent != .image {store.imageGenerationTargetLayerID=nil} }
      .onChange(of:store.showImagePlayground) { _,visible in
        if !visible,let job=store.imageGenerationJob {store.imageSystemInterfaceDismissed(job.id)}
      }
      .onDisappear {store.cancelAIWork()}
  }
}
