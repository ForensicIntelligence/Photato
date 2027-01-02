import AppKit
import PhotoCraftCore

@MainActor extension AppDelegate {
  /// Bind only implemented operations. Unavailable commands remain visible and disabled.
  func installPhotoshopMenus() {
    var actions: [String: Selector] = [
      "Select > Find Layers": #selector(findLayers),
      "Select > Isolate Layers": #selector(isolateLayers),
      "Layer > Arrange > Bring to Front": #selector(arrangeLayerStack(_:)),
      "Layer > Arrange > Bring Forward": #selector(arrangeLayerStack(_:)),
      "Layer > Arrange > Send Backward": #selector(arrangeLayerStack(_:)),
      "Layer > Arrange > Send to Back": #selector(arrangeLayerStack(_:)),
      "Layer > Arrange > Reverse": #selector(arrangeLayerStack(_:)),
      "Filter > Last Filter": #selector(repeatLastFilter(_:)),
      "File > File Info…": #selector(fileInfoDialog),
      "Image > Apply Image…": #selector(applyImageDialog),
      "Image > Image Rotation > Arbitrary…": #selector(rotateArbitraryCanvas),
      "Image > Calculations…": #selector(calculationsDialog),
      "Image > Variables > Define…": #selector(defineVariables),
      "Image > Variables > Data Sets…": #selector(editVariableDataSets),
      "Image > Apply Data Set…": #selector(applyVariableDataSet),
      "File > Import > Variable Data Sets…": #selector(importVariableDataSets),
      "File > Export > Data Sets as Files…": #selector(exportVariableDataSets),
      "File > Print…": #selector(printDocument),
      "File > Print One Copy": #selector(printOneCopy),
      "Layer > Rasterize > Shape": #selector(rasterizeShape),
      "Layer > Rasterize > Fill Content": #selector(rasterizeFillContent),
      "Layer > Rasterize > Vector Mask": #selector(rasterizeVectorMask),
      "Edit > Find and Replace Text…": #selector(findReplaceText),
      "Type > Warp Text…": #selector(warpType),
      "Window > Styles": #selector(stylesPanel),
      "Window > Character": #selector(characterPanel),
      "Window > Paragraph": #selector(paragraphPanel),
      "Type > Panels > Character Panel": #selector(characterPanel),
      "Type > Panels > Paragraph Panel": #selector(paragraphPanel),
      "Window > Glyphs": #selector(showGlyphs),
      "Type > Panels > Glyphs Panel": #selector(showGlyphs),
      "Type > Orientation > Horizontal": #selector(horizontalType),
      "Type > Orientation > Vertical": #selector(verticalType),
      "Type > OpenType > Standard Ligatures": #selector(toggleTypeFeature(_:)),
      "Type > OpenType > Contextual Alternates": #selector(toggleTypeFeature(_:)),
      "Type > OpenType > Discretionary Ligatures": #selector(toggleTypeFeature(_:)),
      "Type > OpenType > Swash": #selector(toggleTypeFeature(_:)),
      "Type > OpenType > Oldstyle": #selector(toggleTypeFeature(_:)),
      "Type > OpenType > Stylistic Alternates": #selector(toggleTypeFeature(_:)),
      "Type > OpenType > Titling Alternates": #selector(toggleTypeFeature(_:)),
      "Type > OpenType > Ornaments": #selector(toggleTypeFeature(_:)),
      "Type > OpenType > Ordinals": #selector(toggleTypeFeature(_:)),
      "Type > OpenType > Fractions": #selector(toggleTypeFeature(_:)),
      "Window > Shapes": #selector(showShapes),
      "Edit > Define Custom Shape…": #selector(defineCustomShape),
      "Layer > New > Frame from Layers…": #selector(frameFromLayers),
      "Layer > New > Convert to Frame": #selector(convertToFrame),
      "Layer > New > Artboard…": #selector(newArtboard),
      "Layer > New > Artboard from Group": #selector(artboardFromGroup),
      "Layer > New > Artboard from Layers…": #selector(artboardFromLayers),
      "View > Fit Artboard on Screen": #selector(fitArtboard),
      "View > Show > Artboard Names": #selector(toggleArtboardNames),
      "View > Show > Guides": #selector(toggleCanvasGuides),
      "View > Show > Canvas Guides": #selector(toggleCanvasGuides),
      "View > Guides > New Guide…": #selector(newCanvasGuide),
      "View > Guides > New Guide Layout…": #selector(newCanvasGuideLayout),
      "View > Guides > Edit Selected Guides": #selector(editCanvasGuides),
      "View > Guides > Clear Guides": #selector(clearAllGuides),
      "View > Guides > Clear Canvas Guides": #selector(clearCanvasGuides),
      "View > Guides > Clear Selected Guides": #selector(clearSelectedCanvasGuides),
      "View > Guides > New Guides From Shape": #selector(newGuidesFromShape),
      "View > Guides > Lock Guides": #selector(lockCanvasGuides),
      "View > Snap": #selector(toggleSnapping),
      "View > Snap To > Guides": #selector(toggleGuideSnap),
      "View > Show > Artboard Guides": #selector(toggleArtboardGuides),
      "View > Guides > Clear Selected Artboard Guides": #selector(clearArtboardGuides),
      "Window > Layer Comps": #selector(showLayerComps),
      "File > Export > Layer Comps to Files…": #selector(exportLayerCompFiles),
      "File > Export > Layer Comps to PDF…": #selector(exportLayerCompPDF),
      "File > Export > Color Lookup Tables…": #selector(exportColorLookupTables),
      "File > Export > Paths to Illustrator…": #selector(exportPathsToIllustrator),
      "File > Export > Artboards to Files…": #selector(exportArtboardFiles),
      "File > Export > Artboards to PDF…": #selector(exportArtboardPDF),
      "File > Automate > Batch…": #selector(showBatch),
      "File > Automate > Fit Image…": #selector(fitImage),
      "Layer > Video Layers > New Blank Video Layer": #selector(newBlankVideoLayer),
      "Layer > Video Layers > New Video Layer from File…": #selector(newVideoLayer),
      "Window > Timeline": #selector(showTimeline),
      "Window > Actions": #selector(showActions),
      "Window > Brush Settings": #selector(showBrushSettings),
      "Window > Brushes": #selector(showBrushes),
      "Edit > Define Brush Preset…": #selector(defineBrushPreset),
      "Photato > About Photato…": #selector(about),
      "Photato > Check for Updates…": #selector(checkForUpdates),
      "Photato > Settings… > General…": #selector(generalPlacementPreferences),
      "Photato > Settings… > File Handling…": #selector(fileHandlingPreferences),
      "Photato > Settings… > Camera Raw…": #selector(cameraRawPreferences),
      "Edit > Color Settings…": #selector(colorSettingsDialog),
      "Edit > Keyboard Shortcuts…": #selector(showKeyboardShortcuts),
      "Edit > Menus…": #selector(showMenuAppearance),
      "Window > Workspace > Keyboard Shortcuts & Menus…": #selector(showKeyboardShortcuts),
      "Edit > Customize Save Dialog File Formats": #selector(customizeSaveDialogFileFormats),
      "Photato > Hide Photato": #selector(hide),
      "Photato > Hide Others": #selector(hideOthers),
      "Photato > Show All": #selector(showAllApplications),
      "Photato > Quit Photato": #selector(quit),
      "File > New…": #selector(newFile),
      "File > New from Clipboard": #selector(newFromClipboard),
      "File > Open…": #selector(openFile),
      "File > Scripts > Load Files into Stack…": #selector(loadImageStack),
      "File > Scripts > Statistics…": #selector(imageStatistics),
      "File > Import > Video Frames to Layers…": #selector(videoFramesToLayers),
      "File > Scripts > Image Processor…": #selector(imageProcessor),
      "File > Scripts > Script Events Manager…": #selector(showScriptEvents),
      "File > Scripts > Delete All Empty Layers": #selector(deleteEmptyLayers),
      "File > Scripts > Flatten All Layer Effects": #selector(flattenAllLayerEffects),
      "File > Scripts > Flatten All Masks": #selector(flattenAllMasks),
      "Edit > Toggle Last State": #selector(toggleLastState),
      "Edit > Fade…": #selector(fadeDialog),
      "Edit > Purge > Clipboard": #selector(purgeCommand(_:)),
      "Edit > Purge > Histories": #selector(purgeCommand(_:)),
      "Edit > Purge > All": #selector(purgeCommand(_:)),
      "Edit > Purge > Video Cache": #selector(purgeCommand(_:)),
      "Edit > Transform > Again": #selector(transformAgain),
      "Edit > Transform > Split Warp Horizontally": #selector(splitWarpHorizontally),
      "Edit > Transform > Split Warp Vertically": #selector(splitWarpVertically),
      "Edit > Transform > Split Warp Crosswise": #selector(splitWarpCrosswise),
      "Edit > Transform > Remove Warp Split": #selector(removeWarpSplit),
      "Image > Adjustments > Brightness/Contrast…": #selector(brightnessContrastDialog),
      "Image > Trap…": #selector(trapDialog),
      "Layer > New Adjustment Layer > Brightness/Contrast…": #selector(newBrightnessContrastLayer),
      "Layer > Delete > Hidden Layers": #selector(deleteHiddenLayers),
      "Layer > Layer Style > Create Layer": #selector(createStyleLayer),
      "Layer > Layer Style > Hide All Effects": #selector(toggleAllLayerEffects),
      "Layer > Layer Style > Scale Effects…": #selector(scaleLayerEffectsDialog),
      "Layer > Rasterize > All Layers": #selector(rasterizeAllLayers),
      "Layer > Combine Shapes > Unite Shapes": #selector(combineShapesCommand(_:)),
      "Layer > Combine Shapes > Subtract Front Shape": #selector(combineShapesCommand(_:)),
      "Layer > Combine Shapes > Unite Shapes at Overlap": #selector(combineShapesCommand(_:)),
      "Layer > Combine Shapes > Subtract Shapes at Overlap": #selector(combineShapesCommand(_:)),
      "Layer > Matting > Color Decontaminate…": #selector(colorDecontaminateDialog),
      "Layer > Matting > Defringe…": #selector(defringeDialog),
      "Layer > Matting > Remove Black Matte": #selector(removeBlackMatte),
      "Layer > Matting > Remove White Matte": #selector(removeWhiteMatte),
      "Select > Grow": #selector(growSelection),
      "Select > Similar": #selector(similarSelection),
      "File > Automate > Crop and Straighten Photos": #selector(cropAndStraightenPhotos),
      "File > Automate > Contact Sheet II…": #selector(contactSheet),
      "File > Automate > Photomerge…": #selector(photomerge),
      "File > Automate > Merge to HDR Pro…": #selector(hdrMerge),
      "File > Place Embedded…": #selector(placeEmbedded),
      "File > Place Linked…": #selector(placeLinked),
      "File > Package…": #selector(packageLinkedSmartObjects),
      "Layer > Smart Objects > Embed All Linked": #selector(embedAllLinkedSmartObjects),
      "Layer > Smart Objects > Reveal in Finder": #selector(revealLinkedSmartObject),
      "Layer > Smart Objects > Update Modified Content": #selector(updateLinkedSmartObject),
      "Layer > Smart Objects > Update All Modified Content": #selector(updateAllLinkedSmartObjects),
      "Layer > Smart Objects > Relink to File…": #selector(relinkSmartObject),
      "Layer > Smart Objects > Embed Linked": #selector(embedLinkedSmartObject),
      "Layer > Smart Objects > Convert to Linked…": #selector(convertLinkedSmartObject),
      "Layer > Smart Objects > Convert to Smart Object": #selector(convertSmartObject),
      "Layer > Smart Objects > Convert to Layers": #selector(convertSmartObjectToLayers),
      "Filter > Convert for Smart Filters": #selector(convertSmartObject),
      "Layer > Smart Filter > Disable Smart Filters": #selector(smartFilterCommand(_:)),
      "Layer > Smart Filter > Delete Filter Mask": #selector(smartFilterCommand(_:)),
      "Layer > Smart Filter > Disable Filter Mask": #selector(smartFilterCommand(_:)),
      "Layer > Smart Filter > Clear Smart Filters": #selector(smartFilterCommand(_:)),
      "Layer > Smart Objects > New Smart Object via Copy": #selector(independentSmartObjectCopy),
      "Layer > Smart Objects > Edit Contents": #selector(editSmartObjectContents),
      "Layer > Smart Objects > Reset Transform": #selector(resetSmartObjectTransform),
      "Layer > Smart Objects > Replace Contents…": #selector(replaceSmartObjectContents),
      "Layer > Smart Objects > Export Contents…": #selector(exportSmartObjectContents),
      "Layer > Rasterize > Smart Object": #selector(rasterize),
      "File > Place Image…": #selector(place),
      "File > Close": #selector(closeWindow),
      "File > Close All": #selector(closeAllDocuments),
      "File > Close Others": #selector(closeOtherDocuments),
      "File > Save": #selector(save),
      "File > Save As…": #selector(saveAs),
      "File > Save a Copy…": #selector(saveCopy),
      "File > Revert": #selector(revertFile),
      "File > Export > Render Video…": #selector(renderVideo),
      "File > Export > Export As…": #selector(export),
      "File > Export > Layers to Files…": #selector(exportLayersToFiles),
      "File > Export > Quick Export as PNG": #selector(quickExportAssets),
      "File > Export > Export Preferences…": #selector(exportPreferences),
      "Layer > Export As…": #selector(exportLayerAssets),
      "Layer > Quick Export as PNG": #selector(quickExportLayerAssets),
      "File > Export > Export Layers to PSD…": #selector(exportPSD),
      "Edit > Undo": #selector(undo),
      "Edit > Redo": #selector(redo),
      "Edit > Cut": #selector(NSText.cut(_:)),
      "Edit > Copy": #selector(NSText.copy(_:)),
      "Edit > Copy Merged": #selector(copyMerged),
      "Edit > Paste": #selector(NSText.paste(_:)),
      "Edit > Paste Special > Paste in Place": #selector(pasteInPlace),
      "Edit > Paste Special > Paste Into": #selector(pasteInto),
      "Edit > Paste Special > Paste Outside": #selector(pasteOutside),
      "Edit > Clear": #selector(clear),
      "Edit > Auto-Align Layers…": #selector(autoAlignLayers),
      "Edit > Auto-Blend Layers…": #selector(autoBlendLayers),
      "Edit > Content-Aware Fill…": #selector(contentAwareFill),
      "Edit > Generative Fill…": #selector(generativeFill),
      "Edit > Generate Image…": #selector(generateImage),
      "Edit > Prompt to Edit…": #selector(promptToEdit),
      "Edit > Content-Aware Scale": #selector(contentAwareScale),
      "Edit > Fill…": #selector(fillDialog),
      "Edit > Stroke…": #selector(strokeSelectionDialog),
      "Edit > Free Transform": #selector(freeTransform),
      "Filter > Vanishing Point…": #selector(vanishingPoint),
      "Edit > Transform > Warp": #selector(warpLayer),
      "Layer > Smart Objects > Warp": #selector(warpSmartObject),
      "Edit > Transform > Scale": #selector(transformScaleMode),
      "Edit > Transform > Rotate": #selector(transformRotateMode),
      "Edit > Transform > Rotate 180°": #selector(rotateLayer180),
      "Edit > Transform > Rotate 90° Clockwise": #selector(rotateLayerCW),
      "Edit > Transform > Rotate 90° Counter Clockwise": #selector(rotateLayerCCW),
      "Edit > Transform > Flip Horizontal": #selector(flipH),
      "Edit > Transform > Flip Vertical": #selector(flipV),
      "Edit > Define Pattern…": #selector(definePattern),
      "Photato > Generated Results…": #selector(generatedResults),
      "Edit > Create with Apple Intelligence…": #selector(ai),
      "Image > Adjustments > Levels…": #selector(levels),
      "Image > Adjustments > Curves…": #selector(curves),
      "Image > Adjustments > Hue/Saturation…": #selector(hueSaturation),
      "Image > Adjustments > Exposure…": #selector(exposureAdjustment),
      "Image > Adjustments > Vibrance…": #selector(vibrance),
      "Image > Adjustments > Black & White…": #selector(blackWhite),
      "Image > Adjustments > Photo Filter…": #selector(photoFilter),
      "Image > Adjustments > Channel Mixer…": #selector(channelMixer),
      "Image > Adjustments > Color Lookup…": #selector(colorLookup),
      "Image > Adjustments > Selective Color…": #selector(selectiveColor),
      "Image > Adjustments > Color Balance…": #selector(colorBalance),
      "Image > Adjustments > Posterize…": #selector(posterize),
      "Image > Adjustments > Threshold…": #selector(threshold),
      "Image > Adjustments > Gradient Map…": #selector(gradientMap),
      "Image > Adjustments > Desaturate": #selector(desaturate),
      "Image > Adjustments > Invert": #selector(invertPixels),
      "Image > Auto Tone": #selector(autoTone),
      "Image > Auto Contrast": #selector(autoContrast),
      "Image > Auto Color": #selector(autoColor),
      "Image > Image Size…": #selector(imageSize),
      "Image > Generative Upscale…": #selector(generativeUpscale),
      "Image > Canvas Size…": #selector(canvasSize),
      "Image > Crop": #selector(crop),
      "Layer > New > Layer…": #selector(newLayer),
      "Layer > New > Background from Layer":#selector(backgroundLayerConversion),
      "Layer > New > Group…": #selector(newGroup),
      "Layer > New > Group from Layers…": #selector(groupFromLayers),
      "Layer > New > Layer Via Copy": #selector(layerViaCopy),
      "Layer > New > Layer Via Cut": #selector(layerViaCut),
      "Layer > Merge Layers": #selector(mergeLayers),
      "Layer > Merge Visible": #selector(mergeVisible),
      "Image > Trim…": #selector(trimImage),
      "Image > Reveal All": #selector(revealAll),
      "Image > Duplicate…": #selector(duplicateDocument),
      "Layer > Flatten Image": #selector(flattenImage),
      "Layer > Duplicate Layer…": #selector(duplicate),
      "Layer > Rename Layer…": #selector(renameLayer),
      "Layer > Lock Layers…": #selector(lockLayers),
      "Layer > Hide Layers": #selector(toggleLayerVisibility),
      "Layer > Delete > Layer": #selector(delete),
      "Layer > New Fill Layer > Solid Color…": #selector(newSolidColor),
      "Layer > New Fill Layer > Gradient…": #selector(newGradientFill),
      "Layer > New Fill Layer > Pattern…": #selector(newPatternFill),
      "Layer > New Adjustment Layer > Color and vibrance…": #selector(newColorVibrance),
      "Layer > New Adjustment Layer > Light…": #selector(newLight),
      "Layer > New Adjustment Layer > Clarity and dehaze…": #selector(newClarityDehaze),
      "Layer > New Adjustment Layer > Grain…": #selector(newGrain),
      "Layer > New Adjustment Layer > Exposure…": #selector(newExposureAdjustment),
      "Layer > New Adjustment Layer > Levels…": #selector(newLevels),
      "Layer > New Adjustment Layer > Curves…": #selector(newCurves),
      "Layer > New Adjustment Layer > Hue/Saturation…": #selector(newHueSaturation),
      "Layer > New Adjustment Layer > Black & White…": #selector(newBlackWhite),
      "Layer > New Adjustment Layer > Photo Filter…": #selector(newPhotoFilter),
      "Layer > New Adjustment Layer > Channel Mixer…": #selector(newChannelMixer),
      "Layer > New Adjustment Layer > Color Lookup…": #selector(newColorLookup),
      "Layer > New Adjustment Layer > Selective Color…": #selector(newSelectiveColor),
      "Layer > New Adjustment Layer > Color Balance…": #selector(newColorBalance),
      "Layer > New Adjustment Layer > Invert…": #selector(invert),
      "Layer > New Adjustment Layer > Posterize…": #selector(newPosterize),
      "Layer > New Adjustment Layer > Threshold…": #selector(newThreshold),
      "Layer > New Adjustment Layer > Gradient Map…": #selector(newGradientMap),
      "Layer > Layer Content Options…": #selector(layerContentOptions),
      "Layer > Layer Mask > Reveal All": #selector(maskRevealAll),
      "Layer > Layer Mask > Hide All": #selector(maskHideAll),
      "Layer > Layer Mask > Reveal Selection": #selector(maskRevealSelection),
      "Layer > Layer Mask > Hide Selection": #selector(maskHideSelection),
      "Layer > Layer Mask > From Transparency": #selector(maskFromTransparency),
      "Layer > Layer Mask > Delete": #selector(maskDelete),
      "Layer > Layer Mask > Apply": #selector(maskApply),
      "Layer > Layer Mask > Enable": #selector(maskEnabled),
      "Layer > Layer Mask > Unlink": #selector(maskLinked),
      "Layer > Vector Mask > Reveal All": #selector(vectorRevealAll),
      "Layer > Vector Mask > Hide All": #selector(vectorHideAll),
      "Layer > Vector Mask > Current Path": #selector(vectorCurrentPath),
      "Layer > Vector Mask > Delete": #selector(vectorDelete),
      "Layer > Vector Mask > Enable": #selector(vectorEnabled),
      "Layer > Vector Mask > Unlink": #selector(vectorLinked),
      "Layer > Create Clipping Mask": #selector(clippingMask),
      "Layer > Rasterize > Layer": #selector(rasterize),
      "Layer > Group Layers": #selector(groupLayers),
      "Layer > Ungroup Layers": #selector(ungroupLayers),
      "Layer > Photato Adjustments > Black & White": #selector(grayscale),
      "Layer > Photato Adjustments > Exposure +1": #selector(exposure),
      "Type > Convert Text Shape Type": #selector(convertTypeShape),
      "Type > Rasterize Type Layer": #selector(rasterizeType),
      "Type > Type Properties": #selector(propertiesPanel),
      "Select > All": #selector(selectAll),
      "Select > Deselect": #selector(deselect),
      "Select > Inverse": #selector(invertSelection),
      "Select > Edit in Quick Mask Mode": #selector(toggleQuickMask),
      "Select > Save Selection…": #selector(saveSelectionChannel),
      "Select > Load Selection…": #selector(loadSelectionChannel),
      "Select > Select and Mask…": #selector(selectAndMask),
      "Select > Color Range…": #selector(colorRange),
      "Select > Focus Area…": #selector(focusArea),
      "Select > Sky": #selector(selectSky),
      "Edit > Sky Replacement…": #selector(skyReplacement),
      "Layer > Harmonize": #selector(harmonizeSubject),
      "Layer > Mask All Objects": #selector(maskAllObjects),
      "Select > Subject": #selector(selectSubject),
      "Select > All Layers": #selector(selectAllLayers),
      "Select > Deselect Layers": #selector(deselectLayers),
      "Select > Transform Selection": #selector(transformSelection),
      "Edit > Transform > Skew": #selector(transformSkewMode),
      "Layer > Link Layers":#selector(linkSelectedLayers),
      "Layer > Select Linked Layers":#selector(selectLinkedLayers),
      "Edit > Transform > Distort": #selector(transformDistortMode),
      "Edit > Transform > Perspective": #selector(transformPerspectiveMode),
      "Select > Reselect": #selector(reselectPixels),
      "Select > Modify > Border…": #selector(borderSelection),
      "Select > Modify > Smooth…": #selector(smoothSelection),
      "Select > Modify > Expand…": #selector(expandSelection),
      "Select > Modify > Contract…": #selector(contractSelection),
      "Select > Modify > Feather…": #selector(featherSelection),
      "View > Zoom In": #selector(zoomIn),
      "View > Zoom Out": #selector(zoomOut),
      "View > Screen Mode > Standard Screen Mode": #selector(standardScreenMode),
      "View > Screen Mode > Full Screen Mode With Menu Bar": #selector(menuBarScreenMode),
      "View > Screen Mode > Full Screen Mode": #selector(canvasOnlyScreenMode),
      "View > Fit on Screen": #selector(fit),
      "View > Fit Layer(s) on Screen": #selector(fitLayersOnScreen),
      "View > 100%": #selector(actual),
      "View > 200%": #selector(twoHundredPercent),
      "View > Print Size": #selector(printSize),
      "View > Flip Horizontal": #selector(toggleViewFlipHorizontal),
      "View > Pattern Preview": #selector(togglePatternPreview),
      "View > Extras": #selector(toggleViewExtras),
      "View > Show > All": #selector(viewShowAll),
      "View > Show > None": #selector(viewShowNone),
      "View > Show > Show Extras Options…": #selector(showExtrasOptionsDialog),
      "View > Snap To > All": #selector(snapToAll),
      "View > Snap To > None": #selector(snapToNone),
      "View > Lock Slices": #selector(toggleLockSlices),
      "View > Clear Slices": #selector(clearSlices),
      "Layer > New Layer Based Slice": #selector(newLayerBasedSlice),
      "View > Pixel Aspect Ratio > Custom Pixel Aspect Ratio…": #selector(customPixelAspectRatioDialog),
      "View > Pixel Aspect Ratio > Delete Pixel Aspect Ratio…": #selector(deletePixelAspectRatioDialog),
      "View > Pixel Aspect Ratio > Reset Pixel Aspect Ratios…": #selector(resetPixelAspectRatios),
      "View > Pixel Aspect Ratio Correction": #selector(togglePixelAspectRatioCorrection),
      "View > 32-bit Preview Options…": #selector(thirtyTwoBitPreviewOptionsDialog),
      "View > Rulers": #selector(rulers),
      "Window > Arrange > Tile All Vertically": #selector(arrangeDocumentWindows(_:)),
      "Window > Arrange > Tile All Horizontally": #selector(arrangeDocumentWindows(_:)),
      "Window > Arrange > 2-up Horizontal": #selector(arrangeDocumentWindows(_:)),
      "Window > Arrange > 2-up Vertical": #selector(arrangeDocumentWindows(_:)),
      "Window > Arrange > 3-up Horizontal": #selector(arrangeDocumentWindows(_:)),
      "Window > Arrange > 3-up Vertical": #selector(arrangeDocumentWindows(_:)),
      "Window > Arrange > 3-up Stacked": #selector(arrangeDocumentWindows(_:)),
      "Window > Arrange > 4-up": #selector(arrangeDocumentWindows(_:)),
      "Window > Arrange > 6-up": #selector(arrangeDocumentWindows(_:)),
      "Window > Arrange > Cascade": #selector(arrangeDocumentWindows(_:)),
      "Window > Arrange > Tile": #selector(arrangeDocumentWindows(_:)),
      "Window > Arrange > New Window": #selector(newWindowForActiveDocument),
      "Window > Arrange > Match Zoom": #selector(matchZoomWindows),
      "Window > Arrange > Match Location": #selector(matchLocationWindows),
      "Window > Arrange > Match Rotation": #selector(matchRotationWindows),
      "Window > Arrange > Match All": #selector(matchAllWindows),
      "Window > Arrange > Consolidate All to Tabs": #selector(consolidateDocumentWindows),
      "Window > Arrange > Float in Window": #selector(floatDocumentWindow),
      "Window > Arrange > Float All in Windows": #selector(floatAllDocumentWindows),
      "Window > Arrange > Minimize": #selector(minimizeDocumentWindow),
      "Window > Arrange > Bring All to Front": #selector(bringDocumentWindowsToFront),
      "Window > Workspace > Essentials (Default)": #selector(selectEssentialsWorkspace),
      "Window > Workspace > Motion": #selector(selectBuiltInWorkspace(_:)),
      "Window > Workspace > Painting": #selector(selectBuiltInWorkspace(_:)),
      "Window > Workspace > Photography": #selector(selectBuiltInWorkspace(_:)),
      "Window > Workspace > Graphic and Web": #selector(selectBuiltInWorkspace(_:)),
      "Window > Workspace > Reset Essentials": #selector(resetWorkspace),
      "Window > Workspace > Lock Workspace": #selector(lockWorkspace),
      "Window > Workspace > New Workspace…": #selector(newWorkspace),
      "Window > Workspace > Delete Workspace…": #selector(deleteWorkspace),
      "Window > Character Styles": #selector(showCharacterStylesPanel),
      "Type > Panels > Character Styles Panel": #selector(showCharacterStylesPanel),
      "Window > Paragraph Styles": #selector(showParagraphStylesPanel),
      "Type > Panels > Paragraph Styles Panel": #selector(showParagraphStylesPanel),
      "Window > Histogram": #selector(showHistogramPanel),
      "Window > Info": #selector(showInfoPanel),
      "Window > Measurement Log": #selector(showMeasurementLogPanel),
      "Window > Navigator": #selector(showNavigatorPanel),
      "Window > Notes": #selector(showNotesPanel),
      "Window > Tool Presets": #selector(showToolPresetsPanel),
      "Window > Options": #selector(toggleOptionsBar),
      "Window > Tools": #selector(toggleToolsBar),
      "Type > Create Work Path": #selector(createWorkPathFromType),
      "Type > Convert to Shape": #selector(convertTypeToShape),
      "Type > Update All Text Layers": #selector(updateAllTextLayers),
      "Type > Manage Missing Fonts": #selector(manageMissingFontsDialog),
      "Type > Paste Lorem Ipsum": #selector(pasteLoremIpsum),
      "Type > Load Default Type Styles": #selector(loadDefaultTypeStyles),
      "Type > Save Default Type Styles": #selector(saveDefaultTypeStyles),
      "Layer > Video Layers > Insert Blank Frame": #selector(insertBlankVideoFrame),
      "Layer > Video Layers > Duplicate Frame": #selector(duplicateVideoFrame),
      "Layer > Video Layers > Delete Frame": #selector(deleteVideoFrame),
      "Layer > Video Layers > Replace Footage…": #selector(replaceVideoFootageDialog),
      "Layer > Video Layers > Interpret Footage…": #selector(interpretVideoFootageDialog),
      "Layer > Video Layers > Show Altered Video": #selector(toggleShowAlteredVideo),
      "Layer > Video Layers > Restore Frame": #selector(restoreVideoFrame),
      "Layer > Video Layers > Restore All Frames": #selector(restoreAllVideoFrames),
      "Layer > Video Layers > Reload Frame": #selector(reloadVideoFrame),
      "Layer > Video Layers > Rasterize": #selector(rasterizeVideoLayer),
      "Layer > Rasterize > Video": #selector(rasterizeVideoLayer),
      "Image > Analysis > Set Measurement Scale > Default": #selector(setDefaultMeasurementScale),
      "Image > Analysis > Set Measurement Scale > Custom…": #selector(customMeasurementScaleDialog),
      "Image > Analysis > Select Data Points > Custom…": #selector(selectMeasurementDataPointsDialog),
      "Image > Analysis > Record Measurements": #selector(recordMeasurementsCommand),
      "Image > Analysis > Ruler Tool": #selector(selectAnalysisRulerTool),
      "Image > Analysis > Count Tool": #selector(selectAnalysisCountTool),
      "Image > Analysis > Place Scale Marker…": #selector(placeScaleMarkerDialog),
      "Edit > Search": #selector(showPhotatoSearch),
      "Edit > Check Spelling…": #selector(checkSpellingDialog),
      "Edit > Toolbar…": #selector(showToolbarCustomization),
      "Edit > Presets > Preset Manager…": #selector(showPresetManager),
      "Edit > Presets > Migrate Presets": #selector(migratePresetsCommand),
      "File > Automate > Create Droplet…": #selector(createDropletDialog),
      "File > Automate > Conditional Mode Change…": #selector(conditionalModeChangeDialog),
      "File > Export > Save for Web…": #selector(saveForWebDialog),
      "File > Import > Notes…": #selector(importNotesDialog),
      "File > Import > Images from Device…": #selector(importImagesFromDeviceDialog),
      "File > Scripts > Browse…": #selector(browseScriptsDialog),
      "Window > Adjustments": #selector(adjustmentsPanel),
      "Window > Channels": #selector(channelsPanel),
      "Window > Clone Source": #selector(cloneSourcePanel),
      "Window > Color": #selector(colorPanel),
      "Window > Gradients": #selector(gradientsPanel),
      "Window > History": #selector(historyPanel),
      "Window > Layers": #selector(layersPanel),
      "Window > Libraries": #selector(librariesPanel),
      "Window > Paths": #selector(pathsPanel),
      "Window > Patterns": #selector(patternsPanel),
      "Window > Properties": #selector(propertiesPanel),
      "Window > Swatches": #selector(swatchesPanel),
      "Help > Photato Help…": #selector(help),
      "Help > Hands-on Tutorials…": #selector(showWelcomeTour),
      "Help > Workspace Feature Map…": #selector(featureMap),
      "Help > Port Status & Shortcuts": #selector(showPortStatusHelp),
      "Help > Open Source & Credits…": #selector(about),
      "Help > Photato Automation API…": #selector(showAutomation),
    ]
    for title in ["None"] + ImageStackMode.allCases.map(\.title) { actions["Layer > Smart Objects > Stack Mode > " + title] = #selector(imageStackMode(_:)) }
    for path in Self.layerStyleMenuPaths { actions[path] = #selector(layerStyleMenu(_:)) }
    for title in Array(Self.proofMenus.keys) + [
      "Custom…", "Internet Standard RGB (sRGB)", "Monitor RGB", "Legacy Macintosh RGB (Gamma 1.8)",
      "Color Blindness - Protanopia-type", "Color Blindness - Deuteranopia-type",
    ] {
      actions["View > Proof Setup > " + title] = #selector(proofCommand(_:))
    }
    for path in Self.viewShowKeyPaths.keys { actions[path] = #selector(toggleViewShowOverlay(_:)) }
    for path in Self.snapToKeyPaths.keys { actions[path] = #selector(toggleSnapToTarget(_:)) }
    for path in Self.parMenuPresets.keys { actions[path] = #selector(selectPixelAspectRatio(_:)) }
    for path in Self.antiAliasMenus.keys { actions[path] = #selector(selectTypeAntiAlias(_:)) }
    for path in Self.fontPreviewSizeMenus.keys { actions[path] = #selector(selectFontPreviewSize(_:)) }
    for path in Self.typeLanguageMenus.keys { actions[path] = #selector(selectTypeLanguageOption(_:)) }
    for path in Self.settingsTabMenuPaths.keys { actions[path] = #selector(showPhotatoSettingsTab(_:)) }
    registerPhase1LocalMenuActions(into: &actions)
    actions["View > Proof Colors"] = #selector(proofCommand(_:))
    actions["View > Gamut Warning"] = #selector(proofCommand(_:))
    for path in Self.inkModeMenus.keys { actions[path] = #selector(inkModeDialog(_:)) }
    for path in Self.restrictedModeMenus.keys { actions[path] = #selector(restrictedModeDialog(_:)) }
    for path in ["Edit > Assign Profile…", "Edit > Convert to Profile…"] { actions[path] = #selector(colorProfileDialog(_:)) }
    for path in Array(Self.documentModeMenus.keys) + Array(Self.documentDepthMenus.keys) { actions[path] = #selector(documentModeDialog(_:)) }
    for path in Self.classicToneMenus.keys {actions[path] = #selector(classicToneDialog(_:))}
    for path in Self.proceduralMenus.keys {actions[path] = #selector(proceduralRenderDialog(_:))}
    for path in Self.filterMenus.keys { actions[path] = #selector(rasterFilterDialog(_:)) }
    func make(_ node: EditorMenuNode, parent: String) -> NSMenuItem {
      if node.title == "-" { return .separator() }
      let path = parent.isEmpty ? node.title : parent + " > " + node.title
      let item = NSMenuItem(title: node.title, action: nil, keyEquivalent: node.key)
      item.identifier = NSUserInterfaceItemIdentifier(path)
      item.keyEquivalentModifierMask = node.modifiers
      if let children = node.children {
        // The initialized Services provider can retain its original menu. Reparent that
        // native menu on rebuild so registration and the visible hierarchy stay identical.
        let submenu =
          (path == "Photato > Services" ? NSApp.servicesMenu : nil) ?? NSMenu(title: node.title)
        if path != "Photato > Services" { submenu.delegate = self }
        if let previous = submenu.supermenu?.items.first(where: { $0.submenu === submenu }) {
          previous.submenu = nil
        }
        for child in children {
          let primary = make(child, parent: path)
          submenu.addItem(primary)
          guard let childPath = primary.identifier?.rawValue else { continue }
          if let operation = Self.stampMenuOperations[childPath] {
            let alternate = NSMenuItem(title: operation.rawValue, action: #selector(stampLayers(_:)), keyEquivalent: primary.keyEquivalent)
            alternate.target = self
            alternate.identifier = NSUserInterfaceItemIdentifier("stamp:" + childPath)
            alternate.representedObject = operation.rawValue
            alternate.keyEquivalentModifierMask = primary.keyEquivalentModifierMask.union(.option)
            alternate.isAlternate = true
            submenu.addItem(alternate)
          }
          for shortcut in PhotoshopMenuCatalog.alternativeShortcuts[childPath] ?? [] {
            let alternate = make(child, parent: path)
            // Native menu dispatch retains validation and first-responder clipboard routing.
            // Hidden aliases accept factory alternate keys without duplicating visible entries.
            alternate.identifier = NSUserInterfaceItemIdentifier("shortcut-alias:" + childPath)
            alternate.keyEquivalent = shortcut.key
            alternate.keyEquivalentModifierMask = shortcut.modifiers
            alternate.isHidden = true
            alternate.allowsKeyEquivalentWhenHidden = true
            submenu.addItem(alternate)
          }
        }
        item.submenu = submenu
        if path == "Photato > Services" { NSApp.servicesMenu = submenu }
        if children.isEmpty && path != "Photato > Services" && path != "File > Open Recent" { item.isEnabled = false }
        return item
      }
      item.action = actions[path]
      item.target = self
      if ["Edit > Cut", "Edit > Copy", "Edit > Paste"].contains(path) { item.target = nil }
      if parent == "Layer > Align" {
        item.action = #selector(alignLayers(_:))
        item.representedObject = node.title
      } else if parent == "Layer > Distribute" {
        item.action = #selector(distributeLayers(_:))
        item.representedObject = node.title
      } else if parent == "Image > Image Rotation",
        let index = CanvasTurn.allCases.firstIndex(where: { $0.rawValue == node.title })
      {
        item.action = #selector(rotateCanvas(_:))
        item.tag = index
      }
      if item.action == nil {
        item.target = nil
        item.isEnabled = false
        item.toolTip = "Not available yet — see Help → Workspace Feature Map"
      }
      return item
    }
    let main = NSMenu()
    PhotoshopMenuCatalog.menus.forEach { main.addItem(make($0, parent: "")) }
    NSApp.mainMenu = main
    NSApp.servicesMenu =
      main.item(withTitle: "Photato")?.submenu?.item(withTitle: "Services")?.submenu
    NSApp.helpMenu = main.item(withTitle: "Help")?.submenu
    // Own the document list: assigning this to windowsMenu lets AppKit inject a different hierarchy.
    NSApp.windowsMenu = nil
    documentWindowMenu = main.item(withTitle: "Window")?.submenu
    let guide = NSMenuItem(title: "Workflow Guide", action: #selector(toggleWorkflowGuide), keyEquivalent: "")
    guide.target = self
    guide.identifier = NSUserInterfaceItemIdentifier("Window > Workflow Guide")
    documentWindowMenu?.addItem(guide)
    let flowchart = NSMenuItem(title: "Workflow Flowchart…", action: #selector(showWorkflowFlowchart), keyEquivalent: "")
    flowchart.target = self
    flowchart.identifier = NSUserInterfaceItemIdentifier("Window > Workflow Flowchart…")
    documentWindowMenu?.addItem(flowchart)
    let scriptStudio = NSMenuItem(title: "Script & Action Studio…", action: #selector(showScriptActionStudio), keyEquivalent: "")
    scriptStudio.target = self
    scriptStudio.identifier = NSUserInterfaceItemIdentifier("File > Scripts > Script & Action Studio…")
    if let scriptsSub = main.item(withTitle: "File")?.submenu?.item(withTitle: "Scripts")?.submenu {
      scriptsSub.insertItem(scriptStudio, at: 0)
      scriptsSub.insertItem(.separator(), at: 1)
    }
    let lookDNA = NSMenuItem(title: "Look DNA Studio…", action: #selector(showLookDNAStudio), keyEquivalent: "")
    lookDNA.target = self
    lookDNA.identifier = NSUserInterfaceItemIdentifier("Image > Adjustments > Look DNA Studio…")
    if let adjSub = main.item(withTitle: "Image")?.submenu?.item(withTitle: "Adjustments")?.submenu {
      adjSub.insertItem(lookDNA, at: 0)
      adjSub.insertItem(.separator(), at: 1)
    }
    let guideSettings = NSMenuItem(title: "Workflow Guide…", action: #selector(showWorkflowGuidePreferences),
      keyEquivalent: "")
    guideSettings.target = self
    guideSettings.identifier = NSUserInterfaceItemIdentifier("Photato > Settings… > Workflow Guide…")
    main.item(withTitle: "Photato")?.submenu?.item(withTitle: "Settings…")?.submenu?.addItem(guideSettings)
    let routerSettings = NSMenuItem(title: "OpenRouter / OpenUncensored…", action: #selector(showOpenRouterSettings), keyEquivalent: "")
    routerSettings.target = self
    routerSettings.identifier = NSUserInterfaceItemIdentifier("Photato > Settings… > OpenRouter…")
    main.item(withTitle: "Photato")?.submenu?.item(withTitle: "Settings…")?.submenu?.addItem(routerSettings)
    workspaceMenu = documentWindowMenu?.item(withTitle: "Workspace")?.submenu
    recentDocumentsMenu = main.item(withTitle: "File")?.submenu?.item(withTitle: "Open Recent")?.submenu
    bindKeyboardShortcuts(to: main)
    bindMenuAppearance(to: main)
  }

  @objc func layerViaCopy() { store?.layerVia(.copy) }
  @objc func layerViaCut() { store?.layerVia(.cut) }
  @objc func mergeLayers() {
    guard let store else { return }
    store.merge(store.menuMergeOperation)
  }
  @objc func mergeVisible() { store?.merge(.visible) }
  static let stampMenuOperations: [String: LayerMergeOperation] = [
    "Layer > Merge Layers": .stampSelected, "Layer > Merge Visible": .stampVisible,
  ]
  @objc func stampLayers(_ item: NSMenuItem) {
    guard let store, let title = item.representedObject as? String,
      let operation = LayerMergeOperation(rawValue: title), operation.preservesSources
    else { return }
    store.merge(store.contextualStamp(operation))
  }

  @objc func hideOthers() { NSApp.hideOtherApplications(nil) }
  @objc func showAllApplications() { NSApp.unhideAllApplications(nil) }

  @objc func fillDialog() {
    if store?.canUsePixelPaint == true{presentPixelPaint(.fill);return}
    guard let store, store.canUseMenuFill else { return }
    let subtitle = store.editingComponent || store.document.inkMode != nil
      ? "Fill the selected color channel in Normal mode. Other channels and transparency are preserved."
      : "Fill the selection using Normal mode at 100% opacity."
    let contents = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 220, height: 26))
    contents.addItems(withTitles: [
      "Foreground Color", "Background Color", "Black", "50% Gray", "White",
    ])
    if store.canBeginContentAwareFill { contents.addItem(withTitle:"Content-Aware…") }
    contents.setAccessibilityLabel("Contents")
    let opacity = NSTextField(string: "100")
    opacity.setAccessibilityLabel("Opacity (%)")
    opacity.translatesAutoresizingMaskIntoConstraints = false
    opacity.widthAnchor.constraint(equalToConstant: 72).isActive = true

    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 10
    stack.addArrangedSubview(PhotoshopDialogChrome.sectionHeader("Contents"))
    stack.addArrangedSubview(PhotoshopDialogChrome.row(label: "Contents:", labelWidth: 90, control: contents))
    if store.editingComponent || store.document.inkMode != nil {
      stack.addArrangedSubview(PhotoshopDialogChrome.sectionHeader("Blending"))
      stack.addArrangedSubview(PhotoshopDialogChrome.row(label: "Opacity:", labelWidth: 90, control: opacity, unit: "%"))
    }
    let dialog = PhotoshopModalDialog(title: "Fill", subtitle: subtitle, content: stack, okTitle: "OK", minWidth: 360)
    guard dialog.runModal() == .OK, store.canUseMenuFill else { return }
    guard let percent = Float(opacity.stringValue), percent.isFinite, (0...100).contains(percent)
    else {
      store.error = "Enter an opacity from 0 to 100 percent."
      return
    }
    let colors = [store.brush.color, store.backgroundColor, .black, Pixel(0.5, 0.5, 0.5), .white]
    if contents.indexOfSelectedItem == colors.count { store.beginContentAwareFill(); return }
    guard colors.indices.contains(contents.indexOfSelectedItem) else { return }
    store.fill(color: colors[contents.indexOfSelectedItem], opacity: percent / 100)
  }


}

extension EditorStore {
  var canCopyWholeLayerViaMenu: Bool {
    clipboardTargetAvailable && document.selection == nil && activeLayer != nil
      && clipboardLayerIDs.count == 1
  }
  func copyWholeLayerViaMenu() {
    guard canCopyWholeLayerViaMenu else { return }
    duplicateLayer()
  }
  var canUseMenuPixelEdit: Bool { !hasHiddenQuickMaskEditingTarget && (!editingComponent || editingChannel != nil || !modeComponentTargets.isEmpty) && canUseMenuFill }
  var canUseMenuFill: Bool {
    if document.inkMode != nil, editingChannel == nil { return canEditInkChannels }
    if editingChannel != nil { return canEditChannels }
    guard !geometryBusy, !hasToneDraft, transformDraft == nil,
      let layer = activeLayer, !document.isLocked(layer.id)
    else { return false }
    if editingMask { return layer.mask != nil }
    if case .raster = layer.content { return layer.smartObject==nil && !document.isImageLocked(layer.id) }
    return false
  }
}
