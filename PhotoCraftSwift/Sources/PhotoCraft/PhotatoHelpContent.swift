import AppKit
import Foundation

struct PhotatoHelpTopic: Identifiable, Equatable {
  let id: String
  let category: String
  let title: String
  let keywords: String
  let steps: [String]
  var related: [String] = []
  var lesson: String? = nil
  var target: String? = nil
  var shortcut: String? = nil
  var available: Bool? = nil

  func matches(_ query: String) -> Bool {
    let readableShortcut = (shortcut ?? "").replacingOccurrences(of: "⌘", with: " command cmd ")
      .replacingOccurrences(of: "⇧", with: " shift ").replacingOccurrences(of: "⌥", with: " option alt ")
      .replacingOccurrences(of: "⌃", with: " control ctrl ")
    let fields = [title, category, keywords, target ?? "", shortcut ?? "", readableShortcut] + steps
    let text = fields.joined(separator: " ")
    return query.split(whereSeparator: \.isWhitespace).allSatisfy { text.localizedStandardContains(String($0)) }
  }
}

enum PhotatoHelpContent {
  static let topics: [PhotatoHelpTopic] = [
    .init(id: "start", category: "Getting Started", title: "Edit your first image",
      keywords: "beginner basics getting started first steps practice image",
      steps: [
        "Choose File › Open (⌘O) to open an image. Choose File › New (⌘N) for a blank canvas.",
        "In Layers, duplicate the original layer before changing pixels. Click the copy so edits go to that layer.",
        "Use Crop (C) to frame the image. Choose Brush (B) and paint on a separate pixel layer, or add an adjustment from the Adjustments panel.",
        "Choose File › Save As (⇧⌘S) and save a .photato document to keep layers and masks. Export a PNG or JPEG when you’re ready to share."
      ], related: ["workspace", "layers", "crop", "save"], lesson: "paint-with-brush", target: "File > Open…"),
    .init(id: "switching", category: "Getting Started", title: "Switch from Photoshop",
      keywords: "adobe migration comparison coming from photoshop PSD PSB compatibility keyboard shortcuts",
      steps: [
        "Tools are on the left, tool options are across the top, and Layers, Channels and Paths are in the right dock. Window opens panels and workspaces.",
        "Use V for Move, M for Marquee, B for Brush, T for Type, ⌘T for Free Transform and ⌘0 to fit. The shortcut reference lists the commands in this build.",
        "Open a copy of a sample PSD or PSB and check its layers, masks, color profile and effects before using it for production. Keep the original. Check the Workspace Feature Map for the commands and behaviors this build supports.",
        "Open Workflow Guide with the lightbulb next to Export As, or choose Window › Workflow Guide. To automate edits, see the optional local Automation API."
      ], related: ["workspace", "save", "automation", "help-reference"], target: "Help > Workspace Feature Map…"),
    .init(id: "camera-raw-studio", category: "RAW & Color", title: "Camera Raw Studio: Linear RAW, DCP Profiles, Optics, Masks & Enhance",
      keywords: "camera raw acr dng rcd xtrans dcp lcp lensfun xmp sidecar upright hdr merge panorama lens blur denoise super resolution enhance",
      steps: [
        "Open Camera Raw Studio via Filter › Camera Raw Filter (⇧⌘A) or open any supported RAW/DNG file directly.",
        "Linear 32-bit float Bayer RCD & Fujifilm X-Trans demosaicing with chromatic highlight recovery pairs with clean-room DNG .dcp camera profiles and .lcp / Lensfun distortion, lateral CA, and vignetting correction.",
        "Use Adobe .xmp (crs:*) sidecars, non-destructive Local Masks (Linear/Radial/Brush/Subject/Sky/Background/People/Luminance/Color Range), Auto Upright geometry, 32-bit HDR Merge, Panorama Stitch + Edge Fill, and Depth Lens Blur.",
        "Run On-Device Linear-RAW AI Denoise and 2x Super Resolution and export standards-compliant 16-bit Linear DNG files directly from Export As."
      ], related: ["save", "workspace"], target: "Filter > Camera Raw Filter…", shortcut: "⇧⌘A"),
    .init(id: "prepress-typography-video", category: "Print, Type & Video", title: "Commercial CMYK PDF/X Prepress, OpenType BiDi Type & Video",
      keywords: "cmyk icc clut swop fogra39 gracol pdfx pdf/x-1a pdf/x-4 soft proof gamut warning overprint opentype bidi rtl video transitions audio",
      steps: [
        "Typography uses full OpenType & BiDi RTL shaping (ligatures, kerning, small caps, swashes, oldstyle/tabular figures, fractions, Arabic/Hebrew/CJK).",
        "Commercial CMYK Prepress runs ColorSync 3D CLUT ICC transforms (SWOP v2, FOGRA39) with live Soft Proofing and Out-of-Gamut warning.",
        "Export press-ready PDF/X-1a:2001 (DeviceCMYK + OutputIntent + TrimBox + BleedBox) and PDF/X-4 files directly from File › Export › Export As."
      ], related: ["save", "workspace"], target: "File > Export > Export As…", shortcut: "⌥⇧⌘W"),
    .init(id: "menu-appearance", category: "Getting Started", title: "Customize the application menus",
      keywords: "menu visibility colors show hide appearance menu set",
      steps: [
        "Choose Edit › Menus. Use the search field to find a command or submenu.",
        "Turn off Visible to hide an item. Choose a color to make the command easier to find.",
        "Choose Save As to name a set, or choose Defaults to use the original menu layout.",
        "Use Show All Menu Items or Command-click a menu to see its hidden items temporarily."
      ], related: ["workspace", "panel-shortcuts", "help-reference"], target: "Edit > Menus…"),
    .init(id: "panel-shortcuts", category: "Getting Started", title: "Customize Layers and Channels shortcuts",
      keywords: "keyboard shortcuts panel menus layers channels alpha channel key bind",
      steps: [
        "Choose Edit › Keyboard Shortcuts and select Panel Menus in Shortcuts For.",
        "Find a Layers or Channels command. Choose Record Shortcut, press the keys, and confirm with OK.",
        "Commands such as New Layer share their assignment with the application menu. Reassign a shortcut in either place to update both.",
        "Panel commands act on the current document. A shortcut is available when its command is enabled."
      ], related: ["layers", "workspace", "help-reference"], target: "Edit > Keyboard Shortcuts…"),
    .init(id: "taskspace-shortcuts", category: "Getting Started", title: "Customize shortcuts in editing workspaces",
      keywords: "keyboard shortcuts taskspaces Select and Mask Content-Aware Fill custom key bind",
      steps: [
        "Choose Edit › Keyboard Shortcuts and select Taskspaces in Shortcuts For.",
        "Find the command in Select and Mask or Content-Aware Fill. Click Record Shortcut, press the keys, and confirm with OK.",
        "Focus the editing canvas before using the shortcut. A key can have a different assignment in each workspace.",
        "Hold the assigned Show Original key to check the source temporarily. Release it to return to your previous preview."
      ], related: ["workspace", "help-reference"], target: "Edit > Keyboard Shortcuts…"),
    .init(id: "workspace", category: "Getting Started", title: "Find tools, options and panels",
      keywords: "toolbar options bar dock tabs fit zoom pan panels workspace shortcut",
      steps: [
        "Select a tool on the left, then use the options across the top. Right-click a tool to see related tools and their shortcuts.",
        "Use the tabs above the canvas to switch documents. Press ⌘0 to fit the canvas or choose View › 100% to inspect pixels.",
        "Open Layers, History or other panels from Window. Use Window › Workspace for saved layouts."
      ], related: ["switching", "history", "help-reference"], lesson: "fit-and-inspect", target: "Window > Workspace"),
    .init(id: "layers", category: "Editing", title: "Organize and blend layers",
      keywords: "opacity fill duplicate layer blend mode groups transparency clipping group smart object panel find filter advanced blending",
      steps: [
        "Select a row in Layers to make it the editing target. Drag a row to change stack order. Use the eye to toggle visibility.",
        "Use the Opacity pop-up or percentage field to blend the active layer with what’s underneath. Choose a blend mode from the menu beside it.",
        "Choose Layer › Duplicate Layer to preserve the original before destructive changes. Use Layer › Group Layers (⌘G) to keep related layers together.",
        "In the Layers filter, choose Group to show folders and their contents. Choose Attribute › Advanced Blending to find layers with settings such as channel exclusions or independent clipping."
      ], related: ["masks", "adjust", "smart", "blend-if", "knockout"], lesson: "blend-opacity", target: "Window > Layers"),
    .init(id: "knockout", category: "Editing", title: "Reveal lower layers with Knockout",
      keywords: "shallow deep fill opacity layers advanced blending knockout",
      steps: [
        "Select an eligible Normal RGB layer and choose Layer › Layer Style › Blending Options.",
        "Choose Shallow to reveal the artwork below the nearest group or clipping boundary. Choose Deep to reach the Background or transparency.",
        "Lower Fill Opacity to reveal more of the artwork. Preview the change and press OK to apply it."
      ], related: ["layers", "blend-if", "masks"], target: "Layer > Layer Style > Blending Options…"),
    .init(id: "blend-if", category: "Editing", title: "Blend layers by tone",
      keywords: "blend if gray RGB black white luminance split range highlights shadows advanced blending",
      steps: [
        "Select an eligible RGB layer, choose Layer › Layer Style › Blending Options, then expand Blend If.",
        "Choose Gray or an RGB component. Adjust This Layer to hide its selected tones, or Underlying Layer to reveal those tones from below.",
        "Keep each black or white pair together for a hard cutoff. Separate its two endpoints for a gradual transition. Reset Channel restores the selected channel’s defaults."
      ], related: ["layers", "masks", "adjust"], target: "Layer > Layer Style > Blending Options…"),
    .init(id: "selection", category: "Editing", title: "Select part of the canvas",
      keywords: "marquee ellipse oval lasso rectangle magic wand object subject selection subtract feather",
      steps: [
        "Choose a Marquee or Lasso tool and draw on the canvas. Use the mode buttons in the options bar to replace, add, subtract or intersect.",
        "Drag inside a marquee to reposition it. Choose Select › Inverse to switch selected and unselected pixels.",
        "Use Select › Select and Mask to refine supported edges, or Select › Save Selection to store coverage for another edit."
      ], related: ["masks", "channels", "crop"], lesson: "create-selection", target: "Select"),
    .init(id: "masks", category: "Editing", title: "Reveal or hide pixels with a mask",
      keywords: "layer mask black white grey alpha non destructive clipping invert feather",
      steps: [
        "Select an eligible layer and choose Layer › Layer Mask › Reveal All, or use the Add Mask button in Layers.",
        "To turn a selection into a mask, choose Reveal Selection or Hide Selection from Layer › Layer Mask.",
        "Click the mask thumbnail. Use Brush with black to hide pixels and white to reveal them.",
        "Use Properties for supported mask controls such as Density and Feather. Click the image thumbnail to edit pixels again."
      ], related: ["layers", "selection", "channels"], lesson: "add-layer-mask", target: "Layer > Layer Mask > Reveal All"),
    .init(id: "rasterize-fill-content", category: "Editing", title: "Convert a fill layer to pixels",
      keywords: "rasterize fill content solid color gradient pattern pixel mask vector mask",
      steps: [
        "Select a Solid Color, Gradient Fill, or Pattern Fill layer.",
        "Choose Layer › Rasterize › Fill Content. The fill becomes paintable pixels and its masks stay editable.",
        "Choose Edit › Undo Rasterize Fill Content to restore the fill controls."
      ], related: ["layers", "masks", "rasterize-vector-mask"], target: "Layer > Rasterize > Fill Content"),
    .init(id: "rasterize-vector-mask", category: "Editing", title: "Convert a vector mask to pixels",
      keywords: "vector mask layer mask rasterize paint density feather path",
      steps: [
        "Select the layer with the vector mask. Choose Layer › Rasterize › Vector Mask.",
        "Select the layer mask thumbnail to paint on the converted mask. Feather and Density are included in its pixels.",
        "Use Edit › Undo Rasterize Vector Mask if you need the editable path back."
      ], related: ["layers", "masks", "channels"], target: "Layer > Rasterize > Vector Mask"),
    .init(id: "paint", category: "Editing", title: "Paint or retouch on a separate layer",
      keywords: "brush pencil eraser clone stamp heal spot healing gradient paint bucket size hardness opacity color",
      steps: [
        "Choose Layer › New › Layer to add a pixel layer and select Brush (B). Click the foreground swatch to choose a color.",
        "Set size, hardness, opacity or flow in the tool options. Use the bracket keys to resize the brush with the canvas focused. Tablet styluses automatically drive pressure, tilt, and barrel rotation across Brush, Clone, and History Brush strokes while keeping mouse strokes bit-exact.",
        "For a blemish, duplicate the image layer and use Spot Healing Brush. For Clone Stamp, hold Option while clicking to set the source before painting."
      ], related: ["layers", "masks", "history"], lesson: "paint-with-brush", target: "Window > Brushes"),
    .init(id: "crop", category: "Editing", title: "Crop, resize or transform",
      keywords: "crop frame straighten ratio transform rotate resize image size canvas size zoom resample",
      steps: [
        "Choose Crop (C), drag the crop edges and inspect the result. Press Return to apply or Escape to cancel.",
        "Choose Image › Image Size to change image dimensions or Image › Canvas Size to change the document boundary.",
        "Choose Edit › Free Transform (⌘T) to move, scale or rotate the selected layer. Drag a handle and press Return to apply."
      ], related: ["workspace", "selection", "save"], lesson: "crop-document", target: "Edit > Free Transform"),
    .init(id: "type", category: "Editing", title: "Add editable type, shapes or paths",
      keywords: "text font paragraph typography horizontal vertical rectangle pen Bézier vector shape",
      steps: [
        "Choose Type (T), click to place point text, and use the options bar or Character panel to set the font and size.",
        "Choose a shape tool (U) and drag to create a shape. Change its fill and stroke in the options bar or Properties.",
        "Use Pen (P) to make a path. Use the Paths panel to select and manage saved paths. Keep an editable copy before rasterizing."
      ], related: ["layers", "crop", "save"], lesson: "add-type", target: "Window > Character"),
    .init(id: "channels", category: "Editing", title: "Inspect color channels and save selections",
      keywords: "channels RGB CMYK Lab grayscale spots alpha quick mask",
      steps: [
        "Open Window › Channels. Select a component channel to inspect or edit that component where supported. Select the composite row to return.",
        "Choose Select › Save Selection to keep reusable coverage as an alpha channel. Use Select › Load Selection to restore it.",
        "Press Q to enter or leave Quick Mask. Check the active editing target before painting or exporting."
      ], related: ["selection", "masks", "color"], lesson: "save-selection", target: "Window > Channels"),
    .init(id: "adjust", category: "Color & Effects", title: "Adjust color and tone",
      keywords: "levels curves contrast color balance vibrance hue saturation adjustment layers color lookup LUT modern",
      steps: [
        "Use Adjustments to create an editable adjustment layer above the image. Select the adjustment and change values in Properties.",
        "Use Levels to set tonal endpoints or Curves to adjust regions of the tonal range. Toggle the adjustment’s eye to compare.",
        "Use the adjustment layer’s mask to limit the effect and save an editable file before flattening."
      ], related: ["masks", "layers", "color", "raw"], target: "Window > Adjustments"),
    .init(id: "color", category: "Color & Effects", title: "Manage color profiles and depth",
      keywords: "ICC color management monitor proof gamut sRGB CMYK Lab mode 8-bit 16-bit 32-bit print soft proof",
      steps: [
        "Check the profile and color mode before you edit. Use Image › Mode for a deliberate mode or bit-depth change.",
        "Assign Profile changes the interpretation of existing values. Convert to Profile transforms values to preserve appearance where supported. Keep a copy before either operation.",
        "Choose View › Proof Setup and Proof Colors to preview represented print conditions. Confirm the profile and format before delivery."
      ], related: ["adjust", "channels", "save"], target: "View > Proof Setup"),
    .init(id: "smart", category: "Color & Effects", title: "Use Smart Objects and Smart Filters",
      keywords: "non destructive embedded linked placement SmartObject filter mask effects rasterize",
      steps: [
        "Place an embedded asset or convert eligible layers to a Smart Object from the Layer menu. Double-click the thumbnail to edit supported embedded contents.",
        "Apply an eligible filter to the Smart Object. Use the filter row to reopen its settings or the filter’s eye to compare.",
        "Keep embedded or linked source artwork available. Check the target file format and reopen a copy to validate interchange."
      ], related: ["layers", "masks", "save"], target: "Layer > Smart Objects"),
    .init(id: "raw", category: "Color & Effects", title: "Develop RAW images",
      keywords: "camera raw DNG XMP exposure highlight crop geometry upright masking radial linear HDR panorama filmstrip",
      steps: [
        "Open a supported RAW image to edit its sensor settings. Use Light and Color for global adjustments. Check the preview before committing.",
        "Press M for Masking. Press K for a Brush, L for a Linear Gradient or R for a Radial Gradient. Press N to start a new mask of the selected component type, or X to invert the selected component.",
        "Use Mask Actions to invert or duplicate an editable mask. Option-X inverts the whole group. Duplicate and Invert Mask creates a separate correction with the complementary coverage.",
        "To copy just one part of the mask, select it and choose Duplicate Component from Component Actions. Brush and gradient copies appear down and to the right. Range and detection copies retain their original coverage.",
        "Press Delete to remove the selected component. The group keeps its adjustments even after its last component is removed. Choose Entire Mask in the Component picker and press Delete to remove the whole group.",
        "Press Y to toggle the coverage overlay and V to toggle gradient handles and brush outlines. Open Mask Overlay Options to choose a different view, change the tint or opacity, or inspect the unaffected area.",
        "Click a pin on the photo to select its component. Pins from the current mask appear alongside its handles. Turn on Show Unselected Mask Pins in Mask Overlay Options to include other masks.",
        "Automatically Toggle Overlay shows coverage on a new mask and hides it when you start adjusting the image. Press Y for a manual preview or turn off the automatic behavior in Mask Overlay Options.",
        "Use Done to save eligible RAW settings or an XMP sidecar. Save Image exports developed pixels. On an RGB layer, open Filter > Camera Raw Filter and press M for Masking. G starts a Linear Gradient and J starts a Radial Gradient.",
        "In Edit Settings, choose Copy Selected Edit Settings and select Masking. Paste Edit Settings on the recipient layer, then choose Merge or Replace when it already has masks. If a feature is absent, its mask appears with a warning."
      ], related: ["raw-subject", "raw-sky", "raw-landscape", "raw-people", "raw-object", "raw-brush", "raw-luminance", "raw-color-range", "adjust", "crop", "save"], target: "File > Open…"),
    .init(id: "raw-subject", category: "Color & Effects", title: "Mask the subject or background of a RAW photo",
      keywords: "Camera Raw automatic mask subject background Apple Vision local select overlay exposure XMP",
      steps: [
        "Open a RAW photo or start Camera Raw Filter on an RGB layer. Press M for Masking. Choose Subject to isolate the foreground or Background to work outside it.",
        "Check Show Overlay and adjust Exposure, Color, or the other local controls. Use Invert to swap the selected area.",
        "Use Add, Subtract, or Intersect to refine the group with another mask. The selection stays attached to the photo as you crop."
      ], related: ["raw", "raw-object", "raw-brush", "raw-luminance", "raw-color-range", "save"]),
    .init(id: "raw-sky", category: "Color & Effects", title: "Adjust the sky in a RAW photo",
      keywords: "Camera Raw Sky local masking clouds sunset exposure overlay",
      steps: [
        "Open a RAW photo or start Camera Raw Filter on an RGB layer. Press M for Masking, and choose Sky.",
        "Check the overlay, then adjust the sky with Exposure, Color or another local control.",
        "Use the group’s Add, Subtract or Intersect menu to refine the mask. When synchronizing Masking across photos, Photato detects the sky for each recipient."
      ], related: ["raw", "raw-subject", "raw-object", "raw-brush", "save"]),
    .init(id: "raw-landscape", category: "Color & Effects", title: "Adjust parts of a RAW landscape",
      keywords: "Camera Raw Landscape sky snow architecture vegetation water ground mountains masking",
      steps: [
        "Open a RAW photo or start Camera Raw Filter on an RGB layer. Go to Masking and choose Landscape.",
        "Choose the detected features you want to edit. Leave Create Separate Masks selected to adjust each region independently. Turn it off to keep the regions in one mask.",
        "Apply local adjustments and use Add, Subtract or Intersect to refine the result."
      ], related: ["raw", "raw-sky", "raw-brush", "save"]),
    .init(id: "raw-people", category: "Color & Effects", title: "Adjust a person or facial feature in a RAW photo",
      keywords: "Camera Raw People mask portrait body skin hair clothing lips teeth eyes eyebrows",
      steps: [
        "Open a RAW photo or start Camera Raw Filter on an RGB layer. Press M for Masking, and choose People. Select a thumbnail or All People.",
        "Choose Entire Person or check the detected features you want to edit. Use Create Separate Masks to make separate adjustments.",
        "Check the overlay and set the local adjustments. Refine the mask with Add, Subtract or Intersect."
      ], related: ["raw", "raw-subject", "raw-brush", "save"]),
    .init(id: "raw-object", category: "Color & Effects", title: "Make an Objects mask on a RAW photo",
      keywords: "Camera Raw Objects Brush Rectangle Select foreground local masking",
      steps: [
        "Open a RAW photo, press M for Masking and choose Objects.",
        "Use Brush to guide selection along a part of the image. Choose Rectangle Select and drag around one or more objects.",
        "Check the overlay and adjust the local controls. Refine the group from its Add, Subtract or Intersect menu."
      ], related: ["raw", "raw-subject", "raw-brush", "masks", "save"]),
    .init(id: "raw-brush", category: "Color & Effects", title: "Paint a mask on a RAW photo",
      keywords: "Camera Raw masking brush paint erase feather size flow density auto mask option stroke XMP",
      steps: [
        "Open a RAW photo and press K to start a Brush mask. Adjust Size, Feather, Flow, and Density in Masking.",
        "Drag on the photo. Use the overlay to judge coverage and choose Exposure or another local adjustment.",
        "Select Erase or hold Option while painting in an existing Brush component. Press W to toggle Auto Mask and limit coverage by source color.",
        "Press Shift-K to add a Brush component to the selected mask. Use the Add, Subtract, or Intersect menus to choose how components combine.",
        "Press Undo to remove the last stroke. Choose Save Settings for XMP or Done to save eligible adjustments to the source."
      ], related: ["raw", "raw-luminance", "raw-color-range", "masks", "save"]),
    .init(id: "raw-luminance", category: "Color & Effects", title: "Mask a RAW photo by brightness",
      keywords: "Camera Raw luminance range shadows midtones highlights eyedropper feather intersect XMP",
      steps: [
        "Open a RAW photo. In Camera Raw, press M for Masking and choose Luminance Range.",
        "Choose Sample Brightness. Click a point for a narrow band or drag across an area. Adjust the four limits to refine the selection and its soft edges.",
        "Turn on Show Luminance Map to see source brightness in grayscale with the affected area in red. Add, Subtract, or Intersect a component to combine the range with a gradient.",
        "Adjust Exposure or another supported mask control. Choose Save Settings to reuse the recipe or Done to save eligible settings to the source."
      ], related: ["raw", "masks", "adjust", "save"]),
    .init(id: "raw-color-range", category: "Color & Effects", title: "Mask a RAW photo by color",
      keywords: "Camera Raw color range refine eyedropper chroma samples Shift Option compound XMP",
      steps: [
        "Open a RAW photo or start Camera Raw Filter on an RGB layer. Press M for Masking. Choose Color Range or press Shift-C.",
        "Click a color or drag across an area. Hold Shift to add up to five samples, or Option-click a marker to remove its sample.",
        "Use Refine to change how closely colors must match. Combine Color Range with another component with Add, Subtract, or Intersect.",
        "Photato keeps samples editable in native documents and XMP. Newly created samples use Photato metadata when a Camera Raw color model is unavailable."
      ], related: ["raw", "raw-luminance", "masks", "save"]),
    .init(id: "filters", category: "Color & Effects", title: "Apply filters and compare results",
      keywords: "filter gallery blur noise sharpen liquify vanishing point layer effect preview",
      steps: [
        "Select a pixel layer, or prepare a Smart Object when the intended filter can run as an editable Smart Filter.",
        "Choose a filter such as Gaussian Blur from Filter. If the dialog offers Preview, compare the filtered and original image at the same zoom before applying.",
        "Use Filter › Vanishing Point for supported perspective edits. For Liquify or another specialized workspace, check the preview and cancel to discard the preview changes."
      ], related: ["smart", "paint", "history"], target: "Filter"),
    .init(id: "repair", category: "Color & Effects", title: "Fill a selection or replace the sky",
      keywords: "content aware fill sky replacement retouch repair inpainting patch background",
      steps: [
        "For a repair, select the area and open Edit › Content-Aware Fill. Review the proposed fill and available output options before applying.",
        "To replace a sky, open Edit › Sky Replacement. Choose or import an image, preview the edge, and adjust edge, scale and lighting controls as needed.",
        "Use separate layers where the workspace supports them, so you can hide the new result and compare the original."
      ], related: ["selection", "paint", "ai"], target: "Edit > Content-Aware Fill…"),
    .init(id: "combine", category: "Color & Effects", title: "Merge exposures or stitch a panorama",
      keywords: "hdr merge photomerge panorama exposure bracket align geometry registration",
      steps: [
        "Use overlapping photographs for panorama stitching or different exposures of the same view for HDR. Keep the source files available.",
        "Choose File › Automate › Photomerge or Merge to HDR Pro for the native document workflows. Inspect the alignment and preview before committing.",
        "For supported RAW originals, select the photos in Camera Raw and use the merge menu. Save the new DNG as its own file so the originals remain available."
      ], related: ["raw", "crop", "save"], target: "File > Automate > Photomerge…"),
    .init(id: "history", category: "Working with Files", title: "Undo edits and recover work",
      keywords: "undo redo history recovery autosave restore revert snapshot",
      steps: [
        "Use Edit › Undo (⌘Z) to go back or Edit › Redo (⇧⌘Z) to go forward. Open Window › History to inspect recent operations.",
        "Save your editable document regularly. If the app offers a recovered document, review it, then save it under a distinct name before replacing anything.",
        "When a file needs an earlier revision, preserve your current copy before using Revert or opening a backup."
      ], related: ["workspace", "save"], lesson: "undo-and-redo", target: "Window > History"),
    .init(id: "save", category: "Working with Files", title: "Save an editable document or export a copy",
      keywords: "save as save a copy export jpeg jpg png tiff psd psb xmp photato file output print",
      steps: [
        "Save a .photato file when you need to retain Photato edits, layers and masks. Use Save As to start a separate file.",
        "Export PNG for lossless web delivery, JPEG for smaller photo files, or TIFF for supported high-depth and print workflows.",
        "For PSD or PSB interchange, save to a new file and reopen it in the destination editor. Verify represented layer types, profiles and masks before delivering."
      ], related: ["history", "color", "automation"], lesson: "export-copy", target: "File > Export"),
    .init(id: "print", category: "Working with Files", title: "Proof and print an image",
      keywords: "printer paper layout margins crop labels print pdf separations spot plates proof gamut",
      steps: [
        "Check the source profile and proof setup, then choose File › Print. Select paper size and orientation and review the page preview.",
        "Use the print controls for supported color handling, scale and output marks. Inspect the placement at the actual page size.",
        "If you need separations or spot plates, verify that the source and output represent the intended inks. Proof a copy before sending a production job."
      ], related: ["color", "channels", "save"], target: "File > Print…"),
    .init(id: "artboards", category: "Working with Files", title: "Arrange and export artboards",
      keywords: "artboard boards slices guides layout web assets multi page PDF",
      steps: [
        "Choose Artboard in the Move tool group. Create an artboard and organize the layers you want to keep inside it.",
        "Name each artboard in Layers and check its edges and layer order before delivery.",
        "Use File › Export › Artboards to Files or Artboards to PDF for represented output. Inspect the exported sizes and page order."
      ], related: ["layers", "crop", "save"], target: "File > Export > Artboards to Files…"),
    .init(id: "timeline", category: "Working with Files", title: "Work with frames and the timeline",
      keywords: "timeline animation frames video keyframes playback audio gif movie",
      steps: [
        "Open Window › Timeline and choose an available frame or video workflow. Use the timeline controls to set the playhead and inspect timing.",
        "In frame animation, review the layer visibility and duration for each frame. Preview playback before trying an export.",
        "Save the editable document first. Confirm format, frame rate and playback in the exported copy because editing and export support vary by workflow."
      ], related: ["layers", "history", "save"], target: "Window > Timeline"),
    .init(id: "automation", category: "Photato", title: "Automate a workflow",
      keywords: "workflow guide actions batch scripting API Photoshop Firefly HTTP tools network alpha",
      steps: [
        "Use Window › Actions for supported desktop recordings, or File › Automate and File › Scripts for represented batch workflows.",
        "Open Help › Photato Automation API to review the optional local HTTP server and access preferences. The API publishes document commands and accepted parameters at GET /v1/capabilities.",
        "For Firefly Photoshop API v2 clients, check the compatibility matrix for implemented endpoints. Use test copies before automating writes."
      ], related: ["save", "switching", "help-reference"], target: "Help > Photato Automation API…"),
    .init(id: "ai", category: "Photato", title: "Use optional AI tools",
      keywords: "apple intelligence machine learning local model private cloud compute vision generative fill subject background",
      steps: [
        "Check Apple Intelligence and model availability on your Mac. The workspace exposes eligible options for the current OS and hardware.",
        "Use Select Subject or Remove Background on supported source layers. Review the resulting selection or editable mask before saving.",
        "Review the selected model or provider before sending a prompt. Keep the original layer and compare generated changes at 100%."
      ], related: ["selection", "masks", "save"]),
    .init(id: "help-reference", category: "Photato", title: "Find a command or a keyboard shortcut",
      keywords: "help search shortcuts command keyboard menu tool available support reference",
      steps: [
        "Press ⌘F in this window and search a task, tool, menu name or shortcut. Select a result to read its instructions and related topics.",
        "Menu and tool entries show the current build’s bindings and whether an action is implemented. Actions may also depend on the active document and layer.",
        "Open Help › Hands-on Tutorials to replay onboarding. The Workflow Guide can display highlights for supported steps while you edit."
      ], related: ["workspace", "switching"]),
    .init(id: "photoshop-feel", category: "Getting Started", title: "Photoshop modifier keys, marching ants & 60fps floating windows",
      keywords: "modifiers space scrubby zoom marching ants cursor accepts first mouse floating child windows about card splash shortcuts tear off",
      steps: [
        "Every tool updates its cursor immediately on hover (with precision gunsight cursors and Spectrum-blue active highlights) and executes on the very first click, whether the document is docked or floating.",
        "Selection tools display live 60fps 4px black-and-white marching ants from the first pixel dragged. Hold Shift to constrain 1:1 or Add, Option to center or Subtract, and Shift+Option to Intersect.",
        "Hold Space to pan temporarily, Space+⌘ to Scrubby Zoom in, Space+⌘+⌥ to Scrubby Zoom out, ⌘ for temporary Move, Option while painting for temporary Eyedropper, [ and ] for logarithmic brush size, Shift+[ and Shift+] for hardness, and ⌥Delete / ⌘Delete to fill with Foreground / Background.",
        "Tear off any document tab in one continuous 60fps drag to float it, redock cleanly in the top 32pt tab strip, and restore minimized floating windows from the Dock icon. Launch splash holds solid for 3 seconds and dismisses immediately on any tap, click, or keypress. The About card drags anywhere and closes on click inside, click outside, or Esc."
      ], related: ["workspace", "selection", "switching"], lesson: "float-and-compare"),
    .init(id: "drag-drop-formats", category: "Working with Files", title: "Drag & drop 50+ formats onto the Desktop or Dock icon",
      keywords: "drag drop dock desktop icon open with formats psd psb raw png jpg tiff exr webp svg pdf jsx js atn 8bf plugin aco ase acb abr grd pat cube 3dl icc russet",
      steps: [
        "Drag any supported file directly onto the Photato Desktop icon or Dock icon (both while Photato is running and from a cold launch; the startup splash dismisses immediately).",
        "Images & Projects: .photato, .pcswift, .russet, .pcraft, .psd, .psb, PNG, JPEG, TIFF, WebP, GIF, BMP, TGA, QOI, ICO, JXL, HEIC/HEIF, AVIF, EXR, HDR, PDF, SVG/EPS/AI, DICOM, video timelines, and 20 Camera RAW formats.",
        "Scripts, Actions & Plugins: .jsx/.js/.jsxbin ExtendScripts execute immediately in your workspace; .atn and .photatoactions load or play in Actions; .8bf/.plugin/.ccx plugins run on the active document or install to Photato Plugins.",
        "Presets, LUTs & Profiles: .abr brushes, .grd gradients, .pat patterns, .photatoshapes, .aco/.ase/.acb swatches and Adobe Color Books, .cube/.3dl/.look/.csp 3D LUTs (attached as live Color Lookup layers), and .icc/.icm profiles load automatically."
      ], related: ["save", "scripting-and-plugins", "adobe-atn"], lesson: "drag-drop-formats", target: "File > Open…"),
    .init(id: "scripting-and-plugins", category: "Photato", title: "Photoshop ExtendScript (.jsx + ScriptUI), UXP & .8bf Plugins",
      keywords: "extendscript jsx js jsxbin scriptui include evalfile file folder uxp batchplay imaging storage 8bf plugin rosetta",
      steps: [
        "Open or drop any Photoshop .jsx / .js script via File › Scripts › Browse…, File › Open (⌘O), Finder Open With, or Dock drag-and-drop. Photato supports recursive #include / //@include / $.evalFile, real File & Folder disk I/O with native OS file panels, multi-document app.documents sessions, and interactive AppKit ScriptUI dialogs (new Window).",
        "Run UXP plugins with batchPlay, HTML <script src>, photoshop.imaging, and uxp.storage.localFileSystem from Plugins › Manage Plugins…",
        "Execute native Apple Silicon and x86_64 Adobe .8bf FilterRecord C-ABI plugins via Photato's built-in Rosetta 2 out-of-process worker bridge (64/64 bit-exact)."
      ], related: ["automation", "drag-drop-formats", "adobe-atn"], lesson: "run-extendscript", target: "File > Scripts > Browse…"),
    .init(id: "adobe-atn", category: "Working with Files", title: "Play, record & export Adobe Photoshop .atn v16 action files",
      keywords: "actions atn v16 export photoshop binary action playback automation batch panosfx",
      steps: [
        "Open Window › Actions and click Play .atn… (or drag any .atn file directly onto the Photato Desktop or Dock icon).",
        "Photato parses and exports Adobe binary v16 Action Descriptors natively (11/11 PanosFX packs = 132 actions, 7,109 steps verified) and executes each action as a single undoable step (⌘Z reverts the entire action).",
        "Export recorded actions to standard Photoshop .atn v16 binaries or .photatoactions JSON libraries alongside full HTTP /v1 and Adobe /v2 automation."
      ], related: ["automation", "scripting-and-plugins", "save"], lesson: "play-atn-action", target: "Window > Actions"),
    .init(id: "color-books-hdr-luts", category: "Color & Effects", title: "Adobe Color Books (.acb), 3D LUTs & macOS EDR HDR Output",
      keywords: "acb color book pantone ral spot swatches edr hdr 10-bit float 32-bit lut cube 3dl camera raw pv5",
      steps: [
        "Drop or import any Adobe .acb Color Book (12/12 live PS 2026 books = 5,243 colors verified) alongside built-in royalty-free RAL Classic and Open Studio Spot books.",
        "Drag any .cube, .3dl, .look, or .csp 3D LUT onto Photato (or choose Layer › New Adjustment Layer › Color Lookup…) for trilinear or tetrahedral non-destructive grading.",
        "Edit unclamped 32-bit float HDR and 16-bit images with macOS EDR 10-bit/32-bit extended dynamic range display output and calibrated PV5 Camera Raw tone curves."
      ], related: ["color", "drag-drop-formats", "save"], lesson: "apply-color-lut", target: "Layer > New Adjustment Layer > Color Lookup…"),
    .init(id: "apple-silicon-performance", category: "Photato", title: "Apple Silicon Metal GPU, Heterogeneous UMA & Instant Paste",
      keywords: "metal gpu apple silicon m1 m2 m3 m4 m5 uma median neon fast paste colorsync benchmark speed performance",
      steps: [
        "Photato drives Apple Silicon (M1 through M5+) with compact uchar4/ushort4 O(1) sliding-window Metal shaders, single-MTLCommandBuffer GPU-resident ExtendScript batching, and an 800 GB/s hardware blit source cache.",
        "Heavy Median filtering runs concurrently across both GPU threadgroup SRAM and all CPU cores over a single zero-copy Unified Memory buffer, completing the 12.2 MP 155-pass benchmark in 24.85 s (8.80x faster than Photoshop 27.2.0 at 64.01 dB PSNR).",
        "Copy/Paste uses SIMD 64-row ColorSync Display P3 to sRGB strips with zero-copy in-memory clipboard caching (46.7 ms for 3 MP), and Layer Styles composite with alpha-aware Porter-Duff math even when the Background layer is hidden."
      ], related: ["ai", "scripting-and-plugins", "russet-interchange"]),
    .init(id: "reduce-noise-gradients", category: "Color & Effects", title: "Calibrated Reduce Noise, AI Denoise/Sharpen & Noise Gradients",
      keywords: "reduce noise ai denoise sharpen preview bilateral chroma jpeg artifacts noise gradient rgb hsb lab smoothness",
      steps: [
        "Choose Filter › Noise › Reduce Noise… for Photoshop-calibrated luminance denoising (Strength 0–10), Preserve Details, Reduce Color Noise (chroma bilateral), Sharpen Details, and Remove JPEG Artifact.",
        "Use AI Denoise and AI Sharpen with live on-canvas Preview before committing, and Hybrid BiRefNet-Lite + Apple Vision for crisp Remove Background and Select Subject masks.",
        "Choose the Gradient tool (G) or Layer › New Fill Layer › Gradient… to author both Solid (Classic, Perceptual Oklab, Linear) and Noise (RGB, HSB, Lab with Roughness, Restrict Colors, and Add Transparency) gradients."
      ], related: ["filters", "adjust", "ai"], lesson: "remove-background-ai", target: "Filter > Noise > Reduce Noise…"),
    .init(id: "russet-interchange", category: "Photato", title: "Cross-platform interchange with Russet & 7/7 live PS PSD/PSB round-trip",
      keywords: "russet rust cross-platform windows linux macos photato psd psb round trip interchange",
      steps: [
        "Photato (.photato), Russet (.russet), and Photoshop (.psd / .psb) documents round-trip seamlessly across Photato (macOS Swift + Metal), Russet (macOS AppKit, Windows Win32, Linux GTK4), and live Adobe Photoshop 27.2.0 (7/7 bidirectional round-trip verified).",
        "Editable warped TySh/Txt2 text (preserving cached appearance for missing fonts), nested Smart Objects (SoLd/lnk2/FEid), multi-lfx2 Layer Styles (including Bevel & Emboss and transparent-backdrop compositing), live Vector Shapes (vogk/vmsk), Artboards, Spot channels, and PSB v2 retain full fidelity."
      ], related: ["save", "drag-drop-formats", "adobe-atn", "photato-kit-sync"]),
    .init(id: "workflow-macro-export", category: "Photato", title: "Live Workflow Recorder: Export to .jsx, Python & curl",
      keywords: "workflow macro recorder export extendscript jsx python requests curl bash automation script",
      steps: [
        "Work normally in Photato; the built-in Workflow Macro Recorder captures document commands and parameters automatically.",
        "Choose File › Export › Export Workflow Script (.jsx / Python / curl)… and pick a filename ending in .jsx (Adobe ExtendScript), .py (Python requests targeting the local REST API), or .sh (curl shell script).",
        "Run the exported .jsx script inside Photato, Russet, or Adobe Photoshop, or execute the Python/curl scripts against Photato's local loopback API at $0 per call."
      ], related: ["automation", "scripting-and-plugins", "photato-kit-sync"], lesson: "export-workflow-macro", target: "File > Export > Export Workflow Script (.jsx / Python / curl)…"),
    .init(id: "raw-ai-smart-layers", category: "Color & Effects", title: "Non-Destructive RAW & Local AI Smart Layers",
      keywords: "smart layer raw smart parameters camera raw ai mask birefnet skyseg people non destructive re-edit threshold feather invert",
      steps: [
        "Store editable Camera Raw develop recipes (RawSmartParameters: exposure, contrast, highlights, shadows, temperature, tint, vibrance, saturation, clarity, noise reduction) directly alongside immutable original source pixels.",
        "Store editable Local AI mask recipes (AiMaskSmartParameters: BiRefNet, SkySeg, People, threshold, feather, expand, invert, preserve edges) so you can re-refine masks anytime without degrading source quality.",
        "Re-open or tweak parameters non-destructively at any point; Photato re-evaluates cleanly from the original source surface."
      ], related: ["raw", "smart", "ai"], lesson: "raw-ai-smart-layers", target: "Filter > Camera Raw Filter…"),
    .init(id: "photato-kit-sync", category: "Photato", title: "Portable .photato-kit Cross-App Sync with Russet",
      keywords: "photato-kit kit sync export import presets workspace brushes shortcuts actions lut russet cross-app",
      steps: [
        "Choose File › Export › Export Cross-App Kit (.photato-kit)… to save your workspace layout, keyboard shortcuts, active brushes, recorded workflow actions, and LUT references into one canonical JSON .photato-kit package.",
        "Import that exact .photato-kit file into Russet (macOS, Windows, or Linux) or another Mac running Photato via File › Export › Import Cross-App Kit (.photato-kit)…",
        "Both Photato (Swift) and Russet (Rust) share format version 1 identically so your studio environment travels anywhere with zero cloud account."
      ], related: ["russet-interchange", "workflow-macro-export", "workspace"], lesson: "sync-photato-kit", target: "File > Export > Export Cross-App Kit (.photato-kit)…"),
    .init(id: "whats-new-diagnostics-recovery", category: "Photato", title: "What's New, Smart Updater, Diagnostics Bundle & Crash Recovery",
      keywords: "whats new changelog update updater build number developer id signed diagnostics bundle clipboard zero pixel crash recovery restore unsaved banner",
      steps: [
        "After a fresh install or update, Photato automatically displays the What's New dialog highlighting both the Latest Build and Previous Build in separate sections. Check 'Don't show this again' anytime, or reopen it from Help › What's New…",
        "Choose Help › Copy Diagnostics Bundle to copy app version, build, macOS version, Metal GPU working set, memory footprint, and active document metadata to the clipboard with zero pixel data.",
        "If Photato ever exits unexpectedly with unsaved work, a non-blocking 'Restore Unsaved Documents' banner appears automatically across the top of the workspace on next launch. GitHub Releases updates compare both SemVer and Build number and can be toggled in Settings › Updates."
      ], related: ["history", "apple-silicon-performance", "help-reference"], lesson: "diagnostics-and-recovery", target: "Help > Copy Diagnostics Bundle"),
    .init(id: "workflow-flowchart", category: "Photato", title: "Workflow Flowchart, AI Builder, Axon Steps & Script/Action Runner GUI",
      keywords: "script studio action runner gui jsx atn axon flow.json param slider preview flowchart workflow node graph builder ai workflow builder voice microphone dictation smart suggestions top 3 variable animated walkthrough automation",
      steps: [
        "Choose File › Scripts › Script & Action Studio… (or click Script GUI… inside Workflow Flowchart) to run Photoshop Actions (.atn), ExtendScript (.jsx), Axon Kernel scripts (.axon), and Flowchart scripts (.flow.json) through an interactive Parameter GUI. Any // @param annotation, top-level JS variable, Axon op parameter, or Flowchart Variable automatically renders as a live slider, toggle, or dropdown with live Preview.",
        "Choose Window › Workflow Flowchart… to build visual node graphs with Bezier wires, live Variables, toggle-able Top-3 Smart Path Suggestions, and the optional AI Workflow Builder (live typing + lazy Voice Microphone whose permissions are requested only when clicked).",
        "Need an effect beyond standard Action steps (for example 'Make this look like Van Gogh', 'Make this look like Van Gogh on LSD', or 'Van Gogh and Giger')? Click Create Axon to derive compiled kernel code ONCE via your app AI Settings (or Local AI Compiler), inspect the live Preview and compiled Axon code (no prompt stored), and stack multiple Axons per workflow with 0 AI calls on run.",
        "Click Run with GUI Settings or Run Flow to apply as a single undoable edit (⌘Z), save custom scripts to disk, or export runnable ExtendScript (.jsx)."
      ], related: ["workflow-macro-export", "automation", "scripting-and-plugins", "look-dna-studio"], lesson: "build-workflow-flowchart", target: "Window > Workflow Flowchart…"),
    .init(id: "look-dna-studio", category: "Photato", title: "Look DNA Studio: Reverse-Engineer Any Reference Look",
      keywords: "look dna color match grade lut cube 3d lut split tone halation film grain swatches harmony reference flowchart reverse engineer",
      steps: [
        "Choose Image › Adjustments › Look DNA Studio… (or click Look DNA… inside Workflow Flowchart) to open the reverse-engineering grading studio.",
        "Pick one of the 4 built-in studio looks (Teal & Amber Cinema, Kodak Portra Warmth, Cyberpunk Neon Noir, Crisp Editorial B&W) or click Load Reference… to analyze any photo or film still from disk.",
        "Inspect the extracted 5-zone color harmony swatches, scrub the live Before/After split-swipe preview, and tweak Strength, Exposure, Contrast, Saturation, Temperature, Tint, Halation Bloom, and Film Grain in real time.",
        "Click Open in Flowchart to turn the look into a transparent editable node graph (complete with a live golden Variable), click Export .cube LUT to save a standard 17x17x17 3D LUT, or click Apply Look DNA to commit cleanly in one undo step (⌘Z)."
      ], related: ["workflow-flowchart", "camera-raw-studio", "save"], lesson: "look-dna-studio", target: "Image > Adjustments > Look DNA Studio…"),
  ]

  @MainActor static func reference(in menu: NSMenu?) -> [PhotatoHelpTopic] {
    func visit(_ menu: NSMenu) -> [PhotatoHelpTopic] {
      menu.items.flatMap { item -> [PhotatoHelpTopic] in
        guard !item.isHidden, !item.isSeparatorItem else { return [] }
        if let submenu = item.submenu, !submenu.items.isEmpty { return visit(submenu) }
        guard let path = item.identifier?.rawValue, path.contains(" > ") else { return [] }
        let key = shortcut(item.keyEquivalent, modifiers: item.keyEquivalentModifierMask)
        let aliases = (PhotoshopMenuCatalog.alternativeShortcuts[path] ?? []).compactMap {
          shortcut($0.key, modifiers: $0.modifiers)
        }
        let keys = ([key].compactMap { $0 } + aliases).joined(separator: " or ")
        return [.init(id: "menu:" + path, category: "Menu Reference", title: item.title,
          keywords: "shortcut keyboard " + (item.action == nil ? "unavailable" : "available"),
          steps: [item.action == nil
            ? "This menu item is listed for reference and is unavailable in this build."
            : "Use this command from the listed menu. Availability can depend on the active document, tool or selection."],
          related: ["help-reference"], target: path, shortcut: keys.isEmpty ? nil : keys, available: item.action != nil)]
      }
    }
    let menus = menu.map(visit) ?? []
    let tools: [PhotatoHelpTopic] = WorkspaceCatalog.tools.map { tool in
      let available = tool.native != nil
      let summary = available
        ? "Select this tool in the left toolbar. Right-click its group to find related tools and use the options across the top to control it."
        : "This tool is listed for reference and is unavailable in this build."
      let keywords = available ? "toolbar shortcut available" : "toolbar shortcut unavailable"
      let binding = tool.shortcut.isEmpty ? nil : tool.shortcut
      return PhotatoHelpTopic(id: "tool:" + tool.id, category: "Tool Reference", title: tool.title,
        keywords: keywords, steps: [summary], related: ["workspace"], shortcut: binding, available: available)
    }
    var seen = Set<String>()
    return (menus + tools).filter { seen.insert($0.id).inserted }
  }

  private static func shortcut(_ key: String, modifiers: NSEvent.ModifierFlags) -> String? {
    guard !key.isEmpty else { return nil }
    let map: [String: String] = ["\u{1b}": "Esc", "\r": "Return", "\u{7f}": "Delete", " ": "Space",
      "\u{f700}": "↑", "\u{f701}": "↓", "\u{f702}": "←", "\u{f703}": "→"]
    let text = map[key] ?? key.unicodeScalars.first.map { scalar in
      (0xf704...0xf726).contains(scalar.value) ? "F\(scalar.value - 0xf703)" : key.uppercased()
    } ?? key
    let symbols: [(NSEvent.ModifierFlags, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
    return symbols.filter { modifiers.contains($0.0) }.map(\.1).joined() + text
  }

  static var capabilities: [String: Any] {
    ["menu": "Help > Photato Help…",
     "tutorialMenu": "Help > Hands-on Tutorials…",
     "onboardingPaths": ["Switch from Photoshop", "Learn image editing"],
     "topics": topics.map { topic -> [String: Any] in
       ["id": topic.id, "category": topic.category, "title": topic.title,
        "steps": topic.steps, "related": topic.related]
     },
     "scope": "Read-only help topics. Desktop onboarding, search and highlighting run locally."]
  }
}
