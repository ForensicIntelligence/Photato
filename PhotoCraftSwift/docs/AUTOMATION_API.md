### Desktop presentation and build identification

Authenticated `GET /v1/capabilities` includes `desktopPresentation`. It reports the installed marketing version and build when running inside a packaged app, the release channel, the three desktop screen modes, floating-window zoom behavior, and available measurement units. `dimensionUnit` is the current desktop default. Document dimensions and coordinates in API requests remain in pixels. Update checks and window presentation are controlled in the desktop app.

Layer moves and visibility changes use the existing native document commands. The editor refreshes the full image if a `layer.visibility` edit changes compositing rules. Stable, bounded edits still reuse unaffected pixels. The native, authenticated Photato, and supported Adobe-compatible Flatten operations share the same high-level image operation. For eligible compact RGB8, RGB16 and RGB32 raster stacks, the shared Flatten operation uses the full-resolution editor compositor. An exact matching snapshot can be reused for native and shared-document edits. Isolated Action jobs can prepare the same pixels without a live editor snapshot. The shared renderer preserves the exact RGB16 words of Backgrounds produced by Flatten in full and regional composites. The record survives native, PSD and PSB saves. Ordinary Camera Raw Backgrounds retain their original RGB16 compositing and source samples. After an eligible RGB32 flatten, the full editor redraw shares the stored linear Background tiles. [December 3 beta report](BETA_FEEDBACK_2026-12-03.md)

### Layered native component flattening

`layer.flatten` and the Adobe-compatible `flattenImage` action now handle eligible flat Normal CMYK and Lab raster stacks at 8 or 16 bits per channel. They composite the retained numerical planes, apply the same paper matte used by Multichannel conversion, and return an opaque Background at the document depth and profile. The Photato command retains its explicit `discardHiddenLayers` approval and Undo transaction. Native CMYK separations use the same component calculation and retain independent black and spot inks. [Flatten Image](FLATTEN_IMAGE.md)

### Sharp Drop Shadow rendering

The native style editor and the authenticated `layer.style` and `layer.style.patch` commands share the measured integer renderer. The qualified case is a sharp Multiply Drop Shadow on an unmasked Normal raster at full Fill above an opaque Background in RGB8 or RGB16. The effect and overall layer opacity remain editable. Document snapshots, PSD/PSB output and Undo use the same style transaction. The tested distance edit matched 52,704 Photoshop color samples in the exported composites on each architecture. [Development record](DEVLOG.md#december-4-2026--match-sharp-drop-shadows-in-rgb8-and-rgb16)

### Knockout and Blend If on a clipping stack

The native editor and authenticated `mask.feather` and `layer.style.patch` commands share the corrected RGB16 pixel-mask preparation for Knockout. The layer, mask and style values are editable in native saves, PSD and PSB. [Development record](DEVLOG.md#december-4-2026--pixel-masks-with-knockout-and-blend-if)

The shared native and authenticated style paths now reproduce the measured Gray Underlying Layer opacity for RGB32 Normal clipping bases over an opaque backdrop and reveal target. The existing `layer.style.patch` fields and editable PSD and PSB data carry the settings. [Development record](DEVLOG.md#december-4-2026--rgb32-knockout-over-a-background)

The existing `layer.style` and `layer.style.patch` commands apply Normal Knockout with Blend If to the clipping base or a clipped raster. The shared renderer now matches the tested Gray, Green and Blue ranges in RGB8, RGB16 and RGB32. Hiding a styled clip preserves its editable settings and the visible group's RGB32 compositing. PSD and PSB import use the saved merged image to identify the original rounding when the visible layers qualify. Four Photoshop fixtures were applied through the native controls and the authenticated Photato endpoint. [Development record](DEVLOG.md#december-4-2026--knockout-and-blend-if-in-clipping-masks)

### Open a HEIC photo at Camera Raw precision

Send the photo as an image/heic body to the ordinary document import endpoint. Set X-Photato-Open-Format to raw for 16-bit Camera Raw opening. The same native HEIF decode is available in the desktop Open dialog under Camera Raw. Unsupported planar layouts use the system decoder. A normal HEIC open uses its original document depth.

Read embedded device depth from the same file with cameraRaw.lensDepth.prepare and apply the returned controls with filter.apply or smartFilter.set. The file import itself leaves Lens Blur unapplied.

### Lens Blur in Camera Raw settings recipes

Select `"Lens Blur"` in `groups` for `cameraRaw.settings.copy` or `raw.settings.copy`. The optional `lensBlur` recipe field contains `amount`, `nearFocus`, `farFocus`, `bokeh`, `catEye`, and `highlightBoost`. The recipient keeps its own depth and refinements. Without a retained depth map, the recipient needs aligned device depth where available or a configured local depth model. A selected Lens Blur group with no `lensBlur` field clears the effect.

Set `focusOnSubject: true` with the Lens Blur group in a copy request to include the option within the returned `lensBlur` recipe. The recipient is analyzed locally. The source focus range supplies the starting width for a narrow result. For a direct `raw.synchronize` request with `sourceLayerID`, set `focusOnSubject: true` beside `groups`. A recipient without usable subject depth causes the batch to fail before any target is edited.

Send the recipe to `cameraRaw.settings.paste` to prepare settings for the recipient RGB layer. For embedded RAW Smart Objects, pass the recipe fields and `targetLayerIDs` to `raw.synchronize`. A request using `sourceLayerID` takes its optical settings from that layer. A RAW batch records one Undo entry after all recipients are prepared.

### Camera Raw Lens Blur

Use `cameraRaw.lensDepth.prepare` on an authenticated document commands route. In `embedded` or `estimate` mode, provide the base64 contents of a photo in `image` (up to 5 MiB decoded). Photato reads embedded device depth in the photo’s orientation. Optional estimation uses Apple’s Depth Anything V2 Small F16 P6 Core ML model on Apple Silicon with macOS 26 or later. Place its `.mlpackage` or `.mlmodelc` directory under `Photato/DepthModels` in the app’s Application Support directory. Development builds use `~/Library/Application Support`. Estimation runs locally.

The command returns a `lensBlur` recipe without editing the document. Use `focus` mode with that recipe in `settings` and a normalized `region` array in source coordinates `[left, top, width, height]`. Use zero width and height for a point. In the desktop editor, Point or Area Focus maps the displayed crop and orientation back to the same source coordinates. Visualize Depth shows the focal band in the photo preview.

Use `subject` with `settings` and a `layerID` to find foreground depth with Apple Vision. Use `filterID` when targeting an existing Camera Raw Smart Filter, or set `rawSource` for the original sensor image of a RAW Smart Object. The calculation respects the document revision and returns a revised recipe.

Use `refine` with `settings` and a `refinement` object containing a `mode` of `focus` or `blur` and a RAW brush `stroke`. Stroke radius is relative to the source width. Density represents Brush Amount. Set `samplesColor` on the dabs for Auto Mask. Use `resetRefinements` with the recipe to clear the strokes. Photato retains all strokes in native archive version 117.

Pass the returned recipe under `cameraRaw.lensBlur` with `filter.apply` or `smartFilter.set`. Sensor RAW development takes it under `settings.adjustments.lensBlur` for `raw.develop`. Photato native documents retain the map and optical controls. Adobe-compatible XMP has no depth export here. The Adobe v2 route continues to expose its published edit controls.

### Camera Raw selected-photo orientation (checkpoint 829)

The new authenticated raw.orient operation turns up to 64 distinct embedded RAW layers in one Undo step. It validates all targets before committing. Original RAW bytes, independent crop state and untargeted instances remain intact.

[Qualification](SOURCE_PUBLICATION_829.md).

### Camera Raw rotation and flips (checkpoint 828)

The native workspace and authenticated raw.develop accept the eight TIFF orientations. raw.inspect and Camera Raw XMP include the current orientation. DNG sources retain their sensor payload after the updated orientation is stored in both the TIFF directory and XMP.

[Qualification](SOURCE_PUBLICATION_828.md).

### Camera Raw Crop and Straighten (checkpoint 827)

The native Crop pane and authenticated raw.develop share the non-destructive crop renderer and expose the optional clockwise angle through raw.inspect, XMP and DNG source downloads. Older angle-zero crops remain readable.

[Qualification](SOURCE_PUBLICATION_827.md).

### Automatic Upright modes (checkpoint 826)

Authenticated raw.develop accepts the four automatic modes and optional previously resolved matrices. The native and HTTP paths resolve the same projection. The XMP writer and editable DNG save preserve the mode and matrix. Geometry synchronization analyzes each destination photo with its own source.

[Qualification](SOURCE_PUBLICATION_826.md).

### Portable Geometry crop (checkpoint 825)

The authenticated DNG download, native XMP and Photato XMP converter have identical crop fields in the tested workflow. Raw settings export accepts the known decoded source width and height and validates the source size limit. A Nikon vendor sidecar verified that writing the crop leaves the source file unchanged.

[Qualification](SOURCE_PUBLICATION_825.md).

### Guided Upright interchange (checkpoint 824)

The same writer backs the Photato settings export and authenticated editable DNG download. The HTTP workflow verified that the copy retained the guides, projection context and original sensor bytes, and that downloading left the document unchanged.

[Qualification](SOURCE_PUBLICATION_824.md).

### Guided Upright (checkpoint 823)

Photato RAW development and synchronization carry the normalized guides and projection. The authenticated workflow verified projection persistence, clearing guides while retaining Scale, and Undo. Photato can also apply the guide settings already stored in an input DNG.

[Qualification](SOURCE_PUBLICATION_823.md).

### Manual Camera Raw Geometry (checkpoint 822)

Photato RAW development and synchronization expose the manual settings. Photato RAW import and the Adobe-compatible edit route also apply settings already stored on an input DNG.

[Qualification](SOURCE_PUBLICATION_822.md).

### JPEG XL DNG transparency import (checkpoint 821)

The Photato RAW import and Adobe-compatible edit use the same native decoder. The Photato capability `rawDevelopment.preservesJPEGXLDNGTransparency` reports decoder availability.

[Qualification](SOURCE_PUBLICATION_821.md).

### Full-resolution Camera Raw Fill Edges (checkpoint 820)

The Photato API commands `raw.mergePanorama` and `raw.mergeHDRPanorama` use the shared fill path. Fill Edges retains the whole canvas when the request also sets Auto Crop. The advertised limit is 96 MP.

[Qualification](SOURCE_PUBLICATION_820.md).

### Full-resolution Camera Raw panorama merge (checkpoint 819)

The existing `raw.mergePanorama` and `raw.mergeHDRPanorama` commands use the same paged registration pipeline. The authenticated download preserves document history and includes the exact Content-Length.

[Qualification](SOURCE_PUBLICATION_819.md).

### High-resolution Camera Raw HDR merge (checkpoint 818)

Send `raw.mergeHDR` to `POST /v1/documents/{id}/commands` with the current `revision` and the distinct embedded RAW exposure `layerIDs` in `parameters`. Enable document transfers to receive a linear `image/x-adobe-dng` download. The command does not modify the document or its undo history.

`align` and `autoSettings` default to `true`. `deghost` accepts `off`, `low`, `medium`, and `high` and defaults to `off`. Auto Settings writes editable Exposure, Contrast, Highlights, Shadows, Whites, Blacks, Vibrance, and Saturation to XMP. Turning it off omits that recipe and preserves the same linear RAW samples. The native Camera Raw merge uses the same calculation and writer.

This command accepts up to 96 megapixels per source and 384 megapixels across the bracket. Large source, blend and deghost rasters use scratch storage. The server delivers the completed DNG in bounded chunks with a Content-Length header. Embedded RAW originals that are already mapped locally do not count toward the API's estimated owned-heap quota. Upload, decoder and panorama limits are separate.

The existing `raw.mergeHDR` endpoint advertises the larger merge and download limits in the capabilities response. Mapped embedded RAW originals use the separate local source budget. Undo and the document revision were preserved.

[Qualification](SOURCE_PUBLICATION_818.md).

### Camera Raw HDR panorama merge (checkpoint 817)

Send `raw.mergeHDRPanorama` to `POST /v1/documents/{id}/commands` with the current `revision` and an ordered `parameters.layerIDs` list of distinct embedded RAW Smart Objects. Supply at least two complete capture positions. Keep the exposures for each position together and in capture order. Each bracket must contain the same number of exposures and repeat the same relative exposure offsets. Shutter time, aperture, and ISO must be present. Positions may use different base exposures.

`bracketSize` optionally specifies 2–16 exposures per position. Omit it to detect the smallest complete repeated pattern. Projection, Boundary Warp, Fill Edges, Auto Crop, and Auto Settings use the same parameters and defaults as `raw.mergePanorama`. The result is an `image/x-adobe-dng` download. The original layers and document history remain unchanged. Enable document transfers before requesting the download.

HDR panoramas support up to 16 camera positions, up to 16 exposures per bracket, 16 MP per exposure and 32 MP per bracket. The fused positions have a separate 32 MP combined working limit. The panorama supports up to 16 MP. Fill Edges is available up to 4 MP. Adobe's published Firefly Photoshop API has no dedicated HDR panorama endpoint.

The authenticated `raw.mergeHDRPanorama` download matched the DNG from the native workspace in the workflow test. The API accepts an optional bracket size and reports the command in its 302-entry catalogue.

[Qualification](SOURCE_PUBLICATION_817.md).

### Camera Raw panorama merge (checkpoint 816)

Send `raw.mergePanorama` to `POST /v1/documents/{id}/commands` with the current `revision` and `parameters.layerIDs`, an ordered list of two to sixteen distinct embedded RAW Smart Object layer UUIDs. Enable document transfers to download the `image/x-adobe-dng` result. The operation leaves the shared document and its Undo history intact.

`projection` accepts `spherical` (default), `cylindrical`, and `perspective`. `boundaryWarp` accepts 0–100 (default 0). `fillEdges` defaults to `false`; `autoCrop` and `autoSettings` default to `true`. Auto Crop records editable XMP settings and retains the full sensor and transparency data. Camera Raw's Reset Crop and `raw.develop` with `settings.crop: null` restore access to the uncropped scene. To set an axis-aligned crop through `raw.develop`, supply `settings.crop` with normalized `left`, `top`, `right`, and `bottom` coordinates.

Working limits are 16 MP per source, 32 MP combined and 16 MP for the panorama. Fill Edges supports output up to 4 MP. The published Adobe v2 API has no dedicated RAW panorama endpoint.

The authenticated `raw.mergePanorama` download matched the native saved DNG byte for byte in the workflow test. Capability discovery now exposes 301 commands, including panorama options and the `raw.develop` normalized crop setting.

[Qualification](SOURCE_PUBLICATION_816.md).

### Camera Raw HDR Auto Settings (checkpoint 815)

Send `raw.mergeHDR` to `POST /v1/documents/{id}/commands` with the current `revision` and the distinct embedded RAW exposure `layerIDs` in `parameters`. Enable document transfers to receive a linear `image/x-adobe-dng` download. The command does not modify the document or its undo history.

`align` and `autoSettings` default to `true`. `deghost` accepts `off`, `low`, `medium`, and `high` and defaults to `off`. Auto Settings writes editable Exposure, Contrast, Highlights, Shadows, Whites, Blacks, Vibrance, and Saturation to XMP. Turning it off omits that recipe and preserves the same linear RAW samples. The native Camera Raw merge uses the same calculation and writer.

`raw.mergeHDR` with `autoSettings: true` uses the same tone and color calculation as the Camera Raw filmstrip. The authenticated download matched the native DNG byte for byte on the tested exposure bracket.

[Qualification](SOURCE_PUBLICATION_815.md).

### Scene-linear Camera Raw HDR merge (checkpoint 814)

The native workflow and authenticated `raw.mergeHDR` call the same scene-linear merge and DNG writer. The regression test reproduced the DNG bytes across both entry points using the same inputs.

[Qualification](SOURCE_PUBLICATION_814.md).

### Camera Raw HDR merge (checkpoint 813)

Authenticated `raw.mergeHDR` takes distinct shared RAW Smart Object layer IDs plus optional `align`, `autoSettings` and `deghost`. It downloads `image/x-adobe-dng` and leaves source documents and Undo unchanged.

[Qualification](SOURCE_PUBLICATION_813.md).

### Camera Raw photo visibility (checkpoint 812)

Visibility is presentation state in the native Camera Raw session. The authenticated RAW inspection and adjustment commands retain their document scope.

[Qualification](SOURCE_PUBLICATION_812.md).

### Camera Raw session save (checkpoint 811)

The authenticated source-settings API continues to save the explicitly authorized single RAW source. The change applies to Done in the native multi-photo workspace.

[Qualification](SOURCE_PUBLICATION_811.md).

### Camera Raw thumbnails (checkpoint 810)

The thumbnail is a desktop preview. The existing RAW development API continues to use the same editing and rendering path.

[Qualification](SOURCE_PUBLICATION_810.md).

### Camera Raw Grid (checkpoint 809)

Grid uses the same Camera Raw adjustment and photo-marking code as the authenticated Photato API. Thumbnail presentation is local to the native dialog.

[Qualification](SOURCE_PUBLICATION_809.md).

### Camera Raw photo information (checkpoint 808)

The authenticated `raw.inspect` response now includes `photoInformation` for an eligible RAW source. Reading it leaves the document revision and Undo history intact.

[Qualification](SOURCE_PUBLICATION_808.md).

### Camera Raw rating and color labels (checkpoint 807)

Authenticated `raw.markPhoto` edits a single-original shared document’s XMP rating or label through native Undo. `raw.inspect` reports it, and `raw.saveSourceSettings` accepts `photoMarkingOnly` for an authorized metadata-only write.

[Qualification](SOURCE_PUBLICATION_807.md).

### Camera Raw batch export (checkpoint 806)

Authenticated `raw.exportBatch` develops the selected embedded RAW layers and returns a ZIP. It uses the same output and encoding options as the desktop and keeps the shared document and its Undo history intact. The API checks transfer permission, revision and the ZIP budget.

[Qualification](SOURCE_PUBLICATION_806.md).

### Camera Raw synchronization (checkpoint 805)

Authenticated `raw.synchronize` takes a source layer or explicit settings, a list of RAW target layers in the shared document, and settings groups. The entire edit uses one Undo step. Unsupported sensor options and decoder identity stay with each target.

[Qualification](SOURCE_PUBLICATION_805.md).

### Camera Raw Dehaze (checkpoint 804)

Photato capabilities include Dehaze in `rawDevelopment.pagedTone`, with the same nominal sensor and spatial-adjustment limit. The desktop app and authenticated `raw.develop` share the processing path.

[Qualification](SOURCE_PUBLICATION_804.md).

### Camera Raw local tone (checkpoint 803)

The same controls run in the desktop app and authenticated `raw.develop`. Photato capabilities list the four controls in `rawDevelopment.pagedTone`.

[Qualification](SOURCE_PUBLICATION_803.md).

### Camera Raw Detail (checkpoint 802)

The authenticated Photato capabilities list these controls in `rawDevelopment.pagedDetail` and identify the remaining `limitedLargeAdjustments`. The `raw.develop` command shares the desktop processing path.

[Qualification](SOURCE_PUBLICATION_802.md).

### Camera Raw vignette and grain (checkpoint 801)

The authenticated Photato capabilities publish vignette and grain under `rawDevelopment.pagedEffects`. The same controls are used by `raw.develop`.

[Qualification](SOURCE_PUBLICATION_801.md).

### Camera Raw capacity (checkpoint 800)

Authenticated `capabilities.rawDevelopment` describes the local source, sensor and spatial adjustment limits. The desktop and native authorized opening path share the new decoder behavior. The separate binary HTTP upload still uses the established 64 MiB transport limit.

[Qualification](SOURCE_PUBLICATION_800.md).

### Camera Raw ISO-adaptive defaults (checkpoint 799)

Authenticated `/v1/preferences/camera-raw` accepts adaptive preset XMP in its existing revisioned `rawDefaults` object. Use `X-Photato-Raw-Defaults: desktop` for RAW uploads that should apply it. `raw.inspect` reports ISO when recorded. Uploaded explicit XMP and stored image adjustments retain priority. The capability response describes the adaptive preset path.

[Qualification](SOURCE_PUBLICATION_799.md).

### Camera Raw Defaults (checkpoint 798)

Authenticated `GET` and `POST /v1/preferences/camera-raw` include the revisioned `rawDefaults` object. Send `master`, `useOverrides` and `rules` to replace the whole policy. Each choice has a `mode` of `photato`, `camera` or `preset`. A preset includes a `name` and base64 `xmp`. Each rule contains a `camera` with `make`, `model` and optional `serial`, plus its `choice`. Camera RAW uploads opt into desktop defaults with `X-Photato-Raw-Defaults: desktop`. Explicit upload XMP and embedded settings take priority. Desktop defaults are exposed through the Photato API.

[Qualification](SOURCE_PUBLICATION_798.md).

### Camera Raw Save Image (checkpoint 797)

The development and encoder path is available through authenticated RAW import with `X-Photato-Raw-Open-Mode: copy`, optional XMP and workflow headers, and the existing format download. The capability response advertises this workflow. The four tested native and HTTP encoding results were byte-identical.

[Qualification](SOURCE_PUBLICATION_797.md).

### Camera Raw profile conversion (checkpoint 796)

The same conversion code serves the desktop and existing Photato and Adobe-compatible output paths. The change retains their existing profile, alpha and encoding settings.

[Qualification](SOURCE_PUBLICATION_796.md).

### Camera Raw output options (checkpoint 795)

The locally authenticated RAW import route accepts `X-Photato-Raw-Workflow` containing base64-encoded JSON. It can select an output profile, `"8 bit"` or `"16 bit"`, `pixelsPerInch`, and resize. The revisioned Camera Raw preference endpoint includes a separate `workflow` object for desktop defaults. Uploads without the header keep their existing defaults.

[Qualification](SOURCE_PUBLICATION_795.md).

### Camera Raw opening modes (checkpoint 794)

Send `X-Photato-Raw-Open-Mode: image|object|copy` to `POST /v1/documents/import`. Image and Copy create a Background. Object remains the upload default so existing clients retain embedded source data. All upload modes keep their inputs in memory. `GET /v1/preferences/camera-raw` exposes `openAsSmartObject`, and authorized revisioned POST can update it on its own or with `dngStorage`.

[Qualification](SOURCE_PUBLICATION_794.md).

### Camera Raw sensor reuse (checkpoint 793)

The editor uses the same native RAW development transaction as the Photato API. Adobe-compatible and Photato requests retain their existing results and contracts. The cache belongs to the Camera Raw workspace and is not persisted or shared across API requests.

[Qualification](SOURCE_PUBLICATION_793.md).

### Camera Raw light adjustment performance (checkpoint 792)

Camera Raw Filter, the Photato RAW development command, and applicable Adobe-compatible edits use the same native kernel. The optimized path preserves stored samples, alpha, and HTTP contracts.

[Qualification](SOURCE_PUBLICATION_792.md).

### Camera Raw composition performance (checkpoint 791)

The desktop, Photato API preview and supported Adobe-compatible operations share the optimized compositor. The HTTP contracts, rendered samples and stored RAW settings remain the same.

[Qualification](SOURCE_PUBLICATION_791.md).

### Camera Raw DNG storage preferences (checkpoint 790)

Authenticated clients can read `GET /v1/preferences/camera-raw` and update it with a revision and `dngStorage` by POST. The values are `embedXMP`, `sidecarXMP` and `ignoreSidecarXMP`. Updates use the existing native file-preference permission. A local source captures the choice when it opens, and `raw.saveSourceSettings` honors that choice even if the application preference later changes.

[Qualification](SOURCE_PUBLICATION_790.md).

### Camera RAW source files and XMP sidecars (checkpoint 789)

The authenticated `raw.saveSourceSettings` command now selects the XMP destination automatically for the original layer of a locally opened non-DNG RAW. It shares the native coordinated writer and requires local document saving and the current revision. The editor history and original source bytes remain intact.

[Qualification](SOURCE_PUBLICATION_789.md).

### Local DNG source settings (checkpoint 788)

The authenticated `raw.saveSourceSettings` command requires the original DNG layer, a current revision and the native Allow local document saving option. It uses the same coordinated write, checks for external changes and retains editor history and source layer bytes. A sandbox denial returns an error and rolls back the DNG if the output still matches the staged version.

[Qualification](SOURCE_PUBLICATION_788.md).

### DNG copies with embedded Camera Raw settings (checkpoint 787)

The authenticated `GET /v1/documents/{id}/smart-objects/{layerID}/source.dng` downloads a copy using the retained DNG and current committed settings. It requires native document transfers, supports the optional `X-Photato-Revision` header, and shares the native writer. The original source download stays byte-exact. The API reports a stale revision or revoked transfer without changing the document.

[Qualification](SOURCE_PUBLICATION_787.md).

### Opening RAW with sidecar XMP (checkpoint 786)

Authenticated Photato RAW upload accepts base64 XMP through `X-Photato-Raw-XMP` up to 8 KiB decoded. An explicit packet supplies the initial settings. A RAW upload without that header uses embedded settings if present. The Adobe Firefly request contract is unchanged.

[Qualification](SOURCE_PUBLICATION_786.md).

### Camera Raw XMP settings (checkpoint 785)

The authenticated Photato `cameraRaw.settings.convert` command converts XMP text and typed Photato settings in `raw` or `rendered` mode. `raw.develop` also applies XMP directly through the native redevelopment transaction. The Adobe Firefly input contract and the native document format are unchanged.

[Qualification](SOURCE_PUBLICATION_785.md).

### Active Quick Mask in layered TIFF (checkpoint 784)

Native open and save, both TIFF import paths and authenticated Photato download share the codec. The existing `tiffLayers` option selects layered output. Adobe v2 TIFF output fields remain unchanged.

[Qualification](SOURCE_PUBLICATION_784.md).

### RGB16 TIFF white matte (checkpoint 783)

The native TIFF Save Transparency control and the existing Photato `tiffTransparency: false` option share the calculation. Authenticated downloads match native file bytes. Adobe-compatible resource input uses the existing TIFF reader. Adobe v2 output fields remain unchanged.

[Qualification](SOURCE_PUBLICATION_783.md).

### Flat TIFF alpha and spot channels (checkpoint 782)

Lossless Photato TIFF output accepts independent `tiffAlphaChannels` and `tiffSpotColors` booleans. When omitted, their defaults still follow `tiffLayers`. Both existing API input paths decode named channels in flat or layered TIFF. Adobe v2 output retains its published options.

[Qualification](SOURCE_PUBLICATION_782.md).

### Layered TIFF alpha and spot channels (checkpoint 781)

Native Save, Photato import, download and Save As, and Adobe-compatible asset input share the same channel handling. Lossless copy and download retain editable channels with `tiffLayers: true`. The published Adobe output schema and existing transfer size limits remain in effect.

[Qualification](SOURCE_PUBLICATION_781.md).

### Direct paged RGB TIFF import (checkpoint 780)

File Open and the existing authenticated Photato import and supported Adobe-compatible asset input share the optimized decoder. Existing request schemas and HTTP size limits apply.

[Qualification](SOURCE_PUBLICATION_780.md).

### Native BigTIFF output (checkpoint 779)

Native Save, Save a Copy and the authenticated Photato save and download paths use the same encoder. Set tiffBigTIFF=true to choose BigTIFF. Omission or false selects classic TIFF. Existing transfer limits apply.

[Qualification](SOURCE_PUBLICATION_779.md).

### Native BigTIFF input (checkpoint 778)

Native Open, authenticated Photato uploads and Adobe-compatible action inputs share the decoder. The smaller API fixture retained its 225 ppi resolution and its grayscale and opacity samples. The existing HTTP transfer limits apply.

[Qualification](SOURCE_PUBLICATION_778.md).

### JPEG-compressed TIFF output (checkpoint 777)

Photato commands and downloads share the native TIFF writer. Set tiffCompression=jpeg and optionally tiffJPEGQuality=0…12. Authenticated download and document.saveAs use the same compression path as the native editor. The Adobe wire schema retains its published fields.

[Qualification](SOURCE_PUBLICATION_777.md).

### JPEG-compressed TIFF input (checkpoint 776)

Native file Open, authenticated Photato uploads and Adobe-compatible action resource decoding share this TIFF reader. The API test compares all grayscale and opacity samples across these paths without changing Adobe request fields.

[Qualification](SOURCE_PUBLICATION_776.md).

### TIFF image pyramids (checkpoint 775)

The native save accessory and Photato encoding options share the pyramid writer. The HTTP download matched the expected TIFF. The Adobe wire schema retains its published fields.

[Qualification](SOURCE_PUBLICATION_775.md).

### Tiled TIFF component input (checkpoint 774)

Authenticated Photato uploads and Adobe-compatible action resources use the same native tile decoder. The exercised CMYK input retained all raw component values and resolution through both entry points.

[Qualification](SOURCE_PUBLICATION_774.md).

### Streamed editable TIFF output (checkpoint 773)

Photato save commands use the native staged output. Authenticated TIFF downloads still use bounded Data and can retain layers when requested. The Adobe-compatible TIFF output schema stays flat and keeps its documented options.

[Qualification](SOURCE_PUBLICATION_773.md).

### Bounded editable TIFF input (checkpoint 772)

The authenticated Photato upload and Adobe-compatible action resource decoder use the same bounded layer and metadata paths. Both restored the editable layer and XMP from the same 17 MB TIFF. Existing HTTP input limits still apply.

[Qualification](SOURCE_PUBLICATION_772.md).

### Saved selections in large layered RGB8 TIFFs (checkpoint 771)

The authenticated Photato TIFF download preserves the saved channels, and the Adobe-compatible action resource decoder restores them from the exported bytes. Both interfaces use the native TIFF codec. HTTP transfer limits still apply.

[Qualification](SOURCE_PUBLICATION_771.md).

### Large classic RGB TIFF input and output (checkpoint 770)

Authenticated Photato uploads and action resources share the expanded TIFF input, including hidden straight RGB samples. The TIFF writer targets local files and Data through the same compression, endian and profile options. HTTP transfer limits still apply.

[Qualification](SOURCE_PUBLICATION_770.md).

### File-backed classic TIFF input and output (checkpoint 769)

Authenticated TIFF downloads and Save As use the same strip serializer through their existing options. The selected HTTP save and download produced identical files, with exact gray and opacity samples after reopening. HTTP transfer and individual layer payload limits still apply.

[Qualification](SOURCE_PUBLICATION_769.md).

### Paged component TIFF input (checkpoint 768)

Desktop Open, authenticated Photato document uploads and action-job TIFF resource decoding use the same file-backed component reader. The optional API advertises the expanded classic strip input. Its existing HTTP transfer limits still apply.

[Qualification](SOURCE_PUBLICATION_768.md).

### TIFF profile embedding (checkpoint 767)

The native save panel, authenticated Photato TIFF downloads and Photato resource jobs share the optional `tiffEmbedProfile` setting. Omission uses the document’s profile choice. The published Adobe TIFF request schema is unchanged.

[Qualification](SOURCE_PUBLICATION_767.md).

### Grayscale TIFF with Save Transparency off (checkpoint 766)

Native Save, authenticated TIFF downloads and Photato resource jobs use the same encoding option. The published Adobe API request keeps its existing TIFF contract.

[Qualification](SOURCE_PUBLICATION_766.md).

### Grayscale PSD and PSB previews (checkpoint 765)

Desktop Save, authenticated Photato PSD and PSB downloads and the Adobe-compatible PSD output encoder share the writer. The hosted Photato and Adobe-compatible action routes matched the four Photoshop preview references.

[Qualification](SOURCE_PUBLICATION_765.md).

### Paged indexed PNG expansion (checkpoint 764)

Desktop Open, authenticated Photato import and both action resource interfaces use the same paged decoder. The two resource paths passed the 8.39-megapixel test. Existing compressed input, scratch and operation limits still apply.

[Qualification](SOURCE_PUBLICATION_764.md).

### Indexed PNG transparency on import (checkpoint 763)

Desktop Open, authenticated Photato import and the existing Adobe-compatible PNG action-resource reader share the native decoder. The regression also compares the authenticated PNG download with a desktop save. The public schemas stay the same.

[Qualification](SOURCE_PUBLICATION_763.md).

### Layered grayscale PNG transfers (checkpoint 762)

Desktop Save and the authenticated Photato download use the same encoder. The HTTP regression uploads a layered PSD and compares its PNG with Desktop Save. Existing Adobe-compatible routes retain their current operation and format limits.

[Qualification](SOURCE_PUBLICATION_762.md).

### Grayscale PNG transfers (checkpoint 761)

Native Open and Save and authenticated Photato import/download share the codec. The Adobe-compatible action resource reader uses the same implementation within its existing local 8-bit PNG limit. Command and request schemas stay the same.

[Qualification](SOURCE_PUBLICATION_761.md).

### Vanishing Point overlays (checkpoint 760)

The authenticated Photato document state reports the open workspace’s showEdges value alongside showGrid and showMeasurements. These preview flags do not change the renderGrids or renderMeasurements settings or add a document edit. This local preview setting has no corresponding Adobe v2 operation.

[Qualification](SOURCE_PUBLICATION_760.md).

### PNG import samples (checkpoint 759)

The desktop and authenticated Photato import paths preserve 8-bit and 16-bit samples. The Adobe-compatible action input uses the same reader within its current RGB8 limit. Import commands and schemas stay the same.

[Qualification](SOURCE_PUBLICATION_759.md).

### PNG export samples (checkpoint 758)

Native Save, authenticated Photato downloads and the Adobe-compatible action-job output share the same PNG encoder. Compression, interlacing, save policy and API schemas continue to apply.

[Qualification](SOURCE_PUBLICATION_758.md).

### RGB8 rendering (checkpoint 757)

The desktop renderer and the existing authenticated render and file routes share the same RGB8 arithmetic. The established API options and file schemas continue to apply.

[Qualification](SOURCE_PUBLICATION_757.md).

### TIFF Save Transparency (checkpoint 756)

Native Save and authenticated Photato transfers share the TIFF implementation. `tiffTransparency` can be true or false and defaults to the existing transparent export. The Adobe-compatible endpoint uses the published options for its output.

[Qualification](SOURCE_PUBLICATION_756.md).

### Layered TIFF saved selections (checkpoint 755)

Photato’s native Save and authenticated file routes use the same codec. Ordinary Save preserves editable layers by default. Download or Save a Copy can keep layers with `tiffLayers: true`. The Adobe v2 TIFF schema continues to expose its published flattened output.

The transfer capability lists the extended scope. Named saved alpha is supported in editable RGB8 TIFF input and output. [Qualification](SOURCE_PUBLICATION_755.md).

### Vanishing Point raster grids

Manual grid intervals use the same calibrated plane metric as measurement-linked intervals. The returned scene intervals describe the grid used for both preview and output. [Qualification](SOURCE_PUBLICATION_754.md).

Set the top-level `renderGrids` boolean on `filter.vanishingPoint` to rasterize the saved or supplied plane borders and grid lines on Apply. The option defaults to false. The raster uses the current plane grid size or linked measurement scale. Use `newLayer:true` for a separate layer. The planes remain editable, and undo restores the exact prior document. The open workspace’s `renderGrids` field reports the pending desktop choice independently from `showGrid`, which controls the preview overlay.

[Qualification](SOURCE_PUBLICATION_753.md).

### Vanishing Point preview navigation

The open desktop workspace publishes its current `zoom` and `pan` in the authenticated workspace state. Pan uses preview offsets in view points. These fields are read-only observations of the desktop view. The desktop Zoom and Hand tools share the same workspace state and never create an undo step. [Qualification](SOURCE_PUBLICATION_751.md).

### Vanishing Point clipboard placement

Send a `paste` operation to `filter.vanishingPoint` with a `sourceLayerID` and a `canvasPaste` object containing `origin` (an object with `x` and `y`), `width` and `height` in document pixels. A separate plane may be created later. The alternative plane placement takes `plane`, `at`, `width` and optional `pasteHeight` on the operation itself.

The workspace reports which placement is active in `selectedPaste`. Free canvas paste uses the same renderer and document history as a perspective paste. [Qualification](SOURCE_PUBLICATION_749.md). The side handles and arrow keys update the same placement, without adding a command. [Side handle and nudge tests](SOURCE_PUBLICATION_750.md).

### Vanishing Point paste transforms

Send a `paste` operation to `filter.vanishingPoint` with a `sourceLayerID` and the destination `plane`. Supply `at` in normalized plane coordinates. Both `width` and optional `pasteHeight` use fractions of the metric plane width. Omit `pasteHeight` to keep the donor's aspect ratio. Supply `angle` in degrees. Set `flip` for left-to-right reflection and `flop` for top-to-bottom reflection in the pasted rectangle's own coordinates.

The native editor and Photato API share the same renderer and document history. The workspace state exposes the current transform in `selectedPaste`. [Qualification](SOURCE_PUBLICATION_748.md).

### Vanishing Point Eyedropper

Send `vanishingPoint.sampleColor` to the authenticated document command endpoint with the current revision. Supply the target `layerID` and point coordinates `x` and `y` in document pixels. Optional `settings` and `operations` use the same format as `filter.vanishingPoint`. Pass `newLayer: true` to sample the preview that would result from applying the draft to a separate layer.

The response returns `revision`, `color` (RGB with alpha set to 1) and `coverage` from the point sample. Omit `operations` to read the original composite. The command leaves the source document and its Undo history unchanged. [Qualification](SOURCE_PUBLICATION_747.md).

### Vanishing Point Marquee patches
Send a `marquee` operation to the authenticated `filter.vanishingPoint` command. The source and destination rectangles use their own plane index and rectified plane fractions. Rotation is in degrees about the destination center. Feather is in destination image pixels. The existing `opacity`, `clip` and `heal` options apply.

```json
{
  "kind": "marquee",
  "marquee": {
    "source": {"plane": 0, "lower": {"x": 0.1, "y": 0.2}, "upper": {"x": 0.25, "y": 0.4}},
    "destination": {"plane": 0, "lower": {"x": 0.6, "y": 0.5}, "upper": {"x": 0.75, "y": 0.7}},
    "feather": 1
  },
  "opacity": 100,
  "heal": "off"
}
```

The patch uses bicubic interpolation to sample the visible composite and preceding operations in the request. The outer document selection, layer protection, new-layer option and document Undo apply through the same transaction as the desktop. The desktop marquee outline is a workspace selection. Its movement alone does not write pixels.

Set `"wrap": true` on either rectangle to continue it across linked surfaces. Coordinates stay relative to that rectangle's anchor plane. For example, with a plane linked to its right edge, a wrapped rectangle anchored on plane 0 can span `x: 0.8` to `x: 1.2`. Set both rectangles to wrap when both the donor and destination span a hinge. Keep `clip: true` to restrict coverage to the linked faces, or set it to false to allow the anchor plane's projection in uncovered areas. The workspace state reports `marquee.wrap`, `allowMultiSurfaceMarquee` and `clipOperationsToSurfaceEdges`. Omitted or false `wrap` retains single-plane behavior. This operation is part of the Photato API.

The floating Marquee’s desktop scale and rotation handles use the same `destination` rectangle and `angle`. Scale around the rectangle center by changing the bounds equally on opposing sides. `angle` is clockwise in plane degrees.

### Linked Brush and Stamp strokes

Set `straightStroke: true` on a `brush` or `clone` operation to connect the first and last document-pixel points. Desktop Shift-drag and Shift-click use the same renderer. For a Shift-click replay, send the previous endpoint and the clicked point. A one-point request still applies a single dab.

To confine a `brush` or `clone` operation to a perspective Marquee, include `strokeSelection` with `plane`, `lower`, `upper` and optional `wrap`, using the same rectified coordinates as a Marquee patch. The selection and stroke each have their own wrapping flag. Stamp can sample from outside the selection. Omit `strokeSelection` to use the entire eligible destination.

Set `wrap: true` on a `brush` or `clone` operation to continue the stroke through the linked faces. Keep `clip: true` to confine the destination to those faces. With clipping disabled, marks outside the group extend the perspective of the last face the stroke crossed. Point coordinates are document pixels. A wrapped Stamp can supply `sourcePlane` to identify the projection of an aligned donor beyond a visible edge. It samples an immutable view of the composite and earlier operations.

The desktop's Allow Multi-surface Operations menu item enables wrapping. API clients opt in per stroke, so previously saved commands still use their single-plane projection. The workspace reports `allowMultiSurfaceOperations` and the existing `allowMultiSurfaceMarquee` flag. Linked strokes, including healed ones, share the document transaction and Undo.

### Vanishing Point scene export (checkpoint 737)

Send `POST /v1/documents/{shareID}/commands` with the current shared document revision and one of the advertised `sceneExport.formats` values:

```json
{
  "command": "vanishingPoint.export",
  "revision": "<current revision>",
  "parameters": { "format": "3ds" }
}
```

The response is an `application/zip` attachment. `3ds` includes a mesh, its companion VPE scene and their shared PNG textures. `vpe` includes the scene and textures. Export uses the saved planes and visible composite. It leaves document and Undo state intact. The desktop can also export a draft directly from the filter before applying it.

Document transfers must be enabled. A disabled transfer returns 403, an already-running transfer returns 429, and a stale revision or a source changed during export returns 409. An unsupported format returns 400. The service discards the output if the share or transfer authorization is revoked while it renders. Exports have a 4,096-pixel texture side limit, a combined 16,777,216-pixel texture budget and a 128 MiB output limit. [Evidence](VANISHING_POINT_REFERENCES.json).

### Vanishing Point grid size (checkpoint 734)

Send `settings.gridSize` with `filter.vanishingPoint` to set the shared Vanishing Point grid spacing. It accepts a number from 1 to 1,000 and defaults to 100. The document state reports a nondefault value as part of its editable settings. Both PSD and PSB downloads keep the fractional spacing. [File and API checks](SOURCE_PUBLICATION_734.md).

### Vanishing Point plane exchange (checkpoint 733)

Document state and `filter.vanishingPoint` accept measured connected-plane geometry. The optional `rotationSign` is `-1` or `1`. For imported planes, replay the returned `calibration` object alongside its parent, edge, angle and depth. The service validates the shared edge. With document transfers enabled, a PSD or PSB download can retain supported planes. An unchanged recognized plane record is preserved verbatim. [File and API checks](SOURCE_PUBLICATION_733.md).

### Vanishing Point on cropped layers (checkpoint 732)

With `newLayer: false`, `filter.vanishingPoint` can grow the target raster to cover a Brush, Clone Stamp or Paste operation. The target layer ID, existing samples and mask placement are retained. The current selection and transparency or image locks still apply. [Native and HTTP checks](SOURCE_PUBLICATION_732.md).

### Vanishing Point Heal (checkpoint 731)

Send an optional `heal` string on a Brush, Clone Stamp or Paste operation in `filter.vanishingPoint`. The values are `off`, `luminance` and `on`. Omit the field for the default Off. Workspace state includes the active Brush/Stamp mode and selected paste mode. [Archive and replay checks](SOURCE_PUBLICATION_731.md).

### Vanishing Point maximum-size cameras (checkpoint 730)

The existing authenticated `filter.vanishingPoint` command accepts finite, non-negative focal lengths. A requested zero can recover the camera from measured orthogonal axes across a linked hinge. If that calibration is unavailable, the command uses the first plane or the longer canvas side. The resulting projection must be valid. The document state returns the resolved focal length for replay. [Archive and replay checks](SOURCE_PUBLICATION_730.md).

### Narrow Vanishing Point strokes (checkpoint 729)

The existing authenticated `filter.vanishingPoint` command uses area coverage for thin projected brush and stamp marks. The capability response describes the shared rendering work budget. [Native/API checks](SOURCE_PUBLICATION_729.md).

### Vanishing Point preview reuse (checkpoint 728)

The workspace reuses its prepared edit on Apply. The authenticated `filter.vanishingPoint` command still uses the same edit, error handling and history. [Native/API output checks](SOURCE_PUBLICATION_728.md).

### Full-resolution Vanishing Point (checkpoint 727)

The native workspace and authenticated `filter.vanishingPoint` operation support bounded perspective edits on larger canvases. Paste source and per-program work budgets still apply. [Qualification](SOURCE_PUBLICATION_727.md).

### Cropped-layer retouch rendering (checkpoint 726)

The editor and authenticated `retouch.stroke` operation share the same compositor. The renderer uses a bounded area when an eligible transparent raster expands. [Retouch guide](RETOUCH_SAMPLE_REUSE.md).

### RGB depth conversion for retouch samples (checkpoint 725)

The authenticated `retouch.stroke` operation uses the native depth converter before a sampled stroke. It retains the request format, sampled values and editable correction-layer history. [Retouch guide](RETOUCH_SAMPLE_REUSE.md).

### Sampling for Clone Stamp and Healing Brush (checkpoint 724)

Clone Stamp uses stored linear samples for native RGB32 targets, including authenticated commands and recorded replay. Opaque Normal stamping uses the measured Photoshop interpolation during native preview and commit. [Sample evidence](CLONE_STAMP_REFERENCES.json)

The authenticated `retouch.stroke` operation can use the matching raw canvas render for multilayer sampling. The request format, source selection and editable correction-layer history are the same. A stale render or a different sampled layer stack triggers fresh composition. [Retouch guide](RETOUCH_SAMPLE_REUSE.md)

### Refine Hair (checkpoint 723)

Pass `settings.refineHair=true` to `selection.refine` with a rough selection or `fromLayerMask=true` and a pixel mask. The local pass runs before the requested brush strokes. Selection and layer mask edits retain their existing Undo and revision checks. [Refine Hair guide](REFINE_HAIR.md)

### Relink a projected Smart Object (checkpoint 722)

`smartObject.linked.relink` takes the authorized asset ID, its current fingerprint and the target layer ID. Start with the document revision returned by the state endpoint. The native renderer retains the same edge samples for the tested identical-source rebind while keeping editable filters and one Undo. [Linked artwork guide](LINKED_FILTER_EDGE_EXCHANGE.md)

### Layered PSD and PSB with editable type (checkpoint 721)

Desktop Save As, `document.saveAs`, and authenticated `file.psd` and `file.psb` downloads share the corrected type tag and whole-pixel type sampler. The tested downloads match native file bytes in all three RGB depths. [Layered file guide](LAYERED_TYPE_EXCHANGE.md)

### Recover Transparency (checkpoint 720)

`selection.refine` accepts `settings.transparency`. An empty object estimates a smooth background. Set `backgroundLayerID` inside it to use an aligned reference pixel layer. The command requires a single image-layer guide for this mode. Use `settings.decontaminate` for backing-color removal and the existing output value to choose a mask or transparent cutout. Both input forms, options and history use the desktop engine. [Transparency guide](TRANSPARENCY_RECOVERY.md)

### Remove Related Elements (checkpoint 719)

Use `retouch.remove` with `beginRelatedElements`, an object-marking `stroke`, and `findRelatedElements`. The state exposes `removeTool.relatedElements`. Use `configureRelatedElements` with `enabledElements` to choose suggested shadows and reflections. The original strokes become the reviewed object mask and the brush then refines the visible mask. `preview` requires document-transfer permission. `apply` creates a new correction layer and `cancel` discards the review. [Remove Related Elements](REMOVE_RELATED_ELEMENTS.md)

### Generative Remove (checkpoint 718)

`retouch.remove` accepts `settings.mode: generativeOn` for an eligible shared RGB document when the editor has a local LaMa512 model. The state exposes `generativeAvailable` and `resolvedProcessing`. Brush edits and reviewed distractions share one prepared transaction. Use `execute` to submit ordered strokes, or `configure`, `stroke`, and `apply` to stage them. The existing raw `preview` route requires transfer permission and remains capped at 16 megapixels. [Generative Remove](REMOVE_GENERATIVE.md)

### General distractions review (checkpoint 717)

`retouch.remove` adds `findDistractions` and `configureDistractionReview`. The find call creates one review with typed categories and counts. Configure replaces the enabled categories and can set opacity. `stroke` and `preview` share native marking. `apply` records one Undo and `cancel` clears the review. `resolvedProcessing` can report `localFillWhenEligible` in Auto with a configured LaMa512 model. `Generative AI Off` forces traditional fill. [Operation details](REMOVE_GENERAL_DISTRACTIONS.md)

### Approved large linked originals (checkpoint 654)

Approved local PSD, PSB and chunked Photato linked originals can use private backing up to 2 GiB during placement, relink, updates, and packaging. The raw `source` and `linked-source` routes still return HTTP 413 above 64 MiB for linked originals. The 128 MiB shared-document budget continues to include owned embedded bytes, raster caches, and other document data. The temporary file backing for an approved external link does not contribute to that budget because the linked parent serializes a reference and its preview. [Development record](LARGE_LINKED_ORIGINALS_654.md)

### Photoshop placement identifiers (checkpoint 653)

The existing PSD and PSB import and save routes use the shared placement identifier and Smart Filter cache fixes. The native duplicate-layer command and its API use the same layer-transfer implementation. Cached linked copies save against their own source record. Command schemas and transfer size limits are unchanged.

### Gigabyte-scale original files (checkpoint 651)

The local chooser accepts eligible PSD, PSB and chunked native originals up to 2 GiB using file-backed storage. `documentTransfers.nativeArchives.streamingEmbeddedSourceVersion` identifies archive 97 for originals above 512 MiB. The generated child capability reports its disk-backed and in-memory output limits. Existing native archive negotiation accepts version 97. The Photato and Adobe-compatible HTTP transfer budgets still apply. [Development record](GIGABYTE_SMART_OBJECTS_651.md)

### File-backed layered originals (checkpoint 650)

The desktop accepts eligible PSD, PSB and chunked native originals up to 512 MiB. Paged readers admit embedded originals above 256 MiB against the scratch budget. `documentTransfers.nativeArchives.fileBackedEmbeddedSourceVersion` identifies native archive 96, and `documentTransfers.photoshopContainers.photoshopSourceRecords` describes the size and paging thresholds. Archive negotiation accepts explicit version 96. Photato's source POST, shared-document and file download retain their existing HTTP admission budgets. [Development record](FILE_BACKED_SMART_ORIGINALS_650.md)

### Large embedded document originals (checkpoint 649)

The desktop permits up to 256 MiB of encoded PSD, PSB or chunked native data per embedded original. `smartObjects.sourcePlacement.maximumLocalDocumentSourceBytes` describes that file-based limit. The authenticated source POST retains its 64 MiB body limit, and the shared-document and file download limits remain 128 MiB. An explicit `X-Photato-Archive-Version: 95` is required to download a native document that retains an embedded original above 64 MiB. Explicit version 94 is also available, including for the Multichannel order it introduced. [Development record](LARGE_EMBEDDED_ORIGINALS_649.md)

### Photoshop source records (checkpoint 648)

The `documentTransfers.photoshopContainers.photoshopSourceRecords` capability describes bounded open descriptors, chunked file output and encoded source accounting during paged reads. Desktop Open and Save, Photato file transfers and the Photoshop-compatible job codec share this handling. [Development record](EMBEDDED_SOURCE_RECORDS_648.md)

### Generated embedded PSB sources (checkpoint 647)

The `documentTransfers.photoshopContainers.generatedEmbeddedPSB` capability describes the raw, PackBits and compatibility-off preview order. The writer tries the 64 MiB budget first, then the 256 MiB budget introduced in 649. Native save, Photato transfers and Photoshop-compatible job output use the shared encoder. The caller's preview option sets the parent file's preview. An eligible generated child can omit its process preview and retain its editable layers, alpha and auxiliary data. [Development record](EMBEDDED_SMART_SOURCE_647.md)

### Large Smart Filter file transfers (checkpoint 646)

The shared Photoshop file codec preserves implicit RGB source pixels and Smart Filter mask coverage on eligible large files. The authenticated `POST /v1/documents/import` and `GET /v1/documents/{id}/file.psb` round trip preserves the embedded source, editable High Pass and white mask on the tested 9-megapixel file. Adobe-compatible Execute Actions keeps using the shared Photoshop codec and its published output formats. The change affects codec storage and performance. Endpoint schemas, request budgets and selected output options keep their existing contracts. [Development record](PSD_SMART_FILTER_PAGING_646.md)

### Editable Gradient Overlay (checkpoint 645)

Supported `Gradient Overlay` controls now survive PSD and PSB import, native Save and authenticated file downloads. The existing layer-style edit contract applies to the reopened effect. The document-transfer capabilities describe the shared codec under `photoshopContainers.editableLayerEffects`. [Development record](PSD_GRADIENT_OVERLAY_645.md).

### Linked raster preview rounding (checkpoint 644)

Authenticated PSD and PSB downloads, approved Save As and resource jobs use the same preview rounding as the native renderer for supported linked RGB8 and RGB16 raster layers. Tests compare desktop and download bytes at each depth, and verify the retained composite of an unresolved linked cache through both job interfaces. [Development record](LINKED_PREVIEW_644.md).

### Nested Photoshop source decoding (checkpoint 643)

The existing PSD and PSB upload and Adobe Execute Actions job paths restore nested Photoshop sources, preserving the embedded data, layer-comp selection and supported Smart Filters. The iterative reader uses the existing eight-level nested source guard. This repair changes neither command fields nor transfer limits.

[Development record](PSD_NESTED_SOURCES_643.md).

### Older editable Photoshop shapes (checkpoint 642)

`photoshopContainers.liveShapes.legacySolidFillRecords` identifies the older shape records. A supported RGB solid fill with a matching live vector contour opens as an editable shape. Its separate user mask remains editable. An unchanged shape keeps its original records through native Save and authenticated PSD or PSB downloads. A geometry edit writes the current shape records with the same mask.

[Development record](PSD_LEGACY_SHAPES_642.md).

### Bounded RGB viewports (checkpoint 690)

Send the `X-Photato-Viewport` header with a JSON object to `GET /v1/documents/{id}/preview.png`, `channel-preview.png`, or `proof-preview.png`. Fields `x`, `y`, `width`, and `height` specify a positive rectangle in top-left document pixel coordinates. Supply both `outputWidth` and `outputHeight` to reduce the rectangle, or omit them to keep the source dimensions.

The authenticated response represents the committed document and the selected preview view. An optional `X-Photato-Revision` rejects a stale revision with status 409. Invalid or out-of-bounds requests return 400. The 16,777,216 source-pixel and 4,194,304 output-pixel limits return 413 when exceeded. Unsupported preview contexts return 422. The existing routes keep their normal presentation when the viewport header is omitted. [Qualification](SOURCE_PUBLICATION_690.md)

The viewport header belongs to Photato’s local API. The published Adobe v2 contract defines document and job endpoints. [Adobe OpenAPI reference](https://github.com/AdobeDocs/ffs-photoshop-API/blob/main/static/photoshopv2-api.json)

### Paged Pattern Overlay overviews (checkpoint 692)

The ordinary composite, channel and proof PNG routes can reduce supported large oblique Pattern Overlay documents in tile order with a bounded working buffer. The editor shares that reducer for wide fitted views. The exact source pixels are still evaluated. The existing explicit viewport header applies its own source and output limits. [Qualification](SOURCE_PUBLICATION_692.md)

### Quarter-turn Pattern Overlay overviews (checkpoint 691)

The ordinary composite, channel and proof PNG routes can reduce an eligible maximum-size quarter-turn Pattern Overlay without a full-resolution composite. The rotation, scale and phase must keep the existing interpolation weights repeatable across the image. This extends the standard large-document overview. Explicit `X-Photato-Viewport` requests still use the bounded document-coordinate crop. [Qualification](SOURCE_PUBLICATION_691.md)

### Opaque Pattern Overlay previews (checkpoint 689)

`layerStyles.patternCanvasPreview` describes bounded display for an opaque overlay on a supported repeating RGB layer stack. The existing `preview.png`, `channel-preview.png`, and `proof-preview.png` routes use the native preview renderer. Requests retain their existing response size and revision checks. A working-pixel or container export continues through the full-resolution renderer. [Qualification](SOURCE_PUBLICATION_689.md)

### Pattern Overlay on large RGB canvases (checkpoint 688)

The layer style capability reports `regionalPatternOverlay`. Send a basic Pattern Overlay to `layer.style` or modify it through `layer.style.patch`, using a pattern already present in the document. Rendering preserves document and linked layer coordinates when working in regions. Basic Pattern Overlay can use the full 300,000-pixel document dimension. Other effects still use the whole-canvas preparation limit reported by `maximumCanvasPixels`.

For editable RGB PSB transfers, send `X-Photato-Export-Options: {"psdMaximizeCompatibility":false}` to omit the merged image. The saved pattern and overlay remain editable. Maximum-size PSB files can exceed the HTTP response budget because the format still has a placeholder image when compatibility is disabled. Use the native file-backed save for those files. The published Adobe Photoshop API v2 layer-effects contract currently documents Drop Shadow. Pattern Overlay editing uses the Photato commands above.

[Qualification](SOURCE_PUBLICATION_688.md)

### Editable Photoshop Pattern Overlay (checkpoint 687)

`documentTransfers.photoshopContainers.editableLayerEffects.patternOverlay` describes editable single Pattern Overlay interchange. The existing `layer.style` and `layer.style.patch` commands use the native style model. PSD and PSB download preserve embedded tiles, reference point, scale, angle, link, opacity and blend mode. [Development record](EDITABLE_PATTERN_OVERLAY_687.md)

### Legacy shape pattern scaling (checkpoint 686)

`documentTransfers.photoshopContainers.liveShapes.legacyRGB8PatternGrid` describes the scaled legacy pattern tile behavior. Existing `shape.edit`, preview and PSD/PSB import and download share the desktop renderer and retain editable scale and phase. [Development record](LEGACY_PATTERN_SCALING_686.md)

### Legacy pattern placement and Normal RGB8 opacity (checkpoint 685)

`documentTransfers.photoshopContainers.liveShapes` advertises `legacyPatternFillRecords` and `normalRGB8Opacity`. Native preview and existing file downloads use the same opacity and shape renderer. Existing `shape.edit` requests retain fractional phase and embedded pattern identifiers. Linked legacy phase follows the stored reference point. Adobe v2 exposes no dedicated shape endpoint. [Development record](SHAPE_EDGE_COMPOSITING_685.md)

### Patterned shapes and live lines in PSD and PSB (checkpoint 684)

`documentTransfers.photoshopContainers.liveShapes.paints` lists the supported editable fill and stroke types. Use the existing `POST /v1/documents/import`, `shape.edit`, and `GET /v1/documents/{id}/file.psd` or `file.psb` operations. Embedded pattern references, linked or document phase, and supported line endpoints survive the round trip. The published Adobe v2 contract has no dedicated shape endpoint. File resources use the shared native codec where admitted by the job. [Development record](EDITABLE_SHAPE_PATTERNS_684.md)

### Gradient shape paint in PSD and PSB (checkpoint 683)

`documentTransfers.photoshopContainers.liveShapes.paints` lists the supported editable fill and stroke types. Use the existing `POST /v1/documents/import`, `shape.edit`, and `GET /v1/documents/{id}/file.psd` or `file.psb` operations. Supported gradients retain their stops, placement and interpolation. The published Adobe v2 contract has no dedicated shape endpoint. File resources use the shared native codec where admitted by the job. [Development record](EDITABLE_SHAPE_PAINT_683.md)

### Editable PSD and PSB shapes (checkpoint 641)

`photoshopContainers.liveShapes` advertises RGB8/16 rectangles, rounded rectangles and ellipses with supported solid paint. The native and API save paths retain the editable path, dimensions, independent corner radii and the supported stroke properties. A solid-color stroke can use width-relative dash lengths with a zero phase. Native opens and file uploads restore the shape layer and its original cache. Native Save and `GET /v1/documents/{id}/file.psd` or `file.psb` use the same shape serializer. Existing shape commands edit the covered layers.

[Development record](PSD_ROUNDED_ELLIPSE_641.md).

### Vector print output (checkpoint 639)

Use `print.configure` with `settings.vectorData` to set Include Vector Data. It defaults to true. The native print job and downloaded `print.pdf` use eligible top-layer vector outlines in printer-managed RGB document output. Proofing and separations use raster output. Native projects retain the setting, and editable PSD and PSB use the supported Print Style field when the option is set.

[Development record](VECTOR_PRINT_639.md).

### Document print settings (checkpoint 638)

A native Save, Save As, Save a Copy or downloaded `file.photato` now includes the current document's committed print settings. A native file also keeps the hard-proof condition when selected. PSD and PSB files update the supported values in Adobe Print Information and Print Style. `printing.documentPersistence` advertises the format scope. `print.configure` still limits the pending settings to the shared document and keeps the local app defaults intact.

[Development record](DOCUMENT_PRINT_SETTINGS_638.md).

### Remember print settings (checkpoint 637)

`printing.settingsSource` reports `defaults`, `photoshopFile`, or `document`. A native Print sheet accepted with Done or Print saves reusable local defaults. A supported Photoshop Print Information or Print Style resource supplies document values on open. API clients use the usual `print.configure`, `print.settings.read`, and `print.pdf` operations. Configuration through the API stays scoped to the shared document.

[Development record](PRINT_SETTINGS_637.md).

### Large photo printing (checkpoint 636)

`printing.maximumPixels` now allows up to 36,000,000 pixels in the prepared raster. `printing.clipsOversizeSourceToPrintableArea` indicates that an oversized original at a fixed scale can print its visible area within that budget. Both native and API production retain the original output scale and position. Image color and plate counts remain subject to the prepared-byte budget. `print.configure` and `GET /v1/documents/{id}/print.pdf` share these settings and layout.

[Development record](LARGE_PRINT_636.md).

### Print Selected Area (checkpoint 635)

Use `print.configure` with `settings.selectedArea: true` before downloading `GET /v1/documents/{id}/print.pdf`. The document must already have a selection. `printing.maximumPixels` limits the output rectangle and `printing.pixelLimitAppliesTo` reports `outputRegion`. `printing.maximumDocumentDimension` is 300,000. The existing share, heap, preparation and output limits still apply.

[Development record](PRINT_SELECTED_AREA_635.md).

### Print separation pages (checkpoint 634)

Set `print.configure` with `settings.content: "separations"` to prepare individual grayscale pages. The shared native output emits the process and saved spot planes for flat or eligible layered CMYK, Duotone and Multichannel. Multichannel follows the relative order of printing plates and saved spots. Ordinary selection masks do not become pages. Use `settings.sixteenBit: true` for 16-bit image samples. The existing `/v1/documents/{id}/print.pdf` route and printer permission rules apply. Supported cases are described under `printing.separations` in the authenticated catalogue.

### Return to CMYK with spot inks (checkpoint 633)

When converting Multichannel to CMYK through `document.convertMode`, the standard ordered Cyan, Magenta, Yellow and Black plates become native process components if they have the expected swatches and zero Solidity. Additional plates become spot channels. Existing saved masks keep their relative order with those spots. A same-depth return retains the process and spot samples. PSD and PSB file output uses the same process words in the merged preview for an aligned opaque CMYK layer. The authenticated catalogue describes this under `documentModes.multichannelCMYKReturn`. Command, permission, archive and Adobe v2 schemas retain their existing formats.

### Layered Multichannel conversion (checkpoint 632)

When `mergeVisible` is true, `document.convertMultichannel` and `channel.deleteProcess` now compute the requested separations from eligible native CMYK and Lab raster stacks using the same component compositor. Eligible inputs are ungrouped Normal layers with retained components and supported masks. Hidden artwork is excluded. The catalogue lists `cmyk` and `lab` under `inkModes.largeMultichannel.nativeLayeredSeparationModes`. Payloads, permissions, Undo and result schemas keep their existing formats. Firefly v2 has no separate process-separation conversion route.

### Multichannel spot output (checkpoint 631)

Authenticated `GET /v1/capabilities` advertises `inkModes.photoshopSpotOutput` for PSD and PSB. After `document.convertMultichannel` or `channel.deleteProcess`, the shared file writer retains saved spot ink's numerical density, name, display color, Solidity, existing Photoshop identifier and relative channel order. A reopened Multichannel Photoshop document exposes the spot as an editable printing plate. This requires no request change or archive schema migration. Firefly v2 has no dedicated spot-preservation operation.

### Workflow Guide control targets (checkpoint 630)

An authenticated `GET /v1/capabilities` response includes an optional `dialogControl` label for menu targets with a matching dialog. It identifies the preferred first control in that dialog. `savedSelection` identifies Save Selection, and `loadSelection` identifies Load Selection. Their controls include the name field, Channel picker and confirmation button. Existing `kind`, `label` and `dialog` fields retain their format. Local target resolution can fall back to an available control when a dialog's layout omits the preferred field. The desktop handles highlight replay without producing an editing operation. Adobe v2 has no corresponding endpoint.

### Multichannel row order (checkpoint 629)

In a Multichannel document, `channel.edit` accepts `action: "moveMultichannel"`, a printing plate or saved channel UUID as `target`, and an integer final `index` within `selectionChannels.multichannelOrder`. It commits one undoable edit, using the same command as the Channels panel gestures. The former group-relative `move` actions still address that group's indices. Capability discovery advertises the mixed-order archive version 94. Firefly v2 has no documented endpoint.

### Drag channels (preview 628)

`GET /v1/capabilities` includes `alphaChannels.nativeDrag`. Dropping an individual channel onto New Channel or another matching open image uses the numerical operation exposed as `channel.duplicate`. Drag-to-trash uses `channel.deleteProcess`, `channel.edit` with action `delete`, or `ink.channel.manage` with action `delete`, as appropriate. Reordering saved channels or Multichannel ink plates uses the corresponding `move` action. Existing permissions, revisions and payloads apply to all four commands. Firefly v2 has no documented channel drag endpoint.

### Delete process channels (preview 626)

`channel.deleteProcess` takes a `components` array of one to three distinct zero-based integers in the active 8- or 16-bit RGB, CMYK or Lab mode. The operation retains at least one process component and converts the surviving separations into editable Multichannel plates. Set `mergeVisible: true` to authorize merging visible layers and discarding hidden layers when required. The default is false. Success returns the updated shared document state after one undoable edit. Invalid specifications, stale revisions, busy interactions and missing layer-merge consent are rejected. Discover the parameters and output state through `alphaChannels.processDeletion` and `selectionChannels.processDeletion`. The native recorder can replay this edit in the stored input color mode. Firefly v2 defines no corresponding endpoint.

### Workflow Guide menu and dialog highlights (preview 621)

An authenticated `GET /v1/capabilities` response may include `dialog` on a lesson step's existing `target`. The values are `duplicateLayer`, `newLayer`, `savedSelection`, `imageExport`, and `save`. For a menu target, the value identifies the dialog that can receive the cue when the menu command opens it. For a control target, it identifies the dialog that contains the control. Existing `kind` and `label` values keep their formats. Highlighting and Show Me run in the desktop app. The catalogue is read-only and Adobe v2 defines no corresponding operation.

### Paged Multichannel printing plates (checkpoint 620)

Desktop Open and Save, Photato document transfers, and currently supported Photoshop file resource operations use the shared Multichannel PSD/PSB codec. Capability discovery adds paged printing plates at 8 and 16 bits. `documentTransfers.multichannelPhotoshop.maximumPixels` and `alphaChannels.photoshopInterchange.printingPlateMaximumPixels` report the logical canvas limit. `printingPlateDenseMaximumPixels` preserves the bound for dense access. Large editable Photato downloads require `X-Photato-Archive-Version: 93`. Numeric plate read and write operations use a zero-based integer offset into the plane. File and scratch limits continue to apply. Adobe v2 gains no new dedicated ink-channel command or route.

### Ranked Workflow Guide and Show Me (checkpoint 619)

`GET /v1/capabilities` returns `workflowGuide.suggestionOrder` in likely-first order within each editor context. `workflowGuide.preferences` reports `maximumSuggestions`, `defaultMaximumSuggestions`, `allowedMaximumSuggestions`, `opensAtLaunch`, `isShown`, and the native Settings path. Results are filtered for desktop eligibility before applying the limit. Each lesson step now has `target` with `kind` (`menu`, `tool`, or `control`) and `label`. The guide observes the current session locally and saves only the display preferences. App clients can read their values and task catalogue through the existing authenticated route. The highlight and settings controls are desktop presentation features. Adobe v2 routes have no corresponding controls.

### Deep RGB PSD and PSB compatibility setting (checkpoint 618)

`psdMaximizeCompatibility=false` now applies to eligible editable RGB8/16/32. The shared native serializer omits the process preview and retains saved alpha, spot and Quick Mask planes. It writes a fixed process placeholder, using PackBits or raw storage when a wide PSD auxiliary row could overflow the PackBits field. Layer compression remains an independent choice. The existing `Never` preference applies to the same eligible output. `Ask` prompts on native interactive saves and retains a complete preview for unattended requests. Photato job options and downloads keep their existing permission and byte limits. Adobe v2 output retains the published request fields and default preview. Capability discovery describes the three RGB depths in `documentTransfers.photoshopContainers.optionalMergedPreview`.

### Workflow Guide catalogue (checkpoint 617)

The desktop lightbulb next to Export As opens the same panel as **Window > Workflow Guide**. The panel fits its content to the available screen height, and longer content scrolls while navigation stays visible. The catalogue reports these affordances as `toolbar` and `panelSizing`.

The authenticated `GET /v1/capabilities` response includes `workflowGuide`, the read-only catalogue used by **Window > Workflow Guide**. `menu` names the window command, `optional` is `true`, and `processing` is `local`. `suggestionOrder` maps editor context names to ordered lesson IDs. The desktop filters those lists by the active document and layer state before showing up to four suggestions.

Each entry in `lessons` has `id`, `title`, `requirement`, and `steps`. A step contains `instruction` and may contain the `observedCheck` identifier for a change the desktop can recognize. A lesson may contain a `diaryAnchor` for its development record. `scope` describes the catalogue. Fetching it leaves documents and editor history untouched. Workflow Guide is a Photato feature with no Adobe Photoshop v2 endpoint.

### Sparse Photoshop native layer output (checkpoint 616)

Discovery adds `documentTransfers.photoshopContainers.sparseNativeLayerOutput`. Editable Grayscale, CMYK and Lab layer output reuses stored process words and repeated rows through the common PSD/PSB writer. Eligible aligned Gray32 composite previews use the same row support. Desktop saves, Photato API downloads, and supported Photoshop v2 jobs use the shared serializer.

### Sparse Photoshop native process planes (checkpoint 615)

Desktop Open, Photato imports, and both resource job readers share the native component decoder. Discovery adds `documentTransfers.photoshopContainers.sparseNativeProcessInput`. Large Grayscale, CMYK and Lab rasters preserve original process words and alpha samples for Raw, PackBits, ZIP and ZIP with prediction. Native file I/O passed the independent maximum-size Grayscale/16 control. API input and job budgets still apply.

### Large compressed Photoshop layers and masks (checkpoint 614)

Desktop Open, Photato imports, and both resource job readers share the updated parser. Capability discovery adds `documentTransfers.photoshopContainers.sparseLayeredRGBInput` and updates saved-channel import metadata. Large RGB layer pixels, editable pixel masks and saved planes use an implicit value for Raw, PackBits, ZIP and ZIP with prediction. Existing transfer limits apply. The maximum-width ZIP control is independently authored. Photoshop save interoperability still uses Raw or PackBits for the merged preview.

### Large flattened Photoshop RGB import (checkpoint 613)

Desktop Open, Photato `POST /v1/documents/import`, and Photoshop resource inputs in both job interfaces share the same reader. Capability discovery adds `documentTransfers.photoshopContainers.sparseFlattenedRGBInput`. For large flattened Raw and PackBits RGB data, bounded readers keep process and transparency planes separate from later saved channels. Implicit samples and changed tiles preserve editable pixels and alpha within the existing scratch budgets. Native file I/O passed the 300,000 × 300,000 synthetic control. Existing API size limits and Adobe contract still apply.

### Sparse Photoshop saved-channel export (checkpoint 612)

Desktop save, Photato `document.saveAs`, Photato PSD/PSB downloads and applicable outputs of both job interfaces use the shared row writer. Capability discovery adds `alphaChannels.photoshopInterchange.largeSavedChannelExport`. Sparse saved channels supply runs of identical default rows and rebuild changed tile columns. Float32 selected-area and spot output also uses the original gray tile grid, so unchanged source words remain exact. Existing format-specific compression, API size and job limits continue to apply. A maximum-size round trip was checked with native PSB file I/O.

### Large Photoshop saved-channel import (checkpoint 611)

Photato Open, `POST /v1/documents/import`, and the Photato and Adobe-compatible resource jobs share the decoder. Channel capability discovery reports `photoshopInterchange.largeSavedChannelImport`. Large Raw and PackBits planes retain implicit numeric gray with stored tiles for changes. Selected-area and spot Float32 planes retain original gray samples alongside editable coverage. Existing transfer limits, scratch admission and endpoint contracts still apply. The 300,000 × 300,000 control was checked through the native file reader. Large live Photoshop exchange and dense ZIP controls remain open.

Checkpoint485 in progress adds optional/null `settings.ranges[].displayColor` (integer hue0...360,saturation/lightness0...100) to existing Hue/Saturation adjustment-brush settings/state. Sampled display metadata does not change the pixel kernel. Native92 is required to download a document with this retained data; Actions60 retains recorded sampled settings. Old91selected-gray and90video downloads remain supported. Typed command count266unchanged; no new Adobe route. Focused native/API Debug checks pass; normal/nativeUI/finalqualification pending.

Build 523: native layer-mask and Adjustment Brush previews retain validated stroke coverage. Existing `paint.stroke` and `adjustmentBrush.stroke` still accept complete requests and preserve canonical pixels, settings, IDs, history and recording. Capabilities describe retained coverage and fallbacks; no streaming endpoint or Adobe route is added. [Details](RETAINED_MASK_STROKES.md).

Checkpoint484 corrects Quick Mask origin/Selected Areas semantics in existing `channel.edit` and adds `psd.retainedFloat32SelectedGray` state plus native91negotiation for retained selected-area Float32 data. No endpoint or command added. Existing transfer permissions, stale/busy/history rules remain. [Quick Mask semantics](QUICK_MASK_SEMANTICS.md) documents parameters, state, status codes and independent reference limits.

Checkpoint483 adds separately permissioned GET/POST `/v1/automation/events`, complete configuration/state/result schemas and registered-Action mutation guards. Native90/Actions59/266typed document commands remain unchanged; this is a global configuration endpoint. Read [Script Event Actions](SCRIPT_EVENT_ACTIONS.md) for app-wide scope, asynchronous results, persistence, errors and unimplemented Adobe/plugin boundaries.

Checkpoint482 adds developer inventory reconciliation only. Product interfaces remain native90/Actions59/266typed commands; selector counts are not API coverage or functional completion. No new editing operation, route, schema, command, history or cursor behavior. [Scope/evidence](INVENTORY_RECONCILIATION_482.json).

Checkpoint481 adds developer archive tooling outside the application. Photato and Adobe HTTP interfaces, native90, portableActions59 and266typedcommands are unchanged. There is no archive, signing, upload or release endpoint. Selected editing/API regression checks pass104methods perarchitecture in the newlocalpipeline; this is not a fullsuite or publishedFirefly parity claim. [Scope/evidence](ARCHIVE_VALIDATION_481.json).

Checkpoint480: native Color Lookup defaults/reset use Tetrahedral; omitted Photato HTTP parameters retain legacyTrilinear. ExplicitTetrahedral create/set/apply/AdjustmentBrush and Adobe ColorLookup actions share the corrected numeric engine. Existing PSD/native transfers retain original table data and use valid deterministic editable lookup caches. Seven independent Cube references cover RGB8/16/32/DitherOff; other cases remain open. [Exact scope and evidence](INDEPENDENT_COLOR_LOOKUP_480.json). No new endpoint/descriptor/command/version.

**Checkpoint479:** `colorLookup.propertyPreparation` discovery describes asynchronous native Properties preparation and existing busy/status/error/Cancel behavior. Existing adjustment.set/adjustmentBrush.edit request/response/history/revision contracts and Adobe lookup subset are unchanged. No new route/descriptor/command or format. [Guide](LOOKUP_PROPERTY_RESPONSIVENESS.md) · [Evidence](LOOKUP_PROPERTY_RESPONSIVENESS_479.json).

**Checkpoint478:** adjustmentBrush.stroke/object/edit replace support colorLookup with session LUT or Photato preset, partial scalar edits/explicit clearLUT, and read-only lookup state/schema. Same native commands/history/embedded original data. Portable lookup brush requests require Actions 59; native 90/typed 266 unchanged. No invented Adobe route, descriptor or plug-in host. [Guide](ADJUSTMENT_BRUSH_LOOKUP.md) · [Evidence](ADJUSTMENT_BRUSH_LOOKUP_478.json).

**Checkpoint477:** sky.library adds group.create/group.rename/group.delete/move/importBatch and optional groupID for existing import, with operation-specific schemas and observable groups/memberships/filter/dialog state. Native/API share atomic preparation/persistence and revision/cancellation fences. Library edits have no document history. Typed 266/native 90/Actions 58 unchanged; no invented Adobe route or plug-in host. [Guide](SKY_PRESET_GROUPS.md) · [Evidence](SKY_PRESET_GROUPS_477.json).

**Checkpoint476:** video.edit blankLayer shares native creation/history. Video state reports eligibility and logical/stored frame counts. Sparse native downloads require X-Photato-Archive-Version:90; no unqualified Adobe video route is invented. Typed266/Actions58 remain. [Guide](BLANK_VIDEO_LAYERS.md) · [Evidence](BLANK_VIDEO_LAYERS_476.json).

**Checkpoint475:** Interactive AI state/control, layer provenance/original downloads and session-scoped saved-result retrieval/open/Trash use the native generation/recovery engine. Prepare never invokes a model. Shared permissions, revisions, cancellation and lifecycle guards are tested. Typed commands266; no new Firefly v2 route. [API guide](AI_GENERATION_LIFECYCLE.md) · [Evidence](AI_GENERATION_LIFECYCLE_475.json).

**Checkpoint474:** OpenEXR native/API interchange adds file.exr/import/save format plus strict exrCompression/exrSample/exrTransparency options. Shared native Swift decoder/writer retains tested HDR/negative/zero-alpha colors; no Adobe v2/action-job output media type added. All97selected optimized checks pass per architecture/14new. [Guide](OPENEXR.md) · [Evidence](OPENEXR_474.json).

**Checkpoint443:** Adds `pattern.library` for shared groups/presets, selection, organization, PAT import/export and Define, with `patternLibrary` state and operation-specific schemas.256typed/native86/Actions51/settings4; native user-library2 migrates1 read-only. No Adobe endpoint invented. [Guide](PATTERN_LIBRARY.md) · [Evidence](PATTERN_LIBRARY_443.json).

**Imported gradients in build 1018.** The gradient definition accepts an optional boolean `interpolateFinalStop`. The PhotoCraft importer sets it for Classic gradients with zero smoothness so sampling at the final stop retains the source renderer’s Float32 rounding. `gradient.fill.patch` preserves it when omitted, and `gradientFills.activeFill.gradient` returns it for imported fills. Existing documents and API requests can omit the field. [Qualification](SOURCE_PUBLICATION_1018.md)

**Checkpoint442:** Adds `gradient.tool.configure`, `gradient.fill.create`, `gradient.paint` and `gradientTool` state/schemas through shared native factories and prepared history. Options defaults are session-only; portable creation/paint Actions require51.255typed/native86/settings4. No Adobe endpoint invented. [Guide](GRADIENT_CREATION.md) · [Evidence](GRADIENT_CREATION_442.json).

**Checkpoint441:** Read-only `lightPreview` state/schema and `modernAdjustments.interactivePreview` report native paint/retouch pause/resume without changing saved settings, final results or command/format versions. Existing revision tokens include view changes.252typed/native86/Actions50/settings4; no Adobe endpoint added. [Guide](LIGHT_EDITING_PREVIEW.md) · [Evidence](LIGHT_EDITING_PREVIEW_441.json).

**Checkpoint440:** New read-only `tone.histogram` requires a pixel/adjustment `layerID` and shares the native Curves/Levels request, with optional luminance and pixel-layer selection policy, UInt64 counts, strict schemas and stale/busy/session guards.252typed commands; native86/Actions50/settings4 unchanged. No Adobe endpoint added. [Guide](PAGED_HISTOGRAM.md) · [Evidence](PAGED_HISTOGRAM_440.json).

**Checkpoint439:** Existing `text.create`/`text.set`/`text.layout` share new direct native path-entry and curve-editing workflows. New readonly `pathTypeEditing` state/schema/capabilities expose mode, native selection/caret/overset/render/error without new command/route/version.251typed/native86/Actions50/settings4/catalog3 retained. Native/API workflows passbothoptimized architectures; strict imported/point/path output failures remain. [Guide](DIRECT_PATH_TYPE.md) · [Evidence](DIRECT_PATH_TYPE_439.json).

**Checkpoint 438:** Existing `text.create`, `text.set`, portable Actions and supported Adobe text jobs share corrected point-text anchors and native editing. New readonly `textGeometry` state/schema/capabilities describe active/draft metrics, local raster and separate TextKit crop origins, availability/error. No new command/route/version;251typed/native86/Actions50/settings4/catalog3. Selected native/API/Undo workflows pass both optimized architectures; affected suites retain imported-source and Rosettau8output failures. [Guide](POINT_TEXT_LAYOUT.md) · [Evidence](POINT_TEXT_LAYOUT_438.json).

**Checkpoint437development:** New `workspace.panels` (251typed commands) shares native show/hide and complete validated layout with an independent workspace UUID and explicit native global workspace-change permission, off each API session. State/schema/capabilities expose topology/frames/columns/visibility. Native86/Actions50/settings4unchanged. Text edits retain existing APIs.79/80focused cases pass; point-text alignment fails and no stable/full/Photoshop qualification is claimed. [Guide](TYPOGRAPHY_PANELS.md) · [Evidence](TYPOGRAPHY_PANELS_437.json).

**Checkpoint436:** Existing `path.paint` accepts a strict optional `fill` object for contents/colour/pattern/placement/mode/opacity/preserve/feather/antiAlias. Explicit fill excludes brush/stroke/pressure; `paths.fill` reports session state, schemas, availability and limits. Native/API share the existing paint kernel and prepared history/guards. Actions50 captures coverage/pattern; old41/42/49featureminimums retained, typed250/native86/settings4unchanged. History Fill unavailable; no Adobe route invented. [Guide](PATH_FILL.md) · [Evidence](PATH_FILL_436.json).

**Checkpoint435:** `shape.edit` create accepts optional `point:{x,y}`, `fromCenter` and `combine`, mutually exclusive with transform. fromCenter/combine require point; precise placement requires one identity-transformed parametric component with no path override. Other clients retain their original contract. `shapes.creationDraft` and preciseCreation capabilities expose native modal state, schemas and bounds. Same native renderer/history, no Adobe route invented. Typed250/native86/Actions49/settings4 unchanged. [Guide](PRECISE_SHAPE_CREATION.md) · [Evidence](PRECISE_SHAPE_CREATION_435.json).

**Checkpoint434:** `actions.batch` accepts optional `naming` with1–6ordered element objects, startingSerial/platform flags and optional ISO8601 date/timeZone. Explicit naming+suffix returns400. State exposes captured naming while active plus namingCapabilities/request/state schemas. Omitting naming retains old clients. Native and API share the same planner/encoding/protected publication; no Adobe endpoint invented. Typed250/native86/Actions49/settings4 unchanged. [Guide](BATCH_FILE_NAMING.md) · [Evidence](BATCH_FILE_NAMING_434.json).

**Checkpoint433:** Existing `channel.edit` save/load operations now accompany native quick Save/direct Load footer state. `source.kind:smartFilterMask` with owner `id` exposes the shared raw mask projection to selection loading. Strict schema/source lists/capabilities include it; `selectionChannels.footer` discovers current source and availability. No new command/Adobe route invented. Typed250/native86/Actions49/settings4 unchanged. [Guide](CHANNEL_FOOTER.md) · [Evidence](CHANNEL_FOOTER_433.json).

**Checkpoint432:** Existing `retouch.patch` accepts `patternID` instead of `dx`/`dy`, with only diffusion/transparent overrides. Strict alternate schema, document-first saved patterns, selected/captured resource state and separate large-canvas/bounded-solve limits share native Use Pattern preparation and history. No invented Adobe endpoint/unknown descriptor. Typed250/native86/Actions49/settings4 unchanged. [Guide](PATTERN_PATCH.md) · [Evidence](PATTERN_PATCH_432.json).

**Checkpoint431:** Color Lookup RGB stack export adds `.3dl`, `.csp`, `.icc` and `.zip` alongside preserved `.cube`. Single/ZIP routes share native preparation, strict metadata/filename/date/format headers, observable formats and explicit cancel/stale/revocation guards. No Adobe LUT-export route/unknown descriptor invented. Typed250/native86/Actions49/settings4 unchanged. [Guide](COLOR_LOOKUP_FORMATS.md) · [Evidence](COLOR_LOOKUP_FORMATS_431.json).

**Checkpoint 430:** Existing `tone.apply` Equalize now supports paged preparation to native canvas limits. `maximumPixelsByKind` reports per-family bounds; the legacy general `maximumPixels` stays unchanged. Native workspace state adds `overviewOnly`. Native/API/Actions transaction and schema checks pass. Adobe Equalize descriptor mapping stays unqualified. Typed250/native86/Actions49/settings4. [Guide](LARGE_EQUALIZE.md) · [Evidence](LARGE_EQUALIZE_430.json).

**Checkpoint 429:** `transform.reference` changes the active native transform pivot/preset/visibility with a required workspace UUID in addition to the document revision. Strict state/capability/schema discovery and native pointer/stale/busy guards share one setter. No document-byte/Undo/preview change and no Adobe workspace endpoint invented. Typed250/native86/Actions49/settings4. [Guide](TRANSFORM_REFERENCE.md) · [Evidence](TRANSFORM_REFERENCE_429.json).

**Checkpoint 428:** Document state adds `selectionDisplay` with read-only native presentation policy and requested playback. Capabilities/schema describe Core Animation, lifecycle and unchanged data/history/revision contracts. No new typed command or Adobe route; typed 249/native86/Actions49/settings4 remain. [Guide](SELECTION_BORDERS.md) · [Evidence](SELECTION_BORDERS_428.json).

**Checkpoint427:** Existing `artboard.edit` adds `adjacent` with side, optional duplicate/spacing/name; native and API share the request/prepared edit. Bounds now admit current300000-pixel sparse dimensions. Typed249/native86/Actions49 unchanged; no Adobe route added. [Guide](ARTBOARD_NEIGHBORS.md) · [Evidence](ARTBOARD_NEIGHBORS_427.json).

**Checkpoint 426:** Existing application File Handling GET/POST supports `saveDialogFormats` and/or compression patches under the same separate opt-in and preference UUID. Document state exposes visible Save/Copy lists and the preference revision separately from writable encoder capabilities. Typed 249, native archive 86 and Actions 49 remain; settings archive 4. No invented Adobe preference route. All 101 focused tests and 101 selected optimized cases per architecture pass; the universal package is qualified. Full scope and physical UI remain open. [Guide](SAVE_DIALOG_FORMATS.md) · [Evidence](SAVE_DIALOG_FORMATS_426.json).

**Checkpoint 425:** New `layers.selection` shares native single/toggle/filtered-range, All, None and Linked selection, with state, schemas, capabilities and 400/404/409/422 guards. Existing `actions.play` handles pure selection recipes without pixel Undo. Typed catalog 249, native archive 86, Actions 49; no invented Adobe panel-selection route. All 127 focused Debug tests pass. Both optimized architectures pass 393 of 395 cases, including all 66 new feature methods; two exact checkpoint 424 failures remain. The universal package is qualified; current physical UI and full scope remain open. [Guide](LAYER_SELECTION.md) · [Evidence](LAYER_SELECTION_425.json).

**Build 1008:** `layers.filter` accepts `filter.mode: "group"` and attribute values `"advancedBlending"` and `"noAdvancedBlending"`. Group's `matchedLayerIDs` includes closed folder descendants, and `visibleLayerIDs` reflects disclosure. Advanced Blending follows supported layer settings and retained PSD effect flags. See [Layers panel filtering](LAYER_FILTER.md).

**Qualification424:** `layers.filter` adds async Empty/NotEmpty via existing configure/enable plus cancel; state includes evaluation phase/resolved/operationID/candidate/message. Shared native worker, source/lifecycle and HTTP share/token/revision admission; no edit history/recorded Action. Filtering can clear active-layer view selection. Opaque revision hashes are64hex characters, preserving existing256character source-reference limits. Typed248/native86/Actions48 unchanged; no published Adobe panel-state counterpart. All91focused Debugpass; normal358/360each/all57newpass with exact422residuals; universal and bounded actual native workflow pass. Full L01/current suite remain open. [Guide](LAYER_FILTER.md) · [Evidence](LAYER_CONTENT_FILTER_424.json).

**Qualification423:** layers.filter adds document-local filter state, strict patches and native Find/Isolate/selectAll view paths. Selection/disclosure/link-status changes invalidate revisions. Typed248/native86/Actions48; no content/history/archive/recording change for configuration. No published Adobe panel-state counterpart. All13new tests pass; full filtering/current normal/physical qualification remains open. [Guide](LAYER_FILTER.md) · [Evidence](LAYER_FILTER_423.json).

**Qualification422:** New `layers.arrange` accepts distinct layerIDs plus one of five Arrange operations; state/schema/capabilities and native/HTTP/history equivalence are tested. Portable Actions48; native86 and earlier feature minima retained. The published create-composite MoveLayer placement subset shares stack/relocate primitives and isolated jobs. Typed247. Full Adobe/default/Photoshop/physical scope remains open. [Guide](LAYER_STACK_ORDER.md) · [Evidence](LAYER_STACK_ORDER_422.json).

**Qualification421:** Native alpha/spot/QuickMask thumbnail Options projects onto existing `channel.view` and `channel.edit` actions `configure`/`quickMaskOptions`. `nativeThumbnailOptions` capability metadata describes selection/open/Cancel/commit/history, modifier routing and captured stale/interaction guards. No new operation, parameter, schema, Adobe route or serialization version. Native/API documents and archives match acrossRGB8/16/32, with layer pixels/channel planes retained and matching Undo/Redo. All56focused Debug tests pass, including3new regressions. Typed246/native86/Actions47. Current421normal/physical/fullscope remains open. [Guide](CHANNEL_THUMBNAIL_OPTIONS.md) · [Evidence](CHANNEL_THUMBNAIL_OPTIONS_421.json).

**Qualification 420:** Ordinary native Rasterize now shares the existing detached `SmartObjectIO.rasterizationCommand` path with `layer.rasterize` and PDF rasterization. The API operation and parameters remain unchanged; `rasterizationPreparation` capability metadata describes native preparation, source validation and geometry state. No Adobe descriptor or archive/Actions version change. Native/API/old-command documents, saved bytes and Undo/Redo match across RGB8/16/32; cancellation/stale/busy/locked/modal guards pass. Both normal architectures pass all new methods, with two exact old failures retained in the 195-case batch. Typed246/native86/Actions47. [Guide](RASTERIZATION_RESPONSIVENESS.md) · [Evidence](RASTERIZATION_RESPONSIVENESS_420.json).

**Qualification 419:** Native Sky Rename uses existing `sky.library` with `operation: rename`, `skyID` and `name`. It preserves image bytes/IDs/order and changes persistent library metadata without document Undo. State/result schemas add `libraryRenameOpen` and `canRenameSelectedSky`; `nativeLibraryManagement` describes dialog guards and shared persistence. No new command, Adobe route or serialization version. Native/API library bytes match across RGB8/16/32; 57 focused Debug cases pass, including three new regressions. Normal 419 and physical/current Photoshop acceptance remain open. Typed 246, native format 86, Actions 47. [Guide](SKY_PRESET_RENAME.md) · [Evidence](SKY_PRESET_RENAME_419.json).

**Qualification 418:** Frame Timeline dragging projects onto existing `animation.view` source selection and `animation.edit` with `operation: reorder` and final zero-based `index`. Native arrows and drag share the same command/history; selection adds no content Undo and a changed order adds one. New `animation.nativeFrameDrag` capability metadata describes insertion edges, guards and limits. No new operation/parameter/schema/state/Adobe route or serialization version. All three new RGB8/16/32/history/guard regressions and 50 focused Debug cases pass; normal 418 and physical/current Photoshop acceptance remain open. Typed 246, native format 86, Actions 47. [Guide](ANIMATION_FRAME_DRAG.md) · [Evidence](ANIMATION_FRAME_DRAG_418.json).

**Qualification 417:** Existing `image.stack`, `smartObject.stackMode` and supported installed stack-renderer action descriptors share corrected sample variance/deviation, signed skewness, raw kurtosis and unnormalized entropy. No route, operation, schema or archive version changes. Capabilities state actual math and open Photoshop binning/rounding/scaling/degenerate behavior. Native/Photato files and history match; both Adobe job routes produce exact native TIFF for all five corrected RGB32 modes. All eight new 415–417 regressions pass normal builds on both architectures; the affected run is 157/159 each with two exact old failures retained. Typed 246, native format 86, Actions 47. [Guide](STACK_STATISTICS.md) · [Evidence](STACK_STATISTICS_417.json).

**Qualification416:** New `mask.manage` takes `layerID`, `operation: apply/delete` and optional `target: layerMask/vectorMask/smartFilterMask` (defaultlayerMask). Same existing Swift prepared commands as context-sensitive native mask trash, with one Undo and retained layer/other masks. `maskManagement` state/schema/result/capabilities describe target/availability/native confirmation. Explicit API operations do not open dialogs; supported auxiliary presentation is admitted with the existing commit/share/revision/resource checks. Typed246/native86/Actions47; vector portable recording remains open.102focused Debug tests pass; normal416/live/fullscope open. [Guide](MASK_REMOVAL.md) · [Evidence](MASK_REMOVAL_416.json).

PSD and PSB imports retain the saved vector coverage plane when a 16- or 32-bit RGB pixel layer has an editable vector mask and the file includes a generated coverage channel. Density, feather and the vector path remain editable. Desktop Open, native imports and both Photoshop file transfer APIs use the same decoder.

For eligible RGB32 PSD and PSB files, Photato retains the vector-mask samples visible in the saved composite when Photoshop omits the vector plane. The path supplies coverage where the saved preview has no sample. This also works for multiple eligible Normal raster layers with isolated footprints and for two overlapping eligible Normal rasters when their saved RGB and alpha resolve the mask values. With an opaque raster base, a real three-channel preview can supply the RGB evidence. Ambiguous samples remain unrecovered. The same import and Save As paths retain the editable masks and the verified opaque preview encoding. If the file identifies a particular RGB32 rounding convention, the supported Normal raster composite retains it when rendering on either Mac architecture. Both editable and rasterized PSD and PSB previews are checked on import. Both file-transfer APIs use the desktop decoder. It validates RGB32 rounding in supported Normal raster groups against the real saved preview. Opaque groups keep their three process planes alongside any separately saved alpha channel. Native downloads of an incomplete Float32 mask require `X-Photato-Archive-Version: 126`, listed in capabilities as `partialRGB32VectorMaskCoverageVersion`.

Normal flat RGB32 raster stacks also verify their saved Photoshop preview on import when the original planes and supported masks are present. Capability discovery exposes this under `documentTransfers.float32Storage.normalRasterComposition.verifiedSavedPreview` and `transparentRasterPadding`. For eligible stacks, an absent bounding raster sample can retain transparent white padding, and an independent saved alpha channel remains separate from the RGB preview. Photato transfers, archive downloads and both action job routes share this behaviour. The request fields, archive versions and Adobe schemas are unchanged. [Verified scope](RGB32_FLAT_STACKS_1005.md).

For eligible Normal RGB32 raster stacks, independent clipping now preserves the Photoshop preview when the clipping base starts an unseeded raster stack, is inside an isolated Normal folder, or follows a verified opaque backdrop. An isolated folder starts its own composite even when the parent backdrop is translucent. A Pass Through folder uses the parent backdrop. The native editor and both existing job APIs use the same compositor. Discovery reports these bounds under `documentTransfers.float32Storage.normalHierarchyComposition.independentClipping`. Independent Pass Through clipping over partial transparency remains open.

**Qualification415:** Object/Quick Options Select Subject uses existing `selection.subject` with explicit active `layerID`, `sampleAllLayers` and `mode: "replace"`. `selectionTools.canSelectSubject` exposes native availability; `capabilities.selectionTools.subjectSelection` maps sampling/state/limits. API default false/replace stays unchanged; no new command/Adobe route/descriptor/format. Typed245/native86/Actions47. All81focused Debug tests pass, including native/API capture/saved-byte/Undo/Redo regression; normal415/live/fullscope open. [Guide](SUBJECT_OPTIONS.md) · [Evidence](SUBJECT_OPTIONS_415.json).

**Qualification414:** Smart Filter row copy/reorder maps to existing `smartFilter.set` complete ordered target stacks, with fresh IDs for copies and retained masks/state. `smartFilters.nativeDrag` publishes native operation/guards/limits; typed245/native86/Actions47unchanged. No new Adobe endpoint/descriptor.53Debugpass; normal99/100each, all4new413–414methods pass and the exact baseline linked-alpha case remains open. [Guide](SMART_FILTER_DRAG.md) · [Evidence](SMART_FILTER_DRAG_414.json).

**Qualification413:** Eleven Brush Settings sidebar enable controls use existing `brush.configure` boolean paths and brush state. `brushes.sectionToggles` maps native rows to existing fields and documents history/guards; no new operation, schema parameter, Adobe endpoint or descriptor. Typed245/native86/Actions47unchanged. All62focused Debug cases pass, including one new native/API/actual-stroke-byte/Undo regression. Normal/live413and full brush acceptance remain open. [Guide](BRUSH_SECTION_CONTROLS.md) · [Evidence](BRUSH_SECTION_CONTROLS_413.json).

**Qualification412:** Gallery effect-row dragging maps to the existing complete ordered effects arrays in `filter.apply` and `smartFilter.set`; capability `filters.filterGallery.effectReordering` now documents that mapping and stale-transfer guards. Typed245/native86/Actions47unchanged.53Debug,116main+2separate metadata normal cases per architecture pass, including all16new411–412. No new Adobe endpoint or descriptor. Live native interaction and full Photoshop/current-suite acceptance remain open. [Guide](GALLERY_EFFECT_REORDER.md) · [Evidence](GALLERY_EFFECT_REORDER_412.json).

**Development411:** New strict empty-parameter `filter.repeat` shares native Last Filter/current-target/selection/history/portable recording. Read `filterRecall.filter/name/canRepeat`; shared recall changes invalidate revisions. Catalog245/native86/Actions47. All8new/42focused Debugcases pass. No Adobe route/descriptor added; existing isolated jobs remain separate. Normal/universal/live/current-suite qualification and reproduced Debug Adobe-job failure remain open. [Guide](FILTER_RECALL.md) · [Evidence](FILTER_RECALL_411.json).

**Qualification410:** Strict `gradient.fill.patch` edits existing live fill layers through the native transaction, with active state/discovery, one Undo and portable Actions47. Typed catalog244/native86. All8new/82affected normal optimized cases per architecture and74Debugpass. Older action files1–46remain readable; no new Adobe endpoint/descriptor. Creation/Classic painting/preset-library automation, full A05and live UI/Photoshop/current-suite/platform qualification remain open. [Guide](GRADIENT_FILL_API.md) · [Evidence](GRADIENT_FILL_API_410.json).

**Gradient Fill update410 (qualification in progress):** New `gradient.fill.patch` edits an existing live fill through the native history command, merging nested fields and replacing supplied stop arrays. Active-fill state and request/result/discovery schemas are exposed. The source catalog is 244; native archive 86 and Adobe routes are unchanged. Self-contained Gradient Fill Actions add format 47, retaining older formats. [Contract](GRADIENT_FILL_API.md).

**Audit409:** Existing path paint, rich type and shaped-text native/API paths are regression-tested on unchanged 408 Source01. No executable capability, schema, route or typed-command change; catalog243/native86/Actions46 remain. Supported Adobe type paths are included in the scoped tests; no new conformance claim. Curves Auto/options and separate type-panel presentation/API remain stillneeded. [Evidence](QUICKWIN_AUDIT_409.json).

**Shape stroke update408:** Existing `shape.configure` and `shape.edit` accept optional `strokePreset` (`solid`, `dashed`, `dotted`). Layer configure may apply a preset to the current definition. Observable classifications and convenience values are published in shape state/discovery. Native preview/history and generic full-definition clients share the existing engine. No new typed command, Adobe endpoint or file format. [Contract and limits](SHAPE_STROKE_PRESETS.md). All 156 affected normal optimized cases pass each architecture; live408 UI awaits Mac unlock.

**Action duplication update 407:** Existing `actions.manage` gains operation `duplicate`, required `actionID` and optional `name`/`set`. It returns `state`, `revision`, `sourceActionID` and copied `action` information. Discovery/result schema are in `actions.duplication`; availability is `actions.canDuplicate`. Fresh action/step IDs, unchanged payloads, atomic library persistence and no document/history edit share the native path. No new typed command/Adobe route; 243 commands and format maximum46 remain. All eight new focused tests pass. [Contract and remaining scope](ACTION_DUPLICATION.md).

**Component selection update 406:** Existing `mode.channel.select` accepts ordinary RGB8 pairs as well as retained components. Empty/all-three RGB8 sets mean composite; singletons keep `channel.target` compatibility. Selected names/indices and actual visible indices are exposed. Existing `channel.fill`, `mode.channel.edit` and `paint.stroke` share the native engine/history. No new typed command or Adobe route; the catalog remains 243. [Contract and limits](RGB8_COMPONENT_SELECTION.md). Eight new focused tests pass; existing broader timeout/process failures and full qualification remain open.

**Checkpoint405 — Global CUBE export:** File > Export > Color Lookup Tables and the optional API now bake eligible global RGB adjustment stacks through the native compositor without changing pixels/history.80normal Release cases pass on each architecture, including12new; actual native Save/independent8corners/one Undo and normal Quit pass. Full I05/Photoshop/platform qualification remains open. G01Again and A03Brightness/Contrast move to stillneeded; B05controls already work. **C01 is next**, then AUT01. [Guide](COLOR_LOOKUP_EXPORT.md) · [Evidence](COLOR_LOOKUP_EXPORT_405.json).

**Step405 direct cancellation:** `image.export.cancel` also accepts the active `colorLookupExport.operationID`. It cancels only that export, keeps document sharing/transfers enabled and permits retry. Wrong IDs return409; interrupted resource downloads return409without CUBE bytes. Existing asset-export behavior and243typed command identities remain.

**Step405 (qualification in progress) — global CUBE export:** `GET /v1/documents/{id}/color-lookup.cube` bakes an eligible RGB Background/global-adjustment stack through the native compositor and returns CUBE bytes. Requires document transfers. Optional `X-Photato-LUT-Grid-Points` is an integer2–129(default32); `X-Photato-LUT-Description` is percent-encoded UTF-8 up to1024bytes without control characters; optional `X-Photato-Revision` rejects stale source. State `colorLookupExport` reports available/workspaceOpen/operationID/busy; discovery under `colorLookup.stackExport` contains schemas and limitations. Permission403, invalid header400, busy/source/revocation/cancellation409(or existing global transfer429), unsupported spatial stack422. Pixels/history/dirty state remain unchanged. Existing loaded-table routes retain their contracts. CUBE-only/64MiB; exact Photoshop/ICC/default/format/full grid-range/platform qualification stays open. No new Adobe route or unqualified descriptor.

**Checkpoint404 — Major quick-win sweep:** D01 closing and L07 artboard duplicate/background candidates already work:25/15focused cases pass each architecture. Single Row and Single Column Marquee are now native tools with live preview, captured combination/feather, one-step Undo and `selection.shape` row/column API support. 87focused arm64 Debug tests pass, including7new; the documented compiler workaround means normal optimized universal qualification remains open. All full package/Photoshop/platform acceptance remains open. **Next: G01 Transform Again**, then A03. [Guide](SINGLE_PIXEL_MARQUEE.md) · [Evidence](SINGLE_PIXEL_MARQUEE_404.json).

**Checkpoint403 — Delete All Empty Layers:** `layers.deleteEmpty` and `emptyLayerDeletion.canRun` share native preparation, one-step Undo, no-op document/dirty/history semantics and surviving selection. All83affected/14new cases pass each architecture; catalog243/native86/Actions46. Clipping bases and extended data are retained. Automatic empty selection is Photato-only; general Adobe deletion remains a separate gap. Full Photoshop selector qualification remains open. [Guide](EMPTY_LAYER_DELETION.md) · [Evidence](EMPTY_LAYER_DELETION_403.json).

**Checkpoint394 — ordinary RGB8 selected-channel tools:** channel.target keeps legacy state; documentMode.editingComponents reports effective indices. mode.channel.edit matches a selected target, and pixel paint.stroke captures its RGB8/native components. channel.fill retains its Fill command/history and byte arithmetic, with bounded large RGB8 preparation. Nonneutral generic Fill rejects consistently with the desktop. Commands242/native86/Actions46remain unchanged; Adobe contracts remain separately qualified. [Guide](RGB8_COMPONENT_TOOLS.md) · [Qualification](RGB8_COMPONENT_TOOLS_394.json).

**Checkpoint393 — large component tools:** mode.channel.edit and selected-target availability now reach logical300,000²for Fill/Invert/Brush/Eraser and eight basic filters. largeComponentTools metadata reports actions, bounds, bounded patch/support policy, native86and shared brush/filter/scratch/time/fidelity limits. Existing242commands/native86/Actions46remain unchanged; Adobe contract coverage stays separate. [Guide](LARGE_COMPONENT_TOOLS.md) · [Qualification](LARGE_COMPONENT_TOOLS_393.json).

**Checkpoint392 — large native component geometry:** Existing Image Size/Fit Image/turn/Trim/Reframe transactions now use bounded raw native output and derived projection. Capability metadata reports300,000²logical bounds, nearest/bilinear/bicubic, minimum affine area scale,64-block cache per plane and shared scratch limits. Dense time/storage and unfinished profile/interchange/tool/printing/fidelity gates remain explicit. Commands242/native86/Actions46remain unchanged; Adobe coverage remains separate. [Guide](LARGE_COMPONENT_GEOMETRY.md) · [Qualification](LARGE_COMPONENT_GEOMETRY_392.json).

**Checkpoint391 — large native component workflows:** Existing numerical channel pages now address the logical300,000²canvas. Native86is required for large component downloads. State separates owned estimates, mapped sample/index references, logical component bytes and mapped virtual extent. Dense codecs/tools keep explicit limits; size availability and errors share the desktop path. Commands remain242, Actions46and native maximum86; Adobe contracts/job budgets retain separate coverage. [Guide](LARGE_COMPONENT_DOCUMENTS.md) · [Qualification](COMPONENT_DOCUMENT_ADMISSION_391.json).

**Checkpoint390 — component archive format:** Existing native downloads accept X-Photato-Archive-Version:86. The parameter schema/readVersions and storage capabilities expose86 and its bounded raw component pages. Imports use the same native decoder; stale/revoked guards and limits remain. Earlier explicit versions keep their layout. The command count stays242 and Actions46; no new Adobe endpoint is invented. Application component admission remains8MP. [Codec guide](COMPONENT_ARCHIVE_STREAMING.md) · [Qualification](COMPONENT_STREAMING_390.json).

**Checkpoint367 — saved-selection documents; C01 queued:** All17 new cases and all388 affected optimized tests pass, with0 failed assertions,0 unexpected errors and0 crashes. The run used7,074 unchanged frozen inputs and1,007 production Swift files. An independent parser compares1,024 numeric samples/1,536bytes across16 native PSD/PSB outputs with actual Photoshop files. S05 remains in progress pending native live UI and remaining qualification; C01 is preselected and starts after S05 completes and is tested. The full current suite, all-input Photoshop output, full supported-platform coverage, dense maximum capacity and60fps remain open. Installed preview283, private source backup363 and store archive332 are unchanged. No installation, source push, archive, binary upload or release. [Evidence](SELECTION_DOCUMENTS_REFERENCES_367.json)

**Checkpoint366 — Quick Mask and saved selections:** All 15 new cases and all 266 affected optimized tests pass, with 0 failed assertions, 0 unexpected errors and 0 crashes. The 491.43-second optimized build and 34.724-second affected run used 7,065 unchanged frozen inputs and 1,003 production Swift files. Independent readers confirm 640 Photoshop gray samples and 1,152 changed native PSD target bytes. S05 is still in progress: finish the remaining Save/Load source/destination cases and live UI qualification before closure. C01 is preselected next. The full current suite, all-input Photoshop output, supported physical Macs and60fps qualification remain open. Installed preview283, private source backup363 and store archive332 are unchanged; no installation, source push, archive, binary upload or release. [Guide](QUICK_MASK_SELECTION.md) · [Evidence](QUICK_MASK_SELECTION_REFERENCES.json)

# Photato local automation API — v1 preview

**Checkpoint365 — linked preview sampling:** All 12 new cases pass. Of 359 affected optimized cases, 358 pass and 1 fail, with 2 failed assertions, 0 unexpected errors and 0 crashes. Independent math checks cover 5184 raw RGBA bytes; a standalone PSD/PSB parser checks 12432 bytes across all owned layer, alpha, mask and merged-image planes. Integer preview/mask quantization still needs independent Photoshop qualification: the retained strict RGB8 round-trip comparison is not waived. Other current affected failures are recorded by case below. Full L05/I01 functionality, general Photoshop interpolation/ICC/filters/projective/effect/mask defaults, complete live UI, full current suite, supported Macs, dense capacity and physical 60 fps remain open. All 104 work packages retain their full acceptance criteria. [Guide](LINKED_PREVIEW_EXPORT.md) · [Evidence](LINKED_PREVIEW_EXPORT_REFERENCES.json)


**Checkpoint364 — rich layer merging:** All 18 new cases pass. Of 298 affected optimized cases, 297 pass and 1 fail; 2 failed assertions, 0 unexpected errors and 0 crashes. Independent readers verify 288 RGBA bytes and 672 raw merged PSD/PSB component bytes across three PNGs and six Photoshop files. Complete L02 merge/rasterization, numerical/palette/ink/temporal composition, cross-parent selections, clipped artwork without its selected base, hidden descendants inside visible merged groups, stamp/merge-clipping variants and exact Photoshop backdrop/effects/geometry/defaults/live UI remain open. Supported-platform, full-current-suite, dense maximum capacity and physical60fps qualification remain open. All 104 work packages remain open against their full acceptance criteria. [Guide](RICH_LAYER_MERGE.md) · [Evidence](RICH_LAYER_MERGE_REFERENCES.json)


**Checkpoint362 — Trim and Reveal All:** All 24 new cases pass. Of 304 affected optimized cases, 302 pass; 2 fail with 2 assertions and 1 unexpected errors. There are 0 crashes. Independent analytical/PNG readers verify336RGBAbytes; 12 PSD/PSB headers are checked separately. Temporal and ink-mode canvas rebasing, layered native component Trim, advanced mask/effect bounds, authoritative Adobe actionJSON descriptors, exact Photoshop defaults/output/live UI, supported Macs, full current suite, dense maximum capacity and physical60fps remain open. All 104complete package scopes remain open. [Guide](CANVAS_EDGES.md) · [Evidence](CANVAS_EDGES_REFERENCES.json)

**Checkpoint361 — Duplicate Image:** All 15 new cases pass. Of 233 affected optimized cases, 233 pass; 0 fail with 0 assertions and 0 unexpected errors. There are 0 crashes. Independent analytical/PNG readers verify 48 RGBA bytes across three document depths. Merged native component, palette/ink and temporal composition, multi-document Actions, exact Photoshop output/defaults/live UI, supported Macs, full current suite, dense maximum capacity and physical 60fps remain open. All 104 complete package scopes remain open. Rust comparisons do not determine Photoshop acceptance. [Guide](DOCUMENT_DUPLICATE.md) · [Evidence](DOCUMENT_DUPLICATE_REFERENCES.json)

**Checkpoint360 — Flatten Image:** All 19 new cases pass. Of 312 affected optimized cases, 312 pass; 0 fail with 0 assertions and 0 unexpected errors. There are 0 crashes. Independent checks verify 48 RGBA bytes across three analytical vectors and three PNGs, plus six PSD/PSB headers. This is a working Flatten Image increment. Layered/transparent native components, palette/ink and temporal flattening still need their numerical/plate/frame compositors. Full Photoshop output/defaults/live UI, complete L02 merge/rasterization, supported platforms, dense capacity and physical60fps remain open. All 104complete scopes are preserved. [Guide](FLATTEN_IMAGE.md) · [Evidence](FLATTEN_IMAGE_REFERENCES.json)

**Checkpoint359 — Layer capacity:** Shared documents and general layer selections use the common 8,000-layer development target, subject to the existing 128MiB owned-heap budget. Empty-layer creation validates actual prepared storage rather than logical full-canvas RGBA allocation. Native state, schemas, style/Smart Object parsers and Adobe resource admission follow the engine. Adobe output selection keeps the pinned contract maximum of100 references; decoder/source/frame limits remain separate. Command identities (235), native84 and Actions42 remain unchanged. Exact Photoshop2026 capacity and full Adobe contract coverage remain open. [Guide](LAYER_CAPACITY.md).

**Checkpoint358 — Large-document Crop:** document.crop dimensions now share the300000side/90Gpixel RGB admission. State preserves workspaceOpen and adds previewReady/ranges; capability/schema metadata, bounded preparation/presentation and native/API history are tested.235commands/native84/Actions42 unchanged. Separate mode/synthesis/full-parity gates remain. [Guide](LARGE_CROP.md).

**Checkpoint357 — Pattern Fill:** `pixels.fill` now accepts patternID instead of color, optional native placement, and exposes preset inventory/source/busy/availability. Immutable asset, current-target/revision/history paths, self-contained Actions42;235commands/native84, old solid41minimum preserved. No new pattern management endpoint or Adobe route/descriptor claimed. [Guide](PATTERN_PIXEL_FILL.md).

**Checkpoint356 — color Fill and Stroke:** `pixels.fill` and `pixels.stroke` add solid-color Fill and selected/raster-alpha outlines, mode/opacity/transparency and typed raster/mask/channel targets. `pixelPaint` state/schemas/capabilities share native history/Actions41;235commands/native84 and older feature minima retained. Existing published Adobe contracts retained; no dedicated route/descriptor invented. [Guide](PIXEL_FILL_STROKE.md).

**Checkpoint355 — layer links and whole-layer Move:** `layer.links` and `layers.move` add persistent link/unlink/enable/disable/view-select and exact whole-layer translation/copy. `layerLinks` state/schemas/capabilities and created/moved result IDs share native history/Actions39/40/native84. 233commands; older feature minima remain. Existing published Adobe routes are retained; no link route is invented. See [Layer links](LAYER_LINKS.md).

Checkpoint354 also corrects generic Actions discovery/import schema metadata to versions1–38 through one `maximumVersion` authority. New projective HTTP cases check that exposed state and description. Existing affine37 decoding and older operation minima remain. Projective layer matrices reject a horizon across the common source box, including empty gaps; invalid/busy/stale/revoked/cancelled work publishes no edit. [Evidence](PROJECTIVE_LAYER_TRANSFORM_REFERENCES.json).

`layers.transform` now accepts projective document matrices for eligible RGB pixel/Smart/group targets, with target availability and six supported modes in state/schema/capabilities. Shared paging/masks/native history/Actions38; affine37/native83 and231commands retained. Published resource transforms remain separate and unchanged; no new Adobe route. [Guide](PROJECTIVE_LAYER_TRANSFORM.md).

History selection correction353: native/Photato Undo and Redo retain still-existing selected layer IDs when active identity is unchanged. Structural active-layer changes keep the existing fallback. Existing observable selected IDs and history routes cover this correction; no new schema or Adobe UI route. [Collection transforms](LAYER_COLLECTION_TRANSFORM.md).

`layers.transform` adds multi-layer/group transforms using document matrices, shared geometry, captured subtree targets, history/Actions37 and preserved layer hierarchy. Current layerCollectionTransform state/schema/capabilities accompany231commands/native83. Adobe resource/offset operations remain distinct; no invented matrix route. [Guide](LAYER_COLLECTION_TRANSFORM.md).

`channel.transform` adds whole and selected auxiliary-channel transforms using document matrices, scalar sampling, captured target, history/Actions36 and preserved channel context. Current channelTransform state/schema/capabilities accompany230commands/native83. Adobe resource/offset operations remain distinct; no invented matrix route. [Guide](CHANNEL_TRANSFORM.md).

`mask.transform` adds whole unlinked pixel-mask transforms using document matrices, scalar sampling, captured target, history/Actions35 and preserved mask context. Current pixelMaskTransform state/schema/capabilities accompany229commands/native83. Adobe resource/offset operations remain distinct; no invented matrix route. [Guide](PIXEL_MASK_TRANSFORM.md).

`pixels.move` adds selected-content movement/copy, dx/dy/constraints/Background fill with shared native preview/history guards. pixels.transform adds copy. Current selectedPixelMove state/schemas/capabilities reflect the gesture;228 commands/native83/Actions34. No invented Adobe route. [Guide](SELECTED_PIXEL_MOVE.md).

`pixels.transform` now accepts selected RGB Background pixels and optional opaque backgroundColor. Omission captures the current swatch; state/schema/capabilities expose Background and captured color. Native history/previews/Actions33 share the engine. 227 commands/native83 unchanged; no invented Adobe route. [Guide](BACKGROUND_PIXEL_TRANSFORM.md).

`layer.background` and `pixels.clear` add shared Background conversion/clear with native history, target/revision/busy guards and backgroundLayer state/schemas. 227 typed commands; native83/Actions32. Published create-composite background_layer add/edit/delete/conversion and JSON identity share the engine. [Guide](BACKGROUND_LAYERS.md).

`pixels.transform` adds selected-pixel matrix/interpolation edits with native preparation/preview/history/target guards and state/schemas/errors. 225 typed commands; native82/Actions31; existing layer.transform preserved. [Guide](SELECTED_PIXEL_TRANSFORM.md).

`selection.transform` adds matrix/interpolation boundary geometry with selection-only preparation/history/target preservation/state/schemas/errors.224 typed commands; no new Adobe route/descriptor claim. [Guide](SELECTION_TRANSFORM.md).

`selection.modify` and `selection.reselect` add four refinement operations and retained selection recall through shared selection-only preparation/history/state/schemas/errors.223 typed commands; no new Adobe route/descriptor claim. [Guide](SELECTION_MODIFY.md).

`selection.magnetic.configure` and `selection.magneticLasso` add shared native settings/event replay/state/schemas/history/error/cancellation guards.221 typed commands; no new Adobe route or semantic actionJSON claim. [Guide](MAGNETIC_LASSO.md).

## Color Range — checkpoint343

`selection.colorRange` adds sampled/hue/tonal selection, localized clusters, inversion and version1 Photato presets through the same native engine/history path. State, parameters, results, defaults, errors, cancellation/revocation and unsupported modes are documented in [Color Range](COLOR_RANGE.md).219 typed commands; no new Adobe route or semantic descriptor support is claimed.

## Layers to Files — checkpoint342

Adds layers.export/cancel with native batch settings, progress, ZIP/manifest, transfer/revision/busy/cancellation/revocation checks and no history changes.218 commands/native82/Actions30. Native staged file output has separate per-codec budgets from the128MiB API archive. Existing Adobe per-output layers share ancestor/fill/crop handling; no new Adobe batch route is added. All 14 new and 331 affected optimized cases pass, with zero failures, unexpected errors or crashes. The independent reader verifies four PNGs and384 analytical RGBA channels. A260-file native batch totals137216120bytes and publishes successfully while the128MiB API ZIP correctly rejects it. These owned/native checks do not establish full Photoshop2026/default/UI/codec/platform/capacity or current-full-suite acceptance. [Guide](LAYER_FILE_EXPORT.md) · [Evidence](LAYER_FILE_EXPORT_REFERENCES.json).

## Production image export — checkpoint341

Adds image.export, image.export.cancel and export.preferences (216 commands), shared native asset options/previews/serializer, ZIP/manifest state and cancellation. Export requires transfers; persistent Quick Export preference writes require the native preference-change opt-in. Published create-composite per-output layer selection/crop uses the same isolation, separate from Photato web-asset formats and settings. Native82/Actions30 unchanged. All 19 new cases and 317 affected optimized cases pass, with no failed assertions, unexpected errors or crashes. A separate reader verifies five owned PNG outputs and 412 analytical RGBA channels. This is native/format evidence; full-current-suite and Photoshop2026 output/UI/platform acceptance remain open. [Guide](IMAGE_EXPORT.md) · [Evidence](IMAGE_EXPORT_REFERENCES.json).

## Photoshop Global Light interchange — checkpoint340

Existing document.globalLight/layer.style, imports and file outputs now retain supported shared-light resources, participation flags and inactive local angles. Capabilities disclose whole-degree PSD precision and conflicting legacy fallback guards. Native adoption can require archive75; maximum82,213 commands and Actions30 are unchanged. Adobe output shares the encoder; no new Adobe route is advertised. All 11 new cases pass. Source02 passes 482 of 484 affected optimized cases, retaining two existing strict comparison failures (120 assertions): linked PSD/PSB cached pixels and source-effect words. Their diagnostic vectors match332. There are no unexpected errors or crashes. A separate reader verifies resources and style flags in six 8/16/32-bit PSD/PSB outputs. Native round trips and independent metadata checks do not establish Photoshop2026 pixel/UI equivalence or full-current-suite acceptance. [Guide](PSD_GLOBAL_LIGHT.md) · [Evidence](PSD_GLOBAL_LIGHT_REFERENCES.json).

## Photoshop comp interchange — checkpoint339

Existing imports/downloads/copies/exports now retain supported comp catalogues, inherited visibility/integer position and embedded source choices through the shared Swift serializer. Adobe output encoding uses it too. State/schema exposes `sourceCompsCleared`; no-property and explicit-clear semantics require native82. Legacy opaque comp resources survive an absent typed library. Unsupported rich/parent-child/linked/fractional cases remain explicit errors.213 commands/Actions30, with no new route, menu shortcut or tool. All 13 new cases pass. Source03 passes 408 of 409 affected optimized cases; one existing linked PSD/PSB cache case retains two strict failed assertions. Both diagnostic vectors match332. There are no unexpected errors or crashes. The separate reader verifies six output files across8/16/32-bit PSD/PSB metadata. These are native/independent-format checks, not Photoshop2026 execution or full-current-suite acceptance. [Guide](PSD_LAYER_COMPS.md) · [Evidence](PSD_LAYER_COMP_REFERENCES.json).

## Parent Layer Comps — checkpoint338

`layerComps.edit` capture/update now accepts boolean `smartObjects`, publishing it with `unavailableSmartObjectLayerIDs` in state/schema. Apply/restoreLast/export render current source choices through shared native history. Linked originals require session-approved files and current fingerprints/grants; task/share/file revocation cancels or rejects results. Native 81 retains recorded choices;213 commands/Actions 30 remain. All 13 new cases pass. The expanded optimized selection passes 377 of 378 cases, retaining one existing strict linked PSD/PSB cached-pixel case with two failed assertions, zero unexpected errors and no crashes. Its diagnostic vectors match checkpoint 332. Source02 freezes 6898 inputs and 926 production Swift files. No full-current-suite or Photoshop equivalence is claimed. [Guide](PARENT_SMART_OBJECT_COMPS.md) · [Evidence](PARENT_SMART_OBJECT_COMP_REFERENCES.json).

## Smart Object source comps — checkpoint337

`smartObject.layerComp` takes layerID plus a source compID UUID or null for Last Document State. It changes one instance through native preparation/history, preserving original source bytes, sourceID, placement, masks, styles and filters. Shared replacement keeps each instance’s choice and rejects missing selected comps atomically. Layer state/capabilities publish choices and selection;213 typed commands are available. Reopened linked sources require unchanged originals and existing session file authorization; no implicit filesystem/network access. Source/share/file-authorization changes cancel or reject the edit. Native downloads require `X-Photato-Archive-Version:80`. Native80 retains per-instance choices; normal native79 comps remain supported. All14 new cases pass;364/365 affected cases pass with the unchanged strict linked PSD/PSB cache failure retained. No Adobe comp route/descriptor, full-current-suite or Photoshop equivalence is claimed. [Guide](SMART_OBJECT_LAYER_COMPS.md) · [Evidence](SMART_OBJECT_LAYER_COMP_REFERENCES.json).

## Layer Comps — checkpoint336

The Photato catalogue has212 typed commands. `layerComps.edit` captures, updates, applies, restores, duplicates, reorders, deletes and clears comps through shared native commands/history. `layerComps.export` returns six-format variation ZIPs or a multipage PDF from an unchanged immutable source; requires transfers and a current shared revision. `layerComps.export.cancel` uses the active operation UUID. State/capabilities publish recorded options, current matches, missing-layer warnings and job identity. Native downloads with comps require `X-Photato-Archive-Version: 79`. Malformed requests return400, semantic invalid states422, stale/busy/cancelled work409 and disabled transfers403. Schema/document limits still apply. No dedicated Adobe route or comp descriptor support is claimed. All260 affected and17 new optimized cases pass; full/current/platform/Photoshop gates remain open. [Guide](LAYER_COMPS.md) · [Evidence](LAYER_COMPS_REFERENCES.json).


**Layer-effects326 functional subset tested:** `document.globalLight`, descriptor-preserving `layer.style.patch` and optional shared light in `layer.style` share native history and are tested with invalid/busy/stale requests, native equality, Undo/Redo and native75/Actions30. State/defaults/schema/capabilities and206 command definitions reflect the controls. All16 new functional checks pass; strict words and broader native/Adobe/Photoshop gates remain open. [Guide](SOURCE_LAYER_EFFECTS.md).

**Layer-effects contract (implementation324, qualification326):** `layer.style` accepts optional shared light; `document.globalLight` and `layer.style.patch` use native atomic history. Typed advanced state/schema/defaults, native75/Actions30 and explicit inactive/export/budget limits are available. The catalogue has206 commands. All16 new functional checks pass; direct/project exact output and broader Adobe/Photoshop qualification remain open. [Details](SOURCE_LAYER_EFFECTS.md).

**Original adjustments323:** The existing `adjustment.create`/`adjustment.set`/`adjustment.apply` routes now accept explicit source settings, with Float32 scalars/records/options, selection masks, validation and native transaction/history behavior. State/capability discovery exposes `sourceAdjustment`/`sourceAdjustments`. Native74/Actions29 persist the model. All11 new functional/model/source/native/API checks pass; strict whole-document differences remain. Existing Adobe schemas/supported subsets remain distinct; source wrappers are Photato-only. See [source controls](SOURCE_ADJUSTMENTS.md) and [evidence](SOURCE_ADJUSTMENT_REFERENCES.json).

**Source Displace322:** `filter.apply`/`smartFilter.set` share typed inert source references, embedded finite Float32 maps, fractional scales, transparent edges, validation, preview and history. Native73/Actions28 negotiate persistence. All13 new cases pass, including HTTP/native equivalence, invalid/busy/stale requests and PNG8/TIFF32 Photato resource jobs using native input. Native resource admission is Photato-only; Adobe restrictions/descriptors remain explicit. See [the guide](SOURCE_DISPLACEMENT.md) and [evidence](SOURCE_DISPLACEMENT_REFERENCES.json).

**Lighting Effects321:** Shared `filter.apply`/`smartFilter.set`, settings/preset JSON, workspace/capability state, alpha references, local/native history and native72/Actions27 negotiation are functionally tested. Original filter mappings109/110; global Colorize/full Adobe styles/interchange and cross-document alpha remapping remain open. Adobe actionJSON/PSD descriptors explicitly reject rather than claim unqualified compatibility. See [Lighting guide](LIGHTING_EFFECTS.md) and [evidence](LIGHTING_EFFECTS_REFERENCES.json).

**Photographic Relight (318):** filter.apply and smartFilter.set accept kind=relight with six typed relight controls and the shared native command/history path; schema/capability/workspace state, native71 negotiation and Actions26 are exposed. All13 new cases pass, including real HTTP/native pixels/history/invalid/busy/stale/source/resource checks. This Photato extension adds no Adobe descriptor; published Adobe source-format boundaries remain explicit. Full parity/performance/capacity gates stay open. [Parameters and example](RELIGHT.md) · [Evidence](RELIGHT_REFERENCES.json).

**Expanded source filters (315):** Original PhotoCraft import maps107 of110 inventoried commands to existing native typed controls and the same smartFilter.set/filter/resource/history paths. sourceProjectImport capabilities now expose sourceFilterCoverage (declared110, mapped107, three unmapped commands and parameter/depth/context limits). The source Gallery stack retains hidden editable entries; aliases, Float32 defaults and seed bits are preserved. All119 RGB8 fixture variants pass typed API no-op/native editor state; thirteen native/HTTP edits match, with busy/stale/Undo tests. Valid original RGB32 Lens caches can persist/no-op/disable/Undo while unsupported rerender still rejects. Photato-only .pcraft formats and Adobe input rejection are unchanged. Exact source/Photoshop rerender and full depth/range/context support remain unqualified. [Evidence and limits](SOURCE_FILTER_IMPORT_REFERENCES.json).

**Source import worker repair (314):** The actual Photato HTTP import boundary now opens the admitted eighth nested decode and rejects the ninth atomically. All seven source Smart workflows pass, including no-op/history/state/original resources/Warp bounds and Adobe format rejection. This repairs the312 worker crash through the shared native decoder; no route/schema or published Adobe input-format change. The affected selection retains five strict output failures, and broader source-filter/link support remains unfinished. [Current evidence](SOURCE_SMART_IMPORT_REFERENCES.json).

**Experimental source Smart import (312 Source02; recorded313):** The current draft adds original `.pcraft` embedded-source state/capabilities, import/upload/download disclosure and optional `sourceBounds` to existing Warp operations. This is Photato-only format support; Adobe-compatible resources still reject `.pcraft` including disguised filenames. Source01 functional subsets pass, but Source02 nested HTTP import crashes before full workflow qualification. The draft is not a stable API release or a new endpoint-compatibility claim. [Current evidence and limits](SOURCE_SMART_IMPORT_REFERENCES.json).

**Current retouch support (step277):** Actions21 and retouch.stroke cover the nine native tools. Earlier step275/263 gap notes below are historical and superseded by this implementation. See Semantic retouch strokes.

**Retouch release reuse (step275):** Eligible Clone Stamp, Dodge/Burn/Sponge and Blur/Sharpen/Smudge reuse validated preview pixels through release, append unseen samples and commit one native history transaction. Healing Brush/Spot Healing still run complete final algorithms; marker pixels are never committed. Boundary/expanded or special-mode targets keep complete preparation. Existing API history/state/busy rules and capability metadata cover the presentation change. General retouch stroke endpoints and semantic retouch Actions remain unsupported; no new Adobe route, typed operation or format version is claimed.

**Brush release reuse (step274):** Native ordinary RGB raster painting retains its validated brush work through release, completes missing samples and release-only smoothing, then commits through the same PreparedEdit/history/Actions path. The optional `paint.stroke` operation still evaluates its supplied complete stroke through the shared painter; retained desktop output must match it exactly for the same original document, settings, seed and samples. Unsupported retained contexts keep complete preparation. Capability metadata describes the optimization; no new HTTP command, Adobe route or native/Actions format version is introduced.

**Held brush smoothing (step273):** The native Brush/Pencil/Mixer/Eraser preview now advances held-pointer catch-up at a target60Hz when smoothing and catchUp are enabled, excluding pulled-string mode. It stops within0.01 document pixels and preserves the last pressure/tilt/rotation/wheel values with monotonic elapsed time. Release-only tails wait until commit. `brush.configure` exposes the existing smoothing options; `paint.stroke` replays supplied timed samples through the same final engine and one history transaction, with no server wall-clock generation. `interactivePreview.stationarySmoothing` describes this boundary. Native build-up shares the bounded clock. No new Adobe route or Photoshop numerical/physical-frame-rate equivalence is claimed.

## Frame animation to video Timeline (step245)

`animation.edit` accepts `{"operation":"toVideo","frameRate":30}` in the usual command/revision envelope. The frame animation becomes a video Timeline in one undoable transaction. The same command backs Timeline > Convert to Video Timeline. Rate is required, finite and1–240; unrelated fields reject400, stale/busy edits409, unsupported contexts or capacity limits422. Source pixels, layer tree, masks and shared editable content remain intact. Variable frame compositions become Hold Transform/Opacity/Style/Visibility tracks. Visibility only accepts Hold interpolation; new converted keys inherit the evaluated interpolation. Automatic capture edits the selected video time through normal layer controls.

Keys retain exact cumulative source delays using the existing20ms minimum for zero/short delays. Fixed-rate output samples that sequence and rounds total duration upward to a complete frame; a low rate can skip very short source compositions. The selected frame maps to its first available output sample. `finiteLoopCount` preserves positive total-pass counts from the selected frame; zero source loops become infinite. A subsequent `video.edit` loop toggle resets the finite count. Video work areas and both native playback clocks respect these limits. Converted placement keys carry `frameComposition:true` so evaluation changes placement without baking shared content/masks.

Readers accept native1–59. Converted keys, Visibility tracks and finite-loop metadata require native59; request `X-Photato-Archive-Version: 59`. Downgrades reject rather than strip state. The API exposes these values in `animation`, `video` and `keyframes` state/capability schemas; the existing command count remains172. The pinned Adobe v2 contract defines no Timeline conversion endpoint, so this remains a Photato extension. Reverse conversion, editable PSD/Actions animation interchange, exact Photoshop defaults/loop semantics and live/platform qualification remain open. Native controls initially suggest30fps; this default is not yet qualified against Photoshop.

## Trim document duration to the work area (step244)

`video.trimWorkArea` uses the same transaction as **Timeline > Work Area > Trim Document Duration To Work Area**. The typed command inventory is191. The operation takes no parameters beyond the ordinary revision-guarded command envelope:

```json
{"command":"video.trimWorkArea","revision":"<current revision>","parameters":{}}
```

The current work area becomes the full output duration, beginning at frame zero. Clip, soundtrack, keyframe and playhead times move by the work-area start. Wholly unused temporal layers/audio and unnecessary keyframes are removed; surviving layer content stays editable. Clipping bases, group ancestors and crossfade participants remain when needed. Original source frames/movie/audio bytes and bounding interpolation keys are retained as handles so cropping through a fade or crossfade does not restart its envelope. Undo restores the complete original; subsequent native saves retain the cropped output and surviving handles.

`video.timeline.trimmedToWorkArea:true` identifies this representation. Reported clip/audio/group start times and bounding keyframe times may be negative, or extend beyond the output duration. Ordinary editing retains the explicit cropped duration; changing duration/rate or inserting new video/audio can extend it. Clip/audio edge drags use the visible cropped boundary. The signed `startTime` field in `video.edit` and `audio.edit` permits editing retained pre-roll; ordinary untrimmed documents still reject negative placements. Video Group Start remains a nonnegative placement command. Source bounds and fades stay nonnegative. More complex grouped/ripple gestures and exact Photoshop handle-retention semantics remain unqualified.

Trimmed documents require native58; request `X-Photato-Archive-Version: 58` to download them. `nativeArchives.timelineTrimVersion` is58 and readers accept1–59. Earlier work-area/onion-only documents still have minimum version57. Downgrading trimmed documents rejects explicitly. Missing/unknown fields reject400; malformed ranges, locked affected layers or invalid timing reject422; busy/stale requests reject409. Full-range trimming is a content no-op; the native menu disables it. API state/capabilities expose the operation and signed timing schemas. No dedicated Adobe v2 Timeline trim endpoint exists in the pinned contract, so no Adobe route is added.

This supersedes earlier statements that work-area trimming is unavailable. Frame/video conversion, full PSD/Actions interchange, long media, exact Photoshop output/controls and supported-platform acceptance remain open. Qualification is recorded in the step244 development record; module tests do not establish complete Photoshop equivalence.

## Timeline workspace (step242)

`video.workArea` and `video.onionSkin` share the native Timeline model, Undo/Redo and persistence. At step242 the typed command inventory reached171. These are Photato extensions; the pinned Adobe v2 contract defines no corresponding dedicated routes.

```json
{"command":"video.workArea","revision":"<current revision>","parameters":{"operation":"set","startFrame":12,"endFrame":48}}
{"command":"video.onionSkin","revision":"<current revision>","parameters":{"settings":{"enabled":true,"framesBefore":1,"framesAfter":1,"spacing":1,"minimumOpacity":0.25,"maximumOpacity":0.5,"blendMode":"normal"}}}
```

The work area uses zero-based frames: start is inclusive, end exclusive. It must contain at least one frame inside the video Timeline. Other operations are `reset`, `startAtPlayhead` and `endAtPlayhead`, with no range fields. Reset follows the full Timeline duration. Setting the end at the playhead includes that frame. Playback and audio loop/stop inside the work area; a playhead outside starts at the area's beginning. Frame-rate edits preserve interval seconds with outward rounding; duration reductions clamp the range. Changing the work area does not remove any clip or keyframe.

Onion settings require all seven fields, or `settings:null` to reset. Before/after counts accept0–10 each, spacing1–100, and finite ordered opacity values0–1. Blend mode uses the published native blend-mode names. Default settings are disabled, one frame each side, spacing1, min0.25/max0.5, Multiply. These are provisional native defaults; exact Photoshop2026 defaults and overlapping blend behavior remain unqualified. Samples are processed far-to-near, before then after at each distance, without wrapping at Timeline edges. Opacity runs from maximum at the nearest configured distance to minimum at the furthest. Preview is bounded to20 neighbors and268,435,456 pixel visits.

`GET /v1/documents/{id}/onion-preview.png` returns the committed playhead's preview using saved settings, with the existing share/revision/source checks and preview limits. Ordinary `preview.png`, proof/channel output, editing pixels and image/movie exports exclude onion skins. Native canvas display includes them only in the full-composite editing view. No preview call changes history or content.

Both `sequence.export` and `video.render` accept optional `useWorkArea:true`. This requires a video Timeline and rejects explicit `firstFrame` or `lastFrame` fields, even if their values match the work area. The default remains full-range export. Export's first output frame corresponds to the work-area start; movie timestamps begin at zero and audio is mixed from the same source interval. Existing cancellation, transfer permission and snapshot/source-revision rules apply.

Settings are exposed in `video.timeline.workArea` and `video.timeline.onionSkin` (unset optional fields are omitted), with schemas/capabilities in the API. Work-area/onion metadata requires native57 and `X-Photato-Archive-Version: 57`; readers accept1–57. Older files remain readable, and clearing both settings restores the earlier minimum version if no other feature requires it. Invalid fields/types return400, invalid ranges/settings422, and stale/busy edits409, using the ordinary atomic history path.

Trim Document Duration To Work Area, conversion between animation modes, rich Timeline/PSD/Actions interchange, exact rendering/defaults and live/platform qualification remain open. This section supersedes earlier statements that work-area export and onion previews are unavailable; focused and full optimized tests pass; independent outputs are recorded in [workspace evidence](TIMELINE_WORKSPACE_REFERENCES.json).


## Timeline audio (step240)

Three additional typed commands bring the Photato inventory to167. Audio sources, native desktop controls, playback and API edits use the same Swift model/mixer and transaction/history engine. The pinned Adobe v2 contract has no dedicated Timeline audio endpoint; these are Photato extensions.

`POST /v1/documents/{id}/audio` imports an original audio container into an idle shared video Timeline. Bearer authentication, document transfers and a current `X-Photato-Revision` header are required. Accepted content types: `audio/wav`, `audio/x-wav`, `audio/aiff`, `audio/x-aiff`, `audio/mpeg`, `audio/mp4`, `audio/x-m4a`, `audio/aac`, `audio/x-caf`. Actual decoding depends on native AVFoundation codec support. The binary body must be nonempty and at most64MiB. Optional headers:

| Header | Meaning |
| --- | --- |
| `X-Photato-Audio-Track` | Existing track UUID; omission creates a new Audio Track. |
| `X-Photato-Audio-Name` | Percent-encoded UTF-8 clip name,1–256 characters; defaults to Audio. |
| `X-Photato-Audio-Start` | Finite Timeline seconds0–86,400; defaults to the playhead. |

A successful import returns200 document state, selects the new clip and adds one Undo entry. Original bytes remain inside the native document; no local filesystem path is exposed. Busy/stale/cancelled/revoked requests return409; transfers disabled403; unsupported content type415; empty/oversized body413; invalid media or model422. `audio.import.cancel` requires the matching active `operationID`. Cancellation is acknowledged before the worker has necessarily stopped; poll state for the cleared operation. Revoking sharing/transfers also cancels API-owned workers. Desktop import ownership is independent.

`audio.edit` requires exactly the parameters for its operation, plus the ordinary command envelope and current revision:

| Operation | Parameters |
| --- | --- |
| `newTrack` | `name` |
| `renameTrack` | `trackID`, `name` |
| `deleteTrack` | `trackID` |
| `muteTrack` | `trackID`, `muted` |
| `deleteClip` | `clipID` |
| `move` | `clipID`, `trackID`, `startTime` |
| `trim` | `clipID`, `startTime`, `sourceIn`, `sourceOut` |
| `clipSettings` | `clipID`, `volume`, `muted`, `fadeIn`, `fadeOut` |
| `movieSettings` | `layerID`, `volume`, `muted`, `fadeIn`, `fadeOut` |
| `split` | `clipID`, `seconds` |

Times are seconds; sourceOut is exclusive and must exceed sourceIn within the retained source. Gain is0–1, mute Boolean, fades0–86,400seconds. At most32 tracks and512 clips are admitted. Movie settings require an unlocked retained movie with audio. Splitting keeps original source bytes and moves exterior fade settings onto the corresponding halves; exact Photoshop split-envelope behavior is unqualified. Track overlap mixes additively. Each accepted edit is one native history transaction. Missing/irrelevant parameters reject400; invalid source bounds or model settings reject422. Stop playback before API edits.

`audio.view` accepts optional `trackID`/`clipID` (UUID or null) and `settingsVisible` (Boolean). A selected clip selects its owning track; explicitly contradictory track/clip IDs reject. View changes update the revision without content history. State exposes sanitized track/clip names, timings, settings, source duration/retained-byte count, movie settings, `preparing`, `playing`, `importOperationID`, selection and settings visibility. Raw source bytes are omitted from both audio state and the nested video Timeline state.

`GET /v1/documents/{id}/audio.wav` returns the full Timeline as stereo48kHz IEEEFloat32 WAVE using the native playback mixer. It is read-only and requires transfers. It returns422 if no audible clips exist,429 if another preview is busy, and409 if sources or authorization change. Request cancellation and share/transfer revocation cancel rendering. Each source is decoded at its native rate and linearly resampled once per mix, retaining complete duration; trims, speed, volume/mute and linear fades apply before summing/clamping to[-1,1]. API decoded sources and output each have a128MiB budget; desktop budgets are256MiB each. Silence fills uncovered intervals. Movie speed changes use linear resampling and change pitch. The audio clock drives visual preview frames; tests substitute a silent player and do not qualify physical output latency.

New soundtrack metadata or edited movie-audio settings require native56 and `X-Photato-Archive-Version: 56`; readers accept1–56. Older files remain readable. Long disk streaming, pitch-preserving speed, multichannel output, waveforms, full Render Video, PSD/Actions audio interchange and exact/live/platform parity remain open. Step239 and earlier sections below record their historical limits; this section supersedes their statements that audio is silent or unavailable.

## Graphical Timeline and transitions (step239)

The native Timeline now draws editable clip tracks, trim handles, transition regions and a draggable playhead. Horizontal dragging moves independent clips or reorders clips in a Video Group; vertical dragging moves a clip between tracks. Each completed drag is one content-history transaction; Escape cancels a pending gesture. Existing split/group and numeric controls remain available. Transition duration handles and a native popover edit retained transition objects. Preview, playback and image-sequence export share the transition renderer.

`video.edit` adds these operations, with exactly the listed fields:

| Operation | Required fields | Optional fields |
| --- | --- | --- |
| `trim` | `layerID`, `startTime`, `sourceIn`, `sourceOut` | None |
| `transition` | `layerID`, `kind`, `edge`, `duration` | `transitionID`, `previousLayerID`, `color` |
| `removeTransition` | `transitionID` | None |

`trim` applies to a retained movie/sequence clip. Source bounds use source-frame units, including fractional variable-frame-time boundaries; they can recover retained footage beyond previous trims. Grouped clips retain their sequential start. The existing `arrange` operation also accepts `startTime` when `groupID` is null, making detach-and-position a single transaction.

Transition `kind` is `fade`, `crossFade`, `black`, `white` or `color`; `edge` is `start` or `end`. Duration is positive seconds bounded by the affected clips. Omit `transitionID` to create an object, or pass its existing UUID to update it. `crossFade` requires `edge: "start"` and `previousLayerID` naming the preceding nonclipped sibling whose end equals the incoming clip's start. Its duration is centered on that shared boundary. Other kinds omit the partner. Only `color` accepts/requires `color`, an object with numeric r/g/b values in0…1 and a=1. Transitions on the same participant cannot overlap. Invalid values/boundaries, missing IDs and locked participants reject atomically; irrelevant fields reject as malformed requests. Existing authentication, sharing, stale revision and busy-operation guards apply.

The native renderer mixes premultiplied composed branches over the same backdrop, retaining masks, layer styles and current blend modes. Movie crossfades use retained media handles; unavailable handles hold the first/last source frame. Color fades retain the clip's rendered coverage. Split moves an outgoing edge transition to the right portion. Reorder/delete remove broken crossfade boundaries; shorter trims shorten effects. Duplicating a whole track remaps its contained transitions to independent IDs. All content changes participate in Undo/Redo.

`video.view` adds `pixelsPerSecond` (5…400), `transitionID` (existing UUID or null) and `transitionEditorVisible` (Boolean), alongside frame/playing/visible. View changes alter the exposed revision but add no content-history entries. State includes `video.pixelsPerSecond`, `video.selectedTransitionID`, `video.transitionEditorVisible` and `video.timeline.transitions`. The transition capability describes schemas, native behavior and remaining limits. Transition documents require native55 and `X-Photato-Archive-Version: 55` for native API downloads; earlier versions explicitly reject them. Older nontransition documents remain readable.

There is no dedicated Timeline transition endpoint in the pinned Adobe v2 contract, so no Adobe route is invented. Native semantics above are not a claim of exact Adobe output. Dragging a new effect directly from a transition palette, audio editing/playback, Render Video, automatic movie grouping, richer PSD/Actions animation interchange, factory-keyboard/default/preference equality, full accessibility, live acceptance and macOS/Intel qualification remain open.


## Video arrangement (step238)

`video.edit` now accepts five additional operations through the same native history path as the Timeline controls:

| Operation | Parameters besides `operation` | Result |
|---|---|---|
| `split` | `layerIDs` (nonempty distinct UUIDs) | Split selected clips at the current playhead. The right portions become independent editable layers; source frames and original movie bytes remain retained. |
| `group` | `name`, `layerIDs` (empty allowed) | Create a Video Group, optionally collecting selected sibling clips. Order follows the layer stack, bottom to top. |
| `arrange` | `layerID`, `groupID` (UUID or null), `position` | Move/reorder a clip on a video track; null places it on an independent root track. |
| `stillTiming` | `layerID`, `startTime`, `duration` | Set seconds of visibility for an editable still/type/shape/ordinary group. |
| `groupStart` | `layerID`, `startTime` | Move a video group's start and its sequential clips. |

A grouped clip’s `startTime` must retain its current value when trimming; use `groupStart` or `arrange` to move it. Group edits reflow following clips; moved animation keys retain their timing relative to the clip. Keys moved before zero preserve the evaluated boundary value. Split boundaries retain fractional source-frame units, including variable-frame-rate movie cuts. Ordinary painting of one split portion does not overwrite the other's source tiles. `video.clips` exposes numeric `sourceIn`/`sourceOut`; `video.arrangement` exposes `stills` intervals and `groups` with ordered clip UUIDs. Explicit source-frame trim changes reset only the affected exact boundary.

Native files containing arrangement metadata require `X-Photato-Archive-Version: 54`. Older download requests reject rather than lose timing. The archive reader accepts versions1–54. No new command name is added:164 typed commands remain. Missing/irrelevant parameters reject; standard stale, busy, locked and sharing guards apply. The pinned Adobe contract has no dedicated video arrangement endpoint; no Adobe route is invented. Transitions, audio, graphical Timeline bars/dragging, automatic movie grouping, full PSD/Actions and exact/live/platform qualification remain open. All 2,453 optimized tests and 13 final arrangement checks pass; independent PNG inspection verifies 576 analytic channel values. This does not establish Photoshop or live/platform equivalence.

**FOSS release policy (step237):** The optional API menu inventory no longer includes the removed Photato “Support Development…” command. There is no purchase operation or entitlement requirement. The 164 typed editing commands and Adobe v2 routes are unchanged.

### Editable video keyframes (step234)

`video.edit` now accepts `create` with `frameRate` (1–240) and `durationFrames` (1–20,736,001), `duration` with `durationFrames`, and `remove` with no extra parameters. Creation requires an RGB document without frame animation or artboards. Removing a Timeline first requires rasterizing its video clips; it freezes the current property values and removes keys, with Undo. Duration must include all clips and keys. Rate changes preserve duration in seconds and key times; loop changes retain the chosen duration.

`video.keyframe` uses the shared native history engine. All operations require `layerID`:

| Operation | Other parameters | Behavior |
|---|---|---|
| `enable` | `property` | Capture the current value at the playhead; subsequent property edits auto-key. |
| `disable` | `property` | Remove that property's keys while keeping its evaluated value. |
| `set` | `property`, optional `time` | Capture the current value at the requested time in seconds; default is the playhead. |
| `delete` | `keyframeID` | Remove an existing key; removing the last disables its track. |
| `move` | `keyframeID`, `time` | Move an existing key without changing its value; reject occupied times. |
| `interpolation` | `keyframeID`, `interpolation` | Set outgoing `linear` or `hold` interpolation. |

Properties are `position`, `opacity`, `transform` and `style`. Position and Transform are alternative geometry tracks: enabling one replaces the other. Time ranges from zero to 86,400 seconds. At most 4,096 keys per layer/65,536 per document and 64MiB metadata are allowed. New keys can extend the Timeline. Extra/missing/unknown parameters reject; stale/busy/playing requests return 409 without editing. Playback changes the exposed view revision even though it does not add history; clients must refresh it before editing. Locked layers reject. Geometry currently excludes groups, Smart Filters and Warp. Adjustment layers support opacity; style edits remain unsupported by the existing style engine.

To assign values, enable a track, use `video.view` to choose a frame, then use the normal `layer.move`, `layer.opacity`, `layer.transform` or `layer.style` command. Those edits capture or replace the enabled property's key at that time. The keyframe `set` operation captures the currently evaluated value; it does not accept arbitrary values hidden in the keyframe request. Seeking/playback creates no Undo entries. Geometry interpolates subpixel translation and decomposed affine rotation/scale/shear; reflection switches hold until the next key. Matching styles interpolate numeric/color fields; categorical, gradient/pattern and differing effect topology hold until the next key.

The document's `video.keyframes` state lists `{layerID, keys}`. Each key has `id`, `property`, `time`, `interpolation` and its relevant `geometry` (`x`, `y`, `affine`), `opacity` or optional `style`. The video capability publishes the complete schemas and limits. Native keyframe downloads require `X-Photato-Archive-Version: 53`; lower headers reject instead of discarding animation. Both movie/sequence clips and still layers can animate. Image-sequence export uses the same evaluated frames.

No dedicated Timeline/keyframe route exists in the pinned Adobe v2 contract; generic animation action descriptors remain open. Full Photoshop/live/platform and exact pixel equivalence are not established. [Current evidence and gaps](VIDEO_KEYFRAME_REFERENCES.json).



### PNG image-sequence export (step232)

`sequence.export` renders either frame animation or a video Timeline through the shared native PNG encoder. It requires document transfers enabled and the usual current revision:

```json
{"command":"sequence.export","revision":"<current revision>","parameters":{"format":"png","prefix":"shot_","firstFrame":0,"lastFrame":23,"startNumber":1,"digits":4}}
```

Only `format` is required. Defaults: prefix `frame`, firstFrame0, lastFrame equal to the last Timeline frame, startNumber0 and digits4. Frame bounds are zero-based and inclusive. Export allows1–4096 frames; numbering starts0–999999999 and must not overflow that limit. Digits1–9 specify minimum padding, not truncation. Prefixes allow letters, numbers, spaces, underscores and hyphens, with a64-byte UTF-8 limit. The export retains original dimensions and timing; it does not resample to a new rate. Revoking transfers or the shared document cancels the API-owned render worker promptly; ordinary desktop exports are independent.

The200 response is `application/zip`, at most128MiB, containing numbered PNGs in Timeline order and `sequence.json`. ZIP32 uses stored entries (PNG is already compressed), UTF-8 names, CRC32 and a fixed1980-01-01 timestamp for deterministic results. No executable or source document is included. PNG8/16 uses the existing native working-profile encoder and full alpha. HDR32 converts to SDR sRGB16; the source stays editable and unchanged.

The version1 manifest is a JSON object with these fields:

| Field | Value |
|---|---|
| format / version | `photato-image-sequence` / integer1 |
| sourceName / kind | Document name / `frameAnimation` or `video` |
| width / height | Source pixel dimensions |
| sourceDepth / pngBitsPerChannel | Native PixelDepth string / integer8 or16 |
| colorPolicy | Explicit working-profile retention or HDR-to-SDR conversion description |
| firstFrame / lastFrame | Exported inclusive zero-based source range |
| frameRate | Video Timeline rate, or null for frame animation |
| loopCount / videoLooping | Frame-animation passes or null / video preview-loop flag or null |
| frames | Ordered objects with `file` (basename), `sourceFrame` (zero-based integer), `time` (seconds from source Timeline start) and `duration` (seconds, including zero-delay animation frames) |

Document `sequenceExport.operationID` is non-null while rendering/archiving. `sequence.export.cancel` accepts that operationID and can run while the document is busy. A matching cancellation returns200 with `cancellationRequested:true`; the export returns409 without bytes. Missing operations return409. Invalid fields/types/formats return400; stale/busy/cancelled or revoked output409; disabled transfers403; unsupported source/range/prefix or resource limits422. After encoding, the API rechecks sharing, source/revision, transfer permission/generation and service identity before returning the archive. Export adds no Undo entry or dirty-state change.

Both native Timeline panels expose Export Image Sequence. Native frame controls use1-based first/last numbers, then convert to the same renderer's zero-based range. The native picker creates a new `<prefix>-sequence` subfolder in the chosen location. All files are staged before an exclusive folder rename; an existing destination rejects and stays unchanged. Cancellation/errors remove staging, and the source snapshot is rechecked before publication.

PNG is the initial sequence format. Alternate formats, export resizing/rate conversion, work-area selection, alpha modes, complete Render Video and exact Photoshop/live/platform qualification remain open. Native51/Actions20 are unchanged. The pinned Adobe v2 contract has no dedicated sequence route; generic video execute-actions descriptors remain unimplemented. [Sequence export evidence](IMAGE_SEQUENCE_EXPORT_REFERENCES.json).

### Video layers and PNG sequences (step231)

`video.sequence` creates a new shared RGB document with one editable video layer from ordered still documents. It requires document transfers enabled, 1–7 distinct shared source IDs with current revisions (including the command target), and a free output sharing slot:

```json
{"command":"video.sequence","revision":"<target revision>","parameters":{"name":"Image Sequence","frameRate":24,"sources":[{"id":"<shared source UUID>","revision":"<source revision>"}]}}
```

The201 response is the new shared document state. Sources must have equal dimensions and no video Timeline, frame animation or artboards. Each source is composited and converted into the first source's RGB working profile/depth; the originals and their history stay unchanged. The128MiB API frame budget and ordinary4MP/64-layer limits apply. Desktop Timeline > Import Image Sequence accepts1–512 PNG files, sorts filenames numerically and uses the same constructor with a1GiB decoded budget. Movie-file decoding is not yet implemented.

`videoSequenceCreation` state contains nullable `operationID` and `sourceIDs`. Use `video.sequence.cancel` with the active `operationID` on any participating shared document to cancel. Sources remain busy while rendering. Permission/sharing revocation, source revision changes, document open/close changes and cancellation prevent publication. Missing permission403, malformed parameters400, stale/busy/cancelled409, unsupported document context422 and sharing capacity429 are explicit; a missing shared source returns404.

`video.edit` goes through native Undo/Redo and accepts exactly the fields for its operation:

- `timing`: `layerID`, `startTime` (0–86400seconds), `inFrame` (inclusive, zero-based), `outFrame` (exclusive), and source `frameRate` (1–240). The trim must retain at least one source frame. Position-locked video layers reject timing edits.
- `frameRate`: Timeline `frameRate` (1–240), independent of each clip's source rate.
- `loop`: `looping` boolean for playback.

`video.view` accepts any nonempty combination of `frame` (zero-based Timeline frame), `playing` and `visible`. Seeking and playback use view state without content Undo entries. Painting through ordinary native/API raster commands changes the source frame at the playhead; other source frames retain their pixels. Painting outside a clip rejects. Timing and painting are transactional; native Rasterize Layer retains the currently selected frame as a still and Undo restores the video.

Document `video` state includes nullable `timeline` (`frameRate`, `currentFrame`, `durationFrames`, `looping`), nullable transient `previewFrame`, and `clips` metadata (`layerID`, `sourceFrames`, `sourceFrameRate`, `startTime`, `inFrame`, `outFrame`, `duration`). Existing `animation.playing`/`timelineVisible` indicate shared Timeline presentation. Native archive51 stores every video source frame and its timing; download requires `X-Photato-Archive-Version: 51`. `nativeArchives.videoVersion` is51 and `readVersions` includes1–51. Frame animation remains native50 and accepts download negotiation50 or51. Still copies contain the current frame; ordinary nonnative Save and editable PSD writes reject video loss.

These are Photato extensions. The pinned Adobe v2 contract has no dedicated video endpoint; generic execute-actions animation descriptors remain unimplemented. Sequence export, AVFoundation movie import, audio, keyframes/transitions, all-frame geometry/profile conversion, complete rich-layer contexts, editable PSD/Actions, live/platform checks and Photoshop pixel/byte identity remain open. Qualification is recorded in [video evidence](VIDEO_TIMELINE_REFERENCES.json).

### Animated GIF interchange (step230)

Opening a GIF through File > Open or `POST /v1/documents/import` (`Content-Type: image/gif`) now reconstructs all frames, including partial rectangles, transparency and disposal, as editable raster layers in the Timeline. The decoder retains unclamped delays and total-pass loop counts. A single-image GIF remains a still. Import permits at most256 frames and preflights tiled float storage plus frame metadata against1GiB on desktop or128MiB for API uploads; existing API4MP/64-layer limits also apply. Inputs beyond these limits reject instead of silently discarding frames.

`animation.export` uses the normal shared-document command envelope and requires document transfers enabled:

```json
{"command":"animation.export","revision":"<current revision>","parameters":{"format":"gif","alphaThreshold":0.5}}
```

The200 response body is `image/gif`, at most128MiB. Export renders all Timeline frames in order, converts to sRGB8, and uses the native ImageIO palette (up to256 colors). GIF alpha is binary: nonzero alpha greater than or equal to `alphaThreshold` is opaque; other pixels become transparent. The optional threshold ranges0–1 and defaults0.5. Delays round to the nearest centisecond; values above655.35seconds reject. Zero means forever for loop counts; positive values count total passes. Rendering preserves source layers, selected frame, native50 content and Undo/Redo history. Native Timeline > Export Animated GIF uses the same encoder and commits files atomically only after successful encoding.

While exporting, the animation state exposes `exportOperationID`. `animation.export.cancel` with that `operationID` cancels the matching worker; it is available while the ordinary edit preflight is busy. A cancelled export returns409 without output; HTTP task cancellation also cancels the worker. Other edits reject409 while export is active. Stale revision409, unavailable document transfers403, invalid parameters400 and unsupported context422 are explicit. Sharing, transfer permission/generation and source revision are rechecked before returning bytes. Native progress provides Cancel; failed/cancelled writes preserve an existing destination.

No dedicated GIF/animation endpoint exists in the pinned Adobe v2 contract, so these export/cancel commands remain Photato extensions. Generic Adobe animation descriptors, Photoshop Save for Web optimization/palette controls, exact output bytes, image sequences and video remain required work. Tests and platform/live qualification are recorded in [animation evidence](ANIMATION_REFERENCES.json).

### Video-to-frame conversion and source recovery (step246)

`animation.edit` now accepts `fromVideo` and `restoreVideoSource`, with no other parameters. Both use the same prepared Swift transaction and Undo as the native Timeline menus. Existing `toVideo` continues to require `frameRate` from1–240. Busy/stale requests return409, irrelevant fields400, and invalid context/capacity422. The qualified source/test record is in [conversion evidence](VIDEO_FRAME_CONVERSION_REFERENCES.json).

`fromVideo` samples every Timeline frame, up to512 frames/65,536 layer states, at the original rate. Layer types, composition, varying content/masks and sampled transition progress remain editable; source video/audio is retained in a recoverable original. Frame playback is silent. `toVideo` creates Hold property/content keys and sampled transition states. If frame order and delays remain unchanged, the current sampled soundtrack resumes, including movie source-rate timing and trimmed pre-roll. Reordered or retimed animations keep the original audio for explicit recovery; it is not silently resynchronized. `restoreVideoSource` restores original layers and Timeline, replacing conversion edits with Undo available. This is Photato's source-retention design, not a claim about Adobe internals.

Native60 archives preserve the new state. Ordinary JSON state exposes `retainedSource` metadata (rate, frame count, layer count, audio availability, retained byte count and restore operation), frame `sourceVideoFrame`, safe `sampledTimeline` rate/count/audio metadata, sampled `transitions`, layer `payloadSummary`, video `frameTransitionKeys` and key `contentSummary`. These contain no retained image/movie/audio byte payloads. Native document downloads remain gated by existing document-transfer permission and limits. Audio clip state reports effective `playbackRate`; Content keyframes use Hold and capture the current layer content through existing editing commands.

Positive video-derived frame delays retain rates above50fps. Ordinary frame animations retain their20ms preview minimum, and GIF format timing is still rounded to centiseconds. No new Photoshop v2 route is invented: the pinned published contract has no corresponding Timeline endpoint. Exact Photoshop conversion/default semantics, rich animation interchange, complete all-frame geometry/profile changes and live/platform qualification remain open.

### Frame animation and Timeline (step229)

Two Photato commands use the normal shared-document command envelope and revision guard. The same Swift layer state, transaction, rendering and history implementation serves the desktop. `animation.edit` changes one selected frame; `animation.view` selects a frame, shows the Timeline or controls temporary playback without adding content Undo entries.

| Command | Parameters |
| --- | --- |
| `animation.edit` | Required `operation`: `create`, `remove`, `fromVideo`, `restoreVideoSource`, `fromLayers`, `duplicate`, `delete` or `reverse` take no extra fields; `reorder` requires zero-based `index`; `delay` requires seconds0–3600; `loop` requires integer `count`0–65535; `toVideo` requires `frameRate`1–240; `tween` requires `count`1–100 and boolean `position`/`opacity`, at least one true. Irrelevant fields reject. |
| `animation.view` | At least one of `frameID` (existing UUID), `visible` (boolean), `playing` (boolean). Validation completes before any view change. No layer-content/history change. |

Document `animation` state includes `timelineVisible`, `playing`, nullable `previewFrameID` and nullable `animation`. The animation carries ordered `frames` (`id`, `delay`, per-layer composition states), `selectedFrameID` and `loopCount`. Each layer state retains `layerID`, visibility, opacity, x/y, optional affine transform and style. Pixels, text, masks, hierarchy and other layer content are shared; ordinary property changes update the selected frame. Layer insertion/deletion reconciles every frame. Native50/chunked archives and scratch history preserve the complete state. Native downloads require `X-Photato-Archive-Version: 50`; older requests reject instead of dropping animation.

Loop count0 repeats indefinitely; positive values count total passes, beginning at the selected frame. Playback uses a20ms minimum for zero-delay frames. Preview ticks do not invalidate the API revision; deliberate playback, visibility, selection and editing changes do. Stop via `animation.view` before sending editing commands while playback is active; those commands return409. Busy desktop gestures/drafts and stale revisions also return409. Invalid or irrelevant parameters return400; unsupported context or frame/storage limits return422. Limit512 frames,65,536 layer states and 64MiB animation metadata, within the existing document/history/HTTP budgets.

The first native Timeline supports thumbnails, creation, duplicate/delete, order, delay, basic loop options, position/opacity tween and playback. It is docked under the clipped canvas workspace. Still-image copies render the selected frame; ordinary nonnative Save and PSD animation writes reject unsupported animation loss. Advanced frame selection/unify/propagate, effect tween, onion skins, GIF/image-sequence/video/audio/keyframes, semantic Actions, editable PSD animation and exact/live/platform parity remain open. The pinned Adobe v2 contract has no matching Timeline endpoint; these commands are Photato extensions. [Evidence](ANIMATION_REFERENCES.json).

**In-progress step222:** 141 typed commands, native48 ink documents, clipboard envelopes1–2 and Actions20. Multichannel PSD/PSB native and both API file paths pass52 focused tests and2,316 full optimized tests; independent decoding confirms16 exports/768 exact samples. Installed/qualified221 remains the packaged baseline. See [ink evidence](INK_MODE_REFERENCES.json).

### Native ink documents (step222, in progress)

Native48 retains the Duotone gray source, ink curves/names/colors and overprint preview settings, or independent Multichannel8/16-bit ink plates/solidity. Ink documents require `X-Photato-Archive-Version: 48` for native downloads; omission or an older version returns422. Current unknown versions above51 return400. Native48 uploads restore the authoritative samples. `nativeArchives.inkModeVersion` is48; `readVersions` includes1–51. Existing Indexed/Bitmap documents may negotiate47 or48, and existing component documents may still negotiate46.

Document state reports `duotone`/`multichannel` and actual color-channel names. Existing `document.convertMode` converts an ink document into one of its four documented component modes; matching channel counts preserve numerical components, and Duotone-to-Grayscale recovers its original gray samples. Multichannel has no layerID until converted to a layered mode. Native/API history restores the complete original ink document.

Existing geometry commands transform ink samples, saved masks and selections together. Grid transforms retain exact8/16-bit sample bytes. Multichannel canvas extension accepts omitted/white/transparent fill as paper; arbitrary composite-color fill rejects. Duotone extension uses the supplied color's gray value over paper. Ink crop requires Delete Cropped Pixels and currently rejects content-aware fill. The8,388,608-pixel native ink limit and the smaller API resource limits both apply. See `geometry.inkModes`/`inkMaximumPixels` in capabilities.

`document.convertDuotone` accepts optional `settings` and `mergeVisible`. It creates Duotone from Grayscale8 or updates an existing Duotone's options without changing the gray samples. Settings contain one to four `inks` (`id`, `name`, opaque normalized `color:{r,g,b,a}`, and ordered `curve:[{input,output}]`) and `overprints:[{mask,color}]`. Curve inputs run from zero to one, have distinct increasing positions and include both endpoints. Overprint masks select at least two existing inks and change the preview only. Omitted ink IDs receive UUIDs; omitted curves are straight lines. Omitted settings retain an existing Duotone or select Monotone Black for new conversion. Unknown fields, duplicate IDs, invalid curves/colors and out-of-range combinations reject.

`document.convertMultichannel` accepts optional `mergeVisible` and `plateIDs`. Component8/16 and Duotone input produce independent printing channels. Omitted component plate IDs are generated once; explicit IDs must be unique and match the resulting channel count. Existing Duotone/Multichannel ink IDs are retained. Layer stacks that require merging reject until `mergeVisible:true`; hidden layers are then discarded while saved alpha channels remain. A successful conversion is one Undo transaction, with the same preview/commit result as the native dialog.

`ink.settings.read` returns `mode`, `depth`, `settings` (Duotone settings or null), `plates` (Multichannel metadata or an empty array), and `revision`. Each plate entry contains `id`, `name`, `color` and `solidity`. It does not return raw pixels or modify history. Native Load/Save Settings uses the complete Duotone settings JSON returned here; the API can restore it with `document.convertDuotone`. Adobe ADO presets are not supported yet.

All commands use the existing `/v1/documents/{id}/commands` envelope and require the current revision. Capabilities expose `inkModes`, strict parameter/result schemas and `stateSchemas.inkMode`; document state exposes ink conversion availability, merge requirement, open workspace, preview/commit activity and ink count. Busy/stale requests reject before mutation; revoked sharing during preparation prevents commit. Recorded ink conversions require Actions20, share the compositor playback engine and adapt Multichannel identities to each playback document.

Additional ink tools/clipboard/semantic channel Actions and Adobe ink descriptors remain unfinished. Ink PSD/PSB/TIFF output explicitly rejects to prevent silent RGB conversion; rendered PNG/JPEG exports flatten the printed preview. Preserve editable ink data in Photato format. Print separations, Adobe ADO/ATN and complete Photoshop ink-format/tool parity remain open.


### Ink channel editing (step222)

Six operations use the same authenticated command envelope and revision checks as other native edits. Targets are `"duotone"` for the sole gray source or a Multichannel plate UUID from `ink.settings.read`. Explicit API targets do not require changing the desktop selection. Ink writes require an ink editing context; finish any dialog/gesture and exit an alpha-mask target first. All successful changes use the shared prepared transaction and Undo/native48 path. View-only selection/visibility does not add history.

| Command | Parameters and behavior |
| --- | --- |
| `ink.channel.read` | `target`, optional `offset` (default0), `count` (default up to4096 remaining samples). Returns target, offset, normalized values, width, height, depth and revision. |
| `ink.channel.write` | `target`, optional `offset`, and1–4096 `values` in0…1. Replaces raw samples independently of the selection, preserving every other plate and untouched byte. |
| `ink.channel.edit` | Nonempty unique `targets` and `action`: `fill` (`value`, optional `opacity`); `stroke` (`points`, optional `brush`); `invert`; `filter` (`filter`); or `selection` (exactly one target, optional `mode` and `invert`). Irrelevant action fields reject. |
| `ink.channel.manage` | Multichannel only. `create`: name and optional newID/color/solidity/density. `delete`: plateID. `duplicate`: plateID and optional newID/name. `move`: plateID/index. `options`: plateID/name/color/solidity. |
| `ink.channel.select` | `targets`; an empty array selects all. Changes desktop editing targets and their initial visibility. |
| `ink.channel.visibility` | Nonempty `targets`; changes only the preview, independently of editing selection. |

Raw reads/writes retain Duotone gray (zero=black) or Multichannel density (zero=no ink). Fill/brush/filter use channel-view gray: zero means black/full ink, one means white/paper. Those edits honor the document selection and preserve other plate samples. Selection loading uses `mode` values `New` (default), `Add`, `Subtract` or `Intersect`; `invert` defaults false. New spot channels default to black, zero solidity and zero density. Names are nonempty and at most1024 UTF-8 bytes; colors are opaque normalized `{r,g,b,a}`. Optional newID provides deterministic create/duplicate identities. At least one plate must remain; at most56 total ink/alpha channels are allowed.

A single visible Multichannel plate displays numeric gray; multiple plates show their retained printing colors. Duotone keeps its printed composite and one gray channel. The native Channels panel exposes selection/visibility, spot options, create/duplicate/reorder/delete, selection loading and supported filters. Fill and Filter menus and Brush/Eraser share the same target path. Filters are the eight kinds listed by `inkChannels.filters`; unsupported kinds reject. Newly generated desktop brush seeds fit the API's exact53-bit integer range for reproducible replay.

Capabilities expose `inkChannels` with raw-page result schemas and limits. Document `inkMode` state adds `editingTargets`, `visibleTargets`, `channelEditingAvailable` and `channelOptionsOpen`; `/channel-preview.png` matches this ink visibility. There is no fabricated RGB layer in Multichannel. Complete ink-channel semantic Actions, other paint/clipboard contexts, ADO/ATN, Adobe ink actionJSON, editable Duotone PSD/PSB, ink TIFF and separation output remain open. Multichannel PSD/PSB transport is described below. Existing Actions20 conversion support does not imply channel-edit recording. No new Adobe route is claimed.


### Multichannel Photoshop files (step222)

Native Save/Open, `document.saveAs`, authenticated PSD/PSB downloads and imports, and both existing action-job routes share the native mode7 codec. `documentTransfers.multichannelPhotoshop` and `photoshopContainers.colorModes.multichannel` advertise 8- and 16-bit support. This extends existing file operations; it does not add a new typed command or invent an Adobe ink-editing descriptor.

The serializer preserves ink and alpha sample values exactly, supports Raw/RLE/ZIP/ZIP prediction in PSD and PSB, and retains Unicode channel names, display colors, opacity/solidity, resolution and supported saved paths. It emits ink planes followed by saved alpha masks, preserving order within each group. PSD encodes gray samples with the opposite polarity to native ink density; conversion uses integer inversion and byte swapping, without rendering or RGB reseparation. Alpha values keep their original polarity and display settings.

Modern DisplayInfo1077 uses a version word followed by13-byte channel records; old1007 has14-byte records. Supported imported RGB/HSB/CMYK/Lab/Gray color records are reused when their settings are unchanged. New/changed display colors use16-bit RGB and solidity/opacity rounds to the file format's whole percentages. Channel identities within a Photato session are not cross-file Photoshop identifiers. Obsolete channel identifiers/alternate-color metadata are removed on rewriting, preventing stale associations after edits or conversion.

Limits remain explicit: at most56 total channels,52 saved alpha masks,8,388,608 canvas pixels, the shared512MiB decompressed channel budget, and the lower existing HTTP/job budgets. Active Quick Mask, unknown color-book records, malformed/incomplete metadata, non-square resolution and unrepresented layer records reject. Duotone PSD/PSB and ink TIFF editing interchange remain unsupported; Save as Photato retains those structures. New Multichannel native Save shows only formats that retain inks. Live Photoshop interoperability and exact ink composite rendering are still unqualified.


### Semantic Actions playback (steps221–222)

Native `.photatoactions` versions1–20 remain readable. Ink conversion/settings steps require20. Color-mode conversion and clipboard steps require19; a file claiming an older version while containing those steps is rejected. Recording retains settings and portable layer targets. Clipboard images and converted document snapshots are not stored in these steps. Copy/Copy Merged and successful no-op Cut/Paste remain recordable without a new document-history entry. Conversions retain mode/depth/ICC/intent, explicit flatten/HDR clipping consent, Indexed/Bitmap settings, Color Table and explicit Previous palette data.

`actions.play` uses the normal authenticated shared-document command envelope, with required `actionID` and optional `clipboardPayloadBase64` and `sources`. The initial clipboard is a native envelope1/2 up to2MiB. It is required when an enabled Paste precedes any enabled Copy/Cut. Copy/Cut use the current playback pixels; later Paste uses the private playback clipboard. Each step validates document/clipboard extents and resource limits. The response is standard document state plus optional `clipboardPayloadBase64` when successful playback copies or cuts. Output above2MiB rejects before the document commits. The API never accesses the Mac clipboard. Parameter schemas are in command discovery; `actions.playback.resultSchema` describes the optional output field.

Additional master-palette sources use `[{"id":"shared UUID","revision":"current revision"}]`, up to7 distinct additional shares. The target is included automatically; additional sources require an enabled master-palette step. Full snapshot/revision/share/preflight checks apply again before commit. Desktop playback uses eligible open-document snapshots. Previous stores an explicit palette; the document session remembers the last accepted indexed/color-table palette from successful playback even if the action ends in RGB.

`actions.batch` also accepts optional `clipboardPayloadBase64`, reused as the initial private clipboard independently for each source. Internal Copy/Cut do not publish a system clipboard or an API clipboard result. Master palettes use frozen eligible Batch source snapshots, with an8,388,608-pixel/256MiB aggregate preparation limit plus normal per-step/API limits. Current source identity is excluded from its additional masters. Existing per-file atomic publication, cancellation, output-folder permission and source-revocation guards remain.

Native playback stages document and clipboard effects; failure, cancellation, changed master sources or a changed clipboard prevents the document transaction. One successful action makes one Undo entry when document content changes. Undo restores the document, not the clipboard. Recorded Paste retains its placement and optional document-pixel center. New from Clipboard, cross-document action lifecycle, broader unsupported command families, ATN, full Photoshop exactness and live/platform checks remain open. Existing Adobe component-mode actionJSON contracts are separate; this does not qualify new Adobe restricted-mode/clipboard descriptors or invent routes.

### Explicit clipboard transfers (step221)

For the desktop Move tool’s cross-document drag, copy with `clipboard.copy` from the source, then pass the returned `payloadBase64` to `clipboard.paste` on the destination. Set `placement` to `atPoint` and `center` to an `[x, y]` pair in destination document pixels. The pair locates the copied content’s center and overrides the destination selection for placement. Omitting it returns HTTP 400. Use `centered` for the same placement as dropping onto a document tab. Only the destination receives an undo entry.

Use the authenticated `POST /v1/documents/{sharedID}/commands` envelope with a current revision. These operations never read or write the Mac system clipboard. The returned payload can be sent to another shared document. `clipboard` capabilities include parameter/result schemas and limits; document state reports copy/cut/paste-target availability and current background color without exposing system clipboard contents.

| Command | Parameters and result |
|---|---|
| `clipboard.copy` | Optional `layerIDs` (default desktop layer selection) and `merged` (default false). Merged copies visible content regardless of layer selection. Returns `payloadBase64`, `sourceMode`, `kind`, `width`, `height`, `revision`. Read-only. |
| `clipboard.cut` | Optional `layerIDs` and `backgroundColor` (three RGB values 0–1; defaults to the current desktop background). Returns the same payload metadata plus updated `document` state. Actual changes create one Undo. |
| `clipboard.paste` | Required `payloadBase64`; optional `placement` (`centered`, `inPlace`, `into`, `outside`) and `center` (two document-pixel coordinates). Returns updated document state. |
| `clipboard.newDocument` | Required `payloadBase64`; optional `name`. Requires document transfers to be enabled. Returns201 with the newly shared document state; source/history stay unchanged. |

API payloads are native clipboard envelopes, limited to2MiB decoded bytes (2,796,204 base64 characters). Ordinary clipboard content still emits envelope1; retained Indexed/Bitmap samples use envelope2. A payload's document and bounds must also fit the4,194,304-pixel/64-layer/128MiB API limits before flattening or new-document creation. Native system clipboard operations retain their separate512MiB limit. Larger API resource/chunk transfer is not yet implemented.

Centered paste uses the selection center if present, otherwise the supplied center or canvas center. The desktop uses its viewport center for ordinary pixel paste. In Place retains copied coordinates. Into/Outside require a selection. Restricted-mode paste updates the existing flat layer; matching opaque full-coverage samples retain duplicate index identity, while other colors map to the destination table or one-bit output. Copy retains selection alpha separately. Exact New from Clipboard preserves mode; coverage that requires extra transparency produces RGB. Changed profiles invalidate direct index identity before native color conversion.

Cut prepares its bounded payload before changing the image. A payload limit failure returns413 without changing history. Bad request fields/base64 return400; invalid native payloads/context return422; stale, busy or revoked operations return409. New-document creation also checks transfer permission/capacity and lifecycle changes. A disconnected client cannot be guaranteed to receive a completed Cut response; Undo remains available. Adobe clipboard action descriptors are still unsupported; these are Photato commands.

```json
{"command":"clipboard.copy","revision":"<current revision>","parameters":{"merged":true}}
```

```json
{"command":"clipboard.paste","revision":"<destination revision>","parameters":{"payloadBase64":"<payload returned by Copy>","placement":"inPlace"}}
```

### Document geometry (step221)

These commands use the existing authenticated command envelope and current document revision. Results are the updated document state, including dimensions, resolution, mode and history. `geometry` in capabilities describes limits and sampling behavior.

| Command | Parameters |
|---|---|
| `document.resize` | Required integer `width`, `height` (1–32768); optional `resolution` (1–100000 ppi), `method` (`nearest`, `bilinear`, `bicubic`). Default method is nearest for Indexed/Bitmap and bicubic otherwise. Resolution defaults to the current value. |
| `document.canvasSize` | Required `width`, `height`; optional `anchor` (topLeft, top, topRight, left, center, right, bottomLeft, bottom, bottomRight; default center) and `fill` (four RGBA values 0–1). |
| `document.rotate` | Required `turn`: clockwise, counterclockwise, half, horizontal or vertical. |
| `document.resolution` | Required `resolution` in ppi; changes print sizing without resampling. |

Each operation is one prepared Undo/Redo transaction and rejects stale revisions, busy desktop edits and invalid parameters. Indexed/Bitmap output is limited to8,388,608 pixels. Exact grid transforms and nearest resampling preserve stored indices, including duplicate palette entries. Interpolation maps into the current palette or one-bit output. Bitmap extension defaults to white; Indexed extension uses its transparent entry if present, otherwise the nearest palette color to white. Canvas shrinking removes outside samples, recoverable through Undo. Component-mode Canvas Size retains existing off-canvas storage.

`document.crop` also supports these flat modes: require `deleteCroppedPixels=true`; new background/content-aware fill pixels map into the existing layer. Interior transparency and untouched indices remain. This does not qualify Photoshop interpolation or an Adobe action descriptor. The Adobe-compatible interface continues to reject unimplemented geometry actions explicitly.

```json
{"command":"document.resize","revision":"<current revision>","parameters":{"width":1024,"height":768,"method":"nearest"}}
```

### Indexed Color, Bitmap and Color Table (step221)

All commands use the existing authenticated `POST /v1/documents/{sharedID}/commands` envelope with `command`, current `revision` and `parameters`. `restrictedModes` advertises settings/result schemas and limits; `documentMode` reports source mode, actual bit depth, availability, palette count and preview/commit state.

| Command | Parameters and behavior |
|---|---|
| `document.convertIndexed` | Optional `settings`, `mergeVisible`, `sources`, `previousPalette`. Requires RGB/Grayscale8. Palette kind, count, forced colors, custom palette, transparency, matte, dither, amount and Preserve Exact use the native Indexed Color adapter. |
| `document.convertBitmap` | Optional `settings`, `mergeVisible`. Requires Grayscale8. Method, output resolution, frequency, angle, shape and optional grayscale threshold tile use the native Bitmap adapter. Output resolution defaults to the document resolution. |
| `indexed.colorTable.read` | No parameters. Returns RGB byte objects, transparent index (`-1` means none), ACT base64 and revision; no history mutation. |
| `indexed.colorTable.write` | Exactly one of `colors` (1–256 `{red,green,blue}` byte objects) or `actBase64` (768/772 decoded bytes). Optional `transparentIndex`, with `-1` removing transparency. Omission retains the current index for colors or reads it from ACT. Pixel indices, including duplicate-color identity, are preserved. |
| `indexed.indices.read` | Optional row-major `offset` and `count` (1–4096). Returns stored indices, offset, width, height and revision. |
| `indexed.indices.write` | `values` (1–4096 palette indices), optional `offset`. Bypasses selection, preserves the palette, rejects locked pixels and out-of-range entries; one Undo. |

Every edit is an atomic native transaction. Conversion requires `mergeVisible: true` when it would flatten multiple/transformed/effected layers or discard auxiliary channels. Busy desktop previews and stale revisions reject before mutation. Additional master-palette sources are distinct shared documents with `{id, revision}`; the target is included automatically. Every source is rechecked for sharing, revision and snapshot equality before commit. Sources are accepted only by master palette modes. `previousPalette` is explicit, so API requests never depend on desktop session history. Accepted Indexed/Color Table API edits update the desktop's Previous palette just like native edits.

Example parameters for `document.convertIndexed`: `{"settings":{"palette":"localSelective","colors":32,"dither":"diffusion","amount":0.75,"transparency":true},"mergeVisible":true}`. A custom Bitmap threshold tile uses `{"width":2,"height":2,"samples":"AP+AAA=="}`: base64 grayscale bytes in row-major order, dimensions1–1024. Ordinary document and combined-source pixel/memory limits still apply.

The six commands belong to Photato's API. Existing Adobe resource jobs retain restricted files, but restricted conversion action descriptors are still unqualified. UXP conversion-option documentation does not establish a Firefly action descriptor schema, and no Adobe route is invented. Actions19 covers mode conversion and clipboard playback; broader Actions, full Photoshop tool/mode behavior and byte-identical numerical results remain open.

### Restricted-mode file interchange (step221)

Native Open/Save/Save As/Copy and `/v1/documents/import`, `file.psd`, `file.psb`, `file.png` and `file.tiff` share codecs that preserve actual palette indices or packed monochrome samples. Duplicate palette entries and their indices are retained. Indexed transparency uses one transparent palette index; TIFF writes unassociated alpha samples plus Photoshop palette-count/transparent-index resources. PNG output is indexed8 or grayscale1;1/2/4/8-bit indexed PNG input is supported. TIFF accepts supported packed strips/tiles and both byte orders. `documentTransfers.restrictedFormats` records exact compression, sample, metadata and variant limits.

Restricted native download requires `X-Photato-Archive-Version: 47` on `file.photato` or `file.pcswift`; missing/older negotiation returns422 and unknown versions return400. `nativeArchives.readVersions` includes1–51, `restrictedModeVersion` is47, and native component documents can still negotiate46. Existing session/busy/stale revision and lower API memory/pixel limits remain. Uploaded native47 data restores authoritative palette/bit storage; RGB is only its derived display cache.

Ordinary TIFF Save defaults to flat output for these inherently flat modes. The native save accessory disables Layers; Bitmap PSD/PSB disables ZIP prediction. Explicit unsupported options reject. Ordinary JPEG Save rejects mode loss; Save a Copy remains an explicit rendered output. Saved paths require Photato, PSD/PSB or supported unrotated TIFF. Native47 is required for complete native structure.

Both `/v1/action-jobs` and `/v2/execute-actions` accept supported restricted PSD/PNG/TIFF resources and preserve their samples in PNG/TIFF/PSD outputs through the shared engine. Tests exercise the existing selectAllLayers action and36 output combinations; they do not establish every action's restricted-mode availability or Adobe numerical equivalence. No Adobe route, descriptor or request field was invented. Restricted conversion, Color Table editing, complete tool/Action context and broader file variants remain open.

**Historical step220 integration stage:** 118 typed Photato commands; native archives through46. Mode conversion, numerical component access, mode-aware Channels editing/viewing and raster/group/mask PSD/PSB/TIFF interchange have305 broader and126 final focused passing checks. Dedicated Adobe mode/channel integration, restricted modes and full parity are unfinished.219 remains the last fully qualified package. See [mode evidence](DOCUMENT_MODE_REFERENCES.json).

### Document color modes (step220, in progress)

`mode.channel.select` takes a unique array of zero-based `components`; an empty array restores the composite editing target. `mode.channel.visibility` takes a nonempty unique array and changes only the visible components. Both update the native Channels panel and revision without pixel/history changes. Native modes and high-depth RGB use these commands; legacy RGB8 retains its existing channel APIs. State exposes `documentMode.editingComponents`, `visibleComponents` and `componentEditingAvailable`; global `channelTarget`/`channelView` names follow the actual mode. `channel-preview.png` renders the committed mode view.

`mode.channel.edit` requires `layerID`, `components` and `action`. `fill` requires `value` in0...1 and optional `opacity` (default1); `stroke` requires1–4096 document-coordinate `points` and optional `brush` settings; `invert` takes no other fields; `filter` requires a native `filter` object of a kind listed in `documentModes.componentFilters`. Unknown/irrelevant fields and repeated/out-of-range indices reject. Brush erase paints the background gray. Edits respect the selection and layer transform, preserve other planes/alpha, and create one guarded Undo transaction. Selected native UI components must match explicit edit targets. Busy/stale/revoked requests retain the existing guards. View-gray0 is black/full CMYK ink; raw `mode.channel.read/write` values remain stored numerical ink. These are distinct semantics.

The native Channels panel has composite and mode-named rows, independent eyes, Shift selection, fill/brush/erase, an Invert context action and eight filter previews/Cancel/commit. Rich-effect channel previews separate the existing RGB composite; ordinary raster previews use retained planes. Mode-native blend fidelity, complete component tools/menu/shortcut qualification, semantic Actions and corresponding Adobe descriptors remain unfinished. No new Adobe route is invented.


Use the existing authenticated `/v1/documents/<shared-id>/commands` route with the current revision. `document.convertMode` requires `mode` (`rgb`, `grayscale`, `cmyk`, `lab`) and integer `depth` (8/16/32; CMYK/Lab support8/16). Optional `profileBase64` supplies a matching validated ICC; omission uses platform standard profiles. `intent` is perceptual, relativeColorimetric (default), saturation or absoluteColorimetric. `mergeVisible` and `clipHDR` default false. Rich layers/Smart Objects/Filters require explicit merging; hidden layers are then discarded and one visible composite replaces the stack. Artboard/frame merging remains unsupported. Reducing32-bit precision requires explicit HDR clipping; this operation does not perform automatic tone mapping. One conversion is one native Undo.

`mode.channel.read` requires raster `layerID` and zero-based color `component`; optional `offset` defaults0 and `count` defaults to the remaining samples capped at4096. Returns layerID, component, offset, numerical values, width, height and revision without changing history. `mode.channel.write` requires layerID, component and1–4096 `values`, with optional offset. Samples are row-major in layer-local coordinates. Integer samples must lie in0...1; floating-point color values may exceed that range. Component order is Red/Green/Blue, Gray, Cyan/Magenta/Yellow/Black, or Lightness/a/b; Lab uses the normalized retained sample representation. Alpha is preserved and not addressed by these operations. Writes bypass selection, preserve other planes and use one Undo; locked/Smart Object targets are rejected. Convert the document before using component access.

State exposes `documentMode`; capabilities expose `documentModes`, strict parameter/result/state schemas and limits. Invalid requests return400, missing layers404, stale/busy/revoked requests409, unsupported targets422 and resource-budget rejection413. Preview/Cancellation and API mutations use the existing shared transaction guards. Native46 download requires `X-Photato-Archive-Version: 46`; native46 import/reopen is tested. PSD/PSB downloads, native file saves and shared input parsers now retain Gray8/16/32, CMYK/Lab8/16 and RGB8/16/32 raster/group/mask component samples and profiles. Native RGB exports use its authoritative plane values; RGB imports retain the existing RGB working-profile representation. Unsupported non-RGB type/fill/adjustment/Smart Object records reject explicitly. `photoshopContainers.colorModes` advertises depths; native-mode geometry is bounded to8,388,608 pixels with the existing API budgets applied as well. TIFF import/output now retains Gray8/16/32, CMYK/Lab8/16 and nativeRGB output through existing save/download/job paths. `layeredTIFF.colorModes` advertises depths. Native Save defaults to layers; copy/download/Photato jobs use `tiffLayers=true` to preserve exact layer components. The Adobe TiffOutput contract remains flattened and does not accept that extension. Both job routes are tested with mode TIFF input/output. Flattened Lab16 chroma is quantized to the public TIFF signed1/256 scale (up to one native code step); embedded layer planes remain exact. Integer native samples, Float32 Gray HDR, ICC, alpha, orientation and lossless strip storage are supported. Native-mode tiled/JPEG TIFF, spot inks/extra channels and non-RGB rich layer records remain unsupported. PNG is rendered RGB. The merged mode preview is derived from the current RGB compositor, so exact native separation/blend behavior is still open. Adobe create-composite and Photato action jobs now accept the blank-document subset described below; complete Adobe channel descriptors and color/default equivalence remain open. Existing RGB blend/filter algorithms use the RGB cache; these APIs do not establish Photoshop numerical or full mode parity.

**Historical checkpoint219:** 112 typed Photato commands; native archives through45 and Actions through18. Five tone/color workflows add tone.apply and tone.statistics; see the step219 section below. Historical command totals describe their own milestones. The Adobe-compatible interface remains separately scoped and partial.

**Select People (step197;96 typed commands):** `selection.findPeople` runs the person-specific local Vision model and caches separate instances. Optional `refresh`, `includeMasks` and `includeThumbnails` are booleans; masks are full-canvas row-major UInt8 `coverageBase64`, thumbnails are PNG `pngBase64` at most96px per side. Responses expose `peopleSelection` and, when requested, `peopleMasks`/`peopleThumbnails`. A ready empty list means no person was detected. `selection.hoverPerson` accepts the current `cacheID` and an optional `instanceID` (omit to clear); `selection.selectPeople` requires that cache and1–64 unique `instanceIDs`, with optional `mode`/`hardEdge`. It selects the union through the same native history/Actions path as the picker. IDs expire on source/layer/sample/tool/refresh/cancel/close changes; stale/revoked requests reject. Detection/hover do not dirty the document. Step198 adds optional `features` to find/select and `feature` to hover. Values: `wholePerson`, `hair`, `bodySkin`, `faceSkin`, `clothes`, `accessories`; omitted values default to whole person. Find applies classes to optional exported masks; select intersects class confidence with each chosen person mask. Arrays must contain1–6 unique names (400 otherwise). Missing/failing optional native Core ML model preserves whole-person detection; unavailable classes return422. State exposes available `features`, `modelAvailable`, `featureError`, `hoveredFeature`, `selectedFeatures` and `selectedIDs`. Whole Person in a feature list selects the entire person. Eyebrows, eyes, lips, teeth, nose and beard labels remain unavailable. See [feature evidence](PEOPLE_FEATURE_REFERENCES.json). Bounds match Object Finder and shared-document limits; optional raw masks have a16MiB aggregate budget before base64. The corresponding desktop button lives in Object Selection options. No Adobe route is invented. See [evidence](PEOPLE_SELECTION_REFERENCES.json).


### Blank documents in both job interfaces

`POST /v2/create-composite` accepts `image` as published `ImageParameters` instead of an image source. `POST /v1/action-jobs` accepts the same creation parameters as a Photato extension and still requires its existing `options.actions` array. Adobe `POST /v2/execute-actions` continues to require `image.source.url`. Native File → New uses the same factory and exposes mode, depth, resolution, background and optional ICC selection.

```json
{
  "image": {
    "width": 1200,
    "height": 800,
    "name": "Print layout",
    "mode": "cmyk",
    "depth": 16,
    "resolution": {"unit": "density_unit", "value": 300},
    "fill": "transparent"
  },
  "outputs": [
    {"mediaType": "image/vnd.adobe.photoshop", "destination": {"validityPeriod": 3600}}
  ]
}
```

The asynchronous202/status/output flow and session resource-job permission are unchanged. Blank jobs fetch no image. A custom ICC source is fetched only when requested; revocation prevents late output publication. Jobs do not alter or automatically open desktop documents. Capability discovery includes `actionJobs.blankDocumentCreation.imageParametersSchema` and runtime limits.

Supported modes/depths are RGB and Grayscale8/16/32, CMYK and Lab8/16. Width/height are required integers1–32000, with a local4,194,304-pixel and128MiB document limit. `unit` supports `pixels_unit`; `pixelScaleFactor` supports1. Resolution uses `density_unit` and integer1–100000, default72pixels/inch. Defaults are RGB8, white and `Untitled-1`. `fill` accepts `white`, `transparent` or `background_color`; the last means white in isolated jobs. An empty document name is allowed; the maximum is255Unicode code points.

ICC may be omitted for the native platform default, or use `{"type":"standard","name":"sRGB IEC61966-2.1"}` (also `Adobe RGB (1998)`, `Apple RGB`, `Gray Gamma 2.2` and `Dot Gain 20%`). The same named profiles are available on supported outputs. Dot Gain 20% uses the same calibrated working profile as the desktop at 8 and 16 bits. Named profiles must match the document mode and are linearized for32-bit storage. Custom profiles use `{"type":"custom","name":"My profile","source":{"url":"https://…/profile.icc"}}`, are bounded to4MiB and retained exactly after validation. If supplied, `imageMode` must match the document and the published profile variant. Custom32-bit ICC must already be linear; no silent profile replacement occurs. Platform CMYK/Lab profiles and rendering are not qualified as Photoshop working-profile equivalents.

PSD/PSB input admission now includes Gray8/16/32 and CMYK/Lab8/16. Applicable layer operations share the native engine. RGB channel descriptors reject non-RGB documents; matching Gray/CMYK/Lab descriptors are supported as described below. RGB PSD reopening retains the established Surface/embedded-profile representation; non-RGB files retain native planes. Restricted modes, nonpixel units, nonsquare scaling, other named profiles, the guide-only solidColor fill object, editable non-RGB rich layers, complete channel action variants and exact Adobe output remain open. The solidColor object appears in the prose guide but not the pinned string-only fill schema, so this adapter does not claim to support it.

### Color-mode actionJSON in both job interfaces

Both `POST /v1/action-jobs` and `POST /v2/execute-actions` interpret these descriptors through the same native engine used by the Channels panel and mode conversion workspace. Existing session authorization, URL input, isolated jobs, output encoding, status and error handling apply. Capability discovery exposes `actionJobs.colorModeActions`, including canonical conversion parameter and channel-name schemas. This actionJSON interface is separate from Photato's native recorded Actions format; native conversion/clipboard recording uses Actions19; other mode/channel operations still have separate recording gaps.

Select a component using an enumerated channel reference, then issue neutral Normal Fill, Invert or a supported component filter:

```json
[
  {"_obj":"select","_target":[{"_ref":"channel","_enum":"channel","_value":"black"}]},
  {"_obj":"fill","using":{"_enum":"fillContents","_value":"white"},"mode":{"_enum":"blendMode","_value":"normal"},"opacity":{"_unit":"percentUnit","_value":50}},
  {"_obj":"invert"},
  {"_obj":"average"}
]
```

Channel names are `red/green/blue` (RGB), `gray` (Grayscale), `cyan/magenta/yellow/black` (CMYK), and `lightness/a/b` (Lab). Composite selectors `RGB`, `CMYK` and `lab` clear the component target in their matching mode. Gray also accepts the installed `$Gry ` char-ID alias. Every target must exist in the current mode. RGB/Gray8/16/32 and CMYK/Lab8/16 are supported. Targets persist across separate inline action resources, clear on layer selection or mode conversion, and never authorize access to another document. Fill/Invert/filter require one active pixel layer; other targeted planes and alpha remain byte-preserved. CMYK uses channel-view gray, so black means full ink. Selection coverage and layer placement are respected. The qualified legacy RGB8 Fill path is retained; native-profile and higher-depth documents use their authoritative numerical components.

The eight component filters are Gaussian Blur, Box Blur, Motion Blur, Average, Unsharp Mask, High Pass, Add Noise and Mosaic, using their existing actionJSON descriptors. Composite Invert, other component filters/tools, arbitrary fill colors/blends, alpha/spot channels and selection modifiers remain unsupported in this adapter.

Mode conversion accepts the documented named form or installed public scripting class IDs:

```json
[
  {"_obj":"convertMode","to":{"_enum":"colorSpaceMode","_value":"grayscale"},"depth":16,"merge":false}
]
```

Modes are `rgb`, `grayscale`, `cmyk`, `lab`; `to` may instead be `{"_class":"$RGBM"}`, `$Grys`, `$CMYM` or `$LbCM`. Event `$CnvM` and keys `$T   ` (three trailing spaces), `$Dpth`, `$Mrge` are supported aliases. Supply at least mode or depth; duplicates and unknown parameters reject. Depth must be8/16/32 and valid for the mode. Depth-only conversion retains working-profile primaries and linearizes for32-bit storage. Reducing32-bit precision rejects until the image has been toned through an appropriate workflow; no implicit clipping is performed.

`merge:false` retains supported raster/group layers and their selection. Rich content requires explicit `merge:true`, which converts the visible composite and discards hidden layers, matching the native conversion option. Artboard/frame merge conversion remains unsupported. Later command failures discard the isolated result without publishing hosted outputs. Mode/channel descriptors use public interface evidence; the component names include a plugin author's primary observation on Adobe's developer forum, not a current Photoshop2026 recording. Pixel/default/ICC equivalence, full descriptor variants and complete hosted service conformance remain unqualified.

## Object Finder (step196)

The catalogue now contains93 typed commands. Object Finder uses one local Vision inference and cached per-instance masks. It keeps temporary detection/highlight state separate from document/history. Source edits, layer/tool switches, sample mode, refresh, cancellation and reload/close invalidate the cache; selection-only changes reuse it. The current state includes `objectFinder.available`, `enabled`, `busy`, `ready`, `cacheID`, `hoveredID`, `error`, `hardEdge`, `overlayColor`, and each detected object’s `instanceID` and bounds. Capability discovery includes strict parameter/result/state schemas.

| Command | Parameters and result |
| --- | --- |
| `selection.findObjects` | Optional `refresh:boolean` (false) and `includeMasks:boolean` (false). Detects the active source using current Sample All Layers configuration. Returns standard document state with cache/object IDs; optional `objectMasks` contains `instanceID`, `width`, `height`, and row-major UInt8 `coverageBase64`. Explicit API detection also works while the desktop Finder toggle is off. |
| `selection.hoverObject` | Required `cacheID`; optional `instanceID` highlights that instance, omission clears it. This uses the native temporary overlay. Canvas display additionally requires the enabled Object Selection tool. No document/history change. |
| `selection.selectFoundObject` | Required `cacheID` and integer `instanceID`; optional `mode` (replace/add/subtract/intersect) and `hardEdge:boolean`, defaulting to current tool settings. Uses the cached mask and one native Undo. |

`selection.configure` adds `objectFinderEnabled:boolean`, `hardEdge:boolean`, and `finderOverlayColor:{r,g,b,a}`. Existing `sampleAllLayers` selects active-layer versus composite sampling. `selection.object` adds optional `hardEdge` while preserving manual rectangle/lasso and the earlier direct point detector. Hard Edge uses a native128/255 threshold, with Adobe exactness still unqualified.

Normal revision/authentication/desktop-busy guards apply. Invalid types/fractional IDs return400, absent instances404, expired cache/stale/cancelled/revoked requests409 and unavailable/no-object results422. Source pixels remain unchanged. Native limits are8,388,608 pixels,6000 per side,64 instances and16,777,216 aggregate raw mask bytes with the conservative256MiB padded-tile bound; shared API limits additionally require4,194,304 pixels/64 layers/128MiB document data. `includeMasks` can produce about22.4MB of base64 plus JSON; omit it when IDs/bounds are sufficient. Native32 is unchanged; Actions4 records frozen selection coverage rather than re-running detection.

There is no dedicated desktop Object Finder endpoint in the pinned Adobe v2 contract; auto-crop bounding boxes are a different operation. This does not claim Adobe actionJSON/model equivalence. See [Object Finder evidence](OBJECT_FINDER_REFERENCES.json).


## Mask All Objects (step195)

The current catalogue contains90 typed commands. `layer.maskAllObjects` takes only `layerID` (a raster-layer UUID) through the usual authenticated shared-document command route with its current revision. It returns the standard updated document state plus `createdGroupIDs`, ordered bottom to top. `maskAllObjects` state reports desktop availability and geometry-busy status; capabilities expose parameter/result/state schemas and resource limits.

The native Vision adapter runs one local instance inference and creates a separate empty Pass Through masked group for each detected foreground object. Groups are placed above the source clipping family, inside its parent. The top group is selected. Add an adjustment inside a group to affect that object; the source layer, existing masks, pixels, clipping hierarchy and selection are retained. A locked source is allowed because it is unchanged; its parent must be unlocked. The requested layer is sampled in canvas coordinates with its mask/transform, without layer effects, through an SDR/sRGB proxy. The existing selection does not restrict analysis.

```json
{"command":"layer.maskAllObjects","revision":"<current revision>","parameters":{"layerID":"<pixel layer UUID>"}}
```

One successful request creates one Undo step. Invalid parameters return400, missing layer404, stale/busy/cancelled/revoked requests409, unsupported target/model/no-object cases422, and API post-edit document-budget failure413. All failures leave source/history unchanged. Native bounds are8,388,608 canvas pixels,6000 per side,64 instances,16,777,216 aggregate mask pixels and256MiB worst-case padded tile storage; shared API limits additionally require4,194,304 canvas pixels,64 layers and128MiB document data. Excess instances/work fail atomically rather than truncating results.

There is no dedicated Mask All Objects route in the pinned Adobe v2 contract. Auto-crop object bounding boxes are a different result; this does not add an Adobe mask-group endpoint. Mask All Objects actionJSON and recorded Actions remain explicitly unsupported. Native32 saves all editable mask groups. Apple model quality, semantic naming/order and full Photoshop parity remain unqualified. See [evidence and limitations](MASK_ALL_OBJECTS_REFERENCES.json).

## Actions and Batch (step182)

The API now advertises66 typed commands. `actions.manage` takes `operation` and the operation-specific fields below. Each request uses the usual shared-document command route, Bearer token, current revision and desktop-busy checks. Management responses contain `state` and the new `revision`; exports also contain `format`, `version` and base64 `data`. Full document state exposes `actions` and `batch`.

| Operation | Fields |
| --- | --- |
| list | none |
| record | name, optional set (default My Actions) |
| stop / cancel | none; stop saves the recorded action, cancel discards the recording |
| rename | actionID, name, set |
| delete | actionID |
| import | data: base64 native versions1–19 library JSON, at most60000 characters |
| export | optional actionID; omit to export the library |
| step.enable | actionID, stepID, enabled:boolean |
| step.delete | actionID, stepID |
| step.move | actionID, stepID, index:zero-based destination |

Library writes affect the same local library as the Actions panel. Imports create independent copies and preserve existing actions. Existing unreadable libraries cannot be overwritten through management. Native .photatoactions files support128 actions/512 entries each/16MiB; API requests retain their64KiB bound. Native files larger than the API import limit can be loaded through the panel. Recording tracks successful document commits, retained Undo/Redo transaction groups and layer selections. No-op document-only changes and failed/cancelled edits are omitted; successful Copy/Cut/Paste are retained semantically even when pixels do not change. Unsupported edits leave visible blocking entries. Stop before playing or changing the library. Library mutations and start/stop/cancel invalidate API revisions.

`actions.play` takes `actionID`. Active-layer references follow the target document's active layer; named references resolve name plus occurrence, independent of UUIDs. Pixel coordinates/dimensions are absolute; Move records a relative displacement. Playback is atomic, stops with an indexed error, and creates one undo step. Per-step API resource limits apply. Enabled unsupported steps fail explicitly; disabled steps are skipped. Native playback cancellation uses the existing geometry task.

`actions.batch` takes `actionID`, `sources:[{id,revision}]`, `format`, optional `options` (the shared encoding schema), optional `suffix` (default `-processed`) and optional `stopOnError` (default false). Include the command target once among1–8 unique shared sources. Enable **Allow local document saving** and choose the API save folder in the native API window first. No input/output paths are accepted. Batch reads independent snapshots, validates each action step, and writes numbered new copies such as `0001-Example-processed.png`. Existing output names fail; originals, open-document state and history remain unchanged. Outputs use the regular export codecs (PNG/JPEG flatten, Photato preserves native structure; PSD/PSB reject unsupported representation). The API response contains `operationID`, `completed`, `cancelled` and `results:[{source,output,error,cancelled}]`; output is a filename, never a private absolute path.

While the request is running, GET document state exposes `batch.active`, `operationID` and partial results. `actions.batch.cancel` takes that operationID from a participating source. Cancellation, stopped-on-error and revoked permissions preserve already published copies and mark remaining inputs unprocessed. Save permission/folder generation, sharing and source revision are checked before every file publication. Batch output is capped at128MiB per file; exclusive hard-link publication requires a supporting filesystem. No overwrite, Bridge, droplet, recursive scan or Open/Save override mode is implemented.

The existing Adobe `/v2/execute-actions` job adapter remains a separate, bounded descriptor interpreter with resource-based inputs/outputs. These desktop library/batch operations are Photato-specific; this increment does not invent an Adobe endpoint or add `.atn`/JavaScript support. See [evidence and remaining gaps](ACTIONS_BATCH_REFERENCES.json).

## Perspective Warp (step181)

Use `filter.apply` with `layerID` and `filter:{kind:"perspectiveWarp",perspective:{...}}`. Settings include up to16 `planes`, optional `locks`, `interpolation` (Nearest Neighbor/Bilinear/Bicubic; default Bicubic), and optional one-shot `straighten` (horizontal/vertical/auto). Each plane has four perimeter-ordered `source` points `{x,y}` in document pixels and optional corresponding `destination` points (default source). Points must be finite, bounded to±1,000,000 and form convex nondegenerate quads. Source corners within0.5px link and are canonicalized; destination corners in each linked group share one position. Projective horizons crossing a single-plane input reject.

Each lock is `{plane:0,edge:0,axis:"horizontal"}` or vertical, with zero-based plane/edge indices. Edge0 connects corners0–1, edge1 corners1–2, etc. Locks persist, and shared corners carry the constraint. `straighten` modifies canonical destination points once and is not stored as a repeated operation. Whole-layer transforms carry source/destination coordinates. Axis locks rotate between horizontal/vertical for axis-preserving transforms; arbitrary rotations/shears release them after preserving the effective warped geometry.

Example parameters: `{"layerID":"<uuid>","filter":{"kind":"perspectiveWarp","perspective":{"planes":[{"source":[{"x":10,"y":10},{"x":110,"y":10},{"x":110,"y":90},{"x":10,"y":90}],"destination":[{"x":20,"y":10},{"x":100,"y":15},{"x":110,"y":90},{"x":10,"y":90}]}]}}}`.

Ordinary layers bake one undoable edit. Smart Objects retain the program in `layers[].smartFilters`; update it with `smartFilter.set`, preserving filter IDs. Visibility/reordering/blend/opacity/mask controls remain shared. Empty programs are a no-op; identity planes may be retained for future Smart Object editing. Editable programs require `X-Photato-Archive-Version: 26` on downloads. State includes `perspectiveWarp.available/workspaceOpen/previewBusy`; filter capabilities publish schema/limits. Invalid settings return400, unsupported contexts422, stale revisions or busy desktop409. Alpha/Quick Mask targets reject without edits.

No dedicated Perspective Warp route exists in the pinned Firefly v2 contract. Unverified actionJSON and editable PSD/PSB descriptor transport reject explicitly. Use native26 or explicitly rasterize. No Adobe pixel equivalence is claimed; see [Perspective references](PERSPECTIVE_REFERENCES.json).

## Puppet Warp (step180)

Use `filter.apply` with `layerID` and `filter: {kind:"puppetWarp", puppet:{...}}`. `puppet` accepts `mode` (`rigid`, `normal`, `distort`), `density` (`fewer`, `normal`, `more`), `expansion` (−200…200 pixels), `interpolation` (`Nearest Neighbor`, `Bilinear`, `Bicubic`), and up to64 pins. Defaults are Normal mode/density,2px expansion and Bicubic. Each pin has `source:{x,y}`, optional `destination:{x,y}` (defaults to source), optional `rotation` in degrees (null/omitted means Auto), and integer `depth` (−1000…1000; higher draws later). Coordinates are document pixels, with finite magnitudes up to1,000,000. Duplicate source pins reject.

Example parameters: `{"layerID":"<uuid>","filter":{"kind":"puppetWarp","puppet":{"pins":[{"source":{"x":20,"y":30}},{"source":{"x":100,"y":60},"destination":{"x":110,"y":50},"rotation":12}]}}}`. Ordinary layers bake one undoable transaction. Smart Objects retain editable programs in `layers[].smartFilters`; modify existing entries with `smartFilter.set`, preserving their IDs. Existing visibility, blend/opacity, reordering and filter-mask operations apply. Layer moves/transforms carry retained pin coordinates. Empty programs are a no-op; stationary pins on Smart Objects can be retained for later editing.

State includes `puppetWarp.available/workspaceOpen/previewBusy`; filter capabilities expose the schema and limits. Native workspace drafts block API edits. Invalid parameters return400, unsupported contexts422, and stale revisions/busy desktop409. Unlocked RGB pixel/Smart Object targets without selections or vector masks are supported; convert other types to a Smart Object first. Source pixels and embedded Smart Object data remain retained. Downloads containing editable Puppet programs require `X-Photato-Archive-Version: 25`.

No dedicated Puppet route exists in the pinned Firefly contract. Unverified actionJSON descriptors and editable PSD/PSB transport reject explicitly; native25 or explicit rasterization remains available. This is native Rust-derived functionality, not a claim of Adobe pixel equivalence. See [Puppet references](PUPPET_REFERENCES.json).

## Warp (step179)

`layer.warp` takes `layerID` and `settings`. Settings include `style` (`none`, `custom`, or one of the fifteen preset identifiers in `capabilities.warp`), `bend`, `horizontalDistortion`, `verticalDistortion` (−100…100), `vertical` and `interpolation` (`Nearest Neighbor`, `Bilinear`, `Bicubic`). Defaults are None, zero amounts, horizontal orientation and Bicubic. `custom` requires `mesh: {us, vs, points}`. Knots ascend from0 to1; points are row-major `{x,y}` in unwarped source pixels, with `3*(us.count−1)+1` columns and analogous rows. Other styles reject a mesh.

Example parameters: `{"layerID":"<uuid>","settings":{"style":"arch","bend":50}}`. The operation replaces the instance warp on a Smart Object and retains source pixels; ordinary pixel layers bake it once. Both paths use the native prepared edit and Undo/Redo. `style:none` removes a retained warp. `layers[].warp` returns the retained definition. Preview state/availability appears at `warp`; native workspace drafts block API edits. Existing revision, busy, source-lock, cancellation, sharing and document-budget guards apply. Invalid settings return400; unsupported contexts return422.

Warp supports unlocked RGB pixel layers and Smart Objects without selections or vector masks. Native linked pixel masks follow Warp. Unlinked masks and PSD masks already placed by Warp keep their stored document-space geometry during a mesh edit. Native downloads of editable warps require `X-Photato-Archive-Version: 24`; older readers are rejected. PSD and PSB retain supported presets and split meshes on Smart Objects. Relink missing originals before editing their saved Warp. No standalone Warp route is defined in the pinned Firefly v2 contract, and an authenticated corresponding actionJSON descriptor is not implemented. The UXP desktop geometry interface does not establish a Firefly endpoint. See [Warp references](WARP_REFERENCES.json) for limits and remaining parity work.

## Merge to HDR Pro — step177

There are now58 typed commands. Enable document uploads/downloads and explicitly share2–7 source documents. Submit to `POST /v1/documents/{targetID}/commands`, including that target in the source list:

```json
{"command":"document.hdrMerge","revision":"TARGET_REVISION","parameters":{"sources":[{"id":"SHARED_ID_1","revision":"REVISION_1"},{"id":"SHARED_ID_2","revision":"REVISION_2"},{"id":"SHARED_ID_3","revision":"REVISION_3"}],"name":"HDR Scene","settings":{"exposureSource":"manual","exposureEV":[-2,0,2],"align":true,"removeGhosts":true,"ghostBase":1,"depth":"32 bit"}}}
```

`name` and `settings` are optional. Exposure source is `metadata` (default, complete EXIF exposure time/aperture/ISO required), `manual` (one EV per source,−20…20), or `estimate` (explicit native image-based estimation). `align` defaults true; `removeGhosts` false; `ghostBase` is an optional zero-based source index, otherwise automatically chosen. `depth` is `32 bit` (default), `16 bit`, or `8 bit`. Tone-mapped output supports `method`: `localAdaptation` (default), `exposureGamma`, `highlightCompression`, `equalizeHistogram`.

Tone fields: radius1…500(default7), strength0.1…4(default0.52), gamma0.1…4(default1), exposure−5…5(default0), detail−100…300(default30), shadows/highlights/vibrance−100…100(default0), saturation−100…100(default20). Unknown fields/types, invalid source counts and unsupported settings reject400; busy/stale requests409. Sources must have equal dimensions and be opaque camera/display-range exposures. Missing metadata requires manual values or explicit estimation. Extended-range HDR inputs reject; do not use merging as an existing-HDR tone command.

HTTP201 returns a new shared unsaved document and `hdrMergeResult`: relative `exposureEV`, `exposureSource`, integer `offsets`, selected `ghostBase`, `ghostFraction`, estimated `stops`, `responseCurve`(3×256) and `sourceCount`. Input documents/history stay unchanged. New-document saving/recovery and subsequent Undo use ordinary native paths.32-bit output retains linear radiance;16/8-bit output is tone mapped. All sources convert into sRGB; converted out-of-gamut camera colors clamp. Native limits16MP/source and32MP combined; API adds4MP/64layers/128MiB and eight total shared documents.

Participating document state exposes `hdrMerge.operationID`. Cancel with `document.hdrMerge.cancel`, current participating revision and `parameters:{"operationID":"UUID"}`. The acknowledgement requests cancellation; original work ends409 with no document publication. Revocation/API shutdown, source changes and opening/closing/recovery conflicts also prevent publication. Refresh revisions after cancellation. No transfer grant403; missing source404; busy/stale/lifecycle409; resource limit413; unsupported merge422; no share slot429. No local paths are accepted.

Global `hdrMergeState` reports native open/loading/rendering/ready, sourceCount, API creation state and previewExposure. The native32-bit preview exposure only changes the displayed image; it does not alter merged output. The pinned published Adobe v2 contract has no dedicated HDR route, and no authenticated HDR action descriptor is implemented. This orchestration is Photato-specific; existing Adobe-compatible interfaces remain available. [Evidence and limits](HDR_MERGE_REFERENCES.json).

## Photomerge — step176

There are now56 typed commands. Enable native document uploads/downloads, explicitly share2–7 source documents, and submit to `POST /v1/documents/{targetID}/commands`. Include the target among the ordered source IDs. Each source requires its current revision:

```json
{"command":"document.photomerge","revision":"TARGET_REVISION","parameters":{"sources":[{"id":"SHARED_ID_1","revision":"REVISION_1"},{"id":"SHARED_ID_2","revision":"REVISION_2"}],"name":"Panorama","settings":{"projection":"auto","blendImages":true,"fillTransparentAreas":false}}}
```

`name` and `settings` are optional. Projection choices match `photo.autoAlign`; defaults are Auto, blend=true and fill=false. Optional focalLengthPixels is10…1,000,000. Sources are flattened and converted into the first source's depth/working profile before alignment. The output canvas encloses all transformed sources; no silent crop is used to satisfy resource limits. Blending retains masked sources below a merged result. Fill also works without blending, adding only synthesized holes in a separate layer.

Success is HTTP201 with a new shared unsaved document state and `photomergeResult` (projection, matchedPoints, rmsPixels, sourceCount). Source documents and their history remain unchanged. The new document uses ordinary save/recovery/history for subsequent edits. Creation is cancellable and does not append an edit to an arbitrary source's history. Revalidate source revisions after any cancelled operation before retrying. Limits:16MP/source,32MP combined alignment;16MP expanded canvas;4MP blended/fill output and16MP combined blend grid; API4MP canvas/64layers/128MiB and8 total shared documents.

While running, participating document states expose `photomerge.operationID`; global capabilities expose native preview/loading and API creation state. Cancel from any participating source using its current revision:

```json
{"command":"document.photomerge.cancel","revision":"CURRENT_REVISION","parameters":{"operationID":"OPERATION_UUID"}}
```

Cancellation returns an acknowledgement; the original operation ends409 without publishing a document. Revoking document-transfer permission or stopping the API cancels the worker. Unknown fields/types, duplicate/missing inputs and invalid settings reject400; no permission403; unknown shared source404; stale/busy/revoked/lifecycle conflict409; output API limit413; unsupported geometry/matching422; no free share slot429. Inputs must already be explicitly shared; local filesystem paths are never accepted from the API. [Schemas, evidence and limits](PHOTOMERGE_REFERENCES.json).

The pinned [published Photoshop v2 contract](https://developer.adobe.com/firefly-services/docs/photoshop/api/photoshop-v2/) contains no dedicated Photomerge operation. This orchestration is Photato-specific. The existing Adobe-compatible create-composite and execute-actions alignment/blend subsets remain available and are regression-tested; no `/v2/photomerge` route is invented. Exact proprietary behavior and complete endpoint conformance remain open.

## Auto-Align Layers — step175

There are now 54 typed commands. Submit `photo.autoAlign` with a current revision and two to16 unique layer UUIDs to `POST /v1/documents/{id}/commands`:

```json
{"command":"photo.autoAlign","revision":"CURRENT_REVISION","parameters":{"layerIDs":["LAYER_UUID_1","LAYER_UUID_2"],"settings":{"projection":"auto"}}}
```

`settings` is optional. `projection` is `auto` (default), `perspective`, `cylindrical`, `spherical`, `collage` or `reposition`. Optional `referenceLayerID` must be selected; optional `focalLengthPixels` is10…1,000,000. The default reference is the locked input if present, otherwise the first selected layer in document order. Unknown keys/types, invalid UUIDs/counts, duplicates or invalid settings reject400; stale/busy requests409; unsupported contexts/budgets422. Capabilities expose the complete settings schema/limits; state reports native preview availability/open/busy status. Results return the ordinary updated document state/revision.

Visible ordinary raster inputs must share a parent. Only a planar reference may be locked; unsupported Smart Objects/effects/vector masks/clipping reject explicitly. Matching uses a900px registration scale; full-resolution pixels and effective raster masks warp together. Limits are16MP per layer and32MP combined for source/output. Canvas and selection remain unchanged; off-canvas results are retained. Disconnected matches abort without partial edits. Native and API transactions share cancellation, source validation, Undo/Redo and supported native/PSD persistence. Use `photo.autoBlend` afterward for seams or focus stacking.

Both action-job interfaces accept the installed Photoshop content-alignment descriptor within their existing actionJSON envelope:

```json
[{"_obj":"selectAllLayers","_target":[{"_ref":"layer","_enum":"ordinal","_value":"targetEnum"}]},{"_obj":"$Algn","_target":[{"_ref":"$Lyr ","_enum":"$Ordn","_value":"$Trgt"}],"$Usng":{"_enum":"$ADSt","_value":"ADSContent"},"$Aply":{"_enum":"projection","_value":"$Auto"}}]
```

Supported projection enum values are `$Auto`, `$Prsp`, `cylindrical`, `spherical`, `sceneCollage` and `translation`. This does not add an Adobe route or claim other long-string aliases. The native implementation is shared by `POST /v1/action-jobs` and published `POST /v2/execute-actions`. Lens correction/vignette, exact Adobe pixels, difficult-image performance and live/platform qualification remain open. [Evidence and limits](PHOTO_ALIGN_REFERENCES.json).

## Auto-Blend Layers — step174

There are now 53 typed commands. Submit `photo.autoBlend` with current `revision`, two to16 unique `layerIDs` and optional `settings` to `POST /v1/documents/{id}/commands`:

```json
{"command":"photo.autoBlend","revision":"CURRENT_REVISION","parameters":{"layerIDs":["LAYER_UUID_1","LAYER_UUID_2"],"settings":{"method":"stack","seamlessTones":true,"fillTransparentAreas":false}}}
```

Method is `panorama` (minimum-cost seams) or `stack` (focus scoring). Defaults:panorama, seamlessTones=true, fillTransparentAreas=true. Unknown keys/types, duplicate IDs and invalid counts reject400; stale/busy requests409; unsupported contexts/budgets422. `capabilities.photoBlend` exposes settings/ranges, output construction and limitations. `state.photoBlend` reports native UI availability and preview state. The RAW `raw.develop` command schema has also been repaired to advertise the correct sensor settings.

Inputs should already be aligned, visible unlocked pixel layers sharing a parent, with Normal blend and full opacity. Smart Objects/effects/vector masks require rasterization. The clipped source bounding rectangle is limited to4MP; its pixel count times the number of inputs is limited to16MP. Existing selection is retained. New8-bit masks incorporate existing effective layer-mask coverage. Source pixel data stays unchanged. Seamless Tones and Colors applies multiband blending; optional transparent-area fill uses native content-aware synthesis. Either option produces a merged layer and hides its masked sources to avoid double alpha. With both options false, sources remain visible and selected with new masks. Existing native/PSD mask/layer persistence and one-step Undo/Redo apply; no new archive version is required.

The installed Photoshop2026 panorama descriptor is supported through both `POST /v1/action-jobs` and published `POST /v2/execute-actions`, in the existing options.actions/source.content actionJSON envelope:

```json
[{"_obj":"selectAllLayers","_target":[{"_ref":"layer","_enum":"ordinal","_value":"targetEnum"}]},{"_obj":"mergeAlignedLayers","$Aply":{"_enum":"autoBlendType","_value":"panorama"},"$ClrC":true,"autoTransparencyFill":false}]
```

The `$Aply` enum and both booleans are explicit. This bounded vocabulary comes from installed StackSupport.jsx; Stack Images descriptor variants/long-string aliases remain unsupported until verified. Native `photo.autoBlend` supports both blend methods. No new Adobe route is invented. Both job interfaces share native processing and existing async status/output conventions. Auto-Align, Photomerge, HDR/statistics, exact Adobe algorithms and live/platform qualification remain open. [Evidence and limits](PHOTO_BLEND_REFERENCES.json).

## RAW source development — step173

There are now 52 typed commands. `raw.inspect` and `raw.develop` require the current document `revision` and a RAW Smart Object `layerID`. Both use the same original-source decoder and document transaction as Edit Contents.

```json
{"command":"raw.develop","revision":"CURRENT_REVISION","parameters":{"layerID":"LAYER_UUID","settings":{"exposure":0.5,"temperature":5200,"adjustments":{"vibrance":20}},"allInstances":true}}
```

Submit to `POST /v1/documents/{id}/commands`. Omitted top-level settings retain the existing values. A supplied `adjustments` object replaces the RGB group, with omitted RGB fields returning to neutral defaults. Nullable temperature/tint/decoderVersion/lensCorrection/highlightRecovery reset to decoder defaults; allInstances defaults true. Setting it false creates an independent source identity for the target. `raw.inspect` is read-only and returns native dimensions, camera/decoder metadata, supported decoder versions and selected-decoder lens/highlight availability, saved settings and current revision. It exposes no source GPS/private metadata.

`capabilities.rawDevelopment` supplies the strict schema/ranges and limits. Sensor controls include exposure(-5…5), temperature(2000…50000), tint(-150…150), boost(0…1), shadowBoost(0…2), extendedRange(0…2), decoder version and supported lens/highlight booleans. The RGB `adjustments` group uses the Camera Raw schema below. Invalid settings/booleans return400; stale/busy requests409; unsupported sources/decoder/camera controls/locked targets422. Highlight recovery requires macOS26+ and decoder support. No network model or cloud fallback is used for source decoding.

Upload genuine RAW using `POST /v1/documents/import`, media type `image/x-camera-raw` or `image/x-adobe-dng`; optional `X-Photato-Open-Format: raw`. The existing API4MP and 64MiB limits apply. Desktop sensor decoding is bounded to36MP/64MiB. Import defaults to RGB16; redevelopment follows current document depth/profile. State includes `layers[].smartObject.rawDevelopment`; the existing `smart-objects/{layerID}/source` download returns exact original bytes. A source revision now includes its development settings. Native documents containing RAW sources require `X-Photato-Archive-Version: 22`; earlier requested versions reject. Native22 readers also accept1…21. Save native Photato to retain editability; editable PSD RAW descriptors explicitly reject.

The Adobe-compatible `POST /v2/edit` accepts supported RAW/DNG resources in the pinned `EditImageInput` contract, decodes sensors through the same native engine and applies supported LightroomEdits light/color/effects/detail fields. Existing async status/output conventions and PNG/JPEG output remain. DNG output, XMP, Adobe whiteBalance presets, proprietary pixel equality and all-camera support remain open. [Evidence and limitations](RAW_DEVELOPMENT_REFERENCES.json).

## Camera Raw Geometry

Pass `geometry` inside the `settings` object for `raw.develop`. It accepts `vertical`, `horizontal`, `rotation`, `aspect`, `scale`, `offsetX`, `offsetY`, and `constrainCrop`. Missing keys keep their current values. Set `geometry` to null to reset the manual corrections. Geometry also appears in `raw.inspect` and in the supported synchronization groups.

The Camera Raw Geometry panel uses the same render path, retains the original sensor data, and applies the existing crop rectangle after transforming. When Constrain Crop is enabled without an explicit crop, it selects an aspect-preserving rectangle inside the corrected image. Camera Raw XMP reads and writes the corresponding manual Perspective fields. Set `geometry.guided` to an object containing `guides`, with up to two horizontal and two vertical entries. Each guide has `axis`, `start`, and `end`. Endpoints contain `x` and `y` in normalized top-left source coordinates. Once two guides are present, development rectifies their directions. A resolved guide set can include a `projection.values` array of nine row-major normalized matrix coefficients. Set `guided` to null to clear the guides while retaining manual corrections. Guided XMP import retains the Adobe-saved lines and valid transform. XMP and editable DNG downloads write the projection context alongside Photato-authored guides. Saving older Photato guide metadata repairs missing context and retains the original sensor bytes. The native Save Settings command, source sidecars and editable DNG downloads write the computed Constrain Crop bounds when the source size is known. A Photato metadata field preserves automatic recalculation while the exported crop and Geometry settings are intact. After an external change to the crop or Geometry, the reader uses the portable crop. Existing explicit crops remain explicit. With `cameraRaw.settings.convert` in RAW export mode, include `sourceDimensions` as `{"width":360,"height":352}` using the full-resolution decoded source before Geometry. Without dimensions, a settings-only request exports the Geometry controls and any explicit crop. Set `geometry.upright` to an object with `mode` set to `auto`, `level`, `vertical` or `full`. Photato analyzes the source when a saved `projection` is omitted. Set `upright` to null to turn off automatic correction. A supplied normalized projection replays a previously saved transform. Guided and automatic transforms are mutually exclusive. The Geometry synchronization group analyzes each destination photo independently. Camera Raw XMP retains the selected automatic mode and its stored transform. The published Adobe Photoshop v2 edit schema does not expose Camera Raw geometry controls.

### Photato Help and tutorials

The read-only `help` object in `GET /v1/capabilities` lists the supported Help menu paths, the two onboarding paths, and the task articles. Each article identifies its category, title, instructions and related topic IDs. The Help window searches its bundled articles and the installed native menu and tool catalog. The API exposes the static article content. First-run completion and the user's route choice are local to the app, and the API provides no remote control of Help windows or tutorial progress.

### Camera Raw Subject and Background masks

Send an `automaticMask` request to `raw.develop` with the current document revision. The request uses the selected RAW Smart Object's original uncropped frame. The local Vision detector finds the subject. Background uses coverage outside that subject. Both options create an editable mask group with initially neutral adjustments.

```json
{"command":"raw.develop","revision":"CURRENT_REVISION","parameters":{"layerID":"RAW_LAYER_UUID","automaticMask":{"region":"subject"}}}
```

To refine a group, pass its `targetMaskID` and an optional `operation` of `add`, `subtract` or `intersect`. The operation defaults to `add`. Send `automaticMask`, `settings` or `xmp` individually. A failed or stale detection leaves the document and its history intact. A successful request writes one undoable edit.

Read the stored coverage in `raw.inspect` or the shared Smart Object state. The `automatic` component contains the region, width, height, TIFF orientation and base64-encoded zlib coverage. Samples are unsigned 8-bit alpha in top-left row order. Large RAW frames use a detection input up to 2,048 pixels per side. Use `settings.localMasks` in a later request to change local adjustments with the saved coverage.

Photato archive version 104 retains these masks. Photato XMP and embedded DNG settings retain coverage when the compressed recipe fits the XMP packet budget. Adobe's published Photoshop v2 LightroomEdits contract has no corresponding RAW local-mask operation.

### Camera Raw Objects masks

To guide selection, pass `automaticMask.region: "object"` and an `objectGuide`. Use `kind: "brush"` with one or more normalized points and a radius relative to RAW frame width. The gesture seeds edge-aware selection on the photo. Use `kind: "rectangle"` with four consecutive corners to select the local Apple Vision instances that overlap the box.

```json
{"command":"raw.develop","revision":"CURRENT_REVISION","parameters":{"layerID":"RAW_LAYER_UUID","automaticMask":{"region":"object","objectGuide":{"kind":"rectangle","points":[{"x":0.51,"y":0.2},{"x":0.94,"y":0.2},{"x":0.94,"y":0.86},{"x":0.51,"y":0.86}]}}}}
```

Guides use the RAW local mask coordinate system before crop and geometry. The native canvas maps the gesture back to that frame. Use `targetMaskID` and an optional `operation` to combine Objects with other components. The edit, sampled coverage and guide undo together. Archive version 105 retains the guide and coverage. `raw.synchronize` recalculates from the guide on each recipient, using its own orientation.

### Camera Raw Linear and Radial Gradient masking

Use `raw.develop` with `settings.localMasks` to replace the editable gradient masks on an original-backed RAW layer. Each mask carries two UUIDs, a mask and gradient name, normalized `full` and `zero` coordinates, `inverted`, `enabled`, `amount` from 0 to 2, and an `adjustments` object. The supported controls are exposure (−4 to +4 EV), contrast, highlights, shadows, whites, blacks, temperature, tint, saturation, texture, clarity, and dehaze. The latter controls range from −100 to +100. Omit `localMasks` to retain the current masks. Send an empty list or null to clear the editable gradients. The command shares one Undo step with the desktop renderer and `raw.inspect` returns the saved recipes.

Texture, Clarity, and Dehaze take the keys `texture`, `clarity`, and `dehaze` inside each mask's `adjustments`. The same keys are available in `filter.apply` and `smartFilter.set` under `cameraRaw.renderedMasks`. The desktop Masking panel and supported XMP read and write the corresponding recipe. Use `X-Photato-Archive-Version: 114` or later to download a native archive holding these fields in a RAW Smart Object or editable Smart Filter. The Adobe Photoshop v2 LightroomEdits request has no corresponding local mask setting.

Set a mask's `adjustments.sharpness` from −100 to 100 in the same endpoints. The covered positive values add sharpening using the photo's global `sharpenRadius`, `sharpenDetail`, and `sharpenMasking`. The sum of the signed mask contributions reduces global sharpening between 0 and −50. Effective values below −50 soften detail. Camera Raw XMP uses `LocalSharpness`. Editable native files containing this adjustment require `X-Photato-Archive-Version: 115`.

```json
{"command":"raw.develop","revision":"CURRENT_REVISION","parameters":{"layerID":"RAW_LAYER_UUID","settings":{"localMasks":[{"id":"2E5DBFC5-ADFE-4325-9DFE-5D1E5F615069","gradientID":"B5F2AA89-6C3A-477D-BA75-F6A71CFA05CC","name":"Window light","gradientName":"Linear Gradient 1","full":{"x":0.25,"y":0.5},"zero":{"x":0.75,"y":0.5},"inverted":false,"enabled":true,"amount":1,"adjustments":{"exposure":-1.25,"saturation":-20}}]}}}
```

Add `"radial":{"angleDegrees":0,"feather":50}` to a mask for a Radial Gradient. For this shape, `full` and `zero` are opposite corners of the ellipse's rectangle after rotation in sensor pixels. The angle range is −360° to +360° and Feather ranges from 0 to 100. With no `radial` object the two coordinates remain linear endpoints. Both shapes share an ordered stack of up to 32 masks.

Compound masks require native archive version 100 when saved as editable Smart Objects. Send
`X-Photato-Archive-Version: 100` on native file downloads. A request for an older version fails with 422,
so older clients cannot silently lose the component editing recipe. Ordinary RAW Smart Objects retain version 22.

For a compound mask, append ordered gradient components in `additionalComponents`. Each component carries `id`,
`name`, `full`, `zero`, `enabled`, `inverted`, and an `operation` of `add`, `subtract`, or `intersect`. Include `radial`
for a radial component. The primary gradient fields still describe the first component. Use `primaryEnabled`
and `primaryOperation` to set its state separately from the whole mask. The root `amount` and `adjustments`
apply to the combined coverage. Adobe Camera Raw stores intersection as subtraction of an inverted component.

For a Luminance Range component, use `"luminance":{"lowerFeather":0.1,"lowerFull":0.2,"upperFull":0.6,"upperFeather":0.8}`.
The four values are ordered source brightness limits in [0, 1]. Equal neighboring limits give a hard edge.
The interval between `lowerFull` and `upperFull` has full coverage. Optional `samplePoints` records a normalized
sensor point or the center plus four corners of a sampled area. Supply the required `full` and `zero` coordinate
fields for recipe compatibility. Luminance Range has no spatial gradient, so these two fields have no effect.
A component can define `radial` or `luminance`. Range masks retain their recipe in native archive version 101,
including when that component is disabled. Native downloads with older version requests return 422.

Mask coverage is evaluated in original sensor axes before geometry, crop and orientation output transforms. The Radial Gradient feather curve uses calibrated Camera Raw falloff, including the soft edge outside the ellipse. `raw.develop` and the native preview share this coverage. On original RAW images, the shared renderer combines global RAW `adjustments.exposure` and the masks’ weighted local exposure in EV, then applies that gain in the decoder’s linear stage. The independent sensor `exposure` value remains a decoder input. On a rendered pixel layer, Camera Raw Filter keeps its RGB exposure path. Samples with zero effective exposure retain their sensor-decoded values. The other local adjustment controls continue through the RGB adjustment pass. [Masked exposure verification](SOURCE_PUBLICATION_838.md). [Measurements](CAMERA_RAW_RADIAL_FEATHER_837.json). The native Masking pane supports drawing, moving, resizing and inverting gradients, rotating radial gradients, and undoing edits. Supported Linear Gradient, Radial Gradient and Luminance Range masks read and write Camera Raw XMP in DNG files and sidecars, including in compound recipes. Unsupported correction records remain opaque when saving back to the original XMP. Cross-editor feather and rendered pixel equality are still open. The Adobe Photoshop v2 LightroomEdits contract does not define a local gradient mask field.

Camera Raw `localMasks` also accepts a `colorRange` shape with `refine` from 0 to 1 and one to five `samples`. Each sample holds a single `points` coordinate or a center and four corners in original source axes. A component can use one of `radial`, `luminance`, `colorRange`, or `brush`. The optional `interchangeModel` retains coefficients from a supported Adobe-authored point or area sample. Native archive version 102 preserves Photato’s editable Color Range, including disabled components. Replace older archive requests with version 102 or later to retain those settings.

A component can also hold a `brush` with an ordered `strokes` array. Each stroke carries `id`, `enabled`, `radius`, `centerWeight`, `flow`, `density` and `dabs`. Radius is relative to source width. Center weight, flow and density accept 0 through 1. Density zero erases. Each dab contains a `point` in normalized sensor axes and a `samplesColor` Boolean for Auto Mask. The renderer applies strokes in array order. Mixed shape fields are rejected, and the `raw.develop` settings object accepts up to 8 MiB of JSON. Native archive version 103 preserves editable brush strokes. Supported XMP carries the sequence of paint, erase and sampled dabs. The published Photoshop v2 LightroomEdits request has no local mask setting.


`raw.develop`, `raw.inspect`, DNG settings and XMP reads use the same mask recipe. When a group contains newly authored color samples without an Adobe color model, Photato writes the complete group to its own XMP metadata. Supported Adobe-authored point and area models retain an editable Adobe XMP representation. ACR render fidelity and portable writing for new Photato samples remain open. The published Photoshop v2 LightroomEdits contract has no field for this local mask.

### Copy and paste Camera Raw settings

Submit `raw.settings.copy` to `POST /v1/documents/{id}/commands` with a RAW Smart Object `layerID` and the current revision. Without `groups`, the command uses the same default groups as Copy Settings in the native Camera Raw window. Crop & Geometry is excluded by default. To copy a subset, send an explicit list of groups such as `["Light"]` or `["Crop & Geometry"]`.

The response carries `revision` and a `recipe`. The recipe contains `settings`, `groups`, and `sourceSize` when a crop needs its original sensor dimensions. To apply it, pass the recipe's fields as parameters to `raw.synchronize`, add the destination `targetLayerIDs`, and use the destination's current revision. The copy does not change document history. Each paste commits as one Undo step. HTTP requests use a detached recipe and do not access the Mac clipboard.

In the desktop app, Command-C copies the default edit groups, Option-Command-C opens Copy Selected Settings, and Command-V pastes into the current RAW photo or filmstrip selection. These shortcuts leave text editing to the focused field. The Adobe Photoshop v2 contract has no equivalent RAW settings clipboard command.

### Synchronize Camera Raw masks

Choose the `Masking` group in the filmstrip’s Synchronize Settings or Copy Selected Settings dialog. Automatic Subject and Background components use each recipient RAW’s own on-device detection. Manual components transfer in normalized image coordinates. Each recipient keeps its own rotation, crop and unrelated adjustments when you choose only Masking. Undo reverts the whole batch.

Use the same group in the authenticated `raw.synchronize` command. `maskMode: "merge"` updates matching groups and retains the recipient’s other masks. `maskMode: "replace"` replaces the recipient’s mask list. The default API mode is Merge. When the filmstrip finds existing masks, it asks you to choose a mode or cancel.

```json
{"command":"raw.synchronize","revision":"CURRENT_REVISION","parameters":{"sourceLayerID":"DONOR_RAW_LAYER_UUID","targetLayerIDs":["RECIPIENT_RAW_LAYER_UUID"],"groups":["Masking"],"maskMode":"merge"}}
```

To apply across documents, supply the `settings`, `groups` and optional `sourceSize` returned by `raw.settings.copy`. Source dimensions preserve proportional brush size when the transfer swaps sensor axes. Automatic coverage is recalculated on every recipient. If a recipient cannot be analyzed, the request leaves all recipients and their transaction history unchanged. Adobe’s published Photoshop v2 LightroomEdits contract has no counterpart for local-mask synchronization.

### Synchronize Camera Raw Crop & Geometry

Use `raw.synchronize` with `groups: ["Crop & Geometry"]` to copy the active crop, including its straighten angle and saved aspect ratio, together with Geometry corrections. Target layers keep their own TIFF orientation and adjustments from other groups. An uncropped source clears the selected targets' explicit crops, and neutral Geometry clears their active perspective corrections. The existing `"Geometry"` group remains available for clients that only want to copy perspective settings.

Submit this command to `POST /v1/documents/{id}/commands` with the current revision and up to 64 distinct target layer IDs. Give either a `sourceLayerID` or explicit `settings`. With `sourceLayerID`, the engine reads the original sensor dimensions to preserve the crop's scale relative to the frame diagonal. With explicit settings, send `sourceSize` as the original frame's width and height in pixels to get the same scaling. Omit it to supply normalized crop coordinates for each target directly. A crop shifts or shrinks as needed to fit. The whole request shares one Undo step.

```json
{"command":"raw.synchronize","revision":"CURRENT_REVISION","parameters":{"sourceLayerID":"SOURCE_LAYER_UUID","targetLayerIDs":["TARGET_LAYER_UUID"],"groups":["Crop & Geometry"]}}
```

When source and target presentations differ, Guided Upright transfers editable guides and their saved projection into the target’s sensor axes. An explicit guided crop keeps its leveled size and follows the transferred center. Constrain Crop also fits it to the corrected image. Mirrors reverse its straighten angle. Capture the recipe using `raw.settings.copy` to carry the donor’s guide orientation through a later paste. The target’s TIFF orientation stays independent.

The native filmstrip leaves Crop & Geometry unchecked by default. Press Option-S to choose groups or Option-Shift-S to reuse the last accepted groups for the open filmstrip. The published Adobe Photoshop v2 API has no equivalent batch Camera Raw settings command.

### Camera Raw Crop and Straighten

Use `raw.develop` with `settings.crop` containing `left`, `top`, `right`, and `bottom` in normalized original-frame coordinates. The optional `angle` specifies clockwise preview rotation in degrees from −45 to 45. The endpoints become opposite corners of the level crop after rotation around the full-frame center. Existing settings without `angle` keep the original integer-aligned behavior. The Adobe XMP `CropAngle` stores the opposite sign.

Camera Raw's native Crop pane uses those same settings for drawing, moving, resizing and straightening. Adjusting the frame does not rewrite the sensor data. Use `crop: null` with `geometry.constrainCrop: false` to clear both an explicit crop and automatic geometry cropping. The crop state is returned by `raw.inspect` and survives a DNG source download or XMP settings exchange. The published Adobe v2 API has no dedicated Camera Raw crop-angle operation.

Pass `settings.orientation` to `raw.develop` to change the source presentation. It accepts TIFF orientation
codes 1–8, including mirrored quarter-turns, or null to return to the orientation encoded in the source. Camera Raw's
Rotate Left, Rotate Right, Flip Horizontal and Flip Vertical compose in the displayed image axes. The renderer
applies orientation after developing and cropping the original-frame coordinates. DNG downloads write the
matching TIFF directory entry and XMP orientation while retaining the sensor data. The published Adobe Photoshop
v2 API has no corresponding RAW orientation setting. The optional Photato API accepts this setting through
`raw.develop`, and `raw.inspect` and `cameraRaw.settings.convert` expose the saved value and portable XMP.

Use `raw.orient` to rotate or flip specific embedded RAW layers together. Send a current document revision,
one to 64 distinct `layerIDs`, and an `operation` of `rotateLeft`, `rotateRight`, `flipHorizontal` or
`flipVertical`. Each operation is relative to its target's existing orientation, just like a turn in the native
filmstrip or Grid. The request commits all changes in one Undo step. Untargeted Smart Object instances
retain their previous presentation. Discover the operation in the normal command catalogue and in
`rawDevelopment.cropEditor.relativeOrientationCommand`. The published Adobe Photoshop v2 API has no
equivalent Camera Raw batch orientation operation.

A crop can also include `"aspectRatio":{"width":7,"height":4}`. The exact rectangle still comes
from the crop coordinates. The ratio constrains subsequent editing in the native Crop pane. Put the ratio
in sensor axes, just like the crop corners. A rotated photo shows the oriented ratio in the editor while
retaining the stored pair. The Adobe XMP converter and DNG writer use `CropWidth`, `CropHeight` and
`CropUnit: 3`. Omit `aspectRatio` or send it as null for an unlocked crop.

## Camera Raw HDR merge

Send `raw.mergeHDR` to `POST /v1/documents/{id}/commands` with the current `revision` and the distinct embedded RAW exposure `layerIDs` in `parameters`. Enable document transfers to receive a linear `image/x-adobe-dng` download. The command does not modify the document or its undo history.

`align` and `autoSettings` default to `true`. `deghost` accepts `off`, `low`, `medium`, and `high` and defaults to `off`. Auto Settings writes editable Exposure, Contrast, Highlights, Shadows, Whites, Blacks, Vibrance, and Saturation to XMP. Turning it off omits that recipe and preserves the same linear RAW samples. The native Camera Raw merge uses the same calculation and writer.

This command accepts up to 96 megapixels per source and 384 megapixels across the bracket. Large source, blend and deghost rasters use scratch storage. The server delivers the completed DNG in bounded chunks with a Content-Length header. Embedded RAW originals that are already mapped locally do not count toward the API's estimated owned-heap quota. Upload, decoder and panorama limits are separate.

## Camera Raw panorama merge

Send `raw.mergePanorama` to `POST /v1/documents/{id}/commands` with the current `revision` and `parameters.layerIDs`, an ordered list of two to sixteen distinct embedded RAW Smart Object layer UUIDs. Enable document transfers to download the `image/x-adobe-dng` result. The operation leaves the shared document and its Undo history intact.

`projection` accepts `spherical` (default), `cylindrical`, and `perspective`. `boundaryWarp` accepts 0–100 (default 0). `fillEdges` defaults to `false`; `autoCrop` and `autoSettings` default to `true`. Auto Crop records editable XMP settings and retains the full sensor and transparency data. Camera Raw's Reset Crop and `raw.develop` with `settings.crop: null` restore access to the uncropped scene. To set an axis-aligned crop through `raw.develop`, supply `settings.crop` with normalized `left`, `top`, `right`, and `bottom` coordinates.

Working limits are 96 MP per source, 384 MP combined, 96 MP for the panorama and a 2 GiB download. Large projection and stitch rasters use scratch storage. The API streams the completed DNG with Content-Length. Fill Edges supports the same 96 MP output limit. Large fills estimate a bounded patch field and sample full-resolution donor pixels. When both Fill Edges and Auto Crop are requested, Fill Edges retains the full canvas. The published Adobe v2 API has no dedicated RAW panorama endpoint. Camera Raw opens a DNG with supported 8-bit JPEG XL transparency through the desktop, Photato RAW import and Adobe-compatible RAW edit routes. The current runtime reports JPEG XL transparency support in `rawDevelopment.preservesJPEGXLDNGTransparency`. Tiles below 65,536 pixels with an odd width or height require further decoder support.

## Camera Raw HDR panorama merge

Send `raw.mergeHDRPanorama` to `POST /v1/documents/{id}/commands` with the current `revision` and an ordered `parameters.layerIDs` list of distinct embedded RAW Smart Objects. Supply at least two complete capture positions. Keep the exposures for each position together and in capture order. Each bracket must contain the same number of exposures and repeat the same relative exposure offsets. Shutter time, aperture, and ISO must be present. Positions may use different base exposures.

`bracketSize` optionally specifies 2–16 exposures per position. Omit it to detect the smallest complete repeated pattern. Projection, Boundary Warp, Fill Edges, Auto Crop, and Auto Settings use the same parameters and defaults as `raw.mergePanorama`. The result is an `image/x-adobe-dng` download. The original layers and document history remain unchanged. Enable document transfers before requesting the download.

HDR panoramas support up to 16 camera positions, up to 16 exposures per bracket, 96 MP per exposure and 384 MP per bracket. The fused positions have a separate 384 MP combined working limit. The panorama supports up to 96 MP. Fill Edges shares the 96 MP output limit. Adobe's published Firefly Photoshop API has no dedicated HDR panorama endpoint.

## Camera Raw Filter — step172

`filter.apply` accepts `{"kind":"cameraRaw","cameraRaw":{"exposure":0.5,"highlights":-25,"texture":15,"vibrance":20,"sharpenAmount":40,"vignetteAmount":-20}}` in its `filter` parameter, together with the target `layerID` and current document revision. Raster edits bake into the layer; Smart Objects append an editable filter. `smartFilter.set` edits/reorders/disables the same stored settings. There remain 50 typed commands; capability discovery exposes the new kind, complete strict settings schema and ranges under `filters.cameraRaw`.

Settings cover light, temperature/tint, vibrance/saturation, four parametric curve regions and four point curves, eight-band hue/saturation/luminance arrays, four grading wheels, texture/clarity/dehaze, sharpening/noise reduction, grain and vignette. Omitted fields use neutral defaults. Curves accept zero or 2–16 increasing points in 0–255; mixer arrays have eight values. Numeric booleans, unknown keys and invalid ranges reject before mutation. The settings object is bounded to32KiB. UI settings files use this same JSON object. Rendering is native Swift, supports RGB8/16/32 and preserves alpha. Maximum layer size is8,388,608 pixels; existing API limits also apply. Revision/busy/cancellation and history guards remain unchanged.

Download documents containing editable Camera Raw filters with `X-Photato-Archive-Version: 21`; earlier versions fail422, preserving editability. Native21 readers accept previous versions. PSD/PSB editable Camera Raw descriptor export and channel/mask filtering reject explicitly.

The published Adobe `POST /v2/edit` accepts `edits.light` (exposure, contrast, highlights, shadows, whites, blacks), `edits.color` (saturation, vibrance), `edits.effects` (texture, clarity, dehaze, vignette), `edits.noiseReduction` (luminance, color), `edits.sharpness`, and `edits.sharpen` (radius, detail, edgeMasking). Published ranges/types are validated. These use the same Camera Raw engine, flattened input lifecycle and existing PNG/JPEG output jobs/destinations. This changes the former color-only ClassicAdjustment approximation to Camera Raw rendering. AutoTone, autoStraighten, white-balance presets, XMP, Adobe presets, sensor RAW input and Camera Raw execute-actions descriptors remain unsupported. API contract support does not establish Adobe pixel equality. See [provenance and limits](CAMERA_RAW_REFERENCES.json).

## Select and Mask — step166

There are now **42 typed commands**. `selection.refine` runs the same Swift matting and prepared history path as the desktop workspace. Required parameter: `layerID` (ordinary raster layer UUID). Optional parameters: `settings`, `output`, `strokes`, `fromLayerMask` and `sampleAllLayers`. Example command body:

```json
{"command":"selection.refine","revision":"CURRENT_REVISION","parameters":{"layerID":"LAYER_UUID","settings":{"radius":4,"smartRadius":true,"feather":1.5,"shiftEdge":-10},"output":"newLayerWithMask"}}
```

Settings accept radius0–250px, smartRadius boolean, smooth0–100, feather0–1000px, contrast0–100%, shiftEdge−100–100%, decontaminate boolean and amount0–100%. Defaults are0/false except amount100. Output defaults to `selection`; choices are `selection`, `layerMask`, `newLayer`, `newLayerWithMask`, `newDocument`, `newDocumentWithMask`. Decontamination upgrades selection/layerMask to newLayerWithMask. Layer masks replace an existing pixel mask. New layers hide the original; new documents leave it untouched. Mask-free cutouts bake alpha; masked outputs retain editable coverage.

Input is the current selection, or empty when absent. `fromLayerMask:true` starts from the target's stored pixel-mask coverage (ignoring its density/feather display properties). `sampleAllLayers:true` uses the composite color guide. Brush entries take `points:[[x,y],...]` in canvas pixels, with optional `tool` (`add`, `subtract`, `refine`, `eraseRefinement`, `lassoAdd`, `lassoSubtract`), `size`1–5000px (default30), and `hardness`0–1 (default0.8). Limits:1024 strokes,16384 total points,4096 per stroke,250million brush-pixel visits. Canvas and source raster each support up to8,388,608 pixels; existing API document limits remain stricter. Command bodies retain the4MiB limit. Unknown keys, malformed types and out-of-range settings reject before mutation.

Ordinary outputs return200 and the existing document state, with one Undo transaction. New-document outputs require separately enabled document transfers and an available share slot, then return201 with the newly shared document state; the source revision/history is unchanged. Completion rechecks source revision, cancellation, sharing and lifecycle state. Errors retain the standard envelope:400 malformed,403 permission,409 stale/busy/revoked,413 resource limits,422 unsupported context,429 transfer/sharing capacity. `selectionRefinement.available` and `.workspaceOpen` expose desktop availability/draft state; the schema is recorded in [the refinement reference](SELECT_MASK_REFERENCES.json). Capabilities expose settings/stroke schemas and output values.

Adobe's pinned v2 contract has no dedicated refinement endpoint. Refinement action descriptors, proprietary Object Aware/Refine Hair models and exact Photoshop pixels remain unsupported/unqualified; this native command does not invent an Adobe route. All previously supported Adobe routes are retained.


## Native editable text — step162

There are37 typed Photato commands. `text.create` takes required `x`, `y` (integer pixels) and `text`, with optional `name`. `text.set` takes `layerID` and a complete replacement `text` description. Both share desktop history and retain type editability. Example parameters:

```json
{"x":20,"y":30,"name":"Caption","text":{"text":"Hello Photato","kind":"paragraph","width":500,"height":180,"style":{"font":"HelveticaNeue","size":36,"color":{"r":0.1,"g":0.2,"b":0.8,"a":1}},"paragraph":{"alignment":"center"}}}
```

The text object requires `text`; optional `kind` is `point` (default) or `paragraph` (requires width/height). `style` accepts font (installed PostScript name), size, sRGB color, tracking, baseline, leading (0 automatic), horizontalScale/verticalScale, underline and strikethrough. `paragraph` accepts alignment left/center/right/justified, direction natural/leftToRight/rightToLeft, firstIndent/startIndent/endIndent, spaceBefore/spaceAfter and hyphenation. `runs` is an optional complete UTF-16 partition: each element has positive `length`, `style` and optional `paragraph`; boundaries cannot split surrogate pairs. Omitted style fields inherit the top-level style. Empty runs apply the default style to the whole string. `antialias` is boolean. `text.set` replaces the whole description rather than patching omitted fields.

Font size, baseline, leading and paragraph distances use points at the document resolution. Tracking uses thousandths of an em; character scales are factors. Position/frame sizes use pixels. Maximums:100000 UTF-16 units,4096 runs,32768 pixels per frame dimension and16777216 rendered pixels. Existing HTTP transfer limits also apply. Missing fonts and oversized render frames explicitly fail. Read `layers[].text` and `capabilities.text.schema`. Native downloads containing rich text require `X-Photato-Archive-Version: 16`; older requested versions return422. Invalid payloads return400, missing layer404, stale/busy409, and unsupported/locked/render-limited operations422.

The published `POST /v2/create-composite` adapter adds `text_layer` add/edit operations. Example layer edit:

```json
{"type":"text_layer","operation":{"type":"add","placement":{"type":"top"}},"name":"Caption","text":{"content":"Hello Photato","frame":{"type":"area","bounds":{"left":20,"top":30,"right":520,"bottom":210}},"characterStyles":[{"characterStyle":{"font":{"postScriptName":"HelveticaNeue"},"fontSize":36,"autoLeading":true}}],"paragraphStyles":[{"paragraphStyle":{"alignment":"center"}}]}}
```

Submit this in `edits.layers`, with the existing `image.source.url` and `outputs` resource/job envelope. Edit an existing text layer with operation.type `edit` and exactly one name or PSD id. `apply:{"from":0,"to":4}` is inclusive; paragraph applies count paragraphs. Adobe font/spacing units are pixels and are converted to native points. Point-frame origins are baseline coordinates; Photato `text.create` coordinates describe its top-left local frame. The current adapter supports horizontal text, none/smooth AA, represented font/underline/alpha/leading/tracking and paragraph options, visibility/clipping and transformMode none. Root `fontOptions` supports installed defaultFontPostScriptName and missingFontStrategy fail/use_default. It never impersonates Adobe Fonts.

The pinned fontColor schema is opaque; custom Adobe fontColor and external fonts explicitly reject, as do synthetic/caps, vertical/path/warped text and unmapped transforms/placement/justification variants. Rich text native persistence supports more options than PSD; unsupported layered output rejects. Both API interfaces remain distinct, and Adobe endpoint support remains partial. [Provenance, tests and open scope](TYPE_EDITING_REFERENCES.json).

## Editable Smart Filters — step161

There are35 typed Photato commands. `filter.apply` appends an editable filter when the target is a Smart Object; ordinary raster targets keep their existing baked behavior. Use the current document revision for every edit. The same native transactions supply preview/commit, Undo/Redo and prepared-operation cancellation.

| Command | Parameters |
|---|---|
| `filter.apply` | Existing `layerID`, `filter:{kind,...parameters}`; Smart Objects append a filter |
| `smartFilter.set` | `layerID`, `stack:{enabled,filters,mask?}`; `stack:null` clears |
| `smartFilter.maskStroke` | `layerID`, `points:[{x,y,pressure?}]`, `size`, `hardness`, `opacity`, `value` |
| `smartFilter.maskFill` | `layerID`, grayscale `value` from0 to1; respects selection |

`filters` is bottom-first application order. Each entry requires `id` (UUID), `filter` (the existing kind-specific schema), `enabled`, `opacity` (0...1) and `blendMode` (a native blend-mode name). Read `layers[].smartFilters`, edit/reorder/remove those entries, then submit `enabled` and `filters` to `smartFilter.set`. Do not submit the read-only `hasMask` or `maskTransform` fields. A first filter creates a white mask, or a selection mask if a selection exists. `mask.operation` accepts `keep`, `reveal`, `hide`, `selection` and `delete`; optional `enabled`, `linked`, `density` (0...1) and `feather` (0...100 pixels) update its properties. Filter-stack edits preserve the embedded source and ordinary layer mask.

Stroke points use document coordinates within±1,000,000. Supply1...4096 points; optional pressure defaults to1. Brush size is0.5...2048 pixels; hardness/opacity/value are0...1. Black hides the filtered effect, white reveals it. Selection coverage also applies. Capabilities expose `smartFilters.stackSchema` and `smartFilters.layerStateSchema` plus limits and supported kinds. There are at most32 filters and8,388,608 pixels in the union of canvas and placed source bounds. Existing overall API document limits also apply. Invalid request shapes return400, missing layers404, stale/busy/cancelled requests409, and unsupported/locked/native-invalid operations422. No filter is silently skipped.

Source-bearing stacks require `X-Photato-Archive-Version: 15` on native downloads. Versions14 and below reject. Native15 preserves every supported filter and mask property. PSD/PSB supports Gaussian Blur, Box Blur, Motion Blur, Unsharp Mask, High Pass, Add Noise and Mosaic via editable `filterFX` and `FEid` records. Average, fractional Motion Blur angles and mask density/feather/inversion/fractional outside coverage remain native-only and reject layered PSD export. Raster exports render all supported native filters.

The published Adobe `POST /v2/execute-actions` workflow now accepts exact unique layer-name selection before a filter action on a prepared Smart Object PSD. Submit this actionJSON string in the existing `options.actions[].source.content` object with `contentType:"application/json"`:

```json
[{"_obj":"select","_target":[{"_ref":"layer","_name":"Artwork"}]},{"_obj":"gaussianBlur","radius":{"_unit":"pixelsUnit","_value":12}}]
```

Use the existing `image.source.url`, `outputs`, bearer token and asynchronous status/output lifecycle. The separate `/v1/action-jobs` interface continues to use the same interpreter. PSD/PSB output preserves supported editable filters; flattened raster output renders them. Unsupported actions, ambiguous layer names and unmapped PSD filter options fail explicitly. This remains a partial Adobe implementation; neither all Adobe filters nor exact Photoshop output is claimed. [Provenance, tests and open scope](SMART_FILTER_REFERENCES.json).

## Embedded Smart Objects — step160

The API now has32 typed commands. New commands use the same native source/cache and prepared history transactions as the desktop. `GET /v1/capabilities` publishes their parameter and result-state schemas under `commands` and `smartObjects`.

| Command | Parameters |
|---|---|
| `smartObject.convert` | `layerIDs`: one to64 distinct selected layer UUIDs in the same group |
| `smartObject.place` | `sourceDocumentID`, `sourceRevision`; optional `fit` (defaulttrue) |
| `smartObject.replace` | `layerID`, `sourceDocumentID`, `sourceRevision`; optional `preserveSize` and `allInstances` (both defaulttrue) |
| `smartObject.copy` | `layerID`; equivalent to New Smart Object via Copy |
| `smartObject.resetTransform` | `layerID`; source size/rotation restored at the current integer origin |
| `layer.rasterize` | `layerID`; discards editable source in the new state, recoverable with Undo |
| `layer.transform` | `layerID`, affine delta coefficients `a,b,c,d,tx,ty`; all finite within±1,000,000 with a nonsingular matrix |

Place/Replace take a snapshot of another explicitly shared document. Use existing document transfers or native Open to create that source, edit/share it, then supply its current revision. Authorization and source/target revisions are checked before publication. Ordinary duplicates share replacements; `allInstances:false` detaches the targeted instance. Source edits can use `preserveSize:false` to retain the placement transform when the source canvas changes. Smart Object transforms retain source pixels; ordinary raster transforms resample using bicubic interpolation.

```json
{"command":"smartObject.place","revision":"<target revision>","parameters":{"sourceDocumentID":"<shared source UUID>","sourceRevision":"<source revision>","fit":true}}
```

`GET /v1/documents/{documentID}/smart-objects/{layerID}/source` downloads the exact embedded bytes of an explicitly shared document. Layer state includes `kind`, full document-space `transform` and nullable `smartObject` metadata (`sourceID`, SHA256 `revision`, `fileName`, `mediaType`, `byteLength`, `width`, `height`, `resolution`, `embedded`). The download's media type identifies the original file. To edit contents through the API, download/upload the source as a new document, edit it, and replace the parent from its shared snapshot. Source-bearing native downloads require `X-Photato-Archive-Version: 14`.

Requests share desktop Undo/Redo and cancellation guards. Invalid parameters return400; missing/unshared layer or source404; busy/stale/cancelled/revoked409; unsupported/protected content422; overall API document-size violations413. Existing64-layer/128MiB API document bounds still apply. Embedded sources are limited to64MiB,8,388,608 canvas pixels,256MiB decoded content and eight nesting levels. These are bounded local capabilities, not full Photoshop limits.

The published `POST /v2/create-composite` route now accepts the following embedded Smart Object subset. Enable native resource jobs, use the local bearer token, poll the returned `statusUrl`, and fetch its authenticated output as for other Adobe-compatible jobs.

```json
{"image":{"source":{"url":"https://example.com/input.psd"}},"edits":{"layers":[{"name":"Product","type":"smart_object_layer","operation":{"type":"add","placement":{"type":"top"}},"smartObject":{"isLinked":false,"smartObjectFile":{"source":{"url":"https://example.com/product.png"}}},"transformMode":"fit"}]},"outputs":[{"mediaType":"image/vnd.adobe.photoshop","destination":{"validityPeriod":3600}}]}
```

For a replacement use `operation:{"type":"edit"}`, identify one layer by name or its signed 32-bit PSD ID, and supply `smartObject.smartObjectFile.source.url`. For an embedded replacement, `smartObject.autoResize` defaults to true and matches the old source canvas and resolution. Setting it to false keeps the replacement's dimensions and resolution.

### Original Smart Object geometry

`GET /v1/documents/{documentID}` includes `layers[].smartObject.sourceGeometry` for eligible affine artwork. Its
`transform` maps original artwork pixels to document pixels. `bounds` gives the integer document-aligned rectangle,
and `rotationDegrees` gives the direction of the artwork's transformed X axis, as in the native linked-layer readout.
A source without a single affine placement reports
`sourceGeometry: null`. An affine transform can still be available if its rectangle exceeds supported bounds.

The existing `layers[].transform` describes the displayed surface or linked preview cache. To reposition existing artwork,
apply the desired document-space delta with `layer.transform`; both views of the placement then update. The Adobe job and
manifest interfaces keep their published schema. [Development record](LINKED_SMART_OBJECT_GEOMETRY_659.md)

### Smart Object transform draft

While one affine Smart Object is in Free Transform, `transformReference.artworkFrame` in
`GET /v1/documents/{documentID}` reports four transformed source corners in document pixels, the native
`delta` matrix, the displayed `angleDegrees` and draft-relative `scaleXPercent` and `scaleYPercent`.
The corner order is original top left, top right, bottom right and bottom left.

`transform.reference` can position the pivot in the open draft. To replay a captured `delta` programmatically,
close the draft and send its coefficients with the target layer ID through `layer.transform`.
After a projective edit, the existing `selectionTransform.matrix` carries the projective mapping. The
affine frame is null in that case. [Development record](ORIENTED_SMART_OBJECT_TRANSFORM_660.md)

### Projected Smart Object geometry

A single projected Smart Object in Free Transform exposes `transformReference.projectiveArtworkFrame`. It includes the document-space preview corners, source-to-document `sourceTransform`, draft-relative `delta`, and top-edge `angleDegrees`. Both matrices contain nine row-major coefficients. The optional `layers[].smartObject.projectiveSourceGeometry` reports committed placement outside the draft.

Send a document-space matrix through `layers.transform` to move or distort eligible artwork without replacing its original. Editable PSD and PSB downloads retain supported embedded projective sources. The existing Photoshop-compatible manifest reports the final four corners in `smartObjectData.transform`. [Development record](PROJECTIVE_SMART_OBJECT_ROUNDTRIP_665.md)

### Linked perspective after reopening

PSD and PSB reopen with the cached pixels, link metadata and original artwork quadrilateral. The Photato document response continues to report the homography and the corners in `layers[].smartObject.projectiveSourceGeometry`. The draft exposes the existing `transformReference.projectiveArtworkFrame`. Affine moves remain available while the original is missing. Use an approved asset with `smartObject.linked.relink`, or an approved existing original with `smartObject.linked.update`, to restore source editing. The Adobe-compatible manifest reports the source corners in `smartObjectData.transform`. Linked PDF perspective and editable Warp are outside the covered file workflow. [Development record](LINKED_PROJECTIVE_SMART_OBJECTS_666.md)

### Stack, combine and merge path components

`paths.components` accepts the kind and ID of one editable path, an optional array of zero-based contour indices, and the `operation` named in the command schema. Joined contours act together. The result includes `pathTransformSelection` with the resulting indices. The same commands are available in Path Operations and Path Arrangement. An optional `marqueeScope: "components"` in `paths.select` chooses whole components using the supplied document-coordinate marquee. [Component operations](PATH_COMPONENT_OPERATIONS_679.md).

### Subtract the first component of a shape

Call `paths.components` with `target: "shape"`, the editable shape layer ID, and `operation: "subtract"`. A leading subtract fills the exterior and cuts away the first contour. Inspect the frame in the shape definition’s `exteriorFrame`, which maps a unit rectangle into local shape coordinates. Native downloads containing it require `X-Photato-Archive-Version: 99` or a supported newer version. [Shape subtraction](SHAPE_SUBTRACTION_680.md).

### Move and resize a shape cutout

Use `layers.move` to move the editable contour, and `document.canvasSize` to change the canvas and anchor. A shape with a filled exterior reaches the current canvas edges. The shape definition’s stored `exteriorFrame` preserves its shape-local coordinate basis. Preview, rasterization, and editable PSD/PSB output derive the current canvas frame. [Shape cutouts](EDITABLE_SHAPE_CANVAS_681.md).

### Paint a large shape cutout

Use the existing `shape.edit` definition to set a gradient or pattern fill and stroke. The native renderer keeps these paint settings editable and evaluates the same shape-local coordinates in each viewport. The existing API document-sharing budget still applies. [Bounded shape paint](BOUNDED_SHAPE_PAINT_682.md).

### Align and distribute path components

`paths.layout` accepts the `target` kind and `id` of one saved path, shape, or vector mask. Pass `components` to limit the edit to specific zero-based components, or omit it to use all nonempty components. The `layout` object contains `operation` (align or distribute) and an `edge` value from the schema. Two components are needed for alignment, and three are needed for distribution. The response reports `pathTransformSelection` with the selected component indices. Desktop availability appears in `pathComponentLayout`. [Component layout](PATH_COMPONENT_LAYOUT_678.md).

### Isolate a path’s layer

`paths.isolate` uses the focused shape path or vector mask. Pass `"parameters": {"enabled": true}` to isolate its layer in the Layers and Paths panels and `{"enabled": false}` to exit. The document response includes `pathIsolation.available`, `pathIsolation.active` and the owning `pathIsolation.layerID`, which is null outside isolation. The operation requires the current document revision and leaves artwork and history intact. [Path isolation](PATH_ISOLATION_677.md).

### Warp editable paths

`paths.warp` accepts the path `targets` array and Warp `settings`. The optional row-major `matrix` runs before Warp and `matrixAfter` runs after it. A shared source frame comes from the paths after the first matrix unless supplied explicitly. The result returns `pathTransformSelections` and uses one Undo. Editor state exposes the active Warp or Free Transform mode and the accepted matrix after Warp. [Mode-switch details](PATH_WARP_SWITCH_676.md)

### Cross-layer path selection and transform

Use `paths.select` with a `targets` array. Each entry identifies a saved path, vector mask, or shape using `target` and `id`. Optionally supply `components` or `anchors` in an entry, and `focus` to choose the current path. An optional `marquee` with document-coordinate start and end points resolves an individual anchor scope for each target. Use `paths.transform` with a target array and a single row-major `matrix`. All path edits commit together as one Undo and the response includes `pathTransformSelections`. [Cross-layer path details](CROSS_LAYER_PATHS_674.md)

### Direct Selection marquee

Send `path.configure` with a `marquee` containing `start` and `end` in document pixels. Each point has `x` and `y`. Omit `extend` to replace the anchor selection or set it to true to add to the current selection. Set one of `pathID`, `layerID` for a shape, or `vectorMaskLayerID` for a vector mask to choose a target explicitly. The response includes `paths.transformSelection` and `paths.marqueePreview`. The command shares the native rectangle selector and leaves both path geometry and pixel selection intact. [Direct Selection details](DIRECT_SELECTION_MARQUEE_673.md)

### Transform editable paths

Send `path.transform` with `target` set to `saved`, `vectorMask` or `shape`, the path or layer UUID in `id`, and a nine-element row-major `matrix`. Omit the optional selection fields to transform the whole path. Use `components` for zero-based contour indices or `anchors` for objects containing zero-based `component` and `knot` indices. The response includes `pathTransformSelection` with the resulting indices. The endpoint uses the standard document revision and one atomic Undo. [Path transform details](PATH_TRANSFORM_672.md)

### Vector masks in Perspective and Distort

Use `layers.transform` for a projective edit to supported whole layers. A linked vector mask follows the layer as an editable cubic path. An unlinked mask stays fixed in document coordinates. The fitter matches the projective curve within 1/64 document pixel before file quantization and may add anchors. A horizon crossing, excessive coordinate or insufficient knot capacity rejects the transaction before it changes the document. [Development record](PROJECTIVE_VECTOR_MASKS_671.md)

### PDF Smart Object Perspective

Use the existing `layers.transform` command with a row-major homography in document coordinates. The underlying PDF and its logical placement remain editable in both Photoshop containers. The render adapts source density to local magnification within the existing PDF budget. The Adobe-compatible manifest reports the same four corners. [Development record](PDF_PERSPECTIVE_670.md)

### PDF Smart Object Warp

Use the same `layer.warp` command for a retained PDF page. The editor and API rerasterize when the Warp magnifies the artwork, within the established PDF source budget. Saving or downloading a supported PDF Warp as PSD or PSB keeps the page, crop, vector original or linked reference, and Warp settings. The Adobe-compatible manifest uses the saved placement quad. [Development record](PDF_SMART_OBJECT_WARP_669.md)

### Cylinder Warp

Pass `style: "cylinder"` and its `cylinder` object to `layer.warp`. Provide `left`, `bottom`, `right`, `top`, `topDepth`, `bottomDepth`, and `wrap`. The bounds are in unwarped source pixels. Rim depths are relative to half the width, and wrap ranges from 0 to 1. This uses the same implementation as the Warp sheet. Native archives with Cylinder use version 98. The PSD and PSB manifest uses the Cylinder control hull for its placed quadrilateral. [Development record](CYLINDER_WARP_668.md)

### Editable Smart Object Warp in Photoshop files

Save and download supported warped Smart Objects as PSD or PSB. Their presets, cubic controls, and split positions reopen through the same editable Warp state and `layer.warp` command. A linked preview keeps those settings until its original can be relinked. The Adobe-compatible manifest reports the placed quadrilateral from the Photoshop file encoding. Source-mask reconstruction remains open. PDF page Warp and Cylinder have separate coverage above. [Development record](EDITABLE_SMART_OBJECT_WARP_667.md)

### Smart Object template geometry

`transformMode` accepts `none`, `fit`, `fill` and `custom`. A custom request includes `transform`. A geometry-only edit can omit `smartObject`; the existing original is preserved. Relative adds accept `above`, `below` or `into` with `placement.referenceLayer` by name or PSD ID. Adds can also use `top` or `bottom`.

```json
{"type":"smart_object_layer","name":"Product","operation":{"type":"edit"},"transformMode":"custom","transform":{"offset":{"horizontal":120,"vertical":70},"dimension":{"width":450,"height":280,"unit":"pixels_unit"},"angle":15,"anchor":{"horizontal":0.5,"vertical":0.5}}}
```

Use `points_unit` to convert dimensions from points using the document resolution. `skew` takes integer angles for both axes. Alignment can be left, center or right on the horizontal axis and top, center or bottom on the vertical axis. An explicit offset overrides alignment on that axis. For linked files opened from PSD, the engine composes transforms in the original artwork's coordinate space. The artwork can be absent when a cached layer is available.

The Photato API's `layer.transform` continues to accept an affine delta. Both interfaces use the same Swift transform command. Full Adobe hosted-service behavior remains open. [Development record](ADOBE_SMART_OBJECT_TEMPLATE_658.md)

### Smart Object template appearance

Use `blendOptions.opacity` for an integer percentage from 0 to 100 and `blendOptions.blendMode` for the published v2 names.
`pixelMask.source.url` accepts an authorized grayscale PNG, JPEG, PSD or PSB resource. White reveals the layer and black hides
it. `pixelMask.offset.horizontal` and `vertical` are document-pixel offsets from the object layer origin. `isEnabled` and
`isLinked` both default to true for new masks. Edits preserve omitted settings and an appearance-only edit can omit the
replacement artwork.

```json
{"type":"smart_object_layer","name":"Product","operation":{"type":"edit"},"blendOptions":{"opacity":80,"blendMode":"multiply"},"pixelMask":{"source":{"url":"https://example.com/product-matte.png"},"isLinked":false,"offset":{"horizontal":12,"vertical":8}}}
```

Set `pixelMask.delete` to true in an edit to remove the mask. It takes precedence over the other mask fields, so no mask
resource is fetched. Layer opacity and blend mode still apply in the same job. The native document owns the editable
mask. `GET /v1/capabilities` lists the supported fields under `actionJobs.smartObjectTemplateAppearance`.
[Development record](SMART_OBJECT_TEMPLATE_APPEARANCE_661.md)

### Smart Object content placement

Use `smartObject.contentPlacement` on `POST /v2/create-composite` to replace artwork inside an existing embedded frame.
`mode` is `fit` or `fill`. `horizontalAlign` accepts `left`, `center` or `right`. `verticalAlign` accepts `top`, `center`
or `bottom`. The defaults are left and top. The frame keeps the existing outer placement, and a nested Smart Object retains
the complete asset. Provide its URL in `smartObjectFile.source.url` and omit `autoResize`, `transformMode` and `transform`.

```json
{"type":"smart_object_layer","name":"Artwork Frame","operation":{"type":"edit"},"smartObject":{"smartObjectFile":{"source":{"url":"https://example.com/replacement.png"}},"contentPlacement":{"mode":"fill","horizontalAlign":"center","verticalAlign":"center"}}}
```

Photato's `smartObject.replace` accepts the same `contentPlacement` object in `parameters` alongside the existing shared
`sourceDocumentID` and `sourceRevision`. Omit `preserveSize`. `allInstances` retains its usual default of true. The operation
commits as one Undo step. Linked, skewed, projected, warped and pixel-masked rotated frames are unavailable for content placement.
Both capability entries are discoverable through `GET /v1/capabilities`. [Development record](SMART_OBJECT_CONTENT_PLACEMENT_662.md)

### Photoshop document manifest

Enable resource jobs in the Photato API window. Submit the source PSD or PSB to `POST /v2/generate-manifest` with a JSON destination. Poll the returned `statusUrl` with the local bearer token. For a hosted result, download the returned URL with that same token before it expires.

```json
{"image":{"source":{"url":"https://example.com/template.psd"}},"includeXmp":true,"outputs":[{"destination":{"embedded":"json"},"mediaType":"application/json"}]}
```

The result includes document bounds, mode, bit depth, layer hierarchy, and supported Smart Object, mask and blend properties. Pass a returned layer `id` to `POST /v2/create-composite` against the same template. By default XMP is omitted. Embedded output also accepts `string` or `base64`. For a temporary hosted result use `destination.validityPeriod`. For an authorized external upload use `destination.url` with HTTPS. [Metadata and IDs](ADOBE_DOCUMENT_MANIFEST_663.md)

Set `includeLayerThumbnails` to true to include `thumbnail` objects. Set `maximumThumbnailDepth` to a positive nesting limit or zero for all levels. Select JPEG or PNG in `exportOptions.mediaType`. `trimToTransparency` crops to visible pixels. Photato caps thumbnails at 256 pixels along their longest edge.

Set `extractSmartObjectData` to true to include `smartObject.extracted` URLs for embedded objects. Download thumbnails and original files using the same local bearer token as the manifest. Thumbnail and original-file links for one job share an expiry. [Thumbnail and extraction details](ADOBE_MANIFEST_ASSETS_664.md)

## Subject selection and background removal — step159

At step159 there were25 typed Photato commands. `selection.subject` accepts required `layerID` (pixel layer UUID), optional `sampleAllLayers` (boolean, defaultfalse) and `mode` (`replace`, `add`, `subtract`, `intersect`; defaultreplace). `layer.removeBackground` accepts `layerID` and optional `sampleAllLayers`; it requires an unlocked pixel layer without an existing mask. Both run Apple Vision locally, preserve original pixels and commit one native Undo entry. Removal preserves the current selection. An existing mask must be applied or deleted explicitly first. Stale/busy/cancelled/revoked requests return 409 without committing; invalid parameters400, missing layer404, unsupported target/size/model/no subject422. Document state now reports selection bounds/coverage and subject availability; layers report mask presence, enablement, density and feather. Schemas and runtime limits are recorded in [subject references](SUBJECT_SELECTION_REFERENCES.json). An available command means a request may be attempted; it does not guarantee the system model can run on every Mac.

```json
{"command":"selection.subject","revision":"<current revision>","parameters":{"layerID":"<UUID>","sampleAllLayers":false,"mode":"replace"}}
```

`POST /v2/remove-background` implements a partial published Adobe contract using the same local detector. Enable resource jobs in the native API window and authenticate against the configured local base URL as for other jobs. The request uses singular `output`; it does not accept execute-actions `outputs`/`options` fields. Submit returns202 `jobId`/`statusUrl`; poll `/v2/status/{jobId}`, then fetch the authenticated hosted `result.outputs[].destination.url`.

```json
{"image":{"source":{"url":"https://example.org/photo.jpg"}},"mode":"cutout","output":{"mediaType":"image/png"},"trim":false,"colorDecontamination":1}
```

Modes: `cutout` (default), opaque grayscale `mask`, or editable foreground-mask `psd`. Optional `backgroundColor` requires numeric `red`/`green`/`blue` in0–255 and `alpha` in0–1. Optional `trim` defaultsfalse and crops to detected subject bounds. `colorDecontamination` ranges0–1/default1; this native local edge-unmix approximation is not Adobe's proprietary algorithm. Input is JPEG/PNG/TIFF/WebP within64MiB and6000pixels per side/8,388,608pixels total; decoded documents are limited to64layers/128MiB. Output is PNG/JPEG/PSD. WebP encoding explicitly rejects; TIFF/WebP input needs an explicit supported output. Omitted output retains PNG/JPEG input format; PSD mode infers PSD output. JPEG flattens transparency against the encoder's white matte. Hosted results expire after one hour. RGB8/16/32 editing pixels remain unchanged in desktop/Photato mask operations; detection uses an SDR ColorSync proxy and8-bit mask coverage.

Adobe coverage is four partial routes and four unimplemented routes. No Adobe service credentials, hosted model or byte-equivalence claim is implied. Older dated sections below describe their own checkpoint.

## Layer protection integration — step152 (qualified subset)

There are21 typed Photato commands. `layer.protection` replaces protection on1–64 unique layer UUIDs in one desktop/API history transaction. Required `protection` is `none` or `all` alone, or a nonempty unique combination of `transparency`, `composite` (image pixels), `position`, and `artboard_autonest`. Optional `includeDescendants` defaults false; when true it also replaces each descendant’s stored flags. Group flags otherwise apply through inheritance. Layer state exposes `protection`, `effectiveProtection`, `imageLocked`, `positionLocked`, and `transparencyLocked`; capability discovery includes the state schema. Busy/native sheets and stale revisions reject409; malformed input400, absent layer404, disallowed edit422. Changing protection is undoable and leaves pixels unchanged.

Partial protection requires native archive version12. Desktop Save/Copy/recovery chooses12 only when necessary; ordinary documents retain11. The legacy Core plist encoder uses12 only when necessary, otherwise10. Current readers accept older formats. Old readers reject12 rather than silently lose flags. Existing Photato downloads default to10 and accept explicit10/11 for compatible documents. A document requiring12 returns422 until the client supplies `X-Photato-Archive-Version: 12`; that option always returns chunked12. Both native filename aliases behave identically. No opt-in is needed to upload/open12.

`POST /v2/create-composite` now supports an explicitly limited published protection-edit subset: an existing `image.source.url`, optional `edits.layers` containing `operation: {"type":"edit"}`, one exact unique layer `name` or PSD numeric `id`, optional matching `type`, and `protection`. Adobe missing/null/empty protection leaves existing flags unchanged; `none` removes all. Group protection replaces descendant flags, as specified by Adobe. The pinned schema describes null semantics but lacks an explicit nullable type; the adapter follows the description and records the discrepancy. Output storage, authorization,202 job/status/download lifecycle and supported output formats share execute-actions. The native resource-job permission remains required. Blank canvases use the ImageParameters subset below. Other unimplemented layer properties, add/delete/move variants, scan and unsupported types/resources reject explicitly; this is not a complete create-composite implementation.

Adobe coverage is now three partial routes (create-composite, execute-actions, status) and five unimplemented routes. Photato and Adobe jobs use the same native protection transaction, with their separate shared-document/isolated-job lifecycles. Auto-nest flags survive files/APIs; artboard auto-nesting itself is still unavailable. Independent group/mask/type/shape, brush/eraser/high-depth Photoshop references, full menu contexts and platform qualification remain open. Earlier dated sections below describe their historical increments.


## Protection integration prerequisite (step151)

The isolated Adobe protection-field parser now follows the current pinned GA schema, including omitted/null/empty edits and exclusive none/all. It does not activate create-composite. Photato still exposes20 typed commands, with no protection mutation/state field yet. The next runtime increment must connect desktop, Photato schemas/state/commands and Adobe create-composite jobs through the same engine. No API coverage is claimed from an internal parser alone. See [protection evidence](LAYER_PROTECTION_REFERENCES.json).

## Source project reader prerequisite (step150)

The internal source graph and payload reader now preserves version1 `.pcraft` metadata and editing payloads from ZIP and directory bundles. Native Open and API import still reject `.pcraft`; no route, schema or capability is added until the native adapter can preserve supported editing semantics. Partial locks and sparse/default/profile behavior are next, with desktop and Photato API integration required together. Adobe compatibility remains separately tracked; no `.pcraft` route is invented. See [project evidence](PCRAFT_PROJECT_REFERENCES.json).

## Original PhotoCraft migration prerequisite (step149)

Internal bounded ZIP/Zstandard/BLAKE3 decoding is qualified. No new API route,parameter or executable import capability is exposed yet; `.pcraft` upload/open remains unsupported. The editable import increment must connect the same native decoder/model/history/persistence path to desktop and Photato API workflows,including schemas,state,errors,cancellation,busy/stale behavior and tests. No Adobe-specific `.pcraft` route is invented. See [container evidence](PCRAFT_CONTAINER_REFERENCES.json).

## JPEG Save/Copy and action output (step148)

Native Save/Save As/Save a Copy and Photato `document.save`/`document.saveAs`, `GET /v1/documents/{id}/file.jpeg` and action jobs share these strict encoding options:

| Field | Values | Behavior |
|---|---|---|
| `jpegQuality` | Integer0…12 | Maps locally to ImageIO quality/12; omitted retains0.95 |
| `jpegFormat` | `baseline`, `optimized`, `progressive` | Standard baseline, native Swift Huffman optimization, or ImageIO progressive schedule |
| `jpegMatte` | Three numbers0…1 | Opaque sRGB color behind transparency; omitted is white |
| `jpegEmbedProfile` | Boolean | True embeds the working ICC, false removes ICC APP2; omitted keeps platform profile signaling |

Use `options` for typed saves, `X-Photato-Export-Options` JSON for downloads, and `encodingOptions` on Photato action outputs. Example: `{"jpegQuality":8,"jpegFormat":"optimized","jpegMatte":[1,1,1],"jpegEmbedProfile":true}`. Wrong types/ranges/format return400; existing permission, busy and stale-state guards apply. Successful ordinary saves remember the selected options. Copy/download/job output leaves the shared document and remembered settings unchanged. Ordinary JPEG Save still requires one representable opaque8-bit raster; Copy/download/jobs flatten and convert to opaque8-bit, with SDR sRGB for32-bit input.

Both `/v1/action-jobs` and `/v2/execute-actions` accept `mediaType:"image/jpeg"` and the published `quality` enum: `very_poor`, `poor`, `low`, `medium`, `high`, `maximum`, `photoshop_max`. These map locally to0/2/4/6/8/10/12. Omitted action quality keeps the local0.95 behavior; Adobe does not guarantee an execute-actions default. Duplicate native/published quality choices reject. The Adobe route rejects Photato `encodingOptions` with422. Both execute-action adapters reject `scan` with400 because Adobe's operation-specific output contract excludes it. JPEG input to action jobs remains unsupported; existing PSD/PSB/TIFF/PNG input policy is unchanged.

Optimization changes only Huffman coding, including restart handling; quantized coefficients, sampling, quantization and other markers are retained. Explicit ICC removal leaves other metadata and entropy unchanged. The platform may describe sRGB through EXIF without embedding ICC when the option is omitted. Progressive output uses the platform scan schedule; Photoshop's3–5 scan choice is not exposed or claimed. Five live Photoshop quality8 references confirm different quantization/chroma sampling from the current ImageIO mapping. Its3/4/5 progressive choices produce7/10/14 SOS segments, with scan headers different from the platform schedule even when both have10 segments. Photoshop quantization, exact native dialogs/defaults and whole-file parity remain open. [JPEG evidence](JPEG_ENCODING_REFERENCES.json) records the qualification status.


## Rich TIFF records (step147)

Both byte orders now transport the represented Levels, point Curves, Hue/Saturation, Color Balance, Threshold, Posterize, Gradient Map and vector-mask records through the shared PSD implementation. The existing export restriction on editable Gradient Map layers at32-bit remains; their export coverage is8/16-bit. Retained global mask-display metadata (`LMsk`) survives native archives and TIFF/PSD/PSB output. Existing native Save/Copy and Photato upload/download/save/job interfaces expose the same behavior; both job interfaces retain rich TIFF input in supported PSD output. No routes, command names, permissions or Adobe output fields are added.

Little-endian fill descriptors (`SoCo`, `GdFl`, `PtFl`), saved-path descriptors (`pths`), embedded patterns and opaque metadata remain guarded. Independent synthetic payload/container tests establish the documented transport behavior, not Photoshop2026 rendering or whole-file parity. The live Adobe-produced rich TIFF comparison remains open.


## Editable layered TIFF (steps145–146)

Native Open, `POST /v1/documents/import`, `/v1/action-jobs` and `/v2/execute-actions` share Photoshop-style TIFF import. Uploads use `image/tiff` or `X-Photato-Open-Format: tiff`; job inputs retain the published image/source URL shape. Supported RGB8/16/32 layers, groups, masks, names and common attributes remain editable. Both endian orders and raw/RLE/ZIP/ZIP-predicted input streams are supported. Big-endian rich records share the PSD decoder. The distinct TIFF `MTrn` marker remains separate from PSD `Mtrn`. Saved alpha/spot channels, conflicting profiles/depths, malformed framing and unported records reject atomically instead of returning the preview.

Native Save/Save As and Photato `document.save`/`document.saveAs` now default to preserving supported TIFF layers. `effectiveSaveEncodingOptions.tiff.tiffLayers` reports this default; `saveEncodingOptions` retains requested choices. Explicit `tiffLayers:false` cannot flatten a layered document during ordinary Save. Save a Copy, downloads and resource-job TIFF outputs remain flattened by default; select Layers or provide `tiffLayers:true` to retain supported editable content. Successful saves remember their choices; Copy/download/failure/cancellation preserve document ownership and remembered settings.

| Photato option | Values | Behavior |
|---|---|---|
| `tiffLayers` | Boolean | Preserve supported editable TIFF content; ordinary Save defaults true, other output defaults false |
| `tiffLayerCompression` | `rle`, `zip` | Independent layer/mask compression, default ZIP; requires explicit `tiffLayers:true` |

These fields use the existing strict `options` schema for save commands (native Copy behavior is available through API downloads), `X-Photato-Export-Options` JSON for downloads, and `encodingOptions` for Photato jobs. For example, `{"tiffLayers":true,"tiffLayerCompression":"rle","tiffByteOrder":"littleEndian","tiffCompression":"zip"}` selects RLE layers with a ZIP TIFF composite. Omitted layered byte order is big endian, which supports the shared PSD rich records. Explicit little-endian output converts supported structures and preserves channel sample order; unqualified rich payloads fail before replacing files. Wrong types/enums/format or layer compression without explicit preservation returns400; unsupported representation returns422.

`documentTransfers.layeredTIFF` reports input/output support, separate input/output compression lists and bounds. No new route, permission or typed command is introduced. Both job interfaces can preserve TIFF input layers in PSD output. The pinned Adobe `TiffOutput` has no preservation or layer-compression field: its default TIFF output remains flattened, and Photato `encodingOptions` stays rejected422. Its inherited `layers` array selects export references; it is not a preservation boolean.

Classic TIFF output remains bounded to512MiB and1024 records including group markers. Existing upload/download/job budgets still apply. Little-endian rich adjustment/fill/vector/pattern/opaque blocks, PSB-style ImageSourceData, broader color modes/orientations, saved alpha/spot channels, re-emission of global user-mask display metadata (`LMsk`), Save Transparency/pyramids, Ask Before Saving Layered TIFF Files, exact Photoshop dialogs/defaults, full size/platform and Photoshop byte parity remain open. Synthetic independent fixtures and native round trips do not establish Photoshop2026 parity. See [layer evidence](TIFF_LAYER_REFERENCES.json).

## TIFF storage options (step144)

Native Save/Save As/Save a Copy and Photato save/download/action output share three additional TIFF fields. They are included in the same strict encoding schema, remembered per-document settings and capability/state descriptions as compression:

| Field | Values | Behavior |
|---|---|---|
| `tiffByteOrder` | `bigEndian`, `littleEndian` | Macintosh/IBM PC byte order for pixels and typed TIFF metadata |
| `tiffPixelOrder` | `interleaved`, `perChannel` | RGB(A) samples together or in separate channel strips |
| `tiffPredictor` | Boolean | `true` applies floating-point prediction to32-bit output with explicit `lzw` or `zip`; `false` disables it |

For example, `{"tiffCompression":"zip","tiffByteOrder":"littleEndian","tiffPixelOrder":"perChannel","tiffPredictor":true}` selects planar predicted Float32 TIFF. Wrong enum/type/format or prediction without LZW/ZIP returns400; a floating predictor on an integer document fails representation validation with422 without replacing a destination or adopting settings. TIFF fields cannot be applied to PNG/PSD/PSB/JPEG/native output. Omitted storage fields retain the established ImageIO encoder; requesting any storage field selects the shared native Swift strip writer, using None if compression is omitted. Options remain a complete set, not a patch. Successful ordinary saves remember them; Copy/download and failed/cancelled saves do not.

The strip writer preserves the existing integer associated-alpha and Float32 unassociated-alpha samples, ICC/XMP and supported typed metadata. Swift handles TIFF6 LZW, file/channel order and floating prediction; ZIP uses the macOS zlib library. Supported unassociated RGB/RGBA8/16/Float32 strips import directly when embedded and working RGB profiles match. Planar associated-alpha samples are assembled natively before the established CoreGraphics conversion; interleaved associated-alpha, tiled layouts and required profile conversion retain ImageIO/ColorSync handling. This repairs ImageIO’s observed NaN-alpha Float32 and fully opaque integer planar TIFF decoding for the supported same-profile paths.

`/v1/action-jobs` accepts these fields inside output `encodingOptions`. Adobe’s pinned `TiffOutput` has no equivalent storage fields: `/v2/execute-actions` rejects that Photato extension with422 and keeps its existing TIFF output behavior. Both interfaces still share the native editing/encoding engine, with two partial Adobe endpoints and six unimplemented endpoints. No new typed command or factory menu binding is claimed.

Historical step144 limits: RGB-only bounded flat TIFF,512MiB encoded input/output and existing document/API budgets. Layered TIFF, pyramids, JPEG-TIFF,16/24-bit floating point, broader alpha/color/profile coverage, full4GB and physical Intel/macOS14 qualification, Photoshop2026 dialogs/defaults and byte-identical Photoshop output remain open major requirements. Automated native controls and public Release callbacks do not establish live UI equivalence.

## Float32 TIFF preservation (step143)

TIFF saves, copies and document downloads now retain RGB32 linear floating-point pixels, transparency and the working RGB profile. The shared encoder supports None/LZW/ZIP without an SDR conversion. Native ordinary Save accepts a single representable full-canvas raster layer at RGB32; layered content still requires Save a Copy to flatten. Native controls show the supported depth and use the existing TIFF compression selector.

The existing `document.save`, `document.saveAs` and `GET /v1/documents/{id}/file.tiff` routes share that behavior and retain their permission/revision/busy/error contracts. Document uploads and native Open retain straight Float32 samples directly when the decoded colour space already matches the working space. Other source layouts and profile conversions use ColorSync. No new command, permission or request field is added; capabilities describe the expanded TIFF depth support.

Both `/v1/action-jobs` and `/v2/execute-actions` now accept `image/tiff` output from supported RGB32 PSD/PSB inputs. Adobe retains its pinned `TiffOutput` schema. Only Photato jobs accept `encodingOptions.tiffCompression`; desktop/shared-document output uses the same encoding options. Outputs remain isolated from open documents. PNG32 job output still rejects with an explicit PSD/TIFF alternative. Resource-job TIFF input remains unsupported; ordinary document uploads accept it.

Qualification covers finite HDR/negative/transparent samples, original Adobe linear and Apple linear RGB profiles, compression variants, independently constructed endian/orientation fixtures and real loopback API jobs. This is bounded sample/profile preservation, not complete Photoshop file-byte parity. At step143, layered TIFF and storage controls were still open; steps144–146 add the bounded support above. Broader alpha/layout/profile variants and full size/platform/live-UI qualification remain open. See [TIFF evidence](TIFF_FLOAT_REFERENCES.json).


## Recovery memory admission (step139)

Indexed recovery now checks estimated aggregate capacity before manifest reads, raster expansion and publication. This is an original Photato automatic-recovery policy: one quarter of physical RAM, clamped to256MiB–4GiB. It is not a Photoshop preference or a whole-process RSS limit. Existing open-document payload, resident history and conservative metadata/render allowances count toward the estimate; temporary workers, GPU allocations, drafts and general allocator overhead are not fully accounted. AppKit’s independent restoration and explicit Open/Open Copy retain their existing limits and are outside this admission policy.

`GET /v1/recovery` adds `lastDeferred`. Its nullable `operation` adds phase `accounting`, `memory` and `deferredByReason`. `memory` contains exactly `limitBytes`, `estimatedUsedBytes`, `availableBytes` and `metadataReadLimitBytes`. Reason counts contain exactly `aggregate`, `metadata`, `raster` and `workspaceGrowth`. These are the latest stable accounting snapshot and completed decisions, not a live process-memory monitor. Used capacity may exceed the automatic-recovery budget because already-open documents are retained. Responses expose counts and estimates without private names, file paths or contents.

Metadata reads are capped before allocation to the smaller of64MiB and one quarter of remaining capacity. Pre-decode allowance reserves four times the checked manifest size,64KiB of metadata overhead and a conservative canvas-render allowance; the remaining raster budget is capped at1GiB. Workspace/session signatures are checked after background accounting. Up to eight attempts, with cancellable20ms yields after changes, allow finite AppKit startup restoration to settle. Continued mutation returns409 without publishing stale accounting. A fresh post-decode estimate can defer an otherwise valid prepared document if capacity has changed.

Deferral preserves the complete recovery group, its registrations and backup bytes. It does not label a valid backup damaged or fall back to an older snapshot in that group. Smaller groups may still recover. Already-open groups are reported separately. The native results window and File Handling explain deferrals; close unneeded documents and retry, or use Review Backups for an individual independent copy.

`POST /v1/recovery/retry` still returns200 for a completed partial run: inspect `lastDeferred` and reason counts. Cancelled or unstable-workspace runs return409; revoked permission403. Existing operation cancellation, revision checks and separate recovery-management permission apply. No restored document is automatically shared. The existing routes and typed-command count are unchanged; Adobe v2 has no corresponding desktop recovery-admission endpoint. See [admission evidence](RECOVERY_MEMORY_ADMISSION_REFERENCES.json).


## Background indexed recovery (step138)

Indexed startup recovery and File Handling’s Retry Recovery now prepare complete snapshots off MainActor. Native progress shows records checked and offers Cancel. Documents already recovered remain open; cancellation leaves remaining backups registered for retry and resumes queued file-opening requests when recovery is idle, including immediately chained retries. Cancellation is cooperative and may wait for a decoder stage to finish. AppKit’s recovery factory still establishes document dirty/autosave state through a scoped prepared-read handoff.

Authenticated `GET /v1/recovery` adds nullable `operation`: `id`, `active`, `phase`, `totalEntries`, `completedEntries`, `cancellationRequested`, `canCancel`. Phases are `inspecting`, `decoding`, `publishing`, `completed`, `cancelled`, `failed`. Counters describe records checked, including failed/skipped entries; they are not a percentage of bytes decoded. No private document names, paths or contents are exposed.

`POST /v1/recovery/cancel` takes exactly `{"operationID":"<UUID>"}` with JSON Content-Type and **Allow recovery management**. It can cancel the active indexed recovery, including native startup. It returns200 with current state; `active` may remain true until the worker acknowledges. Unknown/inactive operation IDs return409; malformed bodies400, disabled permission403 and incorrect media type415. Authentication remains required.

`POST /v1/recovery/retry` retains its existing revision argument and waits for completion before returning200. Cancellation returns409; revocation returns403. Disabling recovery management cancels the retry owned by that API session; an unrelated native startup/manual recovery continues. Recovered documents are never automatically shared. State/capabilities expose the complete operation schema and limits.

Before publication, the coordinator rechecks snapshot context, archive identity, index bytes/revision, operation generation and permission. Source collisions and recovery groups are checked again after background work. Already-open groups are skipped; source collisions produce independent unsaved recovery copies. Missing files are rechecked before their records are pruned. Native saves/autosave/close and competing opening/maintenance are excluded while discovery runs. A document upload that spans a recovery generation cannot publish afterwards.

Full archive decoding, color validation, fingerprinting and source-format preparation are off MainActor. Bounded index metadata reads/writes, AppKit factory bookkeeping, document construction and window presentation still run on MainActor. Aggregate recovered-document memory and external AppKit restoration routes are not qualified by this increment. There is no corresponding Adobe v2 desktop recovery endpoint; no Adobe route is invented. See [background recovery evidence](BACKGROUND_RECOVERY_DISCOVERY_REFERENCES.json).


## Explicit recovery salvage (step137)

File Handling adds **Find Recovery Copies…**. This native Photato window scans the app’s private `Recovery/Archives` directory on demand, even if `Index.json` is unreadable. It never automatically adopts an unregistered or retired archive. A missing registration may represent deliberate cleanup. Scanning does not open documents, modify an archive or repair the index.

These routes use the existing separate, session-off **Allow recovery-backup access** permission, including GET. Every request also requires session authentication. They accept no arbitrary local paths and do not automatically share opened copies.

| Method and route | Exact JSON fields | Result |
| --- | --- | --- |
| `GET /v1/recovery/salvage` | None | Cached scan state |
| `POST /v1/recovery/salvage/scan` | `revision` |200, fresh scan state and new revision |
| `POST /v1/recovery/salvage/open-copy` | `revision`, `id` |201, fresh `documentID`, `shared:false` |
| `POST /v1/recovery/salvage/download` | `revision`, `id` |200, ordinary native11 file, at most128MiB |
| `POST /v1/recovery/salvage/reset-index` | `revision`, `confirmed:true` |200, state after preserving and resetting a damaged index |

POST requires `Content-Type: application/json` and exactly the listed fields. `revision` is this scan’s UUID, separate from the recovery index revision. `id` is an opaque scan-local item UUID; rescan before reusing an old item. Requests await completion. The capability object `recoverySalvage` includes complete request, result and state schemas, limits and error behavior.

State has exactly `revision`, `isBusy`, `isStale`, `canScan`, `canResetIndex`, `examinedEntries`, `maximumEntries`, nullable `lastError`, nullable `indexError`, and `items`. Item fields are `id`, `name`, `metadata`, `registration`, `bytes`, `canOpenCopy`, and `canDownload`. `metadata` is `current`, `legacy`, `none`, or `unverified`; it describes recovery metadata, not full image-data integrity. `registration` is `registered`, `retired`, `unregistered`, or `unknown` when the index is unreadable. Names are disclosed only with backup permission. Paths and bookmarks are not returned.

The worker enumerates immediate children only, with a limit of1024 total directory entries, including skipped files. Only regular `.photato` files within the native file-size limit are listed. Symlinks and subdirectories are not followed. Excess entries fail without publishing a partial scan. Root, archive-directory and index metadata must remain unchanged; file identity, size, mtime and ctime are checked around inspection/copy reads. External filesystem changes may only become visible in cached state when the next operation checks them. These checks do not provide filesystem compare-and-swap against non-cooperating writers.

Open Copy, native Save Copy and download fully decode the document in a background task. Current or legacy provenance is discarded; damaged recovery metadata can still yield a copy if the document data decodes correctly. Corrupt document data rejects. Open Copy assigns a fresh document ID while preserving layer/content values, marks it unsaved and adopts no source or recovery association. Save Copy and download use the same ordinary native11 serialization. The native save chooser refuses the private recovery folder, known original sources and open-document destinations.

**Reset Damaged Index** requires a fresh scan, all documents closed, and an unreadable regular index of at most2MiB. Its native confirmation or API `confirmed:true` authorizes preserving the exact old index under a unique name in the private recovery directory, then atomically writing an empty valid index. Backup archives and original files stay unchanged. Existing archives remain available as manual copies and are not re-registered. New automatic-recovery registrations can then proceed normally. An interruption before the new index commits leaves the old damaged index; after commit it leaves an empty index. A failed attempt may leave an additional preserved index copy. There is no registration Undo action. A valid, symlinked, missing or oversized index cannot be reset through this operation; oversized and symlinked indexes can still allow archive scanning.

The shared maintenance coordinator excludes competing native opening/closing, discovery, autosave and import publication. Scan revision, filesystem state, cancellation and API permission are rechecked before returning contents or creating documents. Disabling backup access while a read runs prevents publication. Reset has no suspension between its final validation and commit; once committed, the filesystem change is not rolled back by later permission changes.

Errors:400 malformed fields/UUID/confirmation;401 authentication;403 backup permission disabled/revoked;404 unknown item or route;409 busy/stale/cancelled, including open documents preventing reset;415 media type;422 scan/index/output limits, read/decode or reset failure. The twenty typed document commands remain unchanged. Adobe v2 has no corresponding desktop salvage route; its two partial and six unimplemented endpoints remain separately tracked.

This scan covers Photato’s current private Archives folder. Discovery in other legacy locations, fully responsive startup restoration, supported-platform/sandbox/power-loss qualification and live Photoshop/UI parity remain open. See [salvage evidence](RECOVERY_SALVAGE_REFERENCES.json).

## Recovery backup maintenance (step136)

File Handling now offers **Review Backups…**, opening a Photato-specific recovery window. It groups index entries by recovery document, shows availability and record capacity, and provides Open Copy, Save Copy, Move to Trash, Forget Record, and Remove Missing Records. This is a native recovery-management affordance; it is not a newly observed Photoshop factory menu command.

The existing recovery counts/retry permission remains unchanged. A separate **Allow recovery-backup access** toggle, off each API session, authorizes backup filenames/content, independent recovered copies and explicit cleanup. No route accepts arbitrary local paths. All routes require session authentication; GET also requires this new permission.

| Method and route | Exact JSON fields | Result |
| --- | --- | --- |
| `GET /v1/recovery/backups` | None | Cached inspection and current index capacity/state |
| `POST /v1/recovery/backups/inspect` | `revision` | Refresh metadata inspection; return state |
| `POST /v1/recovery/backups/open-copy` | `revision`, `id` |201 with a fresh `documentID` and `shared:false` |
| `POST /v1/recovery/backups/download` | `revision`, `id` |200 with an ordinary native11 document |
| `POST /v1/recovery/backups/trash` | `revision`, `id`, `confirmed:true` | State after retirement, native Trash and index cleanup |
| `POST /v1/recovery/backups/forget` | `revision`, `id`, `confirmed:true` | State after removing this group's registrations |
| `POST /v1/recovery/backups/remove-missing` | `revision` | State after reclaiming missing inactive registrations |

POST bodies use `Content-Type: application/json`; unknown fields reject. `revision` is the current recovery-index UUID; `id` is a known recovery-group UUID. These operations await their work before replying. Clients may read state concurrently, but another maintenance operation rejects while one is active.

State contains exactly `revision`, nullable `inspectedRevision`, `isPersistent`, `isBusy`, `isStale`, `canInspect`, `entryCount`, `maximumEntries`, `availableEntries`, nullable `lastError`, nullable `loadError`, and `items`. The index limit is512 entries; interrupted intents can temporarily occupy more than one entry for a group. Each item contains `id`, `snapshotID`, `name`, `registration` (`intent`, `ready`, `retired`), `status` (`available`, `missing`, `invalid`, `unavailable`), nullable `bytes`, nullable ISO8601 `modifiedAt`, `isOpen`, `canOpenCopy`, `canDownload`, `canTrash`, and `canForget`. Inspect after mutations or external changes when `isStale` is true. The `/v1/capabilities.recoveryBackups` object publishes complete schemas, routes, behavior and limits; `recoveryBackupsEnabled` reports the permission.

Inspection chooses a matching committed snapshot over a newer interrupted intent. **Available means matching metadata**, not proof that the entire document decodes. Open Copy and download fully decode off the main actor and recheck the index/session before returning content. Open Copy retains all layer/content values but assigns a fresh document ID, marks the copy unsaved, and adopts neither the original source association nor the backup's recovery registration. It does not share the document automatically. Native Save Copy and API download produce the same ordinary native11 serialization without private recovery context; download is limited to128MiB. Native Save Copy refuses the registered original and private recovery locations as destinations.

Trash requires an inactive group with matching archive identity and metadata. The app atomically retires the matching record before a coordinated `FileManager` move to Trash, then removes the registration. If a move fails or the process stops, a retired record/remaining archive or a missing retired record may remain. Startup discovery can prune the missing record; Refresh and Remove Missing Records also support review/cleanup. Once the move begins, registration cleanup finishes even if API permission ends; a revoked request then returns403 instead of exposing state. Completed filesystem effects are not rolled back. The native dialog explains the effect before confirmation.

Forget Record removes the group's index entries, stopping automatic recovery through that index, while leaving archive bytes untouched. It is useful for unrecognized or unavailable backups but has no registration Undo operation. It requires explicit confirmation in the native window or `confirmed:true` in the API. Remove Missing Records rechecks absence and removes only inactive groups without deleting a file. All cleanup protects groups still used by open documents. Maintenance excludes competing native opening/closing, recovery discovery, file commands and autosave writes.

Errors:400 malformed fields, UUID or confirmation;401 authentication;403 disabled/revoked backup access;404 unknown group/route;409 busy, stale or cancelled operations;415 media type;422 read/decode/output-limit/index/Trash failure. Errors expose no original paths or bookmarks. External index changes reject instead of overwriting them.

These six operations add application-level API routes; the20 typed document commands remain unchanged. Adobe's pinned v2 contract has no desktop backup-maintenance equivalent, so its two partial/six unimplemented endpoints remain independent. Index reconstruction, orphan/legacy migration, full startup responsiveness, filesystem compare-and-swap guarantees, supported-platform/sandbox/power-loss qualification and live Photoshop UI parity remain open. See [recovery maintenance evidence](RECOVERY_MAINTENANCE_REFERENCES.json).

## Recent documents (step135)

Native **File > Open Recent** lists successfully opened or saved local files, newest first, with **Clear Recent File List**. File Handling adds **Recent File List Contains**, accepting integers from0 through100. The current default20 is provisional pending live Photoshop2026 verification. Decreasing the limit trims the oldest records;0 clears history and stops recording. Clear removes references only and retains the limit. Failed/cancelled opens, unsaved API uploads, recovery-only opens and Save a Copy do not add records. Reopening an already-open source preserves its document identity and unsaved edits.

The optional API has a separate **Allow recent-file access** permission, off at every session start and revoked when the server stops. Even listing requires this permission because filenames may be private. No route accepts arbitrary local paths or exposes stored bookmarks. All routes also require the existing session authentication:

| Method and route | Exact JSON request | Result |
| --- | --- | --- |
| `GET /v1/recent-documents` | None | Current recent state |
| `POST /v1/recent-documents/limit` | `{"revision":"UUID","limit":20}` | State after atomic limit/history update |
| `POST /v1/recent-documents/clear` | `{"revision":"UUID"}` | State after clearing references |
| `POST /v1/recent-documents/open` | `{"revision":"UUID","id":"RECENT_ENTRY_UUID"}` |202 with `operationID`, `statusPath` and `shared:false` |

POST requests require `Content-Type: application/json`; unknown fields reject. State contains exactly `revision`, `limit`, `isPersistent`, `entries`, `canOpen`, `canManage`, nullable `loadError` and nullable `lastWriteError`. Each entry contains only `id` and `name`. Use the recent-list revision, which is separate from the recovery-preference revision. GET capabilities publishes the complete request/result/state schemas under `recentDocuments`, plus `recentFilesEnabled`.

Open resolves a known record and uses the shared native background coordinator. Poll `/v1/document-opening` for completion; an accepted202 may subsequently fail, for example when the source is missing. List revision, session and permission are rechecked before publication. Disabling recent-file access cancels that session's pending reopen; completed documents remain open. The opening cancel route accepts the active operation owned by this enabled recent-file session even without document-transfer permission. Reopening does **not** automatically share a document: clients must separately obtain ordinary document sharing to read or edit its content.

Errors are400 for malformed fields, UUIDs or limits;401 for authentication;403 for disabled permission;404 for missing IDs/routes;409 for busy/stale requests or externally changed settings;415 for media type;422 for unreadable settings, resolution or persistence failure. Opening failures after202 appear in the sanitized opening state. Busy checks include pending native opens, closing, recovery discovery and file operations.

The bounded atomic File Handling archive now writes version2 and reads versions1–2. Legacy version1 settings retain recovery values and gain empty recent history/default20. Older readers reject version2 rather than discard its new fields. Successful image operations remain successful if updating history fails; prior settings/history survive and `lastWriteError` reports the problem. External settings changes reject further writes; restart reloads that external state. Canonical URLs deduplicate records; bookmarks support relocation where macOS can resolve them. Sandbox, disconnected-volume and authorization changes can require reopening through File > Open.

These four application-level routes leave the20 typed document commands unchanged. Adobe's pinned v2 contract has no desktop recent-file/settings equivalent, so no Adobe route is invented; its coverage remains two partial and six unimplemented endpoints. Dock/system recent lists are not integrated by this change. Live menu/default/accessibility, full Finder behavior, sandbox and physical Intel/macOS14 qualification remain open. See [recent-document evidence](RECENT_DOCUMENTS_REFERENCES.json).

## Document opening (steps134–135)

File > Open now offers **Show: All Readable Documents / All Documents** and a supported **Format** selector. On macOS Adobe places format selection in Open; the separate Open As command is Windows-specific. The native worker reads and fingerprints each local file off the main actor. Actual native10/11, PSD/PSB and supported raster containers determine decoding independently of the filename. Explicit format mismatches reject instead of falling back. Already-open documents retain their identity and unsaved edits. Batches proceed after a per-file error; cancellation prevents the current read from publishing and leaves earlier successful documents open. A decoder may finish its current non-interruptible work before cancellation completes.

API uploads use the same format detector and validation before the existing shared decoder:

- `POST /v1/documents/import` accepts optional `X-Photato-Open-Format`: `automatic`, `photato`, `psd`, `psb`, `png`, `jpeg`, `tiff`, `heic`, `bmp`, `gif`.
- `application/octet-stream` is accepted only with that header. Existing supported Content-Types still work. Without the header, legacy Content-Type routing is unchanged. `automatic` detects the actual container; explicit formats validate it. Detection is only routing: full decoding and resource limits still apply.
- Unknown format values return400; mismatches or corrupt input return422; unsupported media types return415. A successful import returns201 and creates a shared, unsaved document. Native archives retain their stored identities/name; ordinary image decoding creates new identities. Existing transfer permission, session authentication, eight-share and input/memory limits remain.
- Uploads reject409 during a native opening or closing operation. Publication also rejects if either lifecycle operation started and finished during decoding, or if sharing/transfer/session permissions changed.

Authenticated `GET /v1/document-opening` returns exactly `active`, nullable `operationID`, `cancellationRequested`, `total`, `opened`, `alreadyOpen`, `failed`, `canCancel`, `queuedFiles` and nullable `lastError`. Batch counts/error concern the current or most recent native opening operation; `queuedFiles` counts pending requests behind it. Errors are sanitized. Status exposes no file names, paths or pixels; reading it requires no shared document.

`POST /v1/document-opening/cancel` requires `Content-Type: application/json`, exactly `{"operationID":"UUID"}`, and the native **Allow document transfers, Revert and opening cancellation** permission, or ownership of the active recent-file reopen under the separate enabled recent permission described above. Both permissions start disabled each API session. Transfer permission can cancel any active native opening operation, including unshared local files, but never closes documents already opened. Missing permission returns403, malformed fields400, stale/inactive IDs409, and wrong media type415. Success returns200 with updated state; `active` may remain true until the worker finishes. Cancellation does not revoke or stop an API upload; existing upload session/permission guards govern that separate operation.

Public AppKit Open calls, including document URLs delivered by LaunchServices, now queue behind startup recovery and active reads. Up to1000 requests may wait in the queue. Each request receives exactly one main-thread callback, including unstarted files in a cancelled batch. Later arriving batches have distinct operation IDs and survive cancellation of an earlier batch. Requests waiting for startup recovery do not yet have an active operation ID. Close/Quit and API uploads reject competing queued opens. Process checks cover three LaunchServices inputs after one recovered document, without an extra blank document; full live Finder/platform behavior remains unqualified.

`GET /v1/capabilities` publishes `documentOpening` with supported formats, upload-header/status/cancellation schemas, state effects and limits. These application-level routes do not add typed document commands; that count remains20. Adobe v2 has no corresponding live file-dialog/cancellation endpoint, so its resource-job contracts remain unchanged (two partial, six unimplemented endpoints).

Camera Raw/PDF/EPS/video import options, complete color-policy dialogs, and full sandbox/platform/live UI parity remain open. Native geometry and automated process probes are recorded separately from live verification. Independently decoded raster models can contain semantically equal ImageIO property lists with different binary dictionary ordering; pixel/model comparisons do not establish universal byte-identical outputs.

## Document closing and Quit (step133)

The native single-document, window, **Close All**, **Close Others** and Quit paths share one serial coordinator. Modified documents use Save, Don’t Save or Cancel, with Apply to All for a batch. Earlier accepted closes remain closed if a later document is cancelled. Save uses the existing native persistence path and format/source checks. Failed/cancelled saves keep the document open. Exact Photoshop prompt/layout parity remains unqualified.

The optional API adds application-level routes, distinct from the20 typed document commands:

- Authenticated `GET /v1/document-closing` returns `revision`, `openDocuments`, `enabled`, `canStart` and nullable `operation`.
- `POST /v1/document-closing` requires **Allow document closing and Quit** in the native API window, `Content-Type: application/json`, and exactly `revision`, `scope`, `mode`, plus `sharedDocumentID` when scope is `document` or `others`. Scope `all` or `quit` forbids that extra field.
- Modes are `review` (native prompts), `discard` (explicit loss of unsaved changes), and `save` (automatic saving). `save` additionally requires local document-saving permission and every modified target to be shared and already associated with an eligible existing source. Use `document.saveAs` first or choose `review` for unsaved/conflicted sources.
- A successful start returns202 with the queued operation. Work begins after successful response transmission. Failed transmission or revoked permission cancels queued work. Poll GET while the app runs; a successful Quit ends the API server. Only the latest operation is retained.
- `POST /v1/document-closing/cancel` accepts exactly `{"operationID":"UUID"}`. It can cancel only the currently active operation started by this API session. It dismisses its own prompt/save panel; an in-progress coordinated save finishes. Saved files and earlier closes are not rolled back.

`operation` contains `id`, `scope`, `mode`, `phase`, `total`, `closed`, `cancellationRequested`, nullable `error`, and `canCancel`. Phases are `queued`, `reviewing`, `saving`, `closing`, `completed`, `cancelled`, `failed`. Native window-close state can report scope `window`; API clients cannot request that scope. Shared document state adds nullable `closeOperationID`. Capabilities publish request/result schemas, behavior/limits and `documentClosingEnabled`.

This separate permission is application-wide: **all/others/quit can close unshared documents**, and discard can lose their unsaved changes. It starts off and is revoked when the API stops. Public status exposes counts, opaque revision/operation IDs and sanitized errors, without unshared names, paths or pixels. A revision binds the current document set and content/association state. Target mutations, new documents, source/save failures and revoked sharing/permissions stop remaining work. Concurrent close operations, recovery discovery and target API mutations are refused.

Errors:400 malformed fields;401 authentication;403 missing closing/saving permission or required sharing;404 missing shared document/route;409 busy/stale/unavailable or Save As required;415 wrong media type. Accepted operations report subsequent failures in their state. Adobe’s pinned v2 contract has no live-desktop Close/Close Others/Quit route; no Adobe route is invented. Its coverage remains two partial and six unimplemented operations.

## Independent recovery discovery (step132)

Production recovery snapshots now use a private `Application Support/Photato/Recovery/Archives` location independent of the original folder. An atomic bounded index registers an intent before writing the archive, then marks the snapshot ready. Each archive binds the recovery group, random snapshot token, document identity and source association. Startup supplements AppKit restoration by inspecting indexed archives, fully decoding valid candidates, and avoiding already-open recovery groups. When the original is already open, recovery creates a separate unsaved copy. Invalid/unavailable backups remain untouched; missing entries can be pruned. Normal Save/close retirement prevents intentional closures from reopening through the index. Legacy archives remain readable; ordinary saves/copies/downloads omit recovery context.

File Handling adds **Retry Recovery**, counters and sanitized errors. The optional API exposes the same discovery implementation:

- Authenticated `GET /v1/recovery` returns `revision`, `isPersistent`, `registeredCount`, `isDiscovering`, `canRetry`, nullable `operation` (step138), `lastDiscovered`, `lastAlreadyOpen`, `lastMissing`, `lastInvalid`, `lastUnavailable` and nullable `loadError`, `writeError`, `discoveryError`.
- `POST /v1/recovery/retry` requires JSON with exactly `{"revision":"<current UUID>"}` and the native **Allow recovery management** permission. This separate permission starts off and is revoked on stop/restart. Recovery opens native documents but does not share them with API clients.
- Invalid JSON/fields return400; authentication401; disabled/revoked permission403; busy/stale/external-index changes409; wrong content type415; recovery failures422. Permission and index generation are rechecked after asynchronous inspection. Retry completes discovery and full image decode; original-source verification may still report `checking`.
- Shared-document state adds `recoveryRegistration`: `status` (`none`, `intent`, `ready`, `retired`, `failed`), `isPersistent` and nullable `lastError`. The six-field `recovery` and four-field `recoverySource` objects remain unchanged. Capabilities include discovery request/state schemas and `stateSchemas.recoveryRegistration`.

The API reports counts and sanitized errors, without source paths, filenames, bookmarks or contents. Index limits are512 entries and2MiB; optional archive context stays bounded at128KiB. Desktop and API use the same native decoder and source-verification policy. Adobe v2 has no corresponding desktop recovery endpoint; its two partial/six unimplemented operations and the20 typed Photato document commands remain unchanged. Full platform, large-document, power-loss and live UI qualification remain open. [Step132 evidence](RECOVERY_DISCOVERY_REFERENCES.json) distinguishes automated tests and process interruption from live interaction.


## Recovery source identity (step131)

Native recovery archives now retain bounded local source information: original format, format-specific Save As review, volume/file identity, a SHA-256 content fingerprint and a bookmark when available. This optional field shares the native archive's manifest integrity check and atomic publication. It is absent from ordinary saves/copies and API downloads. Ordinary Open/uploads read the image but never adopt embedded source information as a file association.

Document state adds `recoverySource`: `status` (`none`, `checking`, `unchanged`, `moved`, `changed`, `replaced`, `missing`, `unavailable`, `unverified`), `isRecovered`, `hasRecord` and nullable `originalFormat`. No paths, bookmarks or hashes are exposed. The existing six-field `recovery` object is unchanged. `/v1/capabilities` includes the corresponding `stateSchemas.recoverySource` and `recoverySource` policy/limitations. No new command, route or permission is introduced.

Background verification initially blocks competing file commands/API mutations with409. A verified unchanged or moved original resumes ordinary Save unless its format already requires review. Save rechecks the recovered original after encoding and before handing the output to AppKit. Changed/replaced/missing/unavailable or unverifiable originals require explicit Save As; recovered source conflicts return409. Save/Save As and Revert refresh the local source record without adding an extra history edit. Existing sharing, revision, busy and permission guards remain in force.

Two limits are explicit: Foundation can resolve an occupied old path to its replacement, which the independent fingerprint refuses; automatic rediscovery of the moved original in that situation needs further work. In the owned crash probe, AppKit did not automatically enumerate the backup of a deleted original. Its archive remained recoverable through the explicit recovery factory, but automatic discovery/registration remains an open D02 requirement. These checks also do not provide a filesystem compare-and-swap guarantee. Large-document capture cost, sandbox entitlements, network/removable filesystems, physical Intel/macOS14 and live UI still need qualification.

Adobe v2 defines no corresponding live desktop recovery-source operation; its wire contracts and two-partial/six-unimplemented coverage remain unchanged. See [source recovery evidence](RECOVERY_SOURCE_REFERENCES.json).

## Atomic persistence (step130)

Native recovery, recovery-settings writes and local Save/Save As/Save a Copy now share the checked file writer. Raster output joins native/PSD/PSB output on this path. It retains the parent directory for relative staging, rename and cleanup, supports folders that grant traversal/write without listing, and checks destination/parent/staging identity before publication. Cancellation, short writes, interrupted system calls and storage failures use the existing error paths. Cleanup checks the private file’s inode and preserves an observed replacement at that name.

Before publication, the writer completes `fsync` and requests `F_FULLFSYNC`. If the latter is unsupported (`EINVAL`, `ENOTSUP` or `ENOSYS`), it retains the successful `fsync` result; actual I/O and space errors reject publication. This is a pre-publication file-flush policy, **not a guarantee that a directory entry or device survives power loss**. Filesystem identity checks are not compare-and-swap operations; full external coordination, network filesystems and supported-platform durability remain under qualification.

`GET /v1/capabilities` adds `atomicPersistence` with scope, publication/synchronization/cleanup/error policy, unsupported full-sync codes, the64KiB maximum write size and limits. Recovery and recovery-preference capabilities point to this shared policy. Existing routes, request/result schemas, document state,20 typed commands and permissions remain unchanged. Recovery errors still return422 and expose `lastWriteFailed`; prior backup/content/history survive pre-publication failures and a later retry can succeed. Settings-write failures preserve disk/model/revision/timer before publication. Neither API download bytes nor Adobe v2 wire contracts change; Adobe coverage remains two partial and six unimplemented endpoints.

Step155 adds `atomicPersistence.visibility`: `newFileHiddenFlag: false`, `preservesExistingHiddenFlag: true`, `preservesOtherStagingFlags: true`, and a textual `policy`. The writer normalizes macOS `UF_HIDDEN` through the retained staging descriptor before synchronization, preserving intentional destination visibility and unrelated staging flags. A dot-prefixed destination remains hidden by its filename. Interrupted flag updates retry; actual flag errors or observed visibility changes before publication reject without replacing the prior destination. External metadata changes after validation remain outside the guarantee. Native Save and Photato local save commands share this behavior. Downloaded image bytes and both action-job contracts remain unchanged; Adobe v2 has no host-file visibility parameter or new endpoint for this repair. Step155 qualification passes native/HTTP persistence and both existing action-job output regressions; see [visibility evidence](FILE_VISIBILITY_REFERENCES.json).

See [atomic persistence evidence](ATOMIC_PERSISTENCE_REFERENCES.json). Full Photoshop parity and D02 remain open.


## Recovery preferences (step129)

Photato > Settings… > File Handling… opens recovery settings with OK and Cancel. Recovery starts enabled at a ten-minute interval. The selector offers5,10,15,30 and60minutes; exact Photoshop2026 dropdown/layout/transition parity still needs live qualification. Settings persist separately from images in the app’s recovery-settings file. Committing updates the timer and asks AppKit to schedule already-dirty documents, without creating an image edit or Undo entry. Disabling blocks automatic recovery-save entries but keeps prior backups and explicit `document.autosave` available. Active file operations reject preference changes; read/write errors and external settings changes preserve current values and the existing file. Cancel discards the window draft, and a concurrent API change makes an older native draft stale.

Authenticated `GET /v1/preferences/recovery` returns application-wide state without requiring a shared document: `revision` (UUID), `enabled`, `intervalMinutes`, `effectiveIntervalSeconds`, `canUpdate`, `isBusy` and nullable `loadError`. The configured interval remains available while disabled, when the effective interval is0.

`POST /v1/preferences/recovery` uses `Content-Type: application/json` and exactly this body:

```json
{"revision":"CURRENT_PREFERENCES_UUID","enabled":true,"intervalMinutes":5}
```

The native API window’s **Allow recovery preference changes** permission must be enabled. It starts off and turns off whenever the API stops. This is separate from document-sharing and local-save permission because recovery settings affect all documents. Updates require the current preference revision; document revisions are independent. The response is the current preference state after successful persistence and scheduling. A no-op keeps the preference revision. No settings file path is accepted or exposed.

Errors:401 invalid/missing session token;403 preference-write permission off;400 malformed/unknown fields, invalid UUID, non-boolean enablement or an unsupported/non-integer interval;409 stale revision, external settings change or busy file operation;415 unsupported media type;422 unreadable settings or persistence failure. Existing same-origin/host/framing/body limits remain enforced. `/v1/capabilities.recoveryPreferences` publishes routes, request/result schemas, defaults and lifecycle/error policy; `preferenceChangesEnabled` reports the current session permission.

The20 typed document commands and six-field document `recovery` state remain compatible. This adds two HTTP methods on one application preference path, with no invented Adobe route. Adobe v2 still has two partial endpoints and six unimplemented endpoints. Exact supported-platform timing, live native/Photoshop settings UX, complete File Handling and other preference categories remain open. See [recovery preferences evidence](RECOVERY_PREFERENCES_REFERENCES.json).

## Background recovery writing (step128)

Recovery now captures an immutable document value on the main actor and writes its native version11 archive on AppKit’s background writer. The writer releases AppKit’s interaction block before serialization. Native edits can continue while a scheduled backup is writing; those edits are not part of the captured snapshot. Explicit generation accounting retains `hasUnautosavedChanges` when edits or Undo happen during writing, because this platform’s legacy autosave path resets its change count without invoking the change-token callbacks. A subsequent automatic backup captures the later committed content. Undo to a clean document can instead cause AppKit to remove an obsolete backup.

The same `document.autosave` command still waits for AppKit completion and returns current state. A successful response can contain `recovery.hasUnautosavedChanges: true` if later edits exist. `isWriting` remains true through AppKit completion. State GET requests remain available while serialization runs; API mutations and competing file operations reject while recovery is busy. Direct document replacement rejects, direct close is deferred until backup completion, and automatic backups defer during other file work. Sharing revocation prevents returning document data even if the already-started backup completes. Failure preserves prior backup bytes and current edits, exposes `lastWriteFailed`, and permits retry.

Capabilities add `backgroundWriting`, `concurrentEditing` and `fileLifecycle` descriptions. The six-field recovery state schema and all20 typed commands remain compatible. There is no new route or invented Adobe operation: the published Adobe v2 coverage remains two partial endpoints and six unimplemented endpoints. Desktop and HTTP share the native recovery implementation.

Focused regressions and disposable production-delegate processes qualify concurrent edits, follow-up backups, abnormal termination/relaunch, cleanup, busy/stale/revoked requests and injected out-of-space failure. The bounded Debug timing fixture is four1024×768 RGB32 layers (48MiB raw pixels); it is not a multi-GB, Release, physical Intel or peak-memory qualification. A repeat verification exposed metadata timestamp changes after saving. Native file reads now retry the entire read once with a fresh descriptor when only that timestamp changes; each attempt retains file-identity and archive-integrity validation. Replacement, size/modification changes, corrupt archives and repeated metadata churn still fail. This shared read behavior also applies to native desktop/API file import and recovery; it changes no API schema or error envelope. Full disk-full/interrupted-write/power-loss durability, original-file identity/bookmarks, recovered Undo history, window/tab layout and live Photoshop presentation remain open. Step129 above adds interval preferences; complete preference parity remains unqualified. See [background recovery evidence](BACKGROUND_RECOVERY_REFERENCES.json).

## Recovery autosave (step127)

The configured native document controller now schedules recovery every600seconds. AppKit owns scheduling and recovery registration; this is a minimum delay, not a guaranteed write deadline. Native version11 snapshots contain committed document content. They preserve the explicit Save source, modified state and current in-process history, and do not commit unfinished text/number fields. Recovery after relaunch restores content and modified state, **not Undo history**. AppKit may store snapshots beside a saved original or in its autosave directory.

The Photato registry now contains20 typed commands. An authenticated shared document can request the same snapshot path without authorizing arbitrary local file writes:

```json
{"command":"document.autosave","revision":"CURRENT_REVISION","parameters":{}}
```

Post to `/v1/documents/{id}/commands`. It waits for AppKit completion and returns current document state. An unchanged document may be a no-op. Existing session authentication, active sharing, revision and busy guards apply; unknown parameters400, missing share404, stale/busy/revoked409, shared-document limit413 and write failure422. Automatic recovery is available with the API off. Separate explicit-local-save permission is unnecessary for an AppKit-managed backup; no path is accepted or returned. A backup already underway may finish if sharing is revoked, but the request cannot return document data afterward.

State adds `recovery` with boolean `enabled`, numeric `intervalSeconds`, and booleans `hasSnapshot`, `hasUnautosavedChanges`, `isWriting`, `lastWriteFailed`. Capabilities publish `recovery` and `stateSchemas.recovery`. `hasSnapshot` reports AppKit’s registered URL, not an ongoing integrity scan. Source-associated recovered documents retain their format and require explicit Save As review before replacing an original, because the backup does not retain its pre-crash file identity. Missing originals remain recoverable.

The bounded process test proves automatic snapshot → abnormal termination → fresh-process reopening for unsaved/native/PSB fixtures, exact content, original-format association, cleanup on close and clean startup. It does not establish full power-loss/disk-full durability, every format/OS/session scenario, preserved window/tab layout, large-document responsiveness or Photoshop recovery UX/preferences parity. Interval preferences UI remains open. The synchronous serialization limitation recorded at step127 is addressed by the bounded step128 background-writing work above. Adobe’s pinned v2 contract has no corresponding live-desktop recovery endpoint, so no Adobe route is invented. See [recovery evidence](RECOVERY_REFERENCES.json).



## Cancellable history navigation (step126)

`history.undo` and `history.redo` retain their existing request envelopes. Both native and HTTP callers prepare a value-copy session off the main actor, then publish it only after cancellation, session-mutation, document-lifecycle, render-revision and API-sharing checks pass. HTTP waits for completion and returns the existing document state. At step126, the API advertised19 typed commands, including `history.cancel` with one required UUID parameter, `operationID`.

Document state adds `historyOperation` with `active`, nullable `id`, nullable `direction` (`undo`/`redo`) and `cancellationRequested`. To cancel, submit the current document revision and the active operation ID to the existing commands route. A200 response acknowledges the request; the operation stays active until its worker finishes. A malformed ID returns400; a stale revision, ended/different operation, cancellation or rejected stale completion returns409. Other edits return409 while history is busy. Empty-stack Undo/Redo remains a successful no-op. `canUndo`/`canRedo` describe stack availability; `historyOperation.active` describes whether navigation is currently in progress.

Native Cancel/Escape and the API cancellation command target the same worker. Revoking a share or stopping the API cancels history started through that share; native history is not cancelled merely because API access ends. Closing/replacing a document invalidates pending and queued native navigation. Failed/cancelled navigation does not change content, stacks, dirty state or revision. Native History-panel jumps perform individual Undo/Redo transitions; cancellation preserves transitions already completed. A client can use the same sequence of existing Undo/Redo commands.

While preparation is active, `historyStorage` reports the last committed accounting snapshot, avoiding the scratch-write lock. `/v1/capabilities` includes the operation schema and `historyNavigation` completion/cancellation/conflict/accounting policy. Progress is indeterminate; no byte-progress or timing guarantee is claimed. Core algorithms, pixel results, disk limits, archive versions and the Adobe-compatible endpoints remain unchanged. Snapshot final-release cleanup and rendering/active-document memory still need large-document qualification. Live factory-menu, progress-overlay and cancellation checks await an unlocked Mac.

### Native archive versions and streaming (step124)

Native desktop Save/Copy and autosave leaf writes use portable version11 with indexed, SHA256-checked raster/selection blobs. Open/Revert and extensionless recovery-file reads use a retained file descriptor with physical reads capped at64KiB. The manifest, selection and active document remain resident; full paging, multi-GB files and crash/relaunch recovery are still unqualified. Existing binary-plist archives1–10 continue to open. Older Photato versions cannot open version11 files; existing files change representation only on save with the new app.

Both `file.photato` and `file.pcswift` **continue to return identical version10 bytes by default** for existing clients. Set `X-Photato-Archive-Version: 11` on either native download route for the same version11 bytes as desktop Save a Copy. Explicit `10` is also supported. Invalid values, or this header on a non-native download, return400. Upload accepts both encodings without a new header. Existing authentication, transfer limits, revision/busy/stale guards and failure envelopes are unchanged. `documentTransfers.nativeArchives` publishes read/write versions, the default download version, header schema, integrity and limits; existing `float32Storage.nativeArchiveVersion` remains10 and additive `nativeArchiveWriteVersions` lists10/11.

The Adobe-compatible API retains its existing PSD contracts and shared Swift engine; no Adobe-native archive route is invented. See the [format specification](NATIVE_ARCHIVE_FORMAT_11.json) and [verification record](NATIVE_ARCHIVE_STREAMING_REFERENCES.json).

## History storage and failures (step123)

`history.undo` and `history.redo` retain their existing empty-parameter command contract and revision/busy checks. Desktop and HTTP navigate the same native history transaction. Old snapshots can spill to private, SHA256-checked scratch files rather than being silently dropped by the RAM payload limit. A failed spill or restore returns HTTP422 without changing document content, history stacks, revision or modified state; stale/busy remains409 and a restored document exceeding API limits remains413. HTTP failures do not open desktop error alerts.

Document state adds `historyStorage`: nonnegative integer `undoStates`, `redoStates`, `spilledStates`, `residentPayloadBytes`, `reusableCurrentRasterBytes`, `sharedScratchBytes`, `residentPayloadLimitBytes`, `scratchLimitBytes` and `cleanupFailures`. `/v1/capabilities` publishes their schema and the storage/failure/lifetime policy. Resident payload counts each shared raster Array once beyond the current document and conservatively estimates other payloads; it excludes index/allocator overhead and is not an RSS limit. Shared scratch bytes account for owned blob lengths across value-copy sessions, not filesystem block allocation. The current defaults remain40 history states,256MiB resident history payload and4GiB scratch; these are development limits, not a claim of Photoshop factory preference parity.

History restoration reuses verified tile arrays from the current restored document. `reusableCurrentRasterBytes` describes buffers already shared with current pixels, not extra history memory. The reuse index retains only the current restoration and is cleared by edits; subsequent restores still verify each owned scratch blob before reusing an array. `/v1/capabilities.historyStorage` advertises this policy. Value-copy sessions remain independent through native COW storage. Shared engine transactions release temporary Foundation coding objects at each edit/Undo/Redo boundary, including calls from API/jobs without an AppKit event-loop drain. This does not impose a process-RAM cap or make navigation asynchronous.

Scratch files are ephemeral, owned by live snapshots, and removed on normal last-owner release. They are neither recovery files nor portable native archives; abnormal process termination can leave private temporary storage. Current document pixels still reside in memory. Undo/Redo and scratch I/O remain synchronous; configurable drives, active-document paging, recovery, snapshots/nonlinear history/Fade/purge and full large-file qualification remain open.

Both Photato action jobs and Adobe-compatible `/v2/execute-actions` use the same `EditorSession` engine and retain their existing request/output contract and limits. This change creates no Adobe history endpoint or new supported action descriptor. [History storage evidence](HISTORY_SCRATCH_REFERENCES.json) records exact scope and qualification.

## Working colour profiles (step116)

Document state includes `workingProfile`: `name`, `embedded`, `sampleEncoding` (`profileRGB` or `linearRGB`), and nullable `iccSHA256`. The schema is exposed in capabilities. `embedded: false` means the historical implicit sRGB working space; it does not infer an interpretation from source metadata. Native archive version10 stores the actual working profile separately from source ICC provenance. Older archives retain their existing sRGB interpretation.

Desktop editing, document uploads/downloads/saving, Photato action jobs and Adobe execute-actions share this policy. PSD raster samples remain in their document RGB coordinates; RGB32 uses linear matrix profiles. Integer raster exports retain the RGB working profile. Float32 TIFF retains the linear working profile; HDR PNG/JPEG copies convert to SDR sRGB. Previews convert to sRGB; individual channel/mask views remain grayscale. Colour parameters are document-coordinate RGB values. Actual ICC bytes are available in the downloaded native/PSD/TIFF document; state carries a compact identity hash.

Profile assignment/conversion commands, complete Photoshop colour settings and exact colour-conversion parity remain outstanding. Cross-profile transfers of editable profile-dependent fills/adjustments require a separately qualified policy; raster transfer converts colours through native ColorSync. See [working-profile evidence and limits](WORKING_PROFILE_REFERENCES.json). Full Debug/Release and bounded final-package/native/Photoshop checks pass from the identical isolated source snapshot; coverage limits remain explicit.

Photato can serve a browser client and a versioned HTTP API while its native application is running. The server, document model, renderer and editing commands are Swift. The optional browser client uses HTML/CSS/JavaScript to call that native engine. The macOS editor remains AppKit/SwiftUI.

## Two maintained API interfaces

Maintain both interfaces as supported product APIs: the Photato API for native document automation and Photato-specific capabilities, and the Adobe Photoshop v2-compatible API for clients using the published contract. They share the native Swift engine; do not duplicate editing algorithms. Preserve the existing Photato /v1 routes and clients rather than replace or silently repurpose them. Every new capability must include Photato API coverage, schemas, documentation and tests; when Adobe defines the corresponding operation, include its compatible interface and conformance tests in the same increment. Keep Photato-only operations distinct rather than inventing Adobe routes. Test equivalent underlying operations across both interfaces and the desktop while respecting each contract’s document/job lifecycle. Report each interface’s actual coverage independently; support for one does not imply support for the other.

Current status (step115): eighteen typed document commands, optional resource action jobs, document uploads/downloads and native Save/Save As. `layer.merge` and Adobe action descriptors use the shared native merge transaction, including direct linear RGB32 storage. Full merge contexts, format/profile fidelity, six Adobe endpoints and complete Photoshop parity remain open.

## Layer stamping (build 574)

Send `layer.merge` to `/v1/documents/{id}/commands` with the current revision. Use `stampVisible` and an empty `layerIDs` array to stamp the visible document above its active layer. Use `stampSelected` with two or more distinct layer IDs or one group to stamp the selected layers above the highest selected layer. Selected stamps require the base of any included clipped layer.

```json
{"command":"layer.merge","revision":"CURRENT_REVISION","parameters":{"operation":"stampVisible","layerIDs":[]}}
```

Both operations create an active pixel layer and preserve the originals. They share native Undo, cancellation and revision checks. Read `layerMerge.stampVisible`, `layerMerge.stampSelected` and `layerMerge.selectedLayerIDs` in document state for current availability. Native Actions require library version 71 for stamps.

The existing Adobe-compatible `/v2/execute-actions` and legacy `/v1/action-jobs` handlers accept `duplicate: true` or `"$Dplc": true` on the corresponding merge event. Ordinary merge semantics apply when the flag is omitted or false. The action uses the shared local compositor.

```json
[{"_obj":"$MrgV","$Dplc":true}]
```

The recorded 8-, 16- and 32-bit comparisons cover local desktop Photoshop and Photato. Build 575 supports the 300,000-pixel-side sparse raster cases through the same command. Both local ActionJSON job routes pass tagged and untagged RGB8 and RGB16 examples. Hosted service equivalence and complex sparse cases remain open. [Build 575 validation](SOURCE_PUBLICATION_575.md).

Build 576 also verifies the prepared Normal RGB32 layer output through the desktop and native API commands, using independent saves for the current architecture. The existing merge and duplicate descriptors keep the same request fields. [Validation](SOURCE_PUBLICATION_576.md).

Build 577 applies stored Normal RGB32 pixel masks through the same prepared layer compositor. The existing merge and stamp request fields cover these documents. Vector masks and live Density and Feather settings remain open. [Validation](SOURCE_PUBLICATION_577.md).

Build 593 accepts `path.edit` with `operation: "vectorMaskProperties"`, `layerID` and a nonempty `maskProperties` object. The object accepts `enabled`, `linked`, `density` (0–1), and `feather` (0–1,000 px). It shares native history and preserves the current path. State appears in `layers[].vectorMask`. The existing selection Feather parameter retains its own range. Builds before 593 reject vector mask Feather above 100 px on reopen. [Validation](SOURCE_PUBLICATION_593.md).

Build 592 accepts `stack.mask.feather` from 0 to 1,000 px in `smartFilter.set`. The range appears in discovery and state. The native renderer visits the mask's projected regions on supported large RGB stacks. Native `.photato` archives store the existing property. Older builds reject filter mask radii above 100 px. Editable PSD/PSB filter-mask Feather remains unsupported. [Validation](SOURCE_PUBLICATION_592.md).

Build 591 uses measured fractional RGB32 Feather schedules in the existing `mask.feather` and `layer.merge` paths. Native and HTTP tests compare the edit, Merge Clipping Mask, and Undo with saved layered PSD output. [Validation](SOURCE_PUBLICATION_591.md).

Build 590 uses shared integer rounding for aligned RGB8 and RGB16 mask Feather in `layer.merge`. The existing mask radius and layer merge operations use the updated renderer. The same prepared operation applies to both local ActionJSON job routes. [Validation](SOURCE_PUBLICATION_590.md).

Build 589 applies contributing raster-mask Feather through 1,000 px in eligible `layer.merge` operations. The existing operation names and undo behavior apply. Compatible `mergeLayersNew` ActionJSON jobs use the same layer-merge preparation. Raster clip operations preserve the clipping base's editable mask. Exact output remains dependent on the measured depth, radius and geometry. [Validation](SOURCE_PUBLICATION_589.md).

Build 585 accepts Linear Dodge (Add), Subtract and Divide on contributing raster clips in supported RGB8, RGB16 and RGB32 merges and stamps. The desktop, Photato HTTP API and both local ActionJSON job routes share the implementation. [Validation](SOURCE_PUBLICATION_585.md).

Build 584 accepts enabled, disabled and integer-translated unfeathered raster pixel masks in supported clipping operations. Mask Density applies at all RGB depths. The clipping base keeps its editable mask. Stamp Group and Stamp Down also keep the contributing mask on its source layer. The native editor, Photato HTTP API and both local ActionJSON job routes share the same compositor. [Validation](SOURCE_PUBLICATION_584.md).

Build 583 accepts Multiply, Darken, Lighten and Difference as contributing modes in supported RGB8, RGB16 and RGB32 clipping stacks. The existing merge and stamp operations use the same updated compositor in the desktop editor, Photato HTTP API and both local ActionJSON job routes. [Validation](SOURCE_PUBLICATION_583.md).

Build 582 accepts supported raster clipping groups with Blend Clipped Layers as Group disabled. The existing `clippingMask`, `stampGroup`, `down`, and `stampDown` operations share the stored-layer compositor with both local ActionJSON job routes. [Validation](SOURCE_PUBLICATION_582.md).

Build 581 accepts adjacent Normal raster clips through `layer.merge` with `down` or `stampDown`. The selected upper clip identifies the destination directly beneath it. Both local ActionJSON job routes share the same rule. [Validation](SOURCE_PUBLICATION_581.md).

Build 580 adds RGB8 and RGB16 Screen clips to the supported `clippingMask`, `stampGroup` and first-clip `down` cases. The existing operation names and ActionJSON descriptors work with the updated compositor. Unchanged in-place stamps create a history entry. [Validation](SOURCE_PUBLICATION_580.md).

Build 579 adds `stampDown` and `stampGroup` to `layer.merge`. Each takes one selected layer ID. The existing `mergeLayersNew` descriptor with the duplicate flag dispatches according to the selection. These two in-place operations use native Action library version 73. [Validation](SOURCE_PUBLICATION_579.md).

The local candidate uses the current host's rounding when `stampDown` bakes an ordinary RGB32 raster destination. The saved document's preview metadata remains available for previewing the layered result. The native command, authenticated Photato API, portable Actions and both ActionJSON job routes share the same preparation. [Development record](DEVLOG.md#december-4-2026--rgb32-stamp-down-rounding)

Build 578 adds `clippingMask` to `layer.merge`. Pass exactly one clipping base ID. The existing `mergeLayersNew` descriptor uses the same compositor when its sole target is a clipping base. Clipboard and document revision guards still apply. The native Action library uses format 72 for this operation. [Validation](SOURCE_PUBLICATION_578.md).

## Layer merging (step115)

Post to `/v1/documents/{id}/commands` with the current revision:

```json
{"command":"layer.merge","revision":"CURRENT_REVISION","parameters":{"operation":"down","layerIDs":["TOP_LAYER_UUID"]}}
```

`operation` is `down`, `selected` or `visible`. `layerIDs` is a unique UUID array: exactly one for Down, at least two for selected, and empty for Visible (which uses the current active visible layer). At most64 IDs are accepted. The response is the current document state. Merging makes one shared Undo entry, sets the merged layer active/selected and marks the document modified. Failed requests leave document/history unchanged. State exposes `selectedLayerIDs` and `mergeAvailability` booleans (`down`, `selected`, `visible`) for the current native selection; custom API IDs, resource bounds and permissions are revalidated at execution.

The supported scope is unlocked root-level Normal pixel layers without masks, affine transforms, clipping or groups. Entirely transparent results remain unsupported. Down retains the immediate lower visible layer's identity/name; selected retains the top selected visible layer; Visible retains the active visible layer, preserves hidden layers and clips to the canvas. Down/selected keep off-canvas content. RGB32 merges retain linear Float32 storage. Imported profiles may already have been converted to the working profile: the Adobe linear-sRGB fixture currently changes RGB bytes during import, so these merges do not yet promise original-profile sample identity. The raw native merge kernel is independently qualified; complete profile-preserving import/export remains open. The merged allocation is limited to4,194,304 pixels before starting background work; existing shared-document limits also apply. Individual channels, mask/path targets and busy desktop interactions reject. Errors: malformed parameters400, missing layers404, busy/stale/revoked409, allocation/document limit413, unsupported contexts422. API work uses the same prepared transaction/history engine as the desktop with cancellation and revision/share/token checks before commit.

Both `/v1/action-jobs` and `/v2/execute-actions` accept the installed Photoshop merge event IDs via the documented `$` character-ID notation:

```json
[{"_obj":"$Mrg2","_options":{"dialogOptions":"dontDisplay"}}]
```

`$Mrg2` merges the current selected layers, or merges down when one layer is selected. `$MrgV` merges visible layers. Input starts with the decoder's active layer selected. To select all supported unlocked root layers before merging, use:

```json
[
  {"_obj":"selectAllLayers","_target":[{"_ref":"layer","_enum":"ordinal","_value":"targetEnum"}]},
  {"_obj":"$Mrg2"}
]
```

Selection carries across action resources in the same request. These action jobs are isolated; they do not modify open desktop documents/history. Unknown parameters, stamp/duplicate options, arbitrary layer references, groups/Background semantics and unsupported contexts reject explicitly. RGB8/16/32 PSD inputs share the merge engine; RGB32 output supports PSD and TIFF; PNG output remains unsupported. This expands two partial endpoints without adding routes or claiming full hosted Adobe compatibility. The descriptor provenance and independent output references are recorded in [merge evidence](LAYER_MERGE_REFERENCES.json).

## Save and Save As (step113)

**File → Save** (Command-S) writes the associated supported format; **Save As…** (Shift-Command-S) chooses a new name, format and association. Eligible formats are Photato, supported PSD, PSB (Large Document Format), PNG, JPEG and TIFF. Source associations use the actual image container, including common .jpg/.jpe/.tif aliases and misleading filename extensions. Ordinary Save keeps the associated filename; Save As chooses a canonical extension. The native selector shows only formats capable of preserving the model's supported editable structure; individual codec constraints can still reject the save. Layered documents use Photato or supported PSD/PSB; flattened conversions remain Save a Copy. PNG/TIFF persistence requires one full-canvas pixel layer with no mask, transform, path, reduced opacity or non-Normal blending, at8/16-bit depth for PNG or8/16/32-bit depth for TIFF. JPEG additionally requires opaque RGB8 and uses95% lossy encoding. Recovery autosaves always use Photato archives.

API saving requires **Allow local document saving** in the native API window, an active share and current revision. Save As additionally requires **Choose Save As Folder…**. Both permissions and the selected folder reset when the service stops. Commands accept no arbitrary local path:

```json
{"command":"document.save","revision":"CURRENT_REVISION","parameters":{}}
```

```json
{"command":"document.saveAs","revision":"CURRENT_REVISION","parameters":{"name":"Edited image","format":"photato","replace":false}}
```

Post to `/v1/documents/{id}/commands`. Save As requires all three parameters: a printable nonblank filename of at most200 UTF-8 bytes, format `photato|psd|psb|png|jpeg|tiff`, and boolean `replace`. Names cannot begin with a dot or contain slash, backslash or colon. The canonical extension is appended when absent; supply a bare basename or the matching extension. Only `replace:true` permits replacing an existing destination in the chosen folder. Symbolic-link destinations and files owned by another open document are refused. Ordinary Save requires an associated file whose modification date still matches the last open/save. Source and destination checks run before encoding and again before coordinated writing.

Successful saving returns current document state, clears `isModified`, and keeps Undo/Redo. Save As changes the document name, format and file association. Failed, cancelled, stale or revoked saves do not adopt a new file or clear the modified flag. `documentSaving` exposes format notices and error/availability policies; `documentSavesEnabled` and `saveAsFolderSelected` expose session availability without disclosing paths. State adds:

```json
{
  "persistenceFormat":"psd",
  "saveFormats":["photato","psd","psb"],
  "sourceSaveNeedsReview":false,
  "canSave":true,
  "canSaveAs":true
}
```

`canSave`/`canSaveAs` reflect permission, association/folder and current interaction state; execution still validates representation, revision, disk state and limits. Imported non-sRGB sources and RGB32 PSD/PSB sources currently require explicit Save As review before ordinary source replacement (`sourceSaveNeedsReview:true`); exact source-profile/float preservation remains unfinished. The format notice identifies conversion limits. Native archive saving retains the current editable model; it does not reconstruct import information already converted by a codec.

Errors: invalid parameters400, disabled saving/missing folder403, missing source/busy/stale/revoked/existing destination/changed file409, output larger than128MiB413, unsupported representation or I/O422. Existing authentication, share, command-body and decoded-document limits apply. Desktop and API use the same native encoder, NSDocument save operation and document history. There is no dedicated desktop Save/Save As endpoint in the pinned Adobe v2 contract; its two partial resource-job endpoints keep using the shared codecs.

## PSD and PSB compression choices (step141)

The shared encoding-options object additionally accepts `psdLayerCompression` and `psdCompositeCompression` for `psd` and `psb`. Each is an optional string: `raw`, `rle`, `zip` or `zipPrediction`. Layer compression includes raster masks. Composite compression applies when the file includes a complete merged image. Omitting a choice preserves the existing encoder default: ZIP prediction for layers/masks and raw merged data. Explicit choices preserve the same sample encoding, profile, layer structure and metadata path.

The native Save As/Copy accessory exposes independent layer/composite choices and keeps separate PSD and PSB drafts. Successful Save/Save As remembers them per format; ordinary Save reuses those successful choices. Cancelling a later accessory draft, failed/stale saves and Save a Copy do not replace remembered settings. File Handling supplies the default compression and compatibility choices when the corresponding output options are omitted.

The same two fields work in `document.save`, `document.saveAs`, the bounded `X-Photato-Export-Options` download header and `/v1/action-jobs` output `encodingOptions`. They appear in capability/parameter schemas and `saveEncodingOptions` state. Wrong enum/type/null, unknown keys or options for an unrelated format return400. The native API command/route count and permissions are unchanged. Options are a complete set, not a patch; `{}` selects defaults.

```json
{"command":"document.saveAs","revision":"CURRENT_REVISION","parameters":{"name":"Layered image","format":"psb","replace":false,"options":{"psdLayerCompression":"rle","psdCompositeCompression":"zipPrediction"}}}
```

PSD RLE row counts are16-bit; an encoded row exceeding65535 bytes is rejected before the destination is replaced. Choose PSB or another method. PSB uses32-bit row lengths. The writer streams rows and patches their length table through the existing bounded atomic output; Data and staged-file output use the same serializer. Existing512MiB decoded-channel/composite, format-dimension, overall output and smaller API resource limits still apply. Cancellation, errors and stale state retain the original file and prior Save settings.

Adobe’s pinned `PsdOutput` has no corresponding compression field. `/v2/execute-actions` therefore keeps its current default PSD encoding and rejects Photato `encodingOptions` with422. A PNG-style `compression` field on PSD is also unsupported. Both interfaces share the same native serializer and retain two partial/six unimplemented Adobe endpoints. No invented Adobe route or field is introduced.

Original Rust PackBits packet decisions are ported to Swift under MIT OR Apache-2.0; zlib remains the macOS system library. Qualification covers44 original-Rust packet cases, all96 depth/container/layer/composite export combinations and independent stream decoding. This establishes bounded format/output behavior, not byte-identical Photoshop rendering or the full file-handling workflow. Exact Photoshop compression defaults, global preferences, compatibility omission and live dialog sequencing remain open major requirements.

## Shared PNG and TIFF encoding options (step140)

Native Save As and Save a Copy expose PNG compression and interlacing and TIFF image compression. Ordinary Save reuses the last successful choices for that format in the open document. These choices are session state: they do not enter document content, Undo/Redo, recovery archives or persisted application preferences. A failed, cancelled or stale save does not adopt its choices; Copy and downloads never change remembered settings. The native controls are an initial format-options implementation; exact Photoshop dialog sequencing/defaults remain unqualified.

`document.save` and `document.saveAs` accept an optional `parameters.options` object. Its exact schema has no required fields and rejects additional properties:

| Field | Values | Applicable format |
|---|---|---|
| `pngCompression` | Integer0–9;0 stores without compression,9 requests strongest compression | `png` |
| `pngInterlaced` | Boolean;true selects Adam7 | `png` |
| `tiffCompression` | `none`, `lzw`, `zip` (TIFF tags1,5,8) | `tiff` |
| `tiffByteOrder` | `bigEndian`, `littleEndian` | `tiff` |
| `tiffLayers` | Boolean | `tiff` |
| `tiffLayerCompression` | `rle`, `zip`; requires `tiffLayers:true` | `tiff` |
| `tiffPixelOrder` | `interleaved`, `perChannel` | `tiff` |
| `tiffPredictor` | Boolean;true requires32-bit and explicit LZW/ZIP | `tiff` |

Omitting `options` in Save/Save As reuses that document's remembered options for the selected format, initially the existing encoder defaults. Supplying `{}` explicitly resets that format to encoder defaults after a successful save. Options are a complete choice set, not a patch: omitted fields within a supplied object use encoder defaults. Invalid types, fractional/out-of-range compression levels, unknown fields and format-mismatched choices return400. Existing permission403, busy/stale/revoked409, output-size413 and representation/I/O422 rules remain in force.

```json
{"command":"document.saveAs","revision":"CURRENT_REVISION","parameters":{"name":"Print image","format":"tiff","replace":false,"options":{"tiffCompression":"zip"}}}
```

`GET /v1/documents/{id}/file.{format}` accepts `X-Photato-Export-Options`, a JSON object with that same schema and a2048 UTF-8-byte limit. Omission or `{}` uses encoder defaults independently of remembered Save settings. For example, the header value `{"pngCompression":9,"pngInterlaced":true}` selects compressed Adam7 PNG. Downloads retain the existing permission, snapshot, size and cancellation guards and do not write a local file.

Document state includes `saveEncodingOptions`, an object keyed by all six supported formats (`photato`, `psd`, `psb`, `png`, `jpeg`, `tiff`). Each value contains the explicitly remembered fields or `{}`. `stateSchemas.saveEncodingOptions`, `documentSaving.encodingOptions`, `documentTransfers.encodingOptions` and action-job capability metadata describe the supported schema, defaults and limitations. The executable command count remains20.

Both `/v1/action-jobs` and `/v2/execute-actions` now support `image/tiff` output alongside PNG and PSD. PNG outputs accept Adobe's published `compression` field: `none`, `very_low`, `low`, `medium_low`, `medium`, `medium_high`, `default`, `high`, `very_high`, `maximum`, mapped to zlib levels0–9. Their output cache distinguishes format and choices. RGB32 PNG action output remains explicitly unsupported; TIFF32 is supported by step143 without silent depth reduction.

Only `/v1/action-jobs` additionally accepts output `encodingOptions` using the native schema. This allows PNG interlacing and TIFF compression/storage options in Photato jobs. The Adobe route rejects that extension with422; it has no TIFF-compression or PNG-interlace field in the pinned output contract. Supplying PNG compression through both fields is rejected with400. Adobe named compression on TIFF is rejected with422. Existing input/actions, destinations, authorization, job lifecycle and storage limits remain unchanged. This expands the tested subset of two partial endpoints; six other endpoints remain unimplemented.

Compression preserves the existing rendering/color/depth path. PNG recompression retains all non-IDAT chunks and the exact filtered sample stream; it streams through bounded buffers using the macOS zlib library. TIFF compression-only defaults use ImageIO; step144 adds native layout/prediction/LZW with system zlib for explicit TIFF storage options. JPEG Photoshop quality mapping and scan counts, full layered TIFF/pyramids, metadata/profile fidelity and complete Photoshop encoder-byte equivalence remain open major save/export requirements. The current authoritative Adobe contract fetch matches the pinned schema; native/API output equality is not evidence of Adobe service byte equivalence.

## File metadata preservation (step112)

Native Copy/download and both resource-job interfaces share the native metadata encoders. Raster imports retain ImageIO properties and XMP in `.photato` archives. Supported raster outputs preserve camera/descriptive/copyright/IPTC fields and custom XMP while updating orientation, dimensions, resolution and working-color fields. PSD copies retain opaque image-resource blocks, regenerate profile/resolution/path/XMP data and omit stale previews, layer-index/selection, version and recovery records. Opaque retention does not implement the Photoshop workflows those records may describe. Binary PSD EXIF remains opaque; full format metadata synchronization remains open.

`documentTransfers.metadata` exposes the retention policy:

```json
{
  "type": "object",
  "required": ["raster", "psd", "profiles", "metadataLimitBytes", "workingProfileLimitBytes", "workingProfileMaximumTags"],
  "properties": {
    "raster": {"type": "string"},
    "psd": {"type": "string"},
    "profiles": {"type": "string"},
    "metadataLimitBytes": {"type": "integer", "const": 16777216},
    "workingProfileLimitBytes": {"type": "integer", "const": 4194304},
    "workingProfileMaximumTags": {"type": "integer", "const": 4096}
  },
  "additionalProperties": false
}
```

The limit applies to each retained metadata payload (and the complete PSD image-resource section). Invalid or oversized stored metadata rejects encoding through existing error responses; failed output does not modify the shared document/history. Working/output pixels use the retained actual RGB working profile, with linear profiles for RGB32 PSD; source metadata remains separate. Complete profile conversion policy and Photoshop pixel/file equivalence remain open. See [metadata evidence and exact limits](SOURCE_METADATA_REFERENCES.json).

## Save a Copy and Revert (step110)

RGB32 storage preserves supported PSD raster sample bits and actual working profiles through native archive version10, metadata-only edits and straight PSD layer output. PSD merged RGB uses separately rounded white-distance matting, including opaque samples. Step117 adds a measured root untransformed Normal raster-stack path, with explicit finite-overflow errors. Native downloads/saves and both action-job interfaces use the same renderer/codecs. Qualification and remaining gaps are in [RGB32 composite evidence](RGB32_COMPOSITE_REFERENCES.json); groups, clipping, transforms, non-Normal blends, adjustments, arbitrary profiles and full HDR/file equivalence remain open. RGB32 source replacement still requires Save As review. Step118 exposes `float32Storage.normalHierarchyComposition` for the shared Normal raster hierarchy evaluator: Pass Through/isolated groups, group opacity/masks and default raster clipping chains. Independent clipping blending, clipped groups, other blends and transforms remain unqualified; current qualification is recorded in the development log.

`documentTransfers.float32Storage` retains `encoding`, `nativeArchiveVersion`, `preservation`, `limits` and `interfaces`, and adds `normalRasterComposition` with the following schema. This is additive capability metadata; command requests, binary response types and error envelopes remain unchanged. The existing413/422 resource/encoding failures and409 busy/stale/revoked handling apply; failed downloads/jobs do not mutate the shared document/history. Both `/v1/action-jobs` and `/v2/execute-actions` use this same output path; endpoint coverage is unchanged.

```json
{
  "type": "object",
  "required": ["scope", "mergedEncoding", "exactWholePSDFile"],
  "properties": {
    "scope": {"type": "string"},
    "mergedEncoding": {"type": "string"},
    "exactWholePSDFile": {"type": "boolean", "const": false}
  },
  "additionalProperties": false
}
```

Step119 adds `psb` to Photato format discovery, `document.saveAs`, associated `document.save`, and `GET /v1/documents/{id}/file.psb`. PSB transfers use `application/x-photoshop`, matching the installed Photoshop type declaration; import also examines the version2 container header. Native Open/Save/Copy and both APIs share the codec. `/v1/action-jobs` and `/v2/execute-actions` accept supported PSB resource input; their published `image/vnd.adobe.photoshop` output still means PSD, not a fabricated PSB contract extension. No command or endpoint count changes.

`documentTransfers.photoshopContainers` exposes `readVersions:[1,2]`, `writeFormats:["psd","psb"]`, `psbMediaType`, `maximumFileBytes:536870912`, `maximumDimension:32768`, `maximumPixels:36000000`, `streamingLargeFiles:false`, and textual `scope`, `adobeJobs`, `limits`. Existing64MiB/4MP transfer/job input and output/decoded budgets remain authoritative. Container framing supports64bit lengths and32bit RLE tables, but multi-gigabyte streaming,300000-pixel documents, all rich Photoshop content and live PSB qualification remain open. See [PSB evidence](PSB_REFERENCES.json). The additive `channelDecoding` object reports `rowBased:true`, `nestedSectionViews:true`, `zipInputChunkBytes:65536`, unused-merged-cache validation and the remaining input/metadata/tile/output constraints. Desktop Open, Photato imports and both job adapters use this same reader; the published Adobe routes and output contract are unchanged. Row decoding reduces temporary buffers but does not remove the advertised file, pixel or transfer limits. Step120 passes1077 Debug/1077 Release tests, universal packaging and Intel engine conformance; live qualification remains pending. See [decoder evidence](PSD_STREAMING_REFERENCES.json). The additive `fileInput` object reports `boundedReads:true`, `readWindowBytes:65536`, `maximumCacheBytes:524288` (cached page payload; row buffers, metadata and tiles are separate), the observed file-change rejection policy and the shared native/API scope. Native PSD/PSB files use a retained descriptor and bounded reads; uploaded/job resources remain Data-backed inputs to the same parser. Existing file/pixel/transfer budgets remain unchanged. Step121 passes final1084 Debug/1084 Release tests, universal packaging and Intel file-input checks; live qualification remains pending; see [file-input evidence](PSD_FILE_INPUT_REFERENCES.json).

**File → Save a Copy…** (Option-Command-S) writes a separate Photato, supported PSD/PSB, PNG, JPEG or TIFF copy. The API equivalent remains `GET /v1/documents/{id}/file.{format}`: the same snapshot and native encoders produce the output without changing the open document, filename, modified flag or Undo/Redo history. Downloads never choose a local save path. The native sheet explains flattening/depth conversions; format-specific compression, profile and metadata options remain incomplete. A native Save panel replacement confirmation can authorize overwriting an existing original; API downloads have no local overwrite operation; the separately enabled Save commands above can write associated files or files inside the approved folder.

**File → Revert** (F12) reloads the document’s associated local file. The Photato API exposes the same operation:

```json
{"command":"document.revert","revision":"CURRENT_REVISION","parameters":{}}
```

Post this to `/v1/documents/{id}/commands`. Revert requires native **Allow document transfers and Revert** enablement and an existing share. It reads only that document’s existing file association; client-supplied file paths are rejected. Upload-only/unsaved documents have no source until saved through the desktop or the separately enabled Save As command. Revert is one shared history edit, clears `isModified`, and can be undone/redone through either client. State adds `hasRevertSource`, `canRevert`, and `fileOperationBusy`; current interaction/revision checks remain authoritative at execution time. AppKit recovery autosaving preserves the last explicit save separately.

The persistence fields in the returned shared-document state follow this schema (other existing state fields remain present):

```json
{
  "type": "object",
  "required": ["isModified", "hasRevertSource", "canRevert", "fileOperationBusy"],
  "properties": {
    "isModified": {"type": "boolean"},
    "hasRevertSource": {"type": "boolean"},
    "canRevert": {"type": "boolean"},
    "fileOperationBusy": {"type": "boolean"}
  },
  "additionalProperties": true
}
```

Disabled permission returns403; missing saved source, busy/stale requests, concurrent edits or revoked access return409; resource limits413; unreadable/unsupported content422. The read uses the same64MiB input,4MP,64-layer and128MiB decoded-document limits as uploads. Failed/revoked/stale reads leave document content/history unchanged. Current native file lifecycle has no corresponding endpoint in the pinned Adobe v2 contract; existing action jobs remain separate and partially compatible.


**Current format policy:** `.photato` and legacy `.pcswift` downloads use Photato’s own archive; `.psd` uses the separate PSD codec. Full PSD support remains required and incomplete. The proposed PSD-backed `.photato` migration was withdrawn. See [format policy](DOCUMENT_FORMAT_POLICY.json).

On Macs with 16 GiB of unified memory or less, local generative worker sessions run one at a time across shared documents. Queued operations honor cancellation.

Capability discovery describes the desktop window preference and document dialog ownership under document opening. Both tabs and floating windows use the same API document IDs and revisions. The desktop preview changes use the existing layer style, filter, adjustment, and document import contracts.

## OpenRouter images

Add a key and choose a model in **Photato > Settings > OpenRouter**. Turn on **Allow authenticated Photato API clients to use OpenRouter** to expose the operation to the optional local API. The document state reports the selected model and availability. The API key stays in Keychain and is used for the HTTPS request to OpenRouter.

Send `openRouter.image` to the shared document command route with its current revision. Parameters are `{"action":"generate","prompt":"A quiet lake at dusk"}` or `{"action":"edit","prompt":"Make the sky overcast"}`. The edit action requires an image-input model and sends a merged image of the visible canvas. A successful request adds one editable layer and one Undo entry. Switching models, removing the key, closing the document or revoking the share while a request runs prevents the result from being added. OpenRouter may already have billed the submitted request.

The command uses the same image preparation, remote request and layer insertion as the desktop. Its credentials are configured in the desktop app. The published Firefly v2 contract has no corresponding OpenRouter operation. [OpenRouter image API](https://openrouter.ai/docs/guides/overview/multimodal/image-generation)

## Document uploads and downloads (step109)

Start the API, then enable **Allow document transfers and Revert** in its native window. This is off each session and separate from resource action jobs. Uploads create a new unsaved document, open its native window and share it with the current API session. Downloads copy an explicitly shared document; they do not save to a local path, overwrite its source, mark it clean or change its undo history. Revoking a document share blocks its downloads. Disabling transfers or stopping the service invalidates in-flight results, including if transfers are enabled again before decoding completes. Already-created documents remain open; stopping the service revokes their shares.

| Operation | Request | Result |
| --- | --- | --- |
| Import | `POST /v1/documents/import` with raw file bytes | HTTP201 and new document state with `id` and `revision` |
| Download | `GET /v1/documents/{id}/file.{format}` | HTTP200 with a binary document snapshot |

Import Content-Type values are `application/vnd.photato.document`, `image/vnd.adobe.photoshop`, `image/png`, `image/jpeg`, `image/tiff`, `image/heic`, `image/bmp` and `image/gif`. The native archive type uses the native archive decoder; image types use the shared native image/PSD decoder and content identification. `X-Photato-Name` optionally supplies a nonblank printable ASCII name of at most256 characters; otherwise images use “Imported Image”. Native archives retain their stored name. Desktop file opening also retains its filename-derived name. Supported decoding does not imply complete metadata, profile, animation or format parity; Animated GIF input follows the Timeline decoder described above and retains all frames within its declared limits.

PSD and PSB downloads of generated artwork use the same editable copy preparation as the desktop Save a Copy command. Where present, embedded alternatives are written as Photoshop documents with editable layers and layer comps. The shared source and native archive retain their Photato generation records.

Download formats are `photato`, `psd`, `psb`, `png`, `jpeg`, `tiff` and `exr`. Photato archives preserve supported editable native structure. PSD output uses the existing supported editable-layer writer; unsupported structures can fail explicitly. Raster downloads flatten through the same native image exporter, with its current depth, profile and alpha limits. Supply `X-Photato-Revision` with the latest state revision to reject a stale download request. A document change, share revocation or session change during encoding also rejects the response. This custom header is a Photato revision token, not an HTTP entity tag. The old `file.pcswift` route remains an alias for `file.photato`, returning identical native archive bytes. Capability metadata advertises this under `documentTransfers.download.formatAliases`; the native MIME type and default version10 encoding remain unchanged. Both aliases also accept the version11 opt-in described above.

```sh
curl --fail -H "Authorization: Bearer $PHOTATO_TOKEN" \
  -H "Content-Type: image/png" -H "X-Photato-Name: Client image" \
  --data-binary @image.png "$PHOTATO_ENDPOINT/v1/documents/import"

curl --fail -H "Authorization: Bearer $PHOTATO_TOKEN" \
  -H "X-Photato-Revision: $PHOTATO_REVISION" \
  "$PHOTATO_ENDPOINT/v1/documents/$PHOTATO_DOCUMENT_ID/file.photato" \
  --output copy.photato
```

Step122 adds `documentTransfers.photoshopContainers.fileOutput`: `boundedWrites:true`, `maximumWriteBytes:65536`, `rowBasedCompression:true`, `checkedLengthBackpatching:true`, `atomicReplacement:true`, and a textual `scope`. Native PSD/PSB Save, Save As, Save a Copy and permitted API local saves stage private files and retain the existing snapshot/permission/state guards. File destinations use bounded writes and atomic replacement; API downloads and both job outputs still return bounded Data through the identical serializer. API local saves retain the128MiB output check before publishing. Renderer surfaces, metadata and native archives remain memory-resident; `streamingLargeFiles` remains false. No Adobe route or contract changes. Qualification is recorded in [output evidence](PSD_FILE_OUTPUT_REFERENCES.json).

Uploads are limited to64MiB,4,194,304 canvas pixels,64 layers and128MiB of decoded document data. Dimensions are checked before pixel decoding; native archive raster expansion also has an explicit128MiB budget. Downloads are limited to128MiB. Only one transfer runs at a time, and the existing eight-share session limit applies. The upload body limit applies only to the exact POST import route; document-command requests retain64KiB and isolated action submissions retain4MiB. Existing internal codec allocation limits still apply; large-document/scratch/streaming work remains open.

Errors distinguish invalid name400, authentication401, disabled403, missing share/route404, busy/stale/revoked409, resource limits413, unsupported Content-Type415, decode/encode/unsupported content422, and transfer/share capacity429. Complete capability metadata appears under `documentTransfers` and `documentTransfersEnabled`; document state adds `isModified` and `persistenceFormat` (`photato`, `psd`, `png`, `jpeg` or `tiff`). Uploading does not create a document until decoding, limits and session checks succeed. Local source-format save-back is not exposed by these routes.

Adobe v2 has no dedicated interactive desktop Open/Save endpoint. Its existing execute-actions input/output adapter remains a separate, limited action-job workflow using the same native RasterIO/PSDCodec implementation. No new Adobe endpoint or broader Adobe action input contract is claimed here. [Document workflow evidence](DOCUMENT_IO_REFERENCES.json) records tests and live scope.

## Adobe compatibility target

The maintainer requires compatibility with [Adobe Photoshop API v2 GA](https://developer.adobe.com/firefly-services/docs/photoshop/getting-started/v2-ga/) in Firefly Services. The `/v1` document routes below are Photato's own preview. The separate `/v2/execute-actions` and `/v2/status/{jobId}` routes implement a **limited Adobe-shaped subset**, not complete Adobe service compatibility. The existing version label does not refer to Adobe Photoshop API v1.

Add a Swift compatibility adapter alongside the maintained Photato API covering published routes, payloads, asset conventions, job submission/status and error behavior. Adobe's [status guide](https://developer.adobe.com/firefly-services/docs/photoshop/guides/photoshop-v2/v1-to-v2/status-migration) documents the job lifecycle; the [font workflow](https://developer.adobe.com/firefly-services/docs/photoshop/guides/fonts/) demonstrates asynchronous submission. Keep Photato-only extensions separate. New Adobe-covered functionality is incomplete until both its Photato API support and its compatible Adobe API path, documentation and conformance tests ship with it.

[The compatibility plan](ADOBE_API_COMPATIBILITY.json) records work packages and gaps. Step101 pins the authoritative [OpenAPI document](contracts/adobe-photoshop-v2.json) with [immutable provenance and endpoint inventory](contracts/adobe-photoshop-v2.provenance.json); all394 internal references resolve. Repository and service licenses are recorded separately. The contract uses jobId/statusUrl for submission and result/errorDetails for status. No live Adobe jobs or client interoperability are qualified. It has no dedicated desktop channel-view-state endpoint; its general actionJSON/ATN/UXP execution could express channel actions and is partially supported for the native RGB8 select/neutral Fill subset below. The view extensions below do not assert Adobe conformance.

## Native component editing and isolated action jobs (step106)

The Channels panel selects a real editing target; Command-2 selects RGB and Command-3/4/5 select Red/Green/Blue when the document canvas owns keyboard input. RGB8 Normal neutral Fill supports opacity and preserves other components and stored alpha. Geometric selections, shared Undo/Redo and layer metadata remain available. Other component tools, colored foreground conversion, RGB16/32 component writes and alpha/spot channels are still unimplemented; unsupported writers fail before a document/history mutation. Existing view-only API operations retain their meaning and never select an editing target.

Both job interfaces run the same native actionJSON/request/PSD/PNG/resource engine on isolated documents. They accept inline actionJSON resources selecting RGB/Red/Green/Blue and applying RGB8 Normal white/black/50%-gray Fill. RGB16/32 PSD input additionally supports composite RGB selection and PSD output preservation; individual-channel selection/writes still reject. PNG input remains RGB8; RGB32 PNG output rejects rather than converting depth. Composite RGB Fill, other actions, ATN/UXP/JavaScript execution, linked assets, fonts and generative actions are unsupported. Unknown options fail explicitly. Independent Photoshop comparisons cover five original single-layer RGB8 fixtures, not global byte equality, file identity or general imported active-layer semantics.

Start the API, then explicitly enable **Enable resource action jobs** in the native API window. This permits authenticated clients to fetch input URLs and upload results to requested destination URLs from this Mac. It does not grant access to unshared open documents or local filesystem paths. Disable the toggle to cancel/revoke jobs and hosted outputs. Stopping the service also revokes the token, document shares and jobs. Resource jobs are off after every start and launch; completed remote uploads cannot be rolled back by revocation.

Use the native window's loopback base URL and `Authorization: Bearer <session-token>` for both interfaces. Configure Adobe-oriented clients with this base URL and local token; Photato does not implement Adobe OAuth, subscriptions, client credentials or proprietary models. Resource URLs supply their own access (for example presigned URLs); the Photato token is never forwarded to a resource server. No Adobe credentials or external-service interoperability have been qualified.

| Method | Route | Result |
|---|---|---|
| POST | `/v1/action-jobs` | Photato isolated action job, using the typed action resource payload below; HTTP202 with jobId/statusUrl |
| GET | `/v1/action-jobs/{jobId}` | In-memory job status and results |
| GET | `/v1/action-assets/{assetId}` | Authenticated temporary PSD/PNG output |
| POST | `/v2/execute-actions` | Partial Adobe actionJSON adapter; HTTP202 with jobId/statusUrl |
| GET | `/v2/status/{jobId}` | Adobe-shaped not_started/running/succeeded/failed status; result.outputs or errorDetails |
| GET | `/v2/assets/{assetId}` | **Photato local extension**, not a published Adobe endpoint; authenticated temporary output |

POST bodies require Content-Type application/json and Content-Length. These two submission routes allow4MiB; existing document commands retain64KiB. A job accepts1–10 inline resources of at most51,200 Unicode scalars each and1–25 PNG/TIFF/PSD outputs. Limits include16 retained jobs, one running job,64MiB input,4,194,304 canvas pixels,64 layers,128MiB decoded document and128MiB hosted storage. Hosted outputs require destination.validityPeriod60–86400 seconds; completed jobs expire after24hours. Jobs are in-memory and lost on restart. Dropbox, resource redirects and Creative Cloud resources are unsupported. External HTTPS PUT destinations may specify Azure BlockBlob storage; overwrite prevention depends on destination HTTP preconditions. No real storage-provider upload is qualified.

Example submission payload for either job interface:

```json
{
  "image": {"source": {"url": "https://your-storage.example/input.psd"}},
  "options": {"actions": [{"source": {
    "contentType": "application/json",
    "content": "[{\"_obj\":\"select\",\"_target\":[{\"_ref\":\"channel\",\"_enum\":\"channel\",\"_value\":\"red\"}]},{\"_obj\":\"fill\",\"using\":{\"_enum\":\"fillContents\",\"_value\":\"white\"},\"opacity\":{\"_unit\":\"percentUnit\",\"_value\":50}}]"
  }}]},
  "outputs": [{"mediaType": "image/vnd.adobe.photoshop", "destination": {"validityPeriod": 60}}]
}
```

Poll the returned statusUrl using the same token. When succeeded, fetch result.outputs[].destination.url with that token for a local hosted output. A failed job returns errorDetails and no partial hosted output; earlier external PUTs may already have completed. Adobe routes use error_code/message for immediate errors; Photato routes retain error. The [pinned contract](contracts/adobe-photoshop-v2.json), [compatibility gaps](ADOBE_API_COMPATIBILITY.json) and [integration evidence](COMPONENT_EDITING_INTEGRATION_REFERENCES.json) distinguish the tested subset from complete conformance.

## Start and connect

1. Open **Help → Photato Automation API…** and click **Start API**.
2. Select an open Photato document and click **Share Current Document**. Sharing grants reading and editing access to clients holding this session's token.
3. Click **Copy Session Token**, then **Open Browser Client**. Paste into the browser's password field and click **Connect**.
4. Edit layer names, opacity, visibility, position or pixel fill; create layers and use shared Undo/Redo. The preview is rendered by Photato. Use **Refresh from Photato** after desktop changes.
5. Click **Revoke** for a document, or **Stop API** for the whole session. Closing the control window keeps the API running. Quitting Photato stops it. Every app launch starts with the API off.

The endpoint is an ephemeral `http://127.0.0.1:<port>` address shown in the native control window. No fixed port, DNS, account or external server is required. The browser demonstration is served at `/`. The token has 256 random bits, rotates on each start and is neither placed in a URL nor persisted by the client. Copying it puts it on the macOS clipboard; treat that clipboard content as a password. All authenticated clients have the same access to the session's shared documents. Previously received data cannot be recalled by revoking access.

## HTTP contract

All `/v1/` requests require `Authorization: Bearer <session-token>`. POST requests also require `Content-Type: application/json` and `Content-Length`. Use ordinary HTTP clients that supply the length automatically. The exact `Host` must match the numeric loopback endpoint. Browser requests must come from that same origin; there is no permissive CORS response, cookie authentication, remote listener or token query parameter.

| Method | Route | Result |
|---|---|---|
| GET | `/v1/capabilities` | API version, twenty executable commands, per-command JSON Schema, channel-view state schema, limits and the separate complete native menu inventory |
| GET | `/v1/documents` | State for explicitly shared open documents |
| GET | `/v1/documents/{id}` | Current document state and opaque revision |
| GET | `/v1/documents/{id}/preview.png` | Flattened native display PNG of the committed document; excludes desktop drafts, selection outlines and channel/mask viewing overlays |
| GET | `/v1/documents/{id}/channel-preview.png` | Committed image/component view with current saved alpha/spot and Quick Mask visibility; excludes uncommitted drafts and selection outlines |
| POST | `/v1/documents/{id}/commands` | Execute one command and return updated document state |

Document state includes a session-specific share ID, display name, canvas size, depth, revision, active layer ID, layer IDs/names/opacity/visibility/positions and Undo/Redo availability, plus `channelTarget` (RGB/Red/Green/Blue) and `channelView` with `preview`, ordered `visible` components and `componentEditing` indicating an individual edit target. Preview remains independent of target selection. No filesystem path is returned. Share IDs become invalid after revocation, close, reload or server restart. Layer IDs identify the actual native document layers.

The command request is:

```json
{
  "command": "layer.opacity",
  "revision": "copy the exact revision from the latest document state",
  "parameters": {
    "layerID": "copy the target layer UUID from that state",
    "opacity": 0.75
  }
}
```

The revision is opaque and must not be synthesized or incremented by a client. Desktop edits and API edits use one history. Two changing commands with the same revision cannot both commit. A successful no-op can leave revision and history unchanged. Display updates can conservatively invalidate a revision even if pixels are unchanged. Undo/Redo validate the destination history document against API resource limits before restoring it.

A revision conflict requires refreshing and reviewing the current state, not blindly replaying the old edit. Network disconnection after sending a mutation can leave its outcome unknown; refresh before deciding whether to retry. v1 has no idempotency keys or atomic multi-command batches.

## Executable commands

All listed parameters are required; extra fields are rejected. Names are nonempty, at most 256 Swift characters, and cannot contain control characters. Numeric values must be finite. Selection coordinates are constrained further by the current document size. Capability schemas describe static constraints; document-dependent limits and native edit validation still apply.

| Command | Parameters | Native behavior |
|---|---|---|
| `view.channelPreview` | `channel` (RGB, Red, Green or Blue; exact case) | Select a display preview; exits mask viewing/editing without changing pixels or history |
| `view.channelVisibility` | `channel`, `visible` (boolean) | Change visible components without changing the selected preview; hiding the last component or composite is a no-op |
| `layer.rename` | `layerID`, `name` | Rename the target layer |
| `layer.opacity` | `layerID`, `opacity` (0–1) | Set layer opacity |
| `layer.visibility` | `layerID`, `visible` (boolean) | Set visibility |
| `layer.move` | `layerID`, integer `x`, `y` (±1,000,000) | Absolute position in document pixels, including native group movement semantics |
| `layer.new` | `name` | Transparent pixel layer above the native active layer |
| `layer.fill` | `layerID`, `r`, `g`, `b`, `a` (0–1) | Native pixel-layer RGBA fill, honoring the document selection; masks are not targets |
| `selection.rectangle` | integer `x`, `y`, `width`, `height` | Replace selection with a rectangle contained in the canvas |
| `selection.clear` | none | Deselect |
| `document.revert` | none | Restore the associated saved file as one undoable edit; requires native transfer permission |
| `document.autosave` | none | Write committed content to AppKit recovery storage; preserves dirty state, source and history |
| `document.save` | optional `options` | Save the associated format/file; requires separate native local-save permission |
| `document.saveAs` | `name`, `format`, `replace`; optional `options` | Save inside the native-selected folder and adopt that file; requires local-save permission |
| `history.undo` | none | Undo the latest document edit from either client |
| `history.redo` | none | Redo the latest undone document edit |

Fill values use the native engine's pixel representation. The browser color picker is a demonstration, not a qualified color-managed web editing workflow. Native layer/group locks apply. API errors do not open desktop alerts. Commands are rejected while desktop numeric/text naming edits, geometry/adjustment dialogs, AI interactions, modal sheets, coalesced edits or pointer interactions in the active shared document window could conflict. Mouse buttons held in another application or unrelated document do not by themselves block automation; document gesture/draft guards still apply after focus changes.

The menu inventory reports paths, node kinds and base key characters; complete modifier bindings remain in the native shortcut reference and are not a web shortcut implementation.

The browser demonstrates eight commands directly. Rectangular selection, deselection and both channel-view operations are available to API clients; their browser controls are future additions. Menu inventory entries are reference/discovery data, including unavailable commands and submenus. Their presence does **not** make them callable. Only `commands` in the capability response identifies executable API commands.

## Error handling and limits

Errors return JSON with an `error` string. Common status codes: 400 malformed request/parameters; 401 missing or expired token; 403 Host/Origin rejected; 404 unshared document/layer/route; 409 stale revision or desktop interaction conflict; 411 missing length; 413 resource limit; 415 unsupported body type; 422 unsupported command or native validation failure; 429 preview/share limit; 503 stopped/cancelled session. Connections over the concurrency limit are closed before request handling.

v1 limits: 16 KiB headers, 64 KiB JSON body, eight connections, 15-second connection lifetime, eight shared documents, one concurrent PNG render, 4,194,304 canvas pixels, 64 layers and 128 MiB estimated document data. Adding a layer uses a conservative worst-case allocation check. HTTP/1.1 only, one request per connection, no chunked bodies or pipelining. Preview generation rechecks the document revision and share/session lifetime before returning data. Core rendering cancellation is bounded by completion of the current native render stage, not guaranteed instantaneous.

## Feature completion requirement

Every new or expanded capability must be reflected in the optional API in the same implementation increment. API coverage is part of feature completion, not deferred follow-up work. Add or update the typed operations, observable state/capabilities, parameter and result schemas, availability/error behavior, usage documentation and relevant API tests. Use the same native Swift implementation and transaction/history path as the desktop, with matching results, validation, undo/redo and document-state effects where applicable. Test desktop/API equivalence and invalid/busy/stale-request behavior as relevant to the feature. For presentation-only changes, explicitly record their API impact and update exposed state or metadata where applicable; do not silently omit the API review. Keep executable capabilities distinct from the reference menu inventory. Existing API coverage gaps remain tracked separately and must not be represented as already implemented.

Channel view state is per open document and is not saved into document archives or history. Selecting RGB restores all components. Selecting a component from RGB, or selecting a hidden component, isolates it; selecting an already-visible component from a component preview preserves the custom visible combination. A single visible component appears grayscale; multiple components keep their colors. Eye visibility never changes the selected preview. `stateSchemas.channelView` in capabilities describes the result object. Isolated mask viewing returns422 for process-eye changes; ordinary mask-edit targets retain their independent visibility. Selecting a preview exits isolated mask viewing. Ordinary busy/stale requests still return409. Changes invalidate revisions; a no-op does not. Neither operation enables channel-targeted painting. The existing `preview.png` always returns the committed full composite; use `channel-preview.png` to reproduce this view state.

For example, send `view.channelPreview` with `{ "channel": "Red" }`, then use the returned revision to send `view.channelVisibility` with `{ "channel": "Green", "visible": true }`. The resulting state has `preview: "Red"` and `visible: ["Red", "Green"]`; the channel-preview PNG matches the native canvas in the qualified fixture. Authentication and shared-document requirements apply to both PNG routes.

## Next stages

Use the pinned Adobe v2 contract to implement the native adapter, then expand the compatible command coverage alongside tested native features, then add selection/brush gestures, thumbnails and delta updates, asynchronous jobs, explicit import/export permissions, streaming preview updates, client SDKs, action recording and richer machine-readable schemas. A complete web workspace also needs the desktop's panels, tools, keyboard behavior, color management, large-document rendering and accessibility.

LAN/internet hosting is a separate product increment: TLS, user identity, per-client/document permissions, pairing/revocation UI, quotas, deployment and threat testing. This preview must not be exposed by a reverse proxy or tunnel. App Store sandbox distribution will also need the incoming-network entitlement and sandboxed network tests. No server entitlement or public hosting was enabled in this increment. The optional API does not complete Photoshop scripting/UXP compatibility or the Photoshop-parity backlog.

See [current status](STATUS.md), [step091 development record](DEVLOG.md#dev-step-091), and [API qualification evidence](AUTOMATION_API_REFERENCES.json).

Component editing integration (step106): the earlier step102 core foundation is now exposed through native channel targeting/Fill, the Photato channel.target and channel.fill commands, and both isolated job interfaces described above. That step’s executable document registry contained fourteen operations; step110 adds document.revert, step113 adds document.save/document.saveAs, and step115 adds layer.merge. Existing view.channelPreview and view.channelVisibility operations still affect display only. See [integration evidence](COMPONENT_EDITING_INTEGRATION_REFERENCES.json) for measured scope and remaining gaps.

## Component document commands

`channel.target` requires `{ "channel": "Red" }` (or RGB/Green/Blue). It updates document-local target and preview state without adding document history. A target change invalidates the revision even if its preview already matches. `channel.fill` requires `{ "value": 1, "opacity": 0.5 }`; both numbers must be finite in0–1. It fills the active RGB8 pixel layer's selected component using the shared native transaction. Select an individual target first. Invalid parameters return400; busy or stale requests409; unsupported target/depth/locked/writer contexts422. Undo/Redo uses the existing shared history commands. These operations add to the original twelve document commands; they do not reinterpret layer.fill or the two view-only commands.

### Photoshop inputs without a merged preview

Layered PSD and PSB files can declare that they lack a merged preview and still
carry saved alpha, spot, or Quick Mask planes. Native Open,
`POST /v1/documents/import`, Photato `/v1/action-jobs`, and Adobe
`/v2/execute-actions` decode those planes from the validated input stream. They
use the editable layers for image pixels. Missing or malformed declared
channel data is rejected. See `documentTransfers.photoshopContainers.optionalMergedPreviewInput`.

## Photoshop File Handling preferences

Authenticated `GET /v1/preferences/photoshop-file-handling` returns the current
`revision`, `disablePSDCompression`, `maximizePSDCompatibility`, and
`saveDialogFormats`, plus persistence, availability and error state.
To update the settings, enable **Allow Photoshop file preference changes** in the
native API window and send the current revision with one or more settings.

```json
{"revision":"<current File Handling revision UUID>","maximizePSDCompatibility":"never"}
```

The permission resets whenever the API starts or stops. Recovery-preference and
recent-file permissions do not grant this write access. Native File Handling
OK/Cancel and this endpoint use the same atomic settings transaction. Invalid
fields/types return400, authentication401, missing permission403, stale or busy
state409, wrong media type415, and settings load/write failure422. Reads remain
available while an operation is busy; responses never expose the settings path.

When enabled, omitted layer or merged-image compression choices become `raw`
for16/32-bit PSD and PSB native Save/Save As/Copy and shared-document downloads.
RGB8 and other formats retain their existing defaults. Explicit per-output
Photato options override each component independently. These overrides are a
Photato extension; exact Photoshop dialog/default equivalence remains open.
`saveEncodingOptions` preserves the requested choices, including omitted fields.
The new `effectiveSaveEncodingOptions` state applies current application defaults.
Thus a later preference change affects future ordinary Saves using defaults.
Each output operation snapshots its preference before background encoding;
already-running downloads retain that snapshot. Native save/recovery operations
and document sheets reject settings changes while busy.

Set `maximizePSDCompatibility` to `always`, `ask`, or `never`. Always includes
a merged preview. Ask prompts on eligible desktop saves and includes the preview
for unattended saves and downloads. Never omits the preview for RGB/8 PSD and PSB
files without saved channels. Other documents keep their previews under the
application preference. The version 4 settings archive records this choice and
loads settings files without it as Always.

A Photato API client can explicitly choose the output independently of the
desktop preference. Set `"psdMaximizeCompatibility":false` in `options` for
`document.save`, `document.saveAs`, or batch output. Use the same JSON in the
`X-Photato-Export-Options` download header, or in `encodingOptions` for Photato
`/v1/action-jobs` PSD output. Explicit omission requires RGB/8 without saved
channels. Use `true` to include the merged preview. Adobe
`/v2/execute-actions` uses its published compatibility default. [Adobe Firefly
technical notes](https://developer.adobe.com/firefly-services/docs/photoshop/getting-started/technical-usage-notes/).


### Original PhotoCraft project input (step153, qualified subset)

Photato adds `pcraft` to `X-Photato-Open-Format` and accepts original PhotoCraft v1 ZIP bytes with `Content-Type: application/vnd.photocraft.project` on `POST /v1/documents/import`. The registered native Open type is `org.photocraft.project`; the MIME/type names describe this local adapter, not a published Adobe format. Format recognition inspects the container/manifest instead of trusting its extension. Upload limits remain64MiB,4,194,304 canvas pixels and128MiB native document memory. Native Open additionally reads stable directory projects; choose **PhotoCraft Project** in the format selector to select a directory.

The shared Swift adapter retains supported RGB8/16/32 raster layers, nested groups, visibility, opacity, blend/clipping settings, protection, color labels, independent grayscale masks, vector masks, saved/work paths, GRAY8 selections and RGB profiles. Pixel tiles retain off-canvas data and hidden RGB. Float32 samples remain linear and retain their bits. IDs map deterministically from exact source UInt64 IDs; `pcraft.manifest` in native source metadata is original provenance, never current editable state. Imported documents have no writable source association: Save As creates a Photato document and leaves the original project unchanged. Existing editing commands, undo/redo and native downloads operate on the imported model. Partial protection requires explicit native archive version12 for API downloads.

`POST /v1/action-jobs` accepts the same ZIP subset as a resource input and produces its existing output formats through the same engine. Existing action, canvas,64-layer,64MiB resource and128MiB model limits still apply. `/v2/execute-actions` and `/v2/create-composite` retain Adobe input policy and reject `.pcraft`; no Adobe route or field was invented. `documentOpening.pcraft` and `actionJobs.photatoAdditionalInput` report the separate scopes.

Unknown fields or unrepresented features reject the entire import with the existing decode/job error envelope. This includes non-RGB modes, nonzero unbounded raster defaults, explicit empty/off-canvas/high-precision selections, fill opacity, fill/adjustment/type/shape/Smart Object content, effects, artboards, auxiliary channels, guides, patterns, comps, timeline and unsupported metadata. No preview is flattened as a substitute. Native editable import is bounded to512layers,1,025surfaces,16MiBmanifest,4MiBprofile blobs and512MiBsource payloads; caller raster limits further bound decoding and allocation. This is a migration subset, not complete PhotoCraft or Photoshop parity.


### Off-canvas raster-mask feather boundaries (step154, qualified boundary repair)

The shared native mask sampler uses outside-mask coverage at a canvas edge when the raster layer extends beyond that edge. Canvas-contained raster controls retain the prior edge-extension behavior. This correction applies to desktop preview, Apply Mask and exports, Photato imports/previews/downloads, and output from both Photato and Adobe-compatible action jobs. It adds no routes, commands or schema fields. Permission, validation and isolated-job lifecycle rules are unchanged.

The new Photoshop reference controls qualify this boundary condition only. The Gaussian feather kernel, vector edge coverage and broader Photoshop byte equivalence remain open; see the step154 development record. Scaled/rotated raster and group/other-content boundary behavior requires further independent qualification.

## Native raster filters (step157)

`filter.apply` adds a prepared, undoable command on an existing shared pixel layer:

```json
{"command":"filter.apply","revision":"<current revision>","parameters":{"layerID":"<layer UUID>","filter":{"kind":"unsharpMask","amount":100,"radius":2,"threshold":3}}}
```

Filter kinds: `gaussianBlur`, `boxBlur`, `motionBlur`, `unsharpMask`, `highPass`, `addNoise`, `mosaic`, `average`. `/v1/capabilities` exposes `filters` with a strict per-kind schema, targets and limits. All parameters besides `kind` are optional and use the native dialog defaults. Unknown parameters, wrong types and out-of-range values reject without editing. RGB8/16 operate on encoded samples; RGB32 operates on linear samples. Pixel selections use document coordinates; masks and layer composition metadata remain intact. Transparency protection preserves alpha. Composite component/mask targets are unavailable. Existing API sharing, revision, busy, cancellation and resource limits still apply. The filter engine caps raster layers at8,388,608 pixels; API document/job limits may be smaller.

| Kind | Parameters (default) |
|---|---|
| gaussianBlur / highPass | radius0.1–1000 (5) |
| boxBlur | integer radius1–1000 (5) |
| motionBlur | angle−360–360 (0), integer distance1–2000 (10) |
| unsharpMask | amount1–500% (50), radius0.1–1000 (1), integer threshold0–255 (0) |
| addNoise | amount0.1–400% (10), distribution uniform/gaussian (uniform), monochromatic boolean (true), UInt32 seed (1) |
| mosaic | integer cellSize2–200 (10) |
| average | no parameters; averages selected raster samples |

The existing `/v1/action-jobs` and Adobe-compatible `/v2/execute-actions` use the same engine. Inline actionJSON uses `$Avrg` for Average, `boxblur` for Box Blur, and the other kind names as action events (the local aliases `average` and `boxBlur` also work). Explicit parameters: pixel quantities as `{"_unit":"pixelsUnit","_value":5}`, angle as `angleUnit`, amounts as `percentUnit`, numeric threshold, and noise distribution `{"_enum":"distribution","_value":"uniformDistribution"}` or `gaussianDistribution`. Noise requires boolean `monochromatic`; the local Adobe adapter uses seed1 and does not invent an Adobe seed field. Generic action options remain supported as before. These are raster edits with existing native/PSD/PSB/TIFF persistence, not Smart Filters. Gaussian uses three running-box passes, Motion Blur at most257 line samples, and Photoshop numerical equality is unqualified. Full endpoint conformance is still partial.


## Editable layer styles (step158)

`layer.style` replaces the entire style for one to64 unique `layerIDs` in one native Undo transaction. `style: null` clears it. Omitted style fields use native defaults; unknown fields and invalid values reject. Read `layers[].style` to copy a complete style, including complex gradient/pattern definitions. Capability discovery includes `layerStyles.schema`, kinds, bounds and limitations. Full locks, busy drafts and stale revisions use the existing shared edit guards. Styles are independent of the pixel selection.

```json
{"command":"layer.style","revision":"CURRENT_REVISION","parameters":{"layerIDs":["LAYER_UUID"],"style":{"effects":[{"kind":"dropShadow","opacity":0.6,"size":12,"distance":18},{"kind":"stroke","size":3,"color":{"r":1,"g":1,"b":1,"a":1}}]}}}
```

Kinds: `bevelEmboss`, `stroke`, `innerShadow`, `innerGlow`, `satin`, `colorOverlay`, `gradientOverlay`, `patternOverlay`, `outerGlow`, `dropShadow`. The native engine supports up to 32 effects. Styles that require whole-canvas preparation retain an 8,388,608-pixel limit. Colors are SDR RGBA0...1, blend names are the native display names. Gradient/Pattern Overlay require the corresponding native `GradientFill`/`PatternFill` object; pattern IDs must exist in the document. Exact source schemas are in `LayerStyle.swift`, `GradientFill.swift`, `Gradient.swift` and `PatternFill.swift`, and complete objects are observable in state.

Native downloads of styled documents require `X-Photato-Archive-Version: 13`; desktop Save automatically selects13. Older version requests reject with422 instead of losing effects. PSD/PSB retain the represented shadows,glows,solid strokes and color overlays. The remaining four effects require a native original or explicitly flattened raster output. Styled merge and unsupported PSD/TIFF descriptor variants reject. Style rendering is approximate; per-style shared light, simple Inner Bevel and bounded canvas sampling are not full Photoshop semantics.

Adobe `POST /v2/create-composite` accepts one to ten `layerEffects.dropShadow` effects for a uniquely named or identified eligible layer. The shadow can set `noise`, `antiAliased`, `layerKnocksOut` and a `Custom` contour. Each curve point uses `horizontal` and `vertical` from 0 to 255, with `continuity` set to true for a smooth point. Photato's `layer.style` and `layer.style.patch` use normalized contour points with optional `smoothPoints`. Eligible shadows stay editable in PSD and PSB. Exact Adobe rendering and other advanced effect mappings remain open. Eligible RGB Drop Shadow stacks, including basic Pattern Overlay combinations, render by region on large documents. Native and HTTP previews share the bounded renderer. Supply both output dimensions in `X-Photato-Viewport` to request a reduced view of an eligible uniform-shadow RGB canvas. The app and the composite, channel and proof PNG routes share that reduction.

## Classic adjustments (step163)

There are40 typed commands. `adjustment.create` takes `adjustment` plus an optional `name`, creates an editable layer and builds its mask from the selection. `adjustment.set` takes `layerID` and a complete `adjustment` description of the existing kind; omitted settings use defaults. `adjustment.apply` takes `layerID` and `adjustment`, bakes an ordinary RGB pixel layer within the selection and commits one native Undo edit. Smart Object/component/mask targets reject. Creation and editing retain native layer history, masks, opacity and blending.

Example parameter object: `{"adjustment":{"kind":"vibrance","vibrance":40,"saturation":-10}}`. Kinds are `vibrance`, `blackWhite`, `photoFilter`, `channelMixer`, `selectiveColor`. Discover strict per-kind schemas/defaults/limits in `capabilities.classicAdjustments`; read `layers[].classicAdjustment` for current values. Unknown/wrong-typed/out-of-range fields reject before mutation. All three commands use the prepared native transaction, reject component/mask targets and validate candidate layer/memory limits before commit. Standard revision/busy/permission/resource guards apply. Native downloads retaining these layers require `X-Photato-Archive-Version: 17`; older versions return422. The minimum stays unchanged for older content.

Percentages are integers. Black & White `weights` has six entries: Reds,Yellows,Greens,Cyans,Blues,Magentas (−200...300), with optional `tint` RGBA or null. Photo Filter takes opaque normalized `color`, `density`0...100 and `preserveLuminosity`. Channel Mixer `matrix` has three output rows (RGB), each with four source percentages (RGB plus Constant, −200...200); `monochrome` uses row0 for gray. Selective Color `adjustments` has nine CMYK rows (Reds,Yellows,Greens,Cyans,Blues,Magentas,Whites,Neutrals,Blacks), −100...100, and `relative` boolean. RGBA colors require alpha1. These are bounded PhotoCraft approximations, not qualified Photoshop-exact results.

Adobe `POST /v2/edit` now accepts the pinned `EditRequest` subset: URL image input, optional `edits.color.vibrance` and `.saturation` (integers −100...100), and one to25 PNG/JPEG outputs with a destination and optional corresponding compression/quality. It edits the input composite in an isolated native document, then uses the existing202/status/job/asset lifecycle. Other Lightroom options, RAW/XMP, presets, white balance and Creative Cloud resources return explicit unsupported errors. Input support is local PNG/JPEG and represented PSD/PSB/TIFF, with existing bounds. No Adobe Camera Raw numerical equivalence is claimed.

The execute-actions route additionally recognizes `vibrance`, `blackAndWhite`, `photoFilter`, `channelMixer` and `selectiveColor` actionJSON subsets. Colors use `RGBColor` with `red`, `grain` and `blue`; unsupported descriptors and contexts fail explicitly. Current coverage is five partial and three unimplemented published routes. Request schema and native job behavior are tested; independent Photoshop action captures and output fidelity remain open. See [evidence](CLASSIC_ADJUSTMENT_REFERENCES.json).

## Color Lookup LUT grading (step164)

The existing40 typed commands now include Color Lookup in `adjustment.create`, `adjustment.set` and `adjustment.apply`. `{"kind":"colorLookup","preset":"warm","dither":false}` selects a generated Photato look. Use `lutID` instead of `preset` for an uploaded table; omit both for identity. `interpolation` is `trilinear` (default) or `tetrahedral`; `dither` defaults to true. Set replaces the settings. Native selection masks, locks, one-step history and stale/busy guards apply.

With document uploads/downloads enabled, `POST /v1/luts` accepts raw `application/octet-stream` data and `X-Photato-LUT-Name` containing a percent-encoded basename ending in `.cube`, `.3dl` or `.look`. The201 response has `lutID` and `lut` metadata. Uploads allow64MiB per file,16 cached tables and 64MiB total retained cache memory. `GET /v1/luts` lists the session cache; `POST /v1/luts/clear` with an empty body clears it. Stop or disabling transfers also clears the cache; tables already assigned to layers remain embedded.

`GET /v1/documents/{shareID}/layers/{layerID}/lut` downloads the original imported bytes or a generated Cube. Optional `X-Photato-Revision` prevents stale exports; revocation and concurrent edits are checked again after encoding. Read the filename and table metadata from `layers[].colorLookup.lut`; the state also includes interpolation/dither. No arbitrary filesystem paths are accepted. Discover the detailed schemas/routes/limits in `capabilities.colorLookup`. Editable native output requires `X-Photato-Archive-Version: 18`; older explicit versions reject. Blank and Tetrahedral LUT layers require native saving; PSD/PSB supports loaded Trilinear tables within its16MiB descriptor bound. Little-endian layered TIFF clrL, ICC abstract/device-link and CSP are not yet supported.

Adobe and Photato action jobs accept a bounded `colorLookup` descriptor with `lookupType` enum `colorLookupType/3DLUT`, `LUTFormat` enum `LUTFormatType/LUTFormatCUBE` (or3DL/LOOK), `dataOrder` enum `colorLookupOrder/rgbOrder`, `tableOrder` enum `colorLookupOrder/bgrOrder`, `LUT3DFileName`, `LUT3DFileData:{"_rawData":"base64","_data":"…"}` and optional boolean `dither`. Put the descriptor array string in the existing `options.actions[].source.content` with `contentType:application/json`. The51,200-character inline-program limit still applies; use the Photato upload route for ordinary large LUTs. Arbitrary local paths, abstract/device-link profiles and unsupported descriptors reject. The create-composite contract has no corresponding LUT adjustment entry, so no Adobe extension route was invented. Exact Photoshop action/rendering qualification remains open. [Provenance and test evidence](COLOR_LOOKUP_REFERENCES.json).


## Liquify (step165)

Use `filter.apply` with `filter: {"kind":"liquify","liquify":{...}}`. Pixel layers bake the result; Smart Objects append an editable filter, and `smartFilter.set` replaces its settings in the same native history path. State returns the full program. Native downloads of editable Liquify require `X-Photato-Archive-Version: 19`. Unsupported PSD/PSB mesh interchange fails explicitly; flatten/rasterize deliberately or save native to retain editability.

A minimal program is `{"width":640,"height":480,"strokes":[{"tool":"forwardWarp","size":100,"points":[[200,200],[240,210]]}]}`. Coordinates are target pixels, y down, with optional third-component pressure0…1. Zero/omitted width and height use the current target; saved dimensions scale the mesh on another target. Smart Objects use the placed filter canvas. Brush defaults are size100, density50, pressure100 and rate80. Supported tools and face parameter names/ranges are advertised in `filters.liquify`; unknown keys/invalid values reject atomically. Limits:8,388,608 pixels,2,048 strokes,32,768 total points,16 faces and250million visited mesh nodes. POST document command bodies allow4MiB; other route limits are unchanged.

`liquify.faces` takes a `layerID` and optional existing `filterID`, with the normal current revision. It returns `{revision,width,height,faces}` from local Apple Vision without editing the document or history. Each face contains normalized `[x,y,width,height]` bounds for `bounds,leftEye,rightEye,nose,mouth`. Supply these as `faces:[{"geometry":...,"parameters":{"smile":30}}]` in the Liquify program. Parameters default to0 and range−100…100. Detection can return an empty list or fail if the local model is unavailable. Concurrent/stale/revoked sharing rejects the result. Freeze masks protect face warps as well as brush deformations.

Mesh import/export uses UTF-8 JSON `{"format":"PhotatoLiquify","version":1,"settings":...}` in `.photatoliquify` files (maximum4MiB), the same settings used by the UI and API. Local workspace Undo, zoom/pan and overlays are presentation state; API clients manage their own preview presentation and can use normal document preview after an undoable edit. Shared-mask/blending effects apply through the existing Smart Filter pipeline.

Adobe's published execute-actions envelope remains supported for the previously documented action subset. Adobe Liquify mesh descriptors, Photoshop `.msh` files and exact proprietary face deformation are **unsupported**, with explicit errors rather than invented compatible JSON. These open gaps do not remove existing Adobe routes. See [Liquify references and limits](LIQUIFY_REFERENCES.json).


### Alpha channels and Quick Mask (step167)

`channel.edit` adds shared native history transactions for create/delete/duplicate/rename/move, saveSelection/loadSelection, quickMask, options, stroke/fill/invert and filter. `channel.view` selects an alpha UUID, `quickMask` or `RGB`, with an optional overlay flag. Read `/v1/capabilities` for parameter schemas and action names. Parameter names not applicable to an action are rejected; revision, busy, share revocation and resource limits apply. Channel state includes IDs, names and overlay settings; `channel-preview.png` uses the shared channel view and `preview.png` stays the image composite.

Example parameters for `channel.edit`: `{"action":"saveSelection","name":"Subject"}`; then `{"action":"loadSelection","target":"<channel UUID>","mode":"replace","invert":false}`. Quick Mask uses `{"action":"quickMask","enabled":true}`; painting uses `{"action":"stroke","target":"quickMask","points":[{"x":20,"y":30}],"size":20,"value":0}`. Black protects, white selects. `options` accepts `overlayColor` (three RGB numbers), `opacity` and `indicates` (`maskedAreas`/`selectedAreas`). `fill` requires value0–1; stroke also accepts hardness/opacity0–1 and pressure0–1. All coordinates are document pixels. The channel engine keeps layer pixels unchanged.

Native downloads containing channels require `X-Photato-Archive-Version: 20`. Alpha planes retain document8/16/32-bit depth; loaded selections currently use GRAY8. PSD/PSB channel export is explicitly unsupported; preserve edits in Photato. Flat image exports contain the composite. Dedicated published Adobe endpoints do not cover these operations; Adobe channel actionJSON descriptors remain unsupported. This increment raises typed Photato commands42→44 without changing existing clients. See [channel evidence](ALPHA_CHANNEL_REFERENCES.json).


### Content-Aware Fill (step168)

`contentAware.fill` fills the current selection on an ordinary raster layer using the same native synthesis and prepared history edit as the desktop workspace. Supply `layerID`; `output` is `current`, `new` (default), or `duplicate`. Settings and strokes are optional. Read `/v1/capabilities` for the settings/stroke schemas and limits. Document state reports availability and whether the workspace is open. A desktop workspace blocks concurrent API document editing; stale revisions, invalid settings and sharing revocation cannot publish an edit.

Example parameters:

```json
{
  "layerID": "<layer UUID>",
  "output": "new",
  "settings": {
    "sampling": "auto",
    "colorAdaptation": "default",
    "rotation": "none",
    "scale": false,
    "mirror": false,
    "sampleAllLayers": false,
    "seed": 1
  }
}
```

Sampling accepts `auto`, `rectangular` (with `margin`, default 64), and `custom`. Custom sampling starts from an optional `samplingChannelID` or an empty source region; add sampling strokes when no saved alpha channel is supplied. `strokes` contain `target` (`sampling` or `selection`), `kind` (`brush` or `lasso`), `add`, `size` and `points` as `[x,y]` document coordinates. Selection strokes run first, then sampling strokes; the resulting selection is retained in the output. Source sampling excludes the fill area and transparent pixels. Color adaptation accepts `none`, `default`, `high`, `veryHigh`; rotation accepts `none`, `low`, `medium`, `high`, `full`. Scale and mirror permit transformed source patches. An unchanged seed produces deterministic output for identical inputs.

The canvas/source budget is 16,777,216 pixels. The synthesis region, including transformed sampling variants, is limited to 4,194,304 pixels. At most 256 strokes and 16,384 total stroke points are accepted. Unknown settings, invalid ranges and a source region with no usable pixels fail explicitly. Output preserves the document depth/profile; RGB32 retains HDR values. One native transaction covers the output and selection, including Undo/Redo. No archive version change is required by this operation.

There is no dedicated CAF endpoint in the pinned Adobe Photoshop v2 contract. Content-aware actionJSON descriptors remain unsupported; Photato does not invent an Adobe route or claim Adobe model/pixel equivalence. The typed Photato catalogue increases from 44 to 45 operations. See [fill evidence](CONTENT_AWARE_FILL_REFERENCES.json).


### Content-Aware Scale (step169)

`contentAware.scale` resizes an ordinary raster layer or its selected pixels with the same native seam-carving and history edit used by the canvas transform. Required parameters are `layerID`, `width` and `height` (integer output pixels). Optional integer `x`/`y` set the output top-left in document coordinates; omitted coordinates retain the original region center, rounded down to an integer origin. `amount` is0–100 (default100); zero uses ordinary bilinear scaling. `protectChannelID` names a saved alpha channel; `protectSkinTones` enables the native RGB skin heuristic. Both protection sources can be combined.

Example parameters:

```json
{
  "layerID": "<layer UUID>",
  "width": 1200,
  "height": 800,
  "amount": 100,
  "protectChannelID": "<alpha channel UUID>",
  "protectSkinTones": true
}
```

The selected region is its nonzero coverage bounds; otherwise the operation uses the whole transformed layer, including off-canvas storage. Selection coverage follows the same seams as the image and moves to the output. The layer name, effects, depth and working profile are retained. Whole-layer masks use geometric linked/unlinked mapping; selected-pixel edits preserve mask positions. Nonlinear seam deformation of masks is not yet qualified. No archive schema change is required.

The maximum dimensions are60,000 pixels per side, with16,777,216 pixels per source/output/intermediate buffer and a500,000,000 estimated seam-pixel processing budget. The latter limits the total requested change as well as image size. Image, position and transparency locks must be clear. Schema/type errors, invalid ranges, unavailable protection channels and processing limits fail explicitly. The desktop preview is cancellable and cannot be overwritten by a stale request. Both desktop and API commits use one undo transaction; busy/stale/revoked API edits cannot publish results.

State exposes transform availability, preview activity and errors; `/v1/capabilities` describes bounds and semantics. This raises the Photato typed catalogue from45 to46 operations. Adobe's pinned v2 contract has no dedicated content-aware-scale endpoint; its actionJSON descriptor remains unsupported. Exact Photoshop pixels and live interaction remain unqualified. See [scale evidence](CONTENT_AWARE_SCALE_REFERENCES.json).


### Crop, straighten and edge fill (step170)

`document.crop` accepts integer `x`, `y`, `width` and `height` in original document pixels. The rectangle can extend outside the old canvas. Optional `angle` is the clockwise crop-frame angle in degrees; the output applies its inverse rotation to straighten the image. The canvas becomes `width`×`height` without resampling to a different resolution. Original working profile, depth and resolution are retained.

```json
{
  "x": -100,
  "y": -60,
  "width": 1400,
  "height": 960,
  "angle": 2,
  "deleteCroppedPixels": false,
  "fill": "contentAware",
  "seed": 1
}
```

`deleteCroppedPixels` defaults to true and trims ordinary raster image storage. False retains off-canvas raster content with editable affine geometry. Smart Object source documents, vector/type data and masks remain editable. Saved alpha channels and paths follow the canvas transform; the active selection is cleared. The desktop's preview/commit/cancel and API use one shared prepared edit and Undo/Redo transaction.

`fill` accepts `transparent` (default), `background` and `contentAware`. Background uses optional `backgroundColor` as three0–1 RGB values, default white. Fill targets gaps exposed outside the original canvas; interior transparency remains untouched. Existing retained off-canvas pixels are reused. Fill output is an additional editable raster layer. `seed` is an optional unsigned32-bit deterministic variation seed.

Dimensions are1–60,000 pixels per side, limited to16,777,216 source/output canvas pixels. Deleting cropped pixels has a64MP total raster processing budget. Content-aware fill currently allows up to4,194,304 output pixels. Invalid types/ranges, missing source samples and exceeded budgets fail explicitly. Desktop draft state blocks API mutation; stale revisions, cancellation and sharing revocation cannot publish partial results. State exposes crop availability and preview activity/error; `/v1/capabilities` describes current limits.

The Photato catalogue now contains47 typed operations. Adobe's `/v1/auto-crop` in the v2 GA contract is a separate automatic detection workflow; this manual crop operation does not implement it. Manual crop actionJSON remains unsupported. See [crop evidence](CROP_WORKFLOW_REFERENCES.json) for pending Photoshop fidelity and advanced options.


### Patch, Content-Aware Move and Red Eye (step171)

All three operations use the same prepared Swift edit as the desktop, with revision validation, busy-state rejection, cancellation on revoked sharing and one history transaction. They require an unlocked ordinary raster layer. Results preserve depth, layer/mask placement and transparency protection; RGB image targets are supported. The catalogue now has 50 typed operations. `state.regionRetouch` reports availability, selection presence and preview state; `capabilities.regionRetouch` describes limits.

- `retouch.patch`: required `layerID`, integer `dx`, `dy`. Optional `mode` (`source` or `destination`), `type` (`normal` or `contentAware`), `diffusion` (1–7, default 5), `transparent` (false), `structure` (1–7, default 4), `color` (0–10, default 0), `sampleAllLayers` (false), `seed` (UInt32, default 1). Source repairs the current selection using the dragged-to region; Destination repairs the dragged-to region using the selected pixels. Both regions must remain inside the canvas.
- `retouch.move`: required `layerID`, `dx`, `dy` in document pixels. Optional `mode` (`move` or `extend`), `scaleX`/`scaleY` (1–1000%, default 100), `angle` (−360…360°, default 0), `structure`, `color`, `sampleAllLayers`, `seed`. Transform centers on the selection; Move fills its vacated area, while Extend retains it. The result selection follows the destination.
- `retouch.redEye`: required `layerID`, integer `x`, `y`, `width`, `height`. Optional `pupilSize` (1–100%, default 50) and `darken` (0–100%, default 50). This is a bounded red-dominance correction, preserving neutral highlights, alpha and selection clipping.

The canvas budget is 16MP and the temporary retouch/solve region budget is 4MP. API-wide transfer/document limits also apply. Invalid parameters return 400; stale or busy edits return 409. Settings and availability are discoverable through the typed schemas. Pattern Patch, mask/channel targets, exact Adobe output and complete preference persistence remain open. No dedicated Adobe v2 endpoint corresponds to these tools; the generic execute-actions descriptors remain unsupported rather than being silently approximated or assigned invented routes.


## Image stacks (step178)

`document.imageStack` creates a new shared unsaved document from `sources:[{"id":"shared UUID","revision":"current revision"},…]` with optional `name` and `settings:{"align":false,"createSmartObject":true,"mode":"median"}`. Two to seven unique sources must include the command target; enable document transfers and leave one sharing slot. No local paths are accepted. `createSmartObject` defaults false, `align` false, `mode` none. A statistical mode requires `createSmartObject:true`. Source files/documents/history remain unchanged. Each input composite becomes a retained photo layer in the first input's working profile/depth, with maximum input width/height as canvas. Optional shared Auto alignment retains that canvas.

Modes: `none`, `entropy`, `kurtosis`, `maximum`, `mean`, `median`, `minimum`, `range`, `skewness`, `standardDeviation`, `summation`, `variance`. Change an existing instance with `smartObject.stackMode`, `parameters:{"layerID":"UUID","mode":"mean"}`. This is one ordinary Undo transaction. Source replacement/edited-content saving preserves each instance's own mode and re-renders its cache, retaining outer transforms, masks and Smart Filters. Removing a mode restores ordinary compositing. RAW source replacement rejects when it cannot retain a statistical mode.

Creation returns HTTP201 document state plus `imageStackResult:{sourceCount,aligned,mode,smartObject}`. Participating sources expose `imageStack.operationID`; `document.imageStack.cancel` with that UUID requests cancellation. No publication occurs after cancellation, revoked permissions/shares, stale source revisions or conflicting lifecycle work. Refresh revisions after cancellation. Invalid request400, missing permission403/source404, stale/busy409, limits413, unsupported processing422 and share capacity429 use the existing envelope. Global `imageStackState` exposes native open/loading/rendering/sourceCount/ready and API creation state. Layer Smart Object state includes its mode and revision. Mode changes apply only to the addressed instance; edited source contents still update ordinary shared instances.

Native23 retains editable statistical metadata. Native downloads require `X-Photato-Archive-Version: 23` for these documents; lower declarations reject. PSD/PSB statistical export rejects explicitly, so use native files for editable stacks or flattened raster exports. Native supports2–16 sources,8MP per canvas and16MP combined sample grid; existing Smart Object64MiB source/256MiB decoded and API4MP/64layers/128MiB caps apply. Population variance and normalized entropy/skewness/kurtosis follow PhotoCraft.8/16-bit samples clamp/quantize;32-bit sums preserve HDR range. These are documented working conventions, not Photoshop byte-equivalence claims.

The published Adobe `/v2/execute-actions` and existing `/v1/action-jobs` accept the installed `applyImageStackPluginRenderer` action with `imageStackPlugin:{"_class":"$medn"}` on the active RGB Smart Object. Class mappings are `$avrg` mean, `$summ` sum, `$minn` minimum, `$maxx` maximum, `$medn` median, `$vari` variance, `$stdv` standard deviation, `$skew` skewness, `$kurt` kurtosis, `$rang` range and `$entr` entropy. Optional `name`/`$Nm  ` is descriptive text. Unknown fields/classes reject; this does not run plugins. Use flattened PNG/TIFF output until editable PSD transport is supported. No dedicated Adobe source-loading endpoint is invented. [Evidence and limits](IMAGE_STACK_REFERENCES.json).

## Artboards (step183)

`artboard.edit` uses the normal command envelope and current revision. `operation` is `create`, `convert`, `configure`, `duplicate`, `guides.clear` or `ungroup` (removes board metadata while retaining the group). Create requires `name` and `bounds`, with optional top-level `layerIDs` and `background`. Convert requires `layerID` and `bounds`, with optional background. Configure requires `layerID` and bounds, with optional name/background/guides/moveContents (default true). Duplicate requires layerID and destination bounds of the unchanged source size, with optional name. Clear/ungroup require only layerID. Irrelevant parameters reject.

Bounds contain integer x/y/width/height in logical pixels. Negative coordinates expand/rebase the physical canvas without resampling; document state exposes originX/originY. Background is RGBA0–1; guides are axis horizontal/vertical and finite local pixel position, at most512. Native schema discovery describes limits. Each edit is one native prepared transaction with matching Undo/Redo, lock/selection/structure validation and stale/busy/revocation guards. Layers expose dimensions/background/preset/guides. Presentation-only names/guides visibility is observable state.

`artboard.export` requires `layerIDs` and `format` (`png`, `jpeg`, `tiff`, `photato`, `pdf`), document transfers enabled and the current revision. Image/native formats require one board; PDF accepts multiple distinct board IDs in output order. It returns binary bytes with the matching Content-Type and preserves document/history. Output is capped at128MiB and stale/revoked results are discarded. Native artboard downloads through the ordinary file route require `X-Photato-Archive-Version: 27`; per-board `photato` exports explicitly use the current native format.

`POST /v2/create-artboard` follows the pinned Adobe request envelope with1–25 `images` (URL source, optional1–255-character name), optional integer `artboardSpacing` (local subset0–32768; default50), and1–25 outputs. The shared engine arranges source composites horizontally as raster children in real native artboards. Existing resource-job authentication/enablement,202 response/status polling, hosted expiry and HTTPS PUT transport apply. PNG/JPEG/TIFF and a document/layer/artboard JSON manifest subset are supported. Cloud/embedded storage, PSD/PSDC artboards, output resizing/JPEG scan, full descriptor manifests and exact Adobe image results remain unsupported and reject explicitly. See [evidence and limitations](ARTBOARD_REFERENCES.json).

## Frames (step184)

`frame.edit` uses the normal revision-checked command envelope. Operations and parameters:

- `create`: name, bounds `{x,y,width,height}`, definition; optional layerIDs. Creates an empty frame or groups existing layers.
- `fromLayers`: name and layerIDs; computes their union bounds and preserves editable children.
- `convert`: layerID of a shape/type layer; captures its outline as an empty frame.
- `configure`: layerID and complete definition (required width/height, optional shape/sides/customPath/strokeWidth/strokeColor/strokeAlignment).
- `transform`: layerID, transform `{a,b,c,d,tx,ty}`, optional contents (default true). Applies an affine delta in physical document coordinates; false changes only the frame boundary.
- `contents.transform`: layerID and transform; retains the frame boundary and embedded sources.
- `fit`: layerID, optional fit (`fill`, `fit`, `original`; default fill); requires one image child.
- `clear`: layerID; removes contents while retaining the frame.

Shapes are rectangle/ellipse/triangle/polygon/custom. Custom geometry uses the exposed VectorPath schema, normalized to the dimensions, with closed contours, fill rule and bounded knots. Stroke width is0–1000 document pixels; alignment inside/center/outside and RGBA color. Unsupported/irrelevant fields reject. Existing API canvas/layer/byte budgets and locks apply. Frame definitions and availability/target/shape/sides are visible in state; target and tool options describe desktop presentation. Content operations are independent of that transient desktop target.

`frame.place` takes layerID, sourceDocumentID, sourceRevision and optional fit. It replaces all frame descendants with one editable embedded Smart Object snapshot. Sources must be explicitly shared; source/target revisions, sharing, busy state and cancellation are checked before commit. Each operation shares the native prepared transaction and Undo/Redo. Source bytes survive fit and content transforms. Ordinary native file downloads containing frames require `X-Photato-Archive-Version: 28`; earlier archives reject. Rendered export is supported; editable PSD/PSB frame interchange rejects.

The pinned Adobe v2 contract has no dedicated image-frame operation; its TextFrame schema describes text layout. No Adobe route has been invented. Existing supported Adobe Smart Object commands retain their separate contract, and linked/generative/PSD frame support remains open. [Frame evidence](FRAME_REFERENCES.json).

## Blur Gallery (step185)

Use `filter.apply` with `filter: {"kind":"blurGallery","gallery":{...}}`, or the same filter object in `smartFilter.set`. `gallery.enabled` contains distinct `field`, `iris`, `tiltShift`, `path`, `spin` values. Enabled effects run in that fixed order. Empty enablement is identity. Default settings and strict bounded schemas are published in `filters.blurGallery`; unknown fields reject. The normal layerID/current revision envelope, prepared transaction, locks, cancellation and Undo/Redo apply.

`field`, `iris`, `tiltShift` and `spin` are arrays of at most64 pin records. x/y are normalized source coordinates; blur is source pixels. Iris/spin radiusX/Y and tilt focus/transition are fractions of the shorter source edge. angle/blurAngle are degrees. Iris uses feather/roundness; tilt uses focus/transition; spin uses blurAngle/feather. A common stored Pin schema retains the remaining tool defaults. `paths` has at most16 objects with2–32 normalized points, speed pixels, taper percent, curved and centered flags. Curved paths use Catmull–Rom interpolation.

Bokeh uses lightBokeh/bokehColor0–100 and lightMin/lightMax0–1. Noise uses uniform/gaussian/grain, noiseAmount/noiseRoughness/noiseColor/noiseHighlights0–100, noiseSize0.1–10 and a deterministic UInt32 seed. Spin strobeStrength0–100, strobeFlashes1–30 and strobeDuration0–360 degrees describe bounded explicit exposures. Settings persist with Smart Filters; masks, visibility, blend/opacity and reordering use the existing stack API. Raw raster application bakes one undoable edit; source Smart Objects remain intact.

Editable gallery downloads require native archive29. PSD/PSB gallery descriptor interchange and Adobe blurGallery actionJSON are not qualified and reject explicitly. There is no dedicated route in the pinned Adobe v2 contract, so no route was invented. Raster output continues through supported rendered export paths. Current source limit is8,388,608 pixels; API sharing retains its4MP/64-layer/128MiB limits. Exact Adobe results, full path/motion controls, mask visualization and other limitations remain in [the reference record](BLUR_GALLERY_REFERENCES.json).

## Lens Correction (step186)

Use `filter.apply` with `filter: {"kind":"lensCorrection","lens":{...}}`, or the same object in `smartFilter.set`. Standard layerID/revision, busy/stale guards, selection/locks and one prepared undoable transaction apply. No correction is applied by default. Parameters and defaults appear in `filters.lensCorrection`.

Manual controls are distortion/redCyan/blueYellow/vignetteAmount/vertical/horizontal −100…100, vignetteMidpoint0…100, angle−360…360 degrees and scale5…800 percent. `autoScale` samples all three colour-coordinate borders and searches up to800%; failure to cover rejects. `edge` is transparency/edgeExtension/black/white/color; custom `edgeColor` has four normalized RGBA values. Optional `straighten` contains two distinct normalized `{x,y}` points and adds the nearest horizontal/vertical correction to angle. Smart Object normalization uses its actual filter input after placement and preceding filters.

Provide either an explicit `profile` or `genericFocalLength`12…200mm (35mm equivalent), never both. The generic estimate is the same native lookup as the desktop button and is not manufacturer calibration. Profile fields are name, radial k1/k2, tangential p1/p2, three vignette coefficients and caRed/caBlue radial colour offsets. Profile component toggles are correctDistortion/correctVignette/correctCA. Strict schemas reject unknown/out-of-range/type-invalid fields. Saving/loading desktop settings uses this same JSON representation. Active workspace state includes its settings/tool/preview/grid/zoom/effective scale/history; document edits remain blocked while its desktop draft is open.

The existing Actions API can store/replay the typed filter; `actions.batch` uses the same engine for shared source snapshots, with output-folder permission/revision checks and atomic new-file publication. Native Actions/Batch can also process files. Originals remain untouched. The dedicated File > Automate > Lens Correction dialog remains unavailable.

Editable saving requires native archive30. Editable PSD/PSB lens descriptors and unqualified Adobe lensCorrection actionJSON reject explicitly; no dedicated route exists in the pinned Adobe contract. Rendered exports use existing paths. Source processing retains the8,388,608-pixel limit and API sharing keeps its separate4MP/64-layer/128MiB bounds. Manufacturer profiles, exact Adobe output and other gaps are recorded in [Lens evidence](LENS_CORRECTION_REFERENCES.json).

## Adaptive Wide Angle (step187)

Use `filter.apply` with `filter: {"kind":"adaptiveWideAngle","wideAngle":{...}}`, or the same filter in `smartFilter.set` and recorded Actions/Batch. LayerID/revision, busy/stale guards, locks/selection and one undoable transaction apply. `filters.adaptiveWideAngle` exposes schema/defaults/limitations. No constraints with scale100 is byte-preserving identity.

Settings: model auto/fisheye/perspective/panorama/fullSpherical; focalLength0…200mm (0 uses default); cropFactor0.1…10; scale5…400 percent; interpolation Nearest Neighbor/Bilinear/Bicubic. Auto chooses Full Spherical for an approximately2:1 image, Fisheye for positive equivalent focal length below17mm, otherwise Perspective. Fisheye defaults12mm, other projections24mm. Panorama is cylindrical. This is not camera/manufacturer/Photomerge calibration.

`constraints` contains at most64 objects and128 total segments. Each has `points` (2…32 normalized `{x,y}` source points), optional `closed` (closed polygons need3points), `orientations` and `angles`. Arrays are empty (free/0 defaults) or have one entry per segment. Orientations are free/horizontal/vertical/angle; angles are clockwise degrees from horizontal, −360…360. Consecutive endpoints must differ. Source normalization uses actual filter input after Smart Object placement and preceding filters. Antipodal/horizon-crossing camera curves reject. The same settings JSON can be saved/loaded in the native workspace.

Document state exposes active workspace settings, preview/rendering, tool, zoom, overlays, selected constraint/edge, pending polygon count, resolved model and local history availability. The native draft blocks external document edits. API clients render their own interaction layer while using the shared correction engine. Editable native downloads require X-Photato-Archive-Version:31; old archive negotiation rejects instead of dropping settings. Editable PSD/PSB and unqualified Adobe actionJSON remain unsupported. No corresponding Adobe operation has been invented. Rendered exports continue through existing routes. Limits and unqualified parity are in [Wide Angle evidence](WIDE_ANGLE_REFERENCES.json).

## Vanishing Point (step188)

`filter.vanishingPoint` takes required `layerID` and optional `settings`, `operations`, `newLayer` (false). Omitting settings reuses saved document planes; an empty operations array saves or clears plane metadata without painting. Each request is one cancellable native transaction with existing revision, stale, busy and sharing guards. Desktop drafts block concurrent document edits.

Settings contain `planes` (up to32), `focalLength`0…100000 pixels (0 infers from the first plane, otherwise the longer canvas axis), and optional `{x,y}` `center`. A root plane has four convex `corners` in document pixels. A related plane has an earlier `parent` index, empty corners, `edge` top/right/bottom/left, `angle`0…180 (default90) and `depth`0.05…20 (default1). Resolved scene corners and metric dimensions are exposed in document and workspace state. Invalid geometry rejects before mutation.

Use `settings.measurements` for up to 512 lines. Each has a zero-based `plane` and two rectified `start` and `end` points with numeric `x` and `y`. The plane corners are at (0,0), (1,0), (1,1), and (0,1). Visible endpoints can extend past a corner or plane edge. Lines that cross the horizon or collapse reject. Pass an empty array to clear the lines. A metadata request can omit geometry and reuse the saved planes.

Each entry in `settings.measurementScales` defines a `root`, positive `pixelsPerUnit`, and `linkedToGrid` boolean for that root and its connected planes. Independent roots have separate scales. Optional top-level `measurementCalibration:{"index":0,"length":60}` applies a known length to the indexed line and updates its family’s scale after the new settings are validated. Document and workspace responses return a `scene.measurements` array with projected document-space endpoints, the root index and calibrated length. Each resolved plane also has `gridIntervals` for its two rectified axes.

Set top-level `renderMeasurements:true` to write lines, endpoint marks, calibrated lengths and angle labels to the target pixel layer on Apply. Set `newLayer:true` to retain that layer and write an independent raster above it. Selection and layer protection follow the same prepared Vanishing Point transaction as Brush, Stamp and Paste. Measurement pixels are optional and the underlying lines remain editable. The flag is a boolean and defaults to false. An empty measurement list adds no annotation pixels. Scene state reports `angleDegrees` separately from length, and workspace state exposes the transient render choice.

Every operation has `kind`, optional `plane` (0), `opacity`0…100 (100) and `clip` (true). Additional fields are:

- `paste`: required `sourceLayerID` referencing a raw raster layer in the original document; optional `at:{x,y}` in plane UV coordinates (0.25,0.25), `width`0.001…20 as a fraction of metric plane width (0.5), `angle`−360…360 clockwise about the paste origin (0). Source aspect is retained in plane metric space.
- `brush`: required `points:[{x,y}]` in document pixels; optional `diameter`1…2000 (40), `hardness`0…100 (50), `color:{r,g,b,a}` with numeric channels0…1 (opaque black).
- `clone`: required `points` and `sourcePoint` in document pixels; optional diameter/hardness as above. Each stroke freezes its visible source including earlier draft operations. The native aligned-source toggle resolves the source point before calling this same engine.

Example parameters, using existing layer UUIDs:

```json
{
  "layerID": "TARGET-UUID",
  "settings": {"planes": [{"corners": [{"x":40,"y":40},{"x":400,"y":70},{"x":360,"y":300},{"x":70,"y":320}]}]},
  "operations": [{"kind":"paste","sourceLayerID":"SOURCE-UUID","at":{"x":0.1,"y":0.1},"width":0.6}],
  "newLayer": true
}
```

Current-layer output preserves placement/masks and applies document selection and transparency/image locks. New-layer output retains the original layer. Smart Object targets require explicit rasterization. Limits are32 planes,256 operations,16,384 points total/4,096 per stroke,128MiB embedded paste sources,8,388,608 canvas/target pixels and134,217,728 raster visits; existing API sharing limits apply as well. Unknown, irrelevant, malformed and out-of-range fields reject.

Native downloads containing saved planes require `X-Photato-Archive-Version:32`. Supported editable PSD and PSB downloads retain their planes. Raster exports remain available. No dedicated Adobe v2 route exists in the pinned contract; no new route is invented. Unqualified Adobe actionJSON and recorded Actions remain explicitly unsupported. Additional gaps are recorded in [Vanishing Point evidence](VANISHING_POINT_REFERENCES.json).

## Brush Settings and presets (step189)

All three commands use the normal shared-document command envelope and revision. `brush.configure` accepts a `brush` object that recursively patches the current tool without changing document pixels. Its schema in capabilities covers diameter/hardness/opacity/color/backgroundColor/erase and all extended `settings`: tip/spacing/angle/roundness/flips, flow/mode, shape/scatter/texture/dual/color/transfer/pose, smoothing/symmetry, noise/wetEdges/buildUp/protectTexture/locks/seed/zoom. Unspecified fields retain current values. Unknown nested keys, incorrect primitive types, invalid enums and out-of-range values reject. Optional tip bitmaps accept null to clear; each bitmap has required width,height and base64 bytes with exactly one coverage byte per pixel.

`brush.presets` requires an `operation`:

- `list`: return current tool and preset metadata.
- `select`: required presetID; apply capture choices and current section locks.
- `save`: required name; optional group and includeSize/includeToolSettings/includeColor (true,true,false).
- `define`: required name, optional group; capture the visible selected area (or canvas) as inverse-luminance coverage, with cancellation and sharing/state admission before saving the preset.
- `rename`: presetID and name, optional group. `delete`: presetID. `move`: presetID and destination index.
- `import`: data in base64, optional format photatobrushes (default) or abr. Creates independent preset IDs and returns unsupported-ABR warnings.
- `export`: optional presetID (otherwise whole library) and format. Returns base64 data. ABR rejects native color/size capture choices, symmetry and custom airbrush rates it cannot preserve; the native format is lossless for supported native settings.

The canvas number keys use the same values. Use `brush.configure` with `{"brush":{"opacity":0.45,"settings":{"flow":0.37}}}` to set 45% opacity and 37% flow. The `brushes.numericShortcuts` capability describes the desktop modifiers and the `brush` state reports the values. A keyboard change advances the brush revision and creates no document history entry. A stroke retains the brush captured at its start.

On the focused canvas, braces adjust the hardness of an antialiased analytic tip in 25-point steps. Left and Right rotate the primary tip by 1° and Shift changes the increment to 15°. Option-digits set smoothing on Brush, Pencil, Mixer Brush and Eraser outside Block mode. To set these values from the API, use `{"brush":{"hardness":0.5,"settings":{"angle":-15,"smoothing":{"amount":0.42}}}}`. Hardness and smoothing use values from 0 through 1. A negative angle rotates clockwise. The `brushes.tipShortcuts` capability describes the eligible tools and keyboard increments. These controls use the same settings and history behavior as the Options bar and Brush Settings panel.

Set `{"brush":{"settings":{"paintMode":"behind"}}}` with `brush.configure`, or include it as a stroke override. Behind paints under existing pixels with Brush. Clear uses `"clear"` and is also available with Pencil through `paint.tool`. These paint modes require unlocked 8- or 16-bit pixel-layer transparency in RGB, Grayscale, CMYK or Lab. A configuration remains available until changed. Setting `paintMode` to `null` returns stroke compositing to the separate `mode` blend setting. The `brushes.paintModes` capability describes the mode names and tool admission. Invalid targets reject atomically.

The `brushes.paintModeShortcuts` capability describes the desktop Brush and Pencil mode keys. Cycle the Mode picker with Shift-plus or Shift-minus on a focused canvas. The direct Shift-Option letter keys set the ordinary paint modes, with Q and R selecting Behind and Clear on Brush. They update the same `brush.settings.mode` and `brush.settings.paintMode` read by state and `brush.configure`. Changes advance the brush revision and apply to subsequent strokes.

Native brush presets carrying either mode require version 4. Recorded raster Brush strokes and Pencil actions carrying either mode require Action version 65. Export such presets in the native format to retain their tool settings. The pinned Adobe endpoint catalogue has no corresponding freehand operation.

Use `{"brush":{"hardness":0.5,"settings":{"tip":null,"roundTipProfile":"calibratedRound"}}}` to use the calibrated falloff with `brush.configure` or as a brush override in `paint.stroke`. The four factory Hard Round and Soft Round presets select this profile. The shared Brush painter applies it to an antialiased analytic primary tip across the hardness range. The earlier `wideSoft` profile retains the build 553 zero-hardness behavior. Omission keeps the active profile and `null` restores the original tip. Brush state and the `brushes.roundTipProfile` capability report the available configuration. Native `.photatobrushes` version 3 and recorded Actions version 64 retain `calibratedRound`. Version 2 presets and version 63 Actions still support `wideSoft`. ABR carries standard diameter, hardness and round-tip settings. Use the Photato format to retain the precise profile. The pinned Adobe v2 contract has no direct freehand brush operation.

`paint.stroke` requires `points:[{x,y}]`. Optional sample fields are pressure0…1 (default1), tiltX/tiltY−90…90 degrees, rotation−360…360 degrees, wheel0…1, and monotonic time0…3600000 milliseconds since stroke start. Optional brush recursively overrides the current settings; presetID applies a preset first. Optional target defaults to pixels; layerID defaults to the active layer. layerMask and smartFilterMask require the corresponding existing mask. alpha requires channelID; quickMask requires an active Quick Mask. Irrelevant target fields reject. Each stroke uses a frozen seed/settings snapshot and is one undoable native command. The native canvas routes the same implementation through its selected target.

Example paint parameters:

```json
{"points":[{"x":30,"y":50,"pressure":0.4,"time":0},{"x":130,"y":80,"pressure":1,"time":200}],"brush":{"size":32,"color":{"r":0.2,"g":0.4,"b":1,"a":1},"settings":{"flow":0.4,"seed":12,"shape":{"enabled":true,"size":{"control":"penPressure"}}}}}
```

The body limit is4MiB, inline preset import is at most3000000 base64 characters, and API strokes have1–4096 samples. Desktop files/strokes have higher bounded limits; see capabilities. Native preset files are version1. Actions containing extended brush/tablet data require action-library version2; old version1 actions retain their painter. Painted document pixels need no archive migration (current native32).

The published Adobe execute-actions `options.brushes` resource path and corresponding paint/path descriptors remain explicitly unsupported. No new Adobe route is invented, and ABR interoperability is not Firefly compatibility. Exact Adobe pixels, full ABR fields, physical bristles and live tablet/platform qualification remain open. See [brush evidence](BRUSH_REFERENCES.json).

## Painting and eraser tools (step190)

**Mode storage update (step221):** Native prepared painting and `paint.tool` now reconcile authoritative RGB/Grayscale/CMYK/Lab components, Indexed palette indices and Bitmap bits before returning previews or committing edits. Native reopen restores the same samples. Untouched component bytes and duplicate palette indices remain unchanged; indexed erasure uses the existing transparent entry when present. Automatic Brush/Pencil layers acquire native components where the mode supports layers. Indexed and Bitmap remain flat. `painting.modeStorage` in capabilities describes this behavior; existing command/parameter contracts are unchanged. All supported mode/depth combinations are covered by focused native and HTTP regressions. Exact Photoshop mode-specific availability, color algorithms and Adobe painting descriptors remain unqualified.

`paint.configure` requires `tool` and `options`. It patches the session settings for that tool without painting or adding history. `paint.tool` requires `tool` and `points`; tool is brush, pencil, colorReplacement, mixerBrush, patternStamp, backgroundEraser or magicEraser. Optional brush/presetID and pixel/layerMask/smartFilterMask/alpha/quickMask targets follow `paint.stroke`; optional options patch the selected tool's settings for this stroke. Each successful stroke is one atomic undoable edit, including any automatic layer creation. Failed, cancelled and stale preparation never changes document pixels or consumes Mixer paint. Magic Eraser requires exactly one point.

The options schema is specific to the tool; unknown or irrelevant fields reject. All fractional values below use0…1:

| Tool | Options |
| --- | --- |
| Pencil | autoErase |
| Color Replacement | sampling: continuous/once/backgroundSwatch; limits: discontiguous/contiguous/findEdges; tolerance; replacementMode: Hue/Saturation/Color/Luminosity; antiAlias |
| Mixer Brush | wet, load, mix, flow; sampleAllLayers; loadAfterStroke; cleanAfterStroke; loadSolidColorOnly |
| Pattern Stamp | aligned; impressionist; placement with scale1…1000 percent, angle in degrees and phaseX/phaseY in document pixels |
| Background Eraser | sampling; limits; tolerance; protectForeground |
| Magic Eraser | tolerance; contiguous; antiAlias; sampleAllLayers |
| Brush | Empty options; use the existing brush settings object |

`patternID` is only accepted for Pattern Stamp and must resolve to a document or library pattern. Without it, the selected library pattern is used. Aligned mode retains the previous stroke phase for the same pattern; unaligned starts at each stroke's first point. Explicit placement.phaseX/phaseY overrides that phase. Available pattern IDs are in painting state. Example parameters:

```json
{"tool":"pencil","points":[{"x":20,"y":30},{"x":90,"y":30}],"options":{"autoErase":true},"brush":{"size":6,"color":{"r":1,"g":0,"b":0,"a":1}}}
```

`paint.mixer` changes session paint without document history. `operation:load` accepts optional color (otherwise foreground); `operation:clean` accepts no other fields. `operation:sample` requires x,y and accepts size,layerID,allLayers,solid. Defaults are current brush size, active layer and Mixer sampling settings. Sampling is asynchronous with normal sharing/revision/cancellation admission. A varied load retains at most256×256 source samples; a solid load uses the hotspot color. Native Option-click uses the same preparation. State exposes reservoir, pickup, remaining amount and tip dimensions. Stroke commit applies configured automatic cleaning/loading; cancelled preview leaves those wells untouched.

Color Replacement and the two new erasers require ordinary pixel-layer targets. Other tools can paint grayscale masks/channels; Sample All Layers on those targets rejects. Brush and Pencil create a transparent layer above nonraster content automatically. Background Eraser converts the recognized native Background representation to an ordinary layer and otherwise rejects locked transparency; Magic Eraser paints background color when transparency stays locked. Selection, inherited protection and target transforms are respected. Body limit4MiB, API points1–4096, generated dabs200000, raster visits134217728, individual footprint and Magic canvas16MP. Request bounds fail explicitly.

The new prepared painting operations are not yet replayable recorded Actions; the recorder preserves them as unsupported steps. Tool-specific options/Mixer reservoir are not stored by the existing brush preset format. Adobe execute-actions brush resources and tool descriptors remain an explicit compatibility gap; no new Adobe HTTP route is claimed. Native archive version remains32. See [painting evidence](PAINT_TOOL_REFERENCES.json).


## Adjustment Brush — step191

The native Adjustment Brush is available through four commands on the existing shared-document command endpoint. All use the normal authentication, current revision, busy and lifecycle guards. Editing responses return the refreshed document state; configuration returns session state without changing document history. Discovery exposes `adjustmentBrush` capabilities and each kind's settings schema/defaults. Native UI and API use the same Swift transaction and Undo path.

| Command | Required | Optional |
| --- | --- | --- |
| `adjustmentBrush.configure` | None | `kind`, `subtract`, `newLayer`, `applyToObject`, `overlay`, `brush` |
| `adjustmentBrush.stroke` | `points` | `kind`, `settings`, `brush`, `layerID`, `newLayer`, `newLayerID`, `subtract` |
| `adjustmentBrush.object` | `x`, `y` | Same optional fields as stroke |
| `adjustmentBrush.edit` | `operation` (`new`, `replace`, `invert`, `mask`) | `layerID`, `kind`, `settings`, `density`, `feather` where applicable |

Kinds are `brightnessContrast`, `levels`, `curves`, `exposure`, `vibrance`, `hueSaturation`, `colorBalance`, `blackWhite`, `photoFilter`, `channelMixer`, `selectiveColor`, `invert`, `posterize`, `threshold`, `gradientMap`. `settings` patches the same-kind existing values or native defaults when changing type. Typed schema/default objects are returned per kind; unknown keys, booleans as numbers and invalid ranges reject. Gradient Map colors accept resolved RGB, HSB or grayscale values.

`configure.kind` sets the default for a new adjustment; use `edit` with `operation:replace` to change an existing layer. Configure toggles object-click mode for the native tool and overlay visibility. `newLayer:true` starts a masked adjustment; it cannot accompany `layerID`. Optional `newLayerID` supplies a UUID only for a newly created layer. Otherwise the current masked adjustment is used, or a new one is created. Subtracting before creating a target rejects. Points use ordinary brush coordinates and sample fields; a partial `brush` overrides the current brush. Mask painting ignores foreground/erase/RGB color dynamics and uses additive or subtractive grayscale coverage.

Example command body (replace the revision with the current shared revision):

```json
{"command":"adjustmentBrush.stroke","revision":"CURRENT-REVISION","parameters":{"kind":"exposure","settings":{"exposure":0.7},"newLayer":true,"points":[{"x":100,"y":100},{"x":180,"y":120}],"brush":{"size":60,"hardness":0.3,"opacity":0.5}}}
```

`object` uses top-left document coordinates and the current visible composite. Apple's local Vision foreground instance at that point supplies coverage, intersected with the current selection. A background/outside point or unavailable model fails explicitly. It does not fall back to cloud processing. Brush opacity does not attenuate the detected object mask; use layer opacity/mask density afterward. Existing masks retain coordinate transforms, density and feather. Locked or disabled masks reject. New adjustment/source pixels remain editable and unflattened.

`edit.new` takes no other parameters and changes the next-stroke session mode. `edit.replace` accepts a kind and partial settings. `edit.invert` accepts only an optional target layer. `edit.mask` takes `density`0…1 and/or `feather`0…100, retaining other mask properties. Irrelevant parameters reject. Each committed stroke/object/replacement/inversion is undoable; cancelled/revoked/stale work leaves the document unchanged. Invalid schemas return400, stale/busy/revoked requests409, unavailable/unsupported editing results retain the existing engine error mapping (for example an out-of-canvas object point422).

State exposes kind/settings, target layer UUID or null, mask density/feather/enabled/inverted or null, `newLayer`, `subtract`, `applyToObject`, `overlay`, and `available`. Limits: request4MiB;1–4096 stroke points and ordinary brush work bounds; object detection8,388,608 canvas pixels/6000 per side; stored object-mask raster16MP. Native archive stays32. Recorded Actions now support library versions1,2,3; version3 stores Adjustment Brush requests and replacement operations with semantic layer targets. Saved object coverage replays without invoking detection again. Existing library limits remain16MiB for native files and60000 base64 characters for API imports; larger recordings can be saved natively but may exceed the API import limit.

No dedicated Adobe Adjustment Brush HTTP route is claimed. The existing Adobe color-adjustment subsets remain supported; masked freehand tool/actionJSON compatibility is still open. Photoshop defaults, complete presets and exact pixel/model parity are unqualified. See [Adjustment Brush evidence](ADJUSTMENT_BRUSH_REFERENCES.json).


## Selection tools — step192

Four commands use the existing authenticated shared-document command endpoint and current revision. Configuration changes tool-session settings without a history entry; editing commands use the desktop's native prepared selection transaction and return updated document state. Discovery includes parameter schemas, `selectionTools` state/result schemas, algorithms, availability and limits. The command catalogue now contains85 operations.

| Command | Required | Optional |
| --- | --- | --- |
| `selection.configure` | None | `mode`, `objectMode`, `sampleAllLayers`, `enhanceEdge`, `overlayColor`, `brush` |
| `selection.quick` | `points` | `brush`, `mode`, `layerID`, `sampleAllLayers`, `enhanceEdge` |
| `selection.object` | `region` | `mode`, `layerID`, `sampleAllLayers`, `enhanceEdge` |
| `selection.brush` | `points` | `brush`, `mode` |

Selection `mode` is `replace`, `add`, `subtract` or `intersect`. Configuration applies an explicit mode to both object and painting defaults. Omitted editing modes use the matching native default. `objectMode` is `Rectangle`, `Lasso` or `Object Click`; it configures the desktop interaction, while API regions are explicit. Configuration does not select a toolbar tool. `brush` partially overrides native Brush Settings. Points use ordinary stroke coordinates/pressure fields, with1–4096 samples. Unknown keys, boolean numbers, nonfinite/out-of-range values and malformed region alternatives reject.

Object `region` must contain exactly one of `point`, `rectangle`, or `polygon`:

```json
{"command":"selection.object","revision":"CURRENT-REVISION","parameters":{"region":{"rectangle":{"x":40,"y":30,"width":280,"height":200}},"mode":"replace","sampleAllLayers":true}}
```

A point is `{"point":{"x":120,"y":90}}`; a polygon is `{"polygon":[{"x":20,"y":20},{"x":160,"y":20},{"x":100,"y":120}]}` with3–4096 vertices. Coordinates use the canvas's top-left origin. Rectangle/lasso initialization runs native iterative color-model graph cut. A point uses Apple's local Vision foreground instance at that location; background/outside/unavailable inference fails explicitly without cloud fallback.

```json
{"command":"selection.quick","revision":"CURRENT-REVISION","parameters":{"points":[{"x":100,"y":100},{"x":180,"y":120}],"brush":{"size":32},"mode":"add","enhanceEdge":true}}
```

Quick Selection follows image edges from the stroke using native seeded graph cut and boundary refinement. `enhanceEdge` applies the shared native matting refinement. Sampling uses the selected raster with placement/masks, or visible composite when requested or the source is nonraster. Locked layers may be sampled. An explicit unknown layer rejects. Original image pixels are unchanged.

Selection Brush paints grayscale soft coverage using brush size/hardness/opacity and other applicable native brush settings; foreground color, erase mode and RGB color dynamics are ignored. Add/Subtract accumulate coverage, Replace starts fresh and Intersect combines the painted coverage. Native overlay color defaults to translucent red. Selection mode modifiers and preview cancellation use the existing canvas lifecycle.

State includes `available`, `objectMode`, `objectSelectionMode`, `paintSelectionMode`, `sampleAllLayers`, `enhanceEdge`, `overlayColor` and `previewActive`, plus the existing selection bounds/soft-coverage state. Each editing operation is undoable. Invalid schema requests return400; stale/busy/revoked requests return 409; engine-unavailable or invalid editing contexts retain the existing error mapping. Cancellation does not commit partial coverage.

The API retains its shared-document4,194,304-pixel ceiling and4MiB request limit. Native selection tools allow16MP; Enhance Edge and point inference allow8,388,608 pixels, with point inference also limited to6000 pixels per side. Graphs use at most160000 working pixels before full-resolution boundary refinement. Native brush size is1–2048. RGB-document analysis uses SDR/sRGB proxies; channel/component-specific detection is unsupported.

Native archives remain version32. Action libraries1–4 are readable; version4 saves resulting coverage with original canvas dimensions, so replay does not silently rerun detection. Existing library/import size limits still apply. No dedicated Adobe selection-tool HTTP route is claimed, and corresponding actionJSON descriptors remain unqualified. See [selection-tool evidence](SELECTION_TOOL_REFERENCES.json).


## Sky workflows — step193

Three commands use the authenticated shared-document command endpoint and a current revision. The catalogue now contains88 commands. `selection.sky` and `sky.replace` use the same Swift preparation, validation and Undo transaction as the desktop. `sky.library` manages the same optional persistent user library without editing document pixels or adding document history. Capability discovery includes selection/settings/stroke schemas, `sky` state, result/library-result schemas, defaults and limits.

| Command | Required | Optional |
| --- | --- | --- |
| `selection.sky` | None | `layerID`, `sampleAllLayers`, `settings`, `mode` |
| `sky.replace` | Exactly one of `skyID`, `sourceLayerID` | `settings`, `strokes`, `useSelection` |
| `sky.library` | `operation` | Operation-specific `skyID`, `name`, `data` |

`selection.sky` defaults to composite sampling, replace mode and threshold/softness50. `mode` accepts lowercase `replace`, `add`, `subtract`, `intersect`. `settings` accepts threshold/softness0–100. If detection finds no sky, it returns an error without changing selection/history. Sampling an existing layer follows the native selection preparation. This is a classical source-derived detector running entirely in Swift; it does not invoke cloud AI or download model weights.

```json
{"command":"selection.sky","revision":"CURRENT-REVISION","parameters":{"mode":"replace","sampleAllLayers":true,"settings":{"threshold":50,"softness":50}}}
```

`sky.library` operations are `list`, `import`, `rename`, `delete`, `export`. Import requires `name` plus base64 `data` containing a supported raster image. Rename requires `skyID` and `name`; delete/export require `skyID`; list takes neither. Unknown or irrelevant fields reject. Import validates dimensions before decoding, then validates the decoded document. Export returns the original image bytes as base64. Results include `revision`, `state` and, when relevant, `skyID`/`data`. Updates are atomic and a corrupt persisted library cannot be silently overwritten. Library changes alter API revision, including changes made from the desktop. User images are stored in Application Support/Photato/Skies.photatoskies; tests use isolated libraries.

`sky.replace` uses either an imported library `skyID` or an existing raster `sourceLayerID`; the latter reads its raw source pixels, independent of its visibility/placement. `useSelection:true` starts from current document coverage instead of automatic detection and requires a selection. The source photo and current selection remain retained. Settings are partial overrides of discoverable defaults:

| Setting | Range/default |
| --- | --- |
| `selection` | `{threshold:50, softness:50}`, each0–100 |
| `shiftEdge`, `brightness`, `temperature` | -100–100; each0 |
| `fadeEdge` | 0–100;50 |
| `scale` | 10–500 percent;100 |
| `offsetX`, `offsetY` | Canvas pixels, ±1000000;0 |
| `flip` | Boolean;false |
| `lightingMode` | `multiply` or `screen`;`multiply` |
| `foregroundLighting`, `edgeLighting`, `colorAdjustment` | 0–100;50,0,35 |
| `output` | `layers` or `duplicate`;`layers` |

```json
{"command":"sky.replace","revision":"CURRENT-REVISION","parameters":{"skyID":"IMPORTED-SKY-UUID","settings":{"scale":115,"flip":true,"temperature":12,"output":"layers"},"strokes":[{"points":[{"x":120,"y":80},{"x":140,"y":90}],"size":30,"hardness":0.6,"opacity":1,"add":false}]}}
```

Optional strokes refine the initial mask. Each needs1–4096 canvas-coordinate points and may specify size1–2048(default40), hardness0–1(default0.5), opacity0–1(default1) and add(defaulttrue). Up to128 strokes are accepted, bounded additionally by134217728 cumulative mask-pixel visits. Controls use native mask painting, shift/feather and sky placement. Layer output adds a group with retained sky raster/affine transform, an unlinked canvas mask, clipped sky brightness/temperature and masked foreground/edge adjustments. Duplicate output appends a merged raster result. Both commit once and preserve the original layers. Saved layers remain independently editable; reopening the original replacement dialog settings from output is not implemented.

`sky` state reports availability, workspace/preview activity, current settings/source IDs/manual-selection flag/stroke count and library metadata/revision/error. Invalid schemas return400; stale/busy/revoked requests409; unavailable or invalid editing contexts use existing422 mapping. Async preparation and import check cancellation, document revisions and sharing before mutation. Preview cancellation, document reload and close leave no late output.

Native Select Sky permits16MP; replacement/sky images permit8,388,608 pixels. API sharing remains limited to4,194,304 canvas pixels,64 layers and128MiB; requests remain4MiB. Library import additionally caps base64 at3000000 characters, whereas native files permit16MiB. Library capacity is64 entries/48MiB image payloads/64MiB file. No proprietary bundled skies are shipped.

Native archive version remains32. Select Sky Actions store coverage in Actions4; replacement recording explicitly remains unsupported. No dedicated Adobe v2 sky route or sky actionJSON conformance is claimed. Float32 duplicate recomposition has an open exact-byte gate (observed maximum2.98e-8 on the opaque synthetic fixture); bounded functional tests do not establish Adobe pixel/model parity. See [sky provenance and qualification](SKY_REFERENCES.json).


## Focus Area — step194

`selection.focus` uses the normal authenticated shared-document command endpoint and current revision. It shares the desktop detector, manual brush processing, six output paths and history. The catalogue now has89 commands. Capability discovery includes settings/stroke/output schemas, `focusArea` state and document-result schema.

Required: `layerID` identifying an ordinary raster layer. Optional: `settings`, `output`, `strokes`, `sampleAllLayers` (defaultfalse). With current-layer sampling, placement is respected and its mask/style are removed from the analysis guide. Composite sampling uses the visible document. The existing selection does not constrain detection. Pixel sources remain retained; analysis uses an SDR/sRGB proxy.

```json
{"command":"selection.focus","revision":"CURRENT-REVISION","parameters":{"layerID":"PIXEL-LAYER-UUID","settings":{"autoRange":false,"range":4,"autoNoise":true,"softenEdge":true},"output":"newLayerWithMask","strokes":[{"tool":"subtract","size":30,"hardness":0.8,"points":[[120,80],[140,90]]}]}}
```

Settings partially override these native defaults:

| Setting | Values/default |
| --- | --- |
| `range` | 0–10;5 |
| `noise` | 0–1;0 |
| `autoRange` | Boolean;true |
| `autoNoise` | Boolean;true |
| `softenEdge` | Boolean;false |

Manual range0 selects the entire image. Increasing range selects only sharper regions. Auto overrides its corresponding manual value; disable Auto to apply an explicit value. Native Auto uses an Otsu threshold on normalized local Laplacian energy and a conservative high-frequency noise floor. Exact Photoshop thresholds, numeric ranges and factory defaults remain unqualified. An image with no sharp area yields empty coverage, which can be corrected with Add brushes. There is no cloud or downloaded model dependency.

`strokes` accepts Add/Subtract corrections: `tool` is `add` (default) or `subtract`; `size`1–5000(default30), `hardness`0–1(default0.8), and required `points` as canvas-coordinate `[x,y]` pairs. Refine-edge/lasso tools belong to the separate `selection.refine` operation and reject here. Unknown keys, boolean numeric values, malformed points and invalid enums/ranges reject. Native UI provides a Select and Mask handoff that retains current coverage/output without committing an intermediate document change; subsequent cancellation leaves the source unchanged. API clients can explicitly apply `selection.refine` to focus coverage as a subsequent operation.

`output` supports `selection` (default), `layerMask`, `newLayer`, `newLayerWithMask`, `newDocument`, `newDocumentWithMask`. The first four return200 and one native Undo transaction. New-document outputs return201 with the newly shared document state, require document-transfer permission and available sharing capacity, and leave source pixels/history unchanged. Layer outputs preserve original pixels and geometry; mask output replaces the target pixel mask. Existing lock, layer-count, size and prepared-operation guards apply. New-document processing retains token/revision/permission/sharing/lifecycle checks before publication.

`focusArea` state includes `available`, `workspaceOpen`, `previewBusy`, nullable requested/effective settings, `strokeCount`, `output` and `previewError`. Effective estimates are visible while the desktop Focus workspace is open; API execution itself does not open that workspace. `selectionRefinement.workspaceOpen` now identifies the separate Select and Mask mode. Invalid requests return400, stale/busy/revoked work409, unavailable targets422, and disabled new-document transfers403.

Native analysis/output supports8,388,608 canvas and source pixels, using at most1MP working resolution. API sharing remains4,194,304 canvas pixels/64 layers/128MiB; requests4MiB. Corrections permit1024 strokes,4096 points per stroke,16384 total points and250000000 raster visits. Whole-image detection is cancellable and document close/reload cannot commit late results.

Native archive32 remains unchanged. Focus selection output records explicit coverage in Actions4; mask/layer outputs remain visibly unsupported for recording. The pinned Adobe v2 contract has no dedicated Focus Area endpoint; actionJSON descriptors are unqualified. Native tests and offscreen synthetic UI do not prove Photoshop pixel/model/live/platform parity. See [Focus Area evidence](FOCUS_AREA_REFERENCES.json).

## Live shapes (step199)

`shape.edit` shares native desktop preparation and history. Operations include `path` (step305: layerID and a complete document-space path), `create` (definition plus optional name, mode, transform and layerID), `configure` (layerID and definition), and `append` (layerID and component). Modes are `shape`, `path` and `pixels`; Pixels requires an unlocked raster target and respects selection/transparency locks. Path creates/replaces the native Work Path. Components retain primitive geometry, local affine transforms and combine/subtract/intersect/exclude operations. `transform` places the shape's logical origin in document pixels; stored raster bounds may extend outside that origin to retain strokes.

`shape.configure` sets the single-component drawing template, mode, combine operation (null means new layer), and optional presetID. It changes session state/revision without document history. `shape.library` lists, defines from selected path/shape, imports/exports base64 `.photatoshapes`, renames and deletes presets. Import preserves existing preset identities by assigning new IDs on collision. Library changes persist atomically and do not alter document history. A damaged saved library is preserved and blocks writes.

`GET /v1/commands` exposes `shapes` defaults, strict definition/component/paint schemas, result/state schemas, bounds and qualification. Start from `shapes.defaults` and alter the required complete component object; top-level omitted definition fields use native defaults. Solid, none, captured gradients and patterns are supported for fill and stroke. Gradients use native encoded stop colors (`{"rgb":{"_0":{"r":1,"g":0,"b":0,"a":1}}}`), placements and methods. Pattern IDs resolve in the document or native pattern library; new resources are embedded in the same edit. Dash/gap lengths and phase are local pixels, or width multiples when the optional `widthRelativeDashes` flag is true. Unknown fields, invalid geometry, missing resources and incompatible targets fail atomically.

Document state exposes `shapes` tool/library availability and each layer's `shape` definition and `shapeTransform`. Revision includes shape tool and preset changes. Existing busy, stale revision, sharing revocation, cancellation and size gates apply. Traditional live shape documents require `X-Photato-Archive-Version: 33`; extended source/path fields require68 (step305); versions below33 are rejected for these documents. Native Actions5 records shape creation/configuration/components and paint resources; path/pixel mode retains native Undo but broader action recording remains separately qualified.

Limits:64 components,8,388,608 shape rasterization pixels,128 native presets/16MiB file,3,000,000 base64 input characters through the API. Shared document4MP/64 layers/128MiB and request4MiB limits remain. Editable PSD shapes, Adobe `.csh`, exact pixels/defaults and live/platform qualification remain open. The pinned Adobe v2 contract defines no dedicated shape route; proprietary actionJSON shape descriptors are not claimed. Existing Adobe routes remain independently supported.

## Pen and Paths (step200)

Five commands share native geometry/history: `path.configure` sets Pen/Freeform/Curvature/direct/component selection, Curve Fit and component operation; `path.draw` fits freehand samples or interpolates curvature anchors into a saved/work path; `path.edit` saves full cubic geometry, deletes a path, loads a selection or creates a vector mask; `path.trace` converts the current selection into a work path; `path.paint` fills with the current foreground color/opacity or strokes with the current Brush (optional pressure simulation).

`path.draw` requires document-coordinate `points`; `method` is `freeform` (default) or `curvature`. Freeform supports `tolerance`0.5–10; Curvature accepts zero-based `corners`. `closed` defaults false. `pathID` replaces an existing saved path; omitted ID creates/replaces the Work Path, unless `workPath:false` creates a named path. `path.edit` requires `operation`: `save` also requires `path`; `delete` requires `pathID`; `vectorMask` requires `layerID`; `selection` accepts `selectionMode`, `feather`, `antiAlias`. Omitted pathID for paint/conversion uses the desktop-selected saved path/vector mask. `path.paint` takes `stroke:true` for brush painting; `simulatePressure` is rejected for fills. Optional `brush` follows the existing brush schema.

Document `paths` state includes retained saved geometry, selected ID/target/geometry, tool, operation, tolerance, gesture status and editability. `/v1/capabilities` publishes complete path/parameter/result/state schemas. Coordinates use pixels with positive Y downward; anchors and both handles remain editable. Invalid/irrelevant fields reject without edits. Native limits4096 knots/256 components/100000 samples; API draws4096 samples, trace/painting16MP plus existing stricter sharing/body limits. Native drawing cancels on Escape; API preflight rejects active gestures. Prepared edits retain stale-generation/sharing-revocation protection.

This adds no Adobe-only route. The pinned v2 contract has no dedicated Pen/Paths endpoint; unsupported execute-actions descriptors continue to reject explicitly. Exact Adobe curve/brush kernels, magnetic pen, multi-anchor editing, clipping-path export and advanced Fill/Stroke dialog options remain open.


## Advanced typography — step201

`text.create` and `text.set` accept `orientation: "horizontal" | "vertical"`. Styles accept `fontOptions` with `features: [{"tag":"liga","value":0}]`, `variations: [{"axis":2003265652,"value":1}]` and an optional language tag. Axis IDs/ranges come from the installed font; the example is not portable to every font. `font.inspect` takes `font` (PostScript name), optional `start` and `count` and returns supported tags, axes, bounded glyph data and glyphCount. It uses the normal settled-document/revision contract.

`text.glyph` takes `layerID`, `font`, `glyphID`, optional UTF-16 `location` and replacement `length`; defaults append without replacement. It shares native glyph construction and document Undo with the desktop. Unicode scalar splits, invalid glyphs/axes and unknown fields reject before mutation. The full returned type description retains explicit glyph identity. Native downloads containing these fields require `X-Photato-Archive-Version: 34`; Actions containing advanced type creation require version6.

The existing Adobe `/v2/create-composite` text_layer adapter now accepts vertical orientation and normal/small caps through the published fields. Arbitrary features/axes/glyphs/language remain native API extensions. Editable PSD supports a bounded vertical/OpenType subset; axes, glyph overrides and other unrepresented metadata reject. See [advanced typography references](ADVANCED_TYPOGRAPHY_REFERENCES.json) for qualification and remaining gaps.

## Editable shaped text (step202)

`text.layout` takes `layerID` and `settings`; `enabled: false` removes the layout without settings. Modes are `warp`, `path`, `inside`, `block`, `circle`, `arch`, and `bow`. The same geometry object is available in `text.create`, `text.set`, `layers[].text.geometry`, and `capabilities.text.layout`. The registered native command count is107.

```json
{"command":"text.layout","revision":"<current revision>","parameters":{"layerID":"<type layer UUID>","settings":{"mode":"circle","width":300,"height":200,"fit":true,"start":0,"end":1}}}
```

`pathID` copies a saved document path into logical type coordinates for `path` or `inside`; a full local `path` may be supplied in settings instead. Width/height, spacing and baseline offset are pixels before the layer affine transform; start/end are fractions of path length. Preset `warp` takes style, bend, horizontalDistortion, verticalDistortion and vertical axis. Settings replace the layout, defaulting omitted fields. Type remains editable, the logical anchor/mask placement is preserved, and one command creates one Undo transaction. Expensive type edits use the cancellable prepared-operation path. Input errors400, stale/busy409, locks and existing share/budget/revocation guards apply.

Native35 retains geometry and requires `X-Photato-Archive-Version: 35` for downloads; type creation in an action requires Actions7. The pinned Adobe contract has no dedicated shaped-type field or route; editable shaped PSD output rejects explicitly. Vertical/bitmap-glyph layouts, exact Adobe fit/warps, live curved carets/delimiter gestures and independent/platform qualification remain open. [Evidence and limits](SHAPED_TEXT_REFERENCES.json).

## Filter Gallery (step203)

`filter.apply` accepts `filter: {"kind":"filterGallery","artistic":{"effects":[{"filter":"cutout","values":{"numberOfLevels":5}},{"filter":"glowingEdges","visible":true,"values":{"edgeWidth":2}}]}}`. The first effect runs first; the native stack displays that effect at the bottom. `smartFilter.set` edits the same saved stack. Hidden entries retain their settings.

`capabilities.filters.filterGallery` lists all47 effects, six categories, per-effect schema/defaults/choices, work limits and qualification. `values` contains integer numeric controls; choices use zero-based indices and boolean controls use0/1. `visible` is a JSON Boolean. Optional foreground/background/glowColor are explicit RGBA objects in0...1; defaults are black/white/blue, while the desktop captures the current paint colors. Preview/workspace state includes current settings, category, selection, zoom and local Undo availability.

Ordinary raster layers bake pixels; Smart Objects retain editable effects and source pixels. The native/API command uses the same selection, protection, prepared cancellation and document Undo path. Maximum32 effects,8,388,608 source pixels and67,108,864 active effect-pixels. Processing uses encoded RGB and bounds output to0...1, preserving source alpha;32-bit storage is linear. Component/channel targets and external texture files are unsupported.

Gallery Smart Filters require native36 (`X-Photato-Archive-Version: 36` for downloads); Actions carrying them require8. Older formats reject instead of dropping metadata. The published Adobe execute-actions workflow covers gallery families, but exact descriptors and editable PSD/PSB mappings remain unqualified and explicitly unsupported. No Adobe route or descriptor is invented. The47 Rust-reference matches are source-port evidence, not Photoshop pixel-equivalence evidence. [Scope and qualification](FILTER_GALLERY_REFERENCES.json).

## Smart Sharpen and Reduce Noise (step206)

`filter.apply` accepts `{"kind":"smartSharpen","sharpen":{"amount":100,"radius":2,"reduceNoise":10,"remove":"motion","angle":30,"shadows":{"fadeAmount":20,"tonalWidth":50,"radius":1},"highlights":{"fadeAmount":0}}}` in its `filter` parameter. Removal values are `gaussian`, `lens`, and `motion`. Amount0 is identity. `capabilities.filters.smartSharpen` describes the full schema and native algorithm qualification.

For noise reduction, use `{"kind":"reduceNoise","denoise":{"strength":6,"preserveDetails":60,"reduceColorNoise":45,"sharpenDetails":25,"removeJpegArtifact":true,"perChannel":{"blue":{"strength":4,"preserveDetails":30}}}}`. Optional `perChannel` entries are `red`, `green`, and `blue`; each applies additional smoothing after the overall pass. Omitted channels have zero additional strength. `capabilities.filters.reduceNoise` provides complete numeric ranges and defaults. Unknown fields, nonnumeric values and invalid ranges reject.

Both use the desktop native engine, selection/protection rules and single history transaction. `smartFilter.set` re-edits the same settings. Document state exposes `photoDetail` availability and native preview/zoom/channel/local-history state. Stale and busy edits return409; invalid filter parameters return400. RGB8/16 process encoded samples, RGB32 processes linear unclipped samples. Alpha and zero-alpha hidden pixels are preserved. JPEG grid coordinates follow the layer transform. Maximum8,388,608 layer pixels; mask/component/auxiliary channel targets remain unsupported.

Editable settings require native37 (`X-Photato-Archive-Version: 37`) and Actions9; older formats reject instead of dropping settings. Photoshop Smart Sharpen is listed in Adobe's execute-actions workflow, but its exact action descriptors and editable PSD mappings are not yet independently qualified. These two descriptor families explicitly reject in the Adobe adapter. Native APIs do not establish Adobe or pixel parity. [Evidence and remaining scope](PHOTO_DETAIL_REFERENCES.json).

## Lens Blur (step207)

Use `filter.apply` with `filter: {"kind":"lensBlur","lensBlur":{"radius":15,"blades":6,"depthSource":"none"}}`. The same settings work in `smartFilter.set`; capability discovery includes the strict schema and parameter ranges. RGB8/16 supports iris curvature/rotation, focal distance/invert, highlight brightness/threshold and deterministic uniform/Gaussian noise with monochrome/color controls. Native preview and API edits use the same command and history path.

`depthSource` accepts `none`, `transparency`, `layerMask` or `alphaChannel`. The last requires `depthChannelID` from the document's channels. Mask/channel depth stays live; edits are reflected in later renders. Layer-mask depth uses raw grayscale with its transform, independent of display feather/density/inversion/visibility. Transparency samples the current filter input. Referenced masks/channels cannot be removed until filters change their source; a Smart Filter mask remains independent. UUID references replay only in documents containing those channels.

The `lensBlur` state reports availability, workspace/preview status, current parameters and available depth sources. The native preview's focus picker sets `focalDistance` (0–255), which API clients can set directly. Editable saving requires native38 (`X-Photato-Archive-Version: 38`); Actions10 retains settings. Older archive requests reject. RGB32, auxiliary targets, invalid sources, stale revisions and concurrent modal edits reject without committing a change.

This adds no unverified Adobe descriptor. Lens Blur Photoshop actionJSON and editable PSD/PSB remain unsupported; exact Photoshop output, live/platform behavior and cross-document source mapping remain open. [Evidence](LENS_BLUR_REFERENCES.json).

Editable Lens Blur on Smart Objects is a Photato extension: [Adobe explicitly excludes Lens Blur from Photoshop Smart Filters](https://helpx.adobe.com/photoshop/desktop/effects-filters/smart-filters/apply-and-manage-smart-filters.html). This extension does not establish Photoshop context or file-format parity.

## Document presentation (step208)

Document state now includes `windowTitle`, formatted as `Photato - <display name>`. The `name` field remains the document name without branding. Desktop title updates share this computation; this presentation metadata adds no editing command or Adobe API field. Canvas containment changes only drawing and child-view clipping; pixel coordinates, editing operations, saved output and history are unchanged.

## Distortion workflows (step212)

`filter.apply` and `smartFilter.set` accept nine kinds: `displace`, `shear`, `wave`, `pinch`, `spherize`, `twirl`, `ripple`, `polarCoordinates`, and `zigzag`. Supply settings in the `distortion` object, for example `{"kind":"twirl","distortion":{"angle":75}}`. The factory Filter > Distort menus use the same Swift commands. Preview Cancel discards changes; OK commits one history step. Smart Filters retain editable settings and original source pixels.

| Kind | Settings |
| --- | --- |
| `displace` | Integer `horizontalScale`/`verticalScale` −999…999; `fit`: `stretchToFit` or `tile`; `edge`: `repeatEdge` or `wrapAround`; required `map`. |
| `shear` | 2–64 `points`, each with `position` 0…1 and `offset` −1…1 in half-widths. Positions strictly increase, with endpoints at 0 and 1. `edge`: `repeatEdge` or `wrapAround`. |
| `wave` | Integer `generators` 1…999, `wavelengthMin`/`wavelengthMax` and `amplitudeMin`/`amplitudeMax` 1…999, each minimum below maximum; horizontal/vertical scales 1…100; `waveType`: `sine`, `triangle`, `square`; unsigned 32-bit `seed`; `edge`. All generators are evaluated. |
| `pinch` | Integer `amount` −100…100. |
| `spherize` | Integer `amount` −100…100; `sphereMode`: `normal`, `horizontalOnly`, `verticalOnly`. |
| `twirl` | Integer `angle` −999…999. |
| `ripple` | Integer `amount` −999…999; `rippleSize`: `small`, `medium`, `large`. |
| `polarCoordinates` | `polarMode`: `rectangularToPolar` or `polarToRectangular`. |
| `zigzag` | Integer `amount` −100…100 and `ridges` 0…20; `zigzagStyle`: `aroundCenter`, `outFromCenter`, `pondRipples`. |

A displacement map is immutable embedded data: `{"width":1,"height":1,"channels":1,"samples":"gA==","name":"Neutral map"}`. Samples are base64 row-major interleaved 8-bit bytes, with an exact width × height × channels length and at most 1,048,576 pixels. The first channel drives horizontal displacement; the second drives vertical displacement, or the first is reused for monochrome maps. Byte128 is neutral. Desktop import reads grayscale or red/green samples from a local image; the API accepts samples, never arbitrary filesystem paths. Map names are limited to256 UTF-8 bytes.

Discovery publishes parameter schemas, defaults and `capabilities.filters.distortion`; document state exposes distortion workspace availability, preview/settings and local-history state. Unknown fields, invalid enums/ranges, fractional integer settings, missing maps and malformed samples reject without changing history. Stale revisions and busy modal work reject409. Supported targets are RGB8/16/32 pixel layers and editable Smart Filters, up to8,388,608 layer pixels, with selection/protection rules. RGB8/16 samples are encoded; RGB32 samples are linear and unclipped. Premultiplied interpolation avoids hidden-color fringes. Auxiliary/component/mask targets remain unsupported.

Editable documents require native39 (`X-Photato-Archive-Version: 39`); recorded settings require Actions11. Older versions reject instead of silently losing settings. Native HTTP, desktop, undo/redo, source/mask retention and both archive encodings have focused regression coverage. These settings are not Adobe actionJSON descriptors: the Adobe adapter and editable PSD mappings explicitly reject these nine unqualified filter families. No Adobe route is invented. Exact Photoshop pixels and physical platform/live interaction qualification remain open. [Evidence](DISTORTION_REFERENCES.json).

## Pixelate workflows (step213)

`filter.apply` and `smartFilter.set` accept `colorHalftone`, `crystallize`, `facet`, `fragment`, `mezzotint` and `pointillize`. Configurable kinds take a `pixelate` object. For example, the filter value `{"kind":"colorHalftone","pixelate":{"maxRadius":8,"angles":[108,162,90,45]}}` uses the same native engine as Filter > Pixelate. Facet and Fragment apply immediately from the menu; the other four open a native preview workspace. Cancel discards the draft; OK creates one document Undo step. Smart Filters retain editable settings and source pixels.

| Kind | Settings and native defaults |
| --- | --- |
| `colorHalftone` | Integer `maxRadius` 4–127 (default 8); exactly four integer `angles` −360–360 (default `[108,162,90,45]`). RGB uses the first three angles; the fourth is retained. |
| `crystallize` | Integer `cellSize` 3–300 (default 10); unsigned 32-bit `seed` (default 0). |
| `pointillize` | Integer `cellSize` 3–300 (default 5); unsigned 32-bit `seed` (default 0); `background` with all four normalized `r`, `g`, `b`, `a` components. API default is opaque white; the desktop snapshots the current background color. |
| `mezzotint` | `pattern`: `fineDots`, `mediumDots`, `grainyDots`, `coarseDots`, `shortLines`, `mediumLines`, `longLines`, `shortStrokes`, `mediumStrokes`, `longStrokes` (default `fineDots`); unsigned 32-bit `seed` (default 0). |
| `facet`, `fragment` | No options: use `{"kind":"facet"}` or `{"kind":"fragment"}`. |

Discovery publishes strict schemas and `capabilities.filters.pixelate`, including kinds, patterns, archive requirements and algorithm limitations. Document state exposes Pixelate availability and active workspace settings, preview and local history. Unknown keys, wrong types, fractional integer values and invalid ranges reject with400; stale revisions and busy documents reject409. Rejected operations do not change pixels or history. Processing is cancellable and limited to8,388,608 layer pixels. RGB8/16 use encoded values; RGB32 uses linear values. Native cell origins are layer-local and edges clamp. Selection, transforms and transparency protection use the shared filter command path; auxiliary/component/mask targets remain unsupported.

Editable Pixelate Smart Filters require native archive40; native downloads must opt in with `X-Photato-Archive-Version: 40`. Older requests reject422 instead of flattening or losing settings. Recorded operations require Actions12. Both native archive encodings, source/mask retention, replay, desktop/HTTP equivalence and invalid/busy/stale behavior have focused coverage. Eighteen synthetic RGB8 fixtures match the licensed original Rust implementation byte-for-byte; this does not establish Photoshop pixel equivalence.

Adobe lists these filters in its [published Smart Filters workflow](https://developer.adobe.com/firefly-services/docs/photoshop/guides/workflows/smart_filters/) and requires recorded actionJSON descriptors. Those descriptors and editable PSD mappings are not yet qualified here; the Adobe adapter explicitly rejects these six filter families. Their Adobe-compatible interface remains an open feature-completion requirement. Exact Photoshop defaults, supported depths, pixels and live/platform qualification also remain open. [Evidence](PIXELATE_REFERENCES.json).

## Stylize workflows (step214)

`filter.apply` and `smartFilter.set` accept `diffuse`, `emboss`, `extrude`, `findEdges`, `oilPaint`, `solarize`, `tiles`, `traceContour` and `wind`. Configurable filters use a `stylize` object, for example `{"kind":"emboss","stylize":{"angle":135,"height":3,"amount":100}}`. Find Edges and Solarize accept only their `kind` and apply immediately from the factory menu. The other seven open native settings/preview workspaces. The desktop and API share rendering, selection/protection handling and document Undo; Smart Filters retain editable settings and source pixels.

| Kind | Settings and native defaults |
| --- | --- |
| `diffuse` | `mode`: `normal`, `darkenOnly`, `lightenOnly`, `anisotropic` (default `normal`); unsigned32-bit `seed` (default0). |
| `emboss` | Integer `angle` −180–180 (135), `height`1–100 (3) and `amount`1–500 (100). |
| `extrude` | `type`: `blocks` or `pyramids`; integer `size`2–255 (30), `depth`1–255 (30); `depthMode`: `random` or `levelBased`; booleans `solidFrontFaces`/`maskIncompleteBlocks` (false); unsigned32-bit `seed` (0). Solid fronts apply to blocks. |
| `oilPaint` | `stylization`0–10 (4), `cleanliness`0–10 (5), `scale`0–10 (1), `bristleDetail`0–10 (5), `shine`0–10 (1); boolean `lighting` (true); integer `angle` −360–360 (−60). The source algorithm retains an internal0.1 floor for stroke stylization/scale. |
| `tiles` | Integer `count`1–99 (10), `maxOffset`1–99 (10); `fill`: `background`, `foreground`, `inverse`, `unaltered`; normalized RGBA `foreground`/`background`; unsigned32-bit `seed` (0). API colors default to opaque black/white; desktop snapshots current colors. |
| `traceContour` | Integer `level`0–255 (128); `edge`: `lower` or `upper` (default `lower`). |
| `wind` | `method`: `wind`, `blast`, `stagger`; `direction`: `fromRight` or `fromLeft`; unsigned32-bit `seed` (0). Defaults: Wind, From the Right. |
| `findEdges`, `solarize` | No settings object or adjustable parameters. |

Discovery exposes strict schemas, `capabilities.filters.stylize`, archive requirements and the active workspace settings/preview/local-history state. Unknown keys, wrong types, fractional integer settings and invalid ranges reject400. Busy documents and stale revisions reject409. Invalid operations do not change history. Cancel closes the preview without edits; OK records one document transaction. Auxiliary/component/mask targets remain unsupported. Native processing supports RGB8/16 encoded and RGB32 linear samples, up to8,388,608 layer pixels, with cancellation. Exact Photoshop depth availability and defaults are not qualified by this broader native support.

Native archive41 preserves editable Stylize filters; downloads require `X-Photato-Archive-Version: 41` and older requested versions reject422. Recorded operations require Actions13. Oil Paint processes256-pixel tiles with source-equivalent halos to bound working buffers. Its original Rust implementation has a small whole-image versus tiled floating-point difference; the wide reference uses the original app's default tiling. This is recorded separately from exact Photoshop matching.

Emboss editable PSD/PSB mapping follows the upstream `Embs` descriptor with integer `Angl`, `Hght` and `Amnt`; current source round trips do not prove live Photoshop interoperability. Other Stylize PSD descriptors and all nine Adobe actionJSON mappings remain unqualified and explicitly reject. Adobe lists these filters for [execute-actions](https://developer.adobe.com/firefly-services/docs/photoshop/guides/workflows/smart_filters/), so their compatible-interface completion gate remains open until the actual descriptors and job behavior are verified. [Evidence](STYLIZE_REFERENCES.json).

## Procedural Render filters (step215)

`filter.apply` and `smartFilter.set` accept `clouds`, `differenceClouds`, `fibers` and `lensFlare`, with settings in `render`. For example, `{"kind":"fibers","render":{"variance":16,"strength":4,"seed":42}}` uses the same native command as Filter > Render > Fibers. Clouds and Difference Clouds apply immediately from the desktop menu. Fibers and Lens Flare open native previews with Cancel, local Undo and a single document Undo on commit. The flare center can be dragged in the preview or entered numerically. Existing Smart Filters can be reopened to edit their retained settings.

| Kind | Native settings and API defaults |
| --- | --- |
| `clouds`, `differenceClouds` | Unsigned32-bit `seed` (0); normalized RGBA `foreground` (opaque black) and `background` (opaque white), each containing exactly `r`, `g`, `b`, `a`. |
| `fibers` | `variance`1–64 (16), `strength`1–64 (4); the same seed and color fields as Clouds. |
| `lensFlare` | `brightness`10–300 (100); `centerX`/`centerY` −0.5–1.5 (0.5), normalized against document width/height; `lens`: `zoom`, `prime35`, `prime105`, `moviePrime` (default `zoom`). |

Desktop generation captures the current foreground/background and a new random seed. API defaults are deterministic; clients can supply a seed, and Actions/Smart Filters retain it for reproducible replay. Clouds and Fibers generate opaque color before selection/transparency clipping, irrespective of the supplied color alpha. Difference Clouds and Lens Flare retain the original alpha. RGB8/16 processing uses encoded samples; RGB32 uses linear samples with color conversion and finite HDR support. These native settings do not claim Adobe depth, modifier-key or exact-pixel equivalence.

Clouds, Difference Clouds and Fibers operate in document coordinates over the selected canvas area, expanding cropped or empty raster storage as needed. Existing pixels outside the affected area, off-canvas storage, transforms, mask placement and transparency locks are retained. Layer/canvas/expanded-target budgets are8,388,608 pixels; cancellation and failures leave the document transaction unchanged. Component, auxiliary-channel and mask targets remain unsupported. Smart Filters retain original source pixels and their captured settings.

Discovery publishes strict per-kind schemas, `capabilities.filters.render`, format requirements and workspace settings/preview/local-history state. Unknown fields, wrong types, invalid colors/enums and out-of-range numbers reject400; busy/stale edits reject409. Editable Render filters require native42; downloads use `X-Photato-Archive-Version: 42`, with older requests rejecting422. Recorded operations require Actions14. Existing native1–41 and Actions1–13 remain readable.

The native normalized center fields are **not** Adobe's pixel-coordinate descriptor. Adobe's public UXP documentation describes Clouds, Difference Clouds and Lens Flare; its Firefly tested Smart Filter list includes those three. Exact actionJSON and editable PSD/PSB mappings are not yet verified and explicitly reject. No unsupported Adobe route or Fibers service claim is invented. These compatible-interface, exact-output, live and physical-platform gates remain open. [Render evidence](RENDER_REFERENCES.json).

## Flame, Tree and Picture Frame (step216)

`render.flame`, `render.tree` and `render.pictureFrame` generate raster pixels through the same native command as their Filter > Render dialogs. All accept optional `settings`, `layerID` and `newLayer` (default `false`). Omitting `layerID` uses the active layer. An ordinary raster target is required unless `newLayer` is true. Layer and ancestor locks, selection coverage, transparency locks, cropped storage, masks and transforms use the shared paint transaction. Successful edits create one Undo entry. Preview controls and local history do not change the document until OK; Cancel discards them.

Flame additionally accepts `pathID`, referring to a saved document path. Path resolution is explicit `pathID`, the desktop-selected path, Work Path, then the first saved path. A missing path rejects; Photato does not silently generate a fallback arc. Native curves are flattened at half-pixel tolerance. The dialog can choose among existing paths. Tree position is adjustable numerically or by dragging its base in the preview.

| Command | Settings and native defaults |
| --- | --- |
| `render.flame` | `flameType`: `oneFlameAlongPath` (default), `multipleFlamesAlongPath`, `multipleFlamesPathDirections`, `multipleFlamesVariousLength`, `candleLight`, `multipleFlamesOneDirection`; `length`, `width`, `interval` 1–1000 (150,40,60); `angle` −180–180 (0); `turbulent`, `jag`, `opacity`, `flameBottomAlignment` 0–100 (25,25,75,20); `flameLines` 1–100 (20); integer `quality` 0–4 (2); `flameStyle`: `normal`, `violent`, `flat`; `flameShape`: `parallel`, `toCenter`, `spread`, `oval`, `pointed`. Booleans: `randomizeLength`, `useCustomColor`, `randomizeShapes` false; `adjustIntervalForLoops` true. `color` defaults to RGBA `[1,0.5,0.1,1]`. |
| `render.tree` | Integer `baseTreeType` 1–34 (1), with names in discovery; integer `lightDirection` 1–5 (3); `leavesAmount` 0–100 (50), `leavesSize` 0–200 (100), `branchesHeight` 50–300 (100), `branchesThickness` 50–200 (100); normalized base `x`,`y` 0–1 (0.5,0.95); `size` 0.05–2 (0.8). `defaultLeaves` true; `customBranchColor` and `flatShading` false. `leavesColor` defaults to `[0.24,0.52,0.16,1]`, `branchesColor` to `[0.36,0.25,0.16,1]`. |
| `render.pictureFrame` | Integer `frame` 1–16 (1), with style names in discovery; integer `lines` 1–5 (1); `margin` 0–30 (4); `size`, `arrangement`, `thickness` 1–100 (50,50,30); `fade` 0–100 (0). `vineColor` defaults to `[0.25,0.4,0.15,1]`, `flowerColor` to `[0.9,0.3,0.45,1]`, `leafColor` to `[0.3,0.6,0.2,1]`. |

Every settings object accepts unsigned32-bit `seed`, default0. Desktop and API defaults are deterministic; the dialog's Randomize button captures a fresh seed. Colors are objects with normalized `r`, `g`, `b`, `a` fields; arrays above describe defaults, not the request syntax. Partial settings merge over the documented defaults, while unknown fields, incorrect types, fractional integer values and out-of-range numbers reject400. Unknown layer/path IDs reject404; busy documents and stale revisions reject409. Invalid operations leave pixels and history unchanged.

`capabilities.proceduralRender` publishes settings schemas/defaults, tree/frame names, limits and format requirements. Document state `proceduralRender` reports per-kind availability, open workspace, preview/commit activity, current settings, path presence, new-layer choice, zoom, preview and local history. Rendering supports RGB8/16 and linear-storage RGB32, with encoded-RGB source-over compositing. Canvas/expanded storage is limited to8,388,608 pixels, generated geometry to200,000 primitives and coverage work to268,435,456 samples. These explicit limits do not establish Photoshop large-document or depth parity.

Results use existing raster persistence, including native archives and PSD/PSB output; this increment does not introduce native version43. Recorded operations require Actions15 and retain settings, a portable layer target and the actual Flame path geometry. Actions1–14 remain readable. The discovery state's `supportedVersions` is authoritative; a legacy description for the `actions.manage` data parameter still mentions an older subset and is tracked for correction.

Adobe's [Smart Filter guide](https://helpx.adobe.com/photoshop/desktop/effects-filters/smart-filters/apply-and-manage-smart-filters.html) excludes these three generators from that mode. Their native commands therefore generate raster pixels. The public Firefly [execute-actions guide](https://developer.adobe.com/firefly-services/docs/photoshop/guides/workflows/smart_filters/) does not supply their raster ActionJSON descriptors. Those descriptors and Adobe `.atn` compatibility remain unqualified and reject explicitly; no route is invented. Seventy original-Rust RGB8 cases match exactly after preserving its floating-point PI constant. That is source-reference evidence, not Photoshop output proof. Exact Photoshop settings, output, platform and live interaction qualification remain open. [Evidence](PROCEDURAL_RENDER_REFERENCES.json).


## Other and Video filters — step217

The existing `filter.apply` and `smartFilter.set` operations accept seven additional filter kinds. They share native desktop commands, prepared transactions, selection/transparency checks, document Undo and Smart Filter source retention. Discovery includes `filters.otherVideo`; document state reports availability, workspace presence, preview busy state and current workspace parameters/history. The typed-command total remains110. Native editable output requires archive43; Actions export uses16 when these operations are recorded. Older native/Actions versions remain supported for older content. The Actions import-description hint now matches supported versions1–16.

Supply `otherVideo` with kind-specific fields; omitted fields use the listed defaults. Unknown fields, wrong types, nonfinite numbers and out-of-range values fail validation. Busy/stale requests retain409 behavior, missing targets404, invalid parameters400; execution/storage/size limitations remain explicit errors.

| Kind | Settings and defaults |
|---|---|
| `customFilter` | `kernel`:25 integer row-major coefficients−999…999, center1/rest0; `scale`:1…9999 default1; `offset`:−9999…9999 default0. Scale/offset accept finite numbers. Alpha is preserved. Original-source all-zero kernel is a no-op. |
| `hsbHsl` | `inputMode`:rgb/hsb/hsl default rgb; `outputMode`:rgb/hsb/hsl default hsb. Reinterprets the three channels and retains alpha. Input channels clamp0…1 as in the licensed source. |
| `maximum`, `minimum` | `radius`:1…500 integer with `preserve:squareness` (default radius1);0.2…500 with `preserve:roundness`. Original-source disc below one pixel is a no-op; exact Adobe fractional morphology remains unqualified. |
| `offset` | `horizontal`, `vertical`:whole document pixels, default0, bounded to±2×document width/height (schema hard cap±600000). `undefinedAreas`:wrap(default),repeatEdge,transparent. Wrap/repeat use current selection bounds or canvas. |
| `deInterlace` | `eliminate`:odd(default)/even; `createBy`:interpolation(default)/duplication. Counts one-based lines from the selection/canvas top. Interpolation uses premultiplied samples; boundary rows use the available neighbor. |
| `ntscColors` | No settings. Restricts YIQ chroma to the original-source composite-signal bounds, retaining alpha. |

Example:

```json
{"command":"filter.apply","revision":"<current revision>","parameters":{"layerID":"<layer UUID>","filter":{"kind":"offset","otherVideo":{"horizontal":24,"vertical":-12,"undefinedAreas":"wrap"}}}}
```

Custom Save/Load uses a UTF-8 `.json` object containing `kind:"customFilter"` and the `otherVideo` settings object. That is exactly the `filter` payload accepted by this API; preserve/reuse it directly. Files are limited to16KiB and25 coefficients. This is Photato preset transport; Adobe `.acf` compatibility remains open. No API filesystem paths are accepted.

Processing supports RGB8/16 encoded samples and RGB32 linear samples, with an8,388,608-pixel canvas/expanded-target limit. Disc extrema additionally limit width×height×(2×floor(radius)+1) to268,435,456 row-window samples. Original off-canvas pixels and layer-mask placement are retained; raster storage expands for shifted/generated coverage. Component/Quick Mask targets remain unavailable for this family.

Adobe's [published Smart Filter workflow](https://developer.adobe.com/firefly-services/docs/photoshop/guides/workflows/smart_filters/) lists Maximum, Minimum, Offset and De-Interlace through execute-actions and directs clients to record the exact Photoshop descriptor. Corresponding ActionJSON/ATN and editable PSD/PSB mappings are not yet qualified here; they remain explicit unsupported paths. Rasterized PSD results can be saved, and native43 retains editability. The44 original-Rust RGB8 fixtures are source-port evidence, not Photoshop parity proof. See `OTHER_VIDEO_REFERENCES.json` for current validation status and limits.

## Remaining Blur, Noise and Sharpen workflows (step218)

`filter.apply` and `smartFilter.set` now accept twelve additional kinds through `classicDetail` settings. Desktop and API share the native transaction, selection/transparency handling, document Undo and Smart Filter source retention. Six immediate desktop commands still use those same filter payloads. The typed-command total stays110. Editable documents require native archive44; recorded filters/stacks require Actions17. Earlier document/action versions remain available for older content.

| Kinds | Settings and defaults |
| --- | --- |
| `blur`, `blurMore`, `despeckle`, `sharpen`, `sharpenEdges`, `sharpenMore` | No settings; send an empty `classicDetail` object or omit it. Each uses its fixed source settings and distinct history label. |
| `radialBlur` | `amount` integer1–100(default10); `method:spin/zoom`(spin); `radialQuality:draft/good/best`(good); `centerX`, `centerY` normalized0–1(default0.5 each). Desktop preview dragging changes the same center coordinates. |
| `shapeBlur` | `radius` accepts 5–1000 in whole pixels and defaults to 10. The built-in shapes are circle, ring, square, diamond, triangle, hexagon, star, heart and cross. Supply `classicDetail.kernel` for a native path. The desktop and API map its filled bounds onto a square. [Custom kernel schema and limits](CUSTOM_SHAPE_BLUR.md). |
| `smartBlur` | `radius` and `threshold` number0.1–100(default3 and25); `quality:low/medium/high`(high); `mode:normal/edgeOnly/overlayEdge`(normal). |
| `surfaceBlur` | `radius` integer1–100(default5); `threshold` integer2–255(default15). |
| `median` | `radius` integer1–500(default1). |
| `dustAndScratches` | `radius` integer1–100(default1); `threshold` integer0–255(default0). |

Example:

```json
{"command":"filter.apply","revision":"CURRENT-REVISION","parameters":{"layerID":"LAYER-UUID","filter":{"kind":"radialBlur","classicDetail":{"amount":30,"method":"zoom","radialQuality":"best","centerX":0.3,"centerY":0.6}}}}
```

Shape Blur's desktop view reports its navigation in `classicDetail.workspace.viewport`. The value includes zoom in backing pixels per document pixel, fit, pan in points, backing scale, and detail-rendering status. When a large document's visible detail is ready, `detail` reports the document rectangle and the sample buffer's `pixelWidth` and `pixelHeight`. At 100% on the standard sheet these match the rectangle dimensions. The read-only `detailSource` field is `region` when the draft rendered the bounded region first and `composite` when the visible samples came from a finished composite. The bounded preview respects rectangular and graded pixel selections, pixel transparency and layer opacity on supported large raster targets. The viewport includes layers above and below the edited layer in supported raster stacks, including nested groups and clipping chains. Dissolve uses the original document coordinates so the same pixels remain selected when the preview pans. An individual RGB8, RGB16 or RGB32 raster and supported stacks can preview editable pixel masks at integer document positions, including feathered masks and masks with their own bounds and outside coverage. The same viewport respects editable vector masks on supported raster layers and groups, including retained vector coverage from PSD imports. The view can wait for the completed composite when the visible samples depend on whether the full filtered layer is opaque. The commit continues to use `filter.apply` and its existing payload.

Discovery exposes `filters.classicDetail`, strict per-kind schemas/defaults and `depthsByKind`. Document state exposes `classicDetail.available`, `availableKinds`, `workspaceOpen`, `previewBusy` and the workspace settings/history state. Smart Blur acceptsRGB8. Despeckle, Dust & Scratches, Median and Sharpen Edges acceptRGB8/16. The remaining operations support nativeRGB8/16/32; their exact Photoshop depth contexts remain unqualified. Component/mask targeting rejects. Unknown or inappropriate fields, invalid enums and fractional integer controls return400. Unsupported depth/context or processing bounds use422; stale/busy/revoked edits use409 without mutation.

Radial center uses the selected bounds or canvas. Neighborhood filters can sample across the selection boundary and apply the resulting pixels through selection coverage. Cropped pixel storage can expand without moving masks; transparency locks preserve alpha. RGB32 calculations use linear samples. The native limit is8,388,608 pixels and268,435,456 estimated neighborhood visits; shared API document limits also apply. Large kernels can fail explicitly before document mutation. Cancellation leaves no partial command/history entry.

These are licensed PhotoCraft algorithms, with native running-rank/prefix optimizations. Radial Best retains the original sample cap; Good and Draft use lower native caps. Exact Photoshop kernels, quality/default behavior, imported Shape presets and Adobe ActionJSON/ATN/editable PSD descriptors remain unqualified. No corresponding Adobe route or descriptor support is claimed. See [current evidence](CLASSIC_DETAIL_REFERENCES.json).


## Classic tone and color adjustments (step219)

The Photato interface adds `tone.apply` and `tone.statistics` through the existing authenticated `POST /v1/documents/{sharedID}/commands` route. Both require the current `revision` and idle desktop state. Capability discovery lists every control, range and default under `classicTone`; new work uses the same Swift transaction path as the desktop.

`tone.apply` takes `kind` (`shadowsHighlights`, `hdrToning`, `matchColor`, `replaceColor` or `equalize`), optional `settings`, and optional target `layerID`. Omit `layerID` for HDR Toning, which composites visible content over white into one background, clears the pixel selection, and restores all original layers through one Undo. Other operations edit the chosen pixel layer; Shadows/Highlights can instead append an editable Smart Filter on a Smart Object. `filter.apply` / `smartFilter.set` also accept `shadowsHighlights` with a `tone` settings object. These editable filters require native archive45; the other raster edits use existing native/raster PSD persistence. Ordinary tone operations and Shadows/Highlights filters require Actions18; semantic HDR Toning action playback is explicitly unsupported.

For Match Color, submit `tone.statistics` to the **source's shared document route**, optionally selecting `layerID` (omitted: Merged) and `useSelection` (default false). It returns `statistics` (`mean` and `standardDeviation`, three Lab components each), `revision`, and `sourceDepth`. Put those statistics in the target's `tone.apply` settings as `sourceStatistics`. There is no implicit access to an unshared source document. Statistics are frozen, portable values. The operation weights samples by alpha and optional selection, does not change history, and rejects empty samples. Cancellation, changed revisions, service restart or revoked sharing reject publication. A concurrent preview/statistics job returns429.

Example target parameters: `{"kind":"matchColor","settings":{"sourceStatistics":{"mean":[55,12,-8],"standardDeviation":[18,15,22]},"luminance":100,"intensity":100,"fade":0,"neutralize":false,"useSelectionInTarget":true,"ignoreSelection":false}}`.

Replace Color accepts one to64 `samples`, each with opaque RGBA `color`, optional normalized `point`, and `subtract` boolean. At least one additive sample is required. Controls include `fuzziness`, `hue`, `saturation`, `lightness`, `localized` and pixel `localRadius`. Equalize's `equalizeEntireImage` applies the histogram derived from the current selection to the whole target; false confines application to the selection. HDR methods are Local Adaptation, Exposure and Gamma, Highlight Compression, and Equalize Histogram; a sorted two-to32 point `curve` is optional for Local Adaptation. Native JSON presets preserve these settings; Adobe STA and preset formats are not accepted as equivalent.

Unknown/irrelevant fields, malformed samples/curves, invalid ranges and an HDR layer target return400. Missing requested layers return404; stale or busy documents return409; unsupported targets, empty statistics and resource limits return422. Native RGB8/16/32 and up to8,388,608 pixels are supported; Photoshop depth/default/output and ICC-specific tone behavior remain unqualified. State reports availability, active preview, commit progress and local history. Adobe v2 endpoint coverage is unchanged: unqualified ActionJSON/ATN/editable PSD descriptors are explicitly unsupported, and no replacement Adobe route is invented.


## Restricted-mode foundation (step221, in progress)

Native47 files can retain Indexed Color indices/palettes and packed1-bit Bitmap data. Document mode state can report `indexed` or `bitmap`; Bitmap reports depth1. The earlier storage-only stage is superseded by the restricted-mode and geometry commands documented above. `document.convertMode`, File New and Adobe creation remain limited to component modes; use the explicit restricted conversion commands where available. Adobe restricted conversion descriptors and full workflow qualification remain open. See [working evidence](RESTRICTED_MODE_REFERENCES.json).


## Proof display (step223)

`proof.configure` accepts a required `settings` object, merged strictly with committed per-document proof settings. `proof.settings.read` returns the committed settings and current revision. Both use the ordinary authenticated share, revision and desktop-interaction checks. Changes advance the view revision without changing pixels, document Undo, dirty state or saved output. Unknown properties, malformed profiles, mismatched plate/profile modes and incompatible Preserve Numbers requests reject atomically.

Settings are `enabled`, `gamutWarning`, `device` (`workingCMYK`, `sRGB`, `custom`), optional base64 ICC `profile`, `profileName`, `intent` (the four mode intents), `blackPointCompensation`, `preserveNumbers`, `simulatePaper`, `simulateBlack`, `plate` (`composite`, `cyan`, `magenta`, `yellow`, `black`, `cmy`), `warningColor` (opaque RGBA), `warningOpacity` (0–1) and `gamutThreshold` (0.01–100 DeltaE76, default4). Complete machine schemas, result/state schemas and limits are in capabilities.proofing. Existing request-body limits also apply to embedded profiles. System Generic CMYK is the current workingCMYK default. Custom device profiles are retained exactly; no Adobe ICC assets are bundled.

`GET /v1/documents/{id}/proof-preview.png` returns a color-managed SDR PNG from committed pixels and committed proof settings. It excludes uncommitted sheets and channel visibility. Concurrent work, stale state and share revocation use the same preview guards as other preview routes. Ordinary `preview.png`, channel preview and native/PSD/TIFF exports keep their existing contracts. An invalid proof after later editing yields an explicit proof-export error; the desktop retains the current ordinary canvas and exposes `proofing.displayError` instead of freezing the old image.

Preserve Numbers bypasses source-to-output conversion and requires matching modes; non-RGB or native-mode RGB currently needs a flat retained native raster. Rendering uses per-operation ColorSync transforms with separately retained alpha. Gamut warnings use a relative-colorimetric device round trip and Lab D50 DeltaE76; this is not a Photoshop byte-equivalence claim. Proof settings are view state, with native JSON Save/Load presets, not document editing Actions or archive data. The published Adobe v2 schema has no corresponding display-proof endpoint; no route is invented. Printing/HDR/global preferences, Adobe PSF and full exact/live/platform parity remain open.


## Native printing and hard proofs (step224)

`print.configure` merges a `settings` object atomically. `print.settings.read` returns the committed settings and last print operation. Both return `printing` and `revision`; the document GET includes the same state. These settings do not change pixels, undo/redo, native archives or the modified flag. The capability response documents the settings/state/result schemas.

`GET /v1/documents/{id}/print.pdf` prepares the committed document, print settings and proof condition. It excludes uncommitted desktop drafts and screen gamut warnings. It uses the same layout, ICC transforms, marks and separation images as native printing. PDF output requires an authenticated shared document, but no printer permission; stale or revoked output is rejected. Concurrent preview/PDF preparation returns429. Copies affect printer submission, not PDF page count.

- All physical measurements are points,72 per inch. Paper/orientation, custom portrait media, printable margins, centering, scale/fit, top/left, selected-area bounds, border and bleed are configurable. Centering uses the printable area; top/left measure from the paper’s top-left.
- `content` is `document`, `hardProof` or `separations`. `colorHandling` is `printerManages` or `photatoManages`. Photato-managed composite/proof output requires a base64 RGB/CMYK/gray ICC `profile`, with `profileName`, `intent`, `blackPointCompensation` and optional `sixteenBit`. A document command accepts the4 MiB ICC maximum after base64 expansion plus bounded JSON overhead; unrelated generic routes retain their64 KiB limit.
- Hard proofs use the committed Proof Setup profile/intent/preserved numbers and print-specific `simulatePaper`/`simulateBlack`. The printer profile is a separate output condition. Disable additional correction in the driver when Photato manages color.
- Separations support retained flat CMYK, Duotone or Multichannel ink densities, with one grayscale image/page per plate. General layered component separations/DeviceN/overprint are unfinished. Selected area prints its rectangular bounds, without multiplying a soft selection mask.
- Preparation is bounded to8,388,608 source pixels and256 MiB prepared images; PDF output is bounded to128 MiB.32-bit source content is converted to bounded8/16-bit printing.

Enable **Allow printing** in the native Automation window to permit `print.present` or `print.submit`. Capabilities then expose installed `printers`; `printingEnabled` reports the current permission. `print.present` opens native controls. `print.submit` starts asynchronous preparation and explicitly submits the committed job to AppKit. Read document `printing.status`/`operationID`/`error` to follow it. Printer names are checked at submission, and selected-device printable bounds constrain the layout; disconnected printers do not prevent PDF previews.

`print.cancel` takes `operationID` and cancels preparation owned by the current API session. Revoking sharing or disabling printing also cancels preparation. Once submitted, manage cancellation in the macOS print queue. `completed` means AppKit completed its operation, not independently verified paper delivery; cancellation or native failure may report `cancelledOrFailed`. Stopping the API resets printing permission. Native commands and tests share the engine; tests inject a transport or force an owned PDF file and never spool a physical job.

No printer endpoint is defined in the pinned Adobe Photoshop v2 contract, so these are Photato-specific interfaces. Complete driver/page-range/print Actions/persistence, color-font/mark output, physical-device and live/platform/Photoshop-equivalence acceptance remain open. See [printing evidence](PRINTING_REFERENCES.json).

## Assign and convert color profiles (step225)

`document.assignProfile` takes `profileBase64` for an ICC profile matching the current RGB, CMYK, grayscale or Lab mode. It changes interpretation while retaining numerical component samples. Alternatively, pass `removeProfile: true` and omit `profileBase64`: the document uses the platform standard interpretation and omits color profile tags on supported exports. Native saving then requires archive49; older API download versions reject rather than silently dropping the untagged state.

`document.convertProfile` requires `profileBase64` and accepts `intent` (`perceptual`, `relativeColorimetric`, `saturation`, `absoluteColorimetric`), `blackPointCompensation` (defaulttrue), and `mergeVisible` (defaultfalse). The native Apple ColorSync transform preserves independent alpha and transparent colors. Precision remains unchanged;32-bit ICC must already be linear, while the native ICC chooser can explicitly linearize a selected profile. RGB/gray32 retain negative and HDR values. Unsupported destination/depth combinations reject. Ordinary RGB raster/group, text, solid fill and simple solid shape layers stay editable; other profile-dependent stacks require explicit merging. Merging replaces the stack with its visible composite and removes hidden layers. All document edits use one shared prepared native history transaction with busy, revision, source, cancellation and authorization checks.

`document.profile.read` returns `profileBase64`, `name`, `untagged` and `revision`. The profile is the effective numerical interpretation even when untagged. The ordinary document response includes `colorProfile` availability, preview and commit state. These operations are limited to8,388,608 canvas pixels and4MiB ICC data. Indexed/Bitmap/ink profiles, semantic Actions, dither, DeviceLink/abstract profiles, full rich-layer conversions, working Color Settings/policies and complete Photoshop byte identity remain open. Capability schemas describe actual support.

The Adobe-compatible job output adapter now accepts the published `outputs[].iccProfile`. Standard profiles currently include `sRGB IEC61966-2.1`, `Adobe RGB (1998)` and `Gray Gamma 2.2`. Custom profiles use `{ "type": "custom", "name": "Profile name", "source": { "url": "https://example.test/profile.icc" }, "imageMode": "rgb" }`; `imageMode` is optional and, when present, must match RGB/gray/CMYK data. URL resources share existing job authentication, aggregate bounds and revocation checks; ICC itself is at most4MiB. Each output converts independently before any output is published, and encoding caches include profile identity. Non-RGB output ICC currently requires PSD/TIFF. Raster output may flatten supported profile-dependent stacks; PSD preserves supported editable layers and rejects conversions requiring unrequested destructive flattening. Other predefined profiles, Creative Cloud source variants, proprietary ACE behavior and full Adobe API equivalence remain unsupported or unqualified. No desktop preference route is invented in the Adobe interface.

## Working Color Settings (step226)

Authenticated `GET /v1/preferences/color-settings` returns `revision`, `settings`, `isPersistent`, `canUpdate` and `loadError`. The settings object always has `workingRGB`, `workingCMYK`, `workingGray` (ICC base64 or null for Photato’s default), `intent` (`perceptual`, `relativeColorimetric`, `saturation`, `absoluteColorimetric`) and `blackPointCompensation` (boolean). Profiles are limited to4MiB each and validated against their mode. Null resolves to sRGB, Generic CMYK or Dot Gain20;32-bit RGB/Gray use linear equivalents. Custom ICC overrides remain explicit.

Enable **Allow Color Settings changes** in the native API window before POST. It is separate from recovery and file-handling permissions and resets when the API stops. POST exactly `{"revision":"<current UUID>","settings":{"workingRGB":null,"workingCMYK":null,"workingGray":null,"intent":"relativeColorimetric","blackPointCompensation":true}}`. The five original settings fields remain required. Step227 adds optional policy/alert fields described below; omitted new fields retain their current values. Unknown fields and invalid types reject400. Authentication401, disabled permission403, stale revision/external edit409, oversized body413, content type415 and unreadable/failed settings storage422 leave current settings and documents unchanged. The request cap is3×base64(4MiB)+16KiB for this route only. Capability discovery supplies strict request/state schemas and runtime permission state.

Settings writes do not modify document content or Undo. Each native dialog/shared-document API operation captures a value snapshot. File New uses working spaces unless the user selects an explicit profile. `document.convertMode` uses the destination working profile and intent for omitted values; precision-only changes retain the document ICC. `document.assignProfile` with `removeProfile:true` retains numbers under the working-space interpretation. `document.convertProfile` still requires an explicit target ICC; omitted intent/BPC use the captured settings. Explicit command parameters override defaults.

Photato and Adobe resource jobs keep their own contract defaults. The published Adobe v2 API has no application Color Settings endpoint; no Adobe route is invented. Step227 adds opening/paste policies and captures actual working-CMYK proof profiles. CSF presets, Spot dot gain, dither and advanced blending remain open. Image Mode uses its existing engine; BPC applies to Convert to Profile.


## Color policies and profile review (step227)

Color Settings now also returns `rgbPolicy`, `cmykPolicy`, `grayPolicy` (`preserveEmbedded`, `convertToWorking`, `off`) and boolean `askMismatchOpening`, `askMismatchPasting`, `askMissingOpening`. Factory Photato values preserve embedded profiles with all alerts off. Any subset of these six fields can accompany the five required original fields in POST; omitted new fields preserve their existing values. The disk archive writes version2 and reads version1 with defaults; old version1-only readers reject the new archive rather than silently dropping its policies.

External document imports snapshot settings before decoding. Tagged files preserve, convert to the working profile, or become untagged according to their mode policy. Untagged files retain numeric samples under the captured working interpretation by default. Policy Off makes new documents untagged unless an explicit ICC is supplied. Native Photato archives retain their saved interpretation; an opening-policy override on a native import rejects400.

If an enabled alert requires a decision, binary document import returns HTTP409 before publishing a document. Its JSON includes `colorProfileReview` with `kind`, `source`, `destination`, `choices`, `importHeader` and `pasteParameter`. Retry the same payload with `X-Photato-Color-Decision` set to one of the returned choices: `preserveEmbedded`, `convertToWorking`, `discard`, `leaveUntagged`, or `assignWorking` as applicable. No native dialog opens for an API request. Invalid/unsupported decisions leave document state unchanged. The native missing-profile dialog also accepts a custom ICC; atomic custom-ICC binary import is still unsupported. Use `leaveUntagged` followed by `document.assignProfile` with `profileBase64`, or configure the working profile and choose `assignWorking`.

`clipboard.paste` accepts optional `colorDecision`: `convertAppearance` or `preserveNumbers`. An enabled mismatch alert returns the same409 review shape before editing. Without an explicit decision, the captured mode policy applies; numeric preservation is used for compatible untagged/Off destinations, otherwise content converts to destination appearance. Numeric preservation requires matching component modes and float-versus-integer storage. Native component Paste Into/Outside does not support this choice. Float32 source content copied into integer-only CMYK/Lab reduces precision on its private copy before conversion; the clipboard original remains unchanged. Native paste also rejects a changed clipboard or destination after review. Accepted paste creates one undoable history transaction.

Working CMYK proof setup captures the currently selected working ICC; stored proof presets retain their captured profile. Explicitly selecting `device:"workingCMYK"` through `proof.configure` refreshes that snapshot. Proof settings and application preference changes do not change image pixels or Undo. Adobe and Photato stateless resource jobs remain independent of desktop policies. No Adobe desktop preference/review route is invented.

ICC identity is currently byte-based, so metadata-only differences can prompt review. Rich unsupported conversions reject without implicit flattening. Restricted/ink clipboard contexts retain their existing behavior; drag/drop and additional import contexts need further integration. Placed Smart Objects retain their own embedded profiles. See [policy evidence](COLOR_POLICY_REFERENCES.json) for focused/full qualification and remaining limits.


## Native movie import and video placement (step233)

`POST /v1/documents/import` accepts `video/quicktime`, `video/mp4` and `video/x-m4v` (optional `X-Photato-Open-Format: movie`). It shares File/Open's native AVFoundation decoder and returns a newly shared document with one editable video layer. Original container bytes, including audio, and exact rational frame presentation timestamps are retained in native52. Variable frame timing is used during playback, trim and export. Frames are currently converted to SDR sRGB16; native audio playback/editing and HDR preservation remain open.

To add the imported clip to another shared document, send `video.place` with `sourceDocumentID` and `sourceRevision` to the target's commands endpoint, including the target revision. Placement converts every frame to the target RGB profile/depth, centers the layer and starts it at the current playhead. One Undo removes the new layer; the shared source remains unchanged. Source/target revisions and transfer permission are rechecked before commit. `video.place.cancel` takes the active `operationID` exposed as `video.placementOperationID`. Busy/stale/revoked operations return409, disabled transfers403, invalid parameters400, unsupported input/context422 and ordinary sharing-capacity limits remain in force.

Each clip's optional `movie` state contains `retainedBytes`, `audioTracks`, `audioPlayback:false`, `originalFrameRate`, `presentationTimes` and `endTime`. Times are objects containing integer `value` and positive integer `timescale`. Native downloads containing movie sources require `X-Photato-Archive-Version: 52`. Sequence-only archives remain51.

Admission limits: one unprotected video track; native host-supported MOV/MP4 codecs;64MiB source;512 frames; desktop1GiB/API128MiB retained frame/source budget, with the existing API4,194,304-pixel/64-layer cap. No partial imports and no external referenced media. The source's audio is preserved but currently silent, with an explicit Timeline indication. Longer disk-backed footage, keyframes/transitions, audio, full Render Video and independent Photoshop equality are still required. The pinned Adobe v2 contract has no dedicated movie import endpoint; these Photato operations do not invent Adobe routes.

Validation: 62 focused and 2,435 full optimized tests pass; independent lossless movie comparison matches 6,144 RGBA8 channel values. This does not establish Photoshop, arbitrary codec/HDR, live UI or universal runtime equality. See [movie import evidence](MOVIE_IMPORT_REFERENCES.json).

Keyframe validation (step234): Native video Timeline creation and Position/Opacity/Transform/Style keyframes, automatic capture, Linear/Hold interpolation, native53 and shared API editing pass 65 focused and 2,450 full optimized tests on 2,302 unchanged inputs. Independent PNG checks match 1,920 analytic RGBA8 channel values. Clip groups/splitting, transitions, audio, Render Video and full exact/live/platform parity remain open. Installed build221 and private universal build232 are unchanged. See [keyframe evidence](VIDEO_KEYFRAME_REFERENCES.json).

### Render Video (step241)

`video.render` renders frame animation or a video Timeline through the same native
Swift compositor, ColorSync conversion, audio mixer and AVFoundation encoder as
**File > Export > Render Video…**. Document transfers must be enabled, the current
revision must match, and playback/editing must be idle. The source document,
playhead, history and saved project remain unchanged.

```json
{"command":"video.render","revision":"<current revision>","parameters":{"codec":"h264","width":1920,"height":1080,"frameRate":30,"firstFrame":0,"lastFrame":119,"includeAudio":true}}
```

The required `codec` is `h264`, `hevc`, `proRes422`, `proRes4444` or `uncompressed`.
Successful output is binary MP4 (`video/mp4`) for H.264/HEVC, or QuickTime
(`video/quicktime`) for ProRes/uncompressed. Optional width/height default to the
source size; rate defaults to the video Timeline or 30 fps for frame animation.
Source frame ranges are zero-based and inclusive; the native dialog labels them
from 1. Optional H.264/HEVC `bitRate` is 100,000–200,000,000 bits/sec; other codecs
reject that option. `includeAudio` defaults true. `preserveAlpha` defaults false
and requires ProRes 4444 or uncompressed. Unsupported codec/hardware settings
fail explicitly instead of silently substituting another format.

Output uses square pixels and SDR Rec.709, converted from the document working
ICC profile. The encoder receives 8-bit BGRA. Transparency is composited on black
unless preservation is requested. H.264/HEVC require even dimensions. Maximum
size is 8192 per dimension and 33,554,432 pixels, with at most 100,000 output
frames. API output is bounded to 128 MiB; desktop output is bounded to 2 GiB.
Decoded audio sources and the mix each have a separate 128 MiB API budget.

Keyframes/transitions evaluate at each output timestamp. Range duration rounds
up to the next output frame, holding the final image and padding audio with
silence where needed. Frame-animation delays use the playback minimum of 0.02
seconds. Export produces one pass; document loop settings are not movie flags.
Audio is mixed to 48 kHz stereo: MP4 uses 192 kbps AAC, QuickTime uses Float32 PCM.
There is no audio track if no audible source clips exist.

`videoRender.operationID` exposes the active encoder. Send
`video.render.cancel` with that `operationID` to cancel while rendering. Closing
the document, cancellation, source/revision changes, or revoking its share or
transfer permission prevents delivery. Native publication stages the completed
movie and replaces the selected destination only after validation.

DPX, HDR, non-square pixel aspect ratios, work-area controls, complete Adobe
presets/action descriptors and exact Photoshop/runtime/platform qualification
remain open. Native encoder output is not claimed byte-identical to Adobe's. Uncompressed QuickTime stores row-stride metadata; the installed FFmpeg6.1 reader ignores it for nonaligned BGRA widths. Apple native decoding and direct packet checks preserve the pixels, but general raw-movie reader interoperability remains unqualified.
The pinned Adobe v2 contract has no dedicated Render Video endpoint; this is a
Photato extension, with no invented Adobe route.


## Variables and Data Sets — step247

The optional Photato API now registers twelve `variables.*` commands. The qualified native checkpoint passes80 focused and2,588 full optimized tests; see [Variables evidence](VARIABLES_REFERENCES.json). This is not complete Photoshop Variables parity. These operations use the same native variable engine and prepared Undo transaction as Image > Variables. The pinned Adobe v2 contract has no dedicated Variables route; corresponding Photoshop Actions descriptors are not yet qualified.

- `variables.preview`: render draft `definitions`, `dataSets` and optional `dataSetID` to a PNG without changing the template, history or revision. Existing embedded images are available to the draft. Sharing/source changes prevent preview delivery.
- `variables.define`: replace `definitions`, each with `name`, `layerID`, `kind` (`visibility`, `textReplacement`, `pixelReplacement`), optional `id` and pixel-only `pixelOptions`. Identical names link layers of the same kind. Pixel options support `fit`, `fill`, `asIs`, `conform`, nine canvas anchors and `clipToBounds`. Retaining an existing binding ID preserves its original image rectangle.
- `variables.configure`: atomically replace `definitions` and `dataSets`, optionally apply `dataSetID`. Existing uploaded image assets are retained.
- `variables.rename`: rename `oldName` to `newName` across bindings and row values.
- `variables.dataSets`: replace or append (`append: true`) typed named rows. Each row has optional `id`, `name`, and a `values` array. Each value has `variable`, `kind`, and exactly one of `visible`, `text`, or `imageID`. A null imageID means Do Not Replace. An omitted variable leaves that layer property unchanged.
- `variables.image`: import still-image base64 `data` with a display `name`; optional `imageID` replaces that asset ID. Images are decoded and converted to the current working profile, then embedded. `variables.image.remove` removes an unused `imageID`.
- `variables.import`: parse decoded CSV/TSV `text`, optional `delimiter` (`comma`/`tab`), `firstColumnNames`, `replaceExisting` (default true) and `imageReferences` entries `{reference,imageID}`. Every variable must occur in the header. Image references map only to embedded assets; the API never reads server-local paths or URLs from CSV. Quoted multiline text is supported. Imports fail atomically on malformed data or missing assets.
- `variables.apply`: apply `dataSetID` as one undoable transaction. `variables.clear` removes definitions, rows and assets while preserving the current artwork.
- `variables.export`: requires enabled document transfers and `format` (`photato`, `psd`, `psb`, `png`, `tiff`, `jpeg`); optional `prefix` and `dataSetIDs` select output. Returns `application/zip` containing numbered variations and `data-sets.json`. Every row starts from the same original template. Native output retains variables; rendered non-native outputs omit template metadata. Export does not edit the source or its history.
- `variables.export.cancel`: cancel the current `operationID`, obtained from `variables.exportOperationID` in document state. Transfer/share revocation and source changes prevent output delivery.

All commands retain the ordinary `{command,revision,parameters}` envelope and busy/stale revision guards. `variables` in document state exposes definitions, placement frames, typed rows, image metadata, active row and export ID. Pixel data are not exposed in state. Capability discovery includes parameter/state schemas and limits. Imports allow up to3,000,000 base64/text characters within the4MiB command-body bound; native template budgets are1,536 bindings,1,000 rows,256 images,16MiB metadata and512MiB assets. Output is bounded to128MiB.

Save templates as native archive61, and explicitly request `X-Photato-Archive-Version: 61` on native downloads. Direct PSD template save rejects unsupported variable metadata rather than silently dropping it. Photoshop Variables XML/interchange, Actions descriptors, broader mode/depth lifecycle, main-canvas preview, exact output/UI behavior and live/platform qualification remain open.

RGB Assign/Convert Profile now updates embedded variable replacement assets through the existing native color-management path, preserving IDs, row references, alpha and hidden RGB. The artwork’s numeric samples remain unchanged on assignment; assets for future placement retain managed appearance. Both profile APIs use the same atomic transaction and Undo. Broader mode/depth and Photoshop-exact conversion behavior remain open.

## Contact Sheet II — step248

`document.contactSheet` generates all pages through the same native Swift engine as File > Automate > Contact Sheet II. Send `sources` as one to seven objects containing an explicitly shared document `id` and its current `revision`; the command target must be among them. Optional `name` sets the page prefix (default ContactSheet). Each source is a still document. Source documents and their history remain unchanged; new pages are unsaved, independently editable documents.

Optional `settings` supports units (`inches`, `cm`, `mm`, `pixels`), width/height, resolution in pixels/inch, columns/rows, placeAcrossFirst, autoSpacing, horizontal/vertical gaps in page units, rotateForBestFit, caption, font (installed PostScript name), fontSize in points and flatten. Color settings are mode (`rgb`, `grayscale`, `cmyk`, `lab`), depth (`8 bit`, `16 bit`, `32 bit`, where supported), and optional base64 ICC profile. Unknown fields, invalid types/UUIDs/profile data and impossible layouts reject. Omitted settings use the native defaults. The full default 8×10-inch/300ppi page exceeds the API's existing4MP sharing limit; lower resolution or dimensions explicitly for API output.

HTTP201 returns `documents` (an array of ordinary shared document states), `pages`, `images`, and `placements` (zero-based source/page/column/row, pixel x/y/width/height and rotated). Document uploads/downloads must be enabled. Every output must fit the existing shared-document4MP/64layer/128MiB limits and the eight-document sharing pool must have room for all pages. No page is published if any page fails. Native preparation additionally limits256 sources,32 pages,64MP combined page area,8MP per page and512MiB source/output storage. The API has no arbitrary local filesystem input; desktop source selection uses explicit user file/folder access.

`document.contactSheet.cancel` takes the operationID exposed in a participating source's contactSheet state. Transfer disablement, source revocation, stale revisions or interrupted document lifecycle discard unpublished results. Settings/source schemas and limits are advertised under contactSheet capabilities; native workspace state reports open/loading/rendering/ready/sourceCount separately from API operation activity.

Example parameters: `{"sources":[{"id":"<shared UUID>","revision":"<current revision>"}],"settings":{"units":"pixels","width":1200,"height":1500,"resolution":150,"columns":5,"rows":6,"caption":true,"flatten":true}}`.

The pinned published Adobe Photoshop v2 contract has no dedicated contact-sheet endpoint. An Execute Actions descriptor is not yet qualified. Photoshop exact spacing/resampling, caption truncation and font defaults, Bridge integration, folder grouping and full supported-platform acceptance remain open. The qualified native increment passes38 focused and2,599 full optimized tests; see [Contact Sheet evidence](CONTACT_SHEET_REFERENCES.json). Full Photoshop equivalence remains open.

After a Contact Sheet preparation is cancelled or rejected, refresh all source document states before retrying: resuming source rendering can invalidate their revision tokens even though document contents and history remain unchanged. Missing caption fonts reject before publication, including layered output.

## Crop and Straighten Photos — step249

`document.cropStraighten.detect` returns detected photo rectangles without creating documents. `document.cropStraighten` uses the same native engine as **File > Automate > Crop and Straighten Photos** to create separate unsaved documents. Both accept optional `layerID` (defaults to the active layer) and `forceSingle` (defaults to false, matching the native Option modifier). The document’s current selection limits detection. Ordinary revision-guarded command envelopes apply.

Detection returns HTTP200 with `photos` (centerX, centerY, width, height, angle and area), `layerID`, `region` and `preservesNativeComponents`. Coordinates are document pixels; angle is degrees. An empty scan returns an empty photos array. Extraction returns HTTP201 with those fields plus `count` and `documents` containing shared document states. No-photo extraction fails with422. Creation prepares every output before publishing any; the source and its history stay unchanged. Output names are `<source> copy <N>` with one Background layer, retained depth/profile/resolution and transparency/position protection.

Detection requires an explicitly shared source. Creation also requires native document-transfer permission and a free sharing slot for every output. The8-document sharing limit and4MP/64-layer/128MiB API document limits apply. Native extraction supports8MP sources and individual photos,64 detections,32MP combined outputs and512MiB budgets. Still component-mode RGB/Grayscale/CMYK/Lab documents are supported; artboards, frames, animation, palette/bit and ink modes remain unsupported.

Use `document.cropStraighten.cancel` with the active `operationID` from the source’s `cropStraighten` state. Cancellation, source changes, close/recovery interruptions and revoked sharing prevent publication. Invalid parameters return400, disabled transfers403, stale/busy state409, invalid scan content422 and insufficient sharing capacity429.

Ordinary native-mode pixel scans retain numerical component planes. Complex non-RGB compositions use the existing RGB compositor and profile conversion, disclosed as `preservesNativeComponents: false`. Detection derives from licensed PhotoCraft source; exact Photoshop segmentation, resampling and complex-mode composition remain unqualified. The pinned Adobe contract defines smart auto-crop/subject bounds, not multi-photo scan extraction. No Adobe route is repurposed; Execute Actions descriptors remain open. The qualified native increment passes19 focused and2612 full optimized tests; see [Scan extraction evidence](SCAN_CROP_REFERENCES.json). Full Photoshop equivalence remains open.

## Image Processor — step250

`document.imageProcessor` exports shared still images through the same native engine as **File > Scripts > Image Processor**. It requires document-transfer permission and `sources` containing1–8 unique shared UUID/current-revision pairs, including the command target. Optional `settings` uses the same JSON object as the native Load/Save controls. Source pixels, metadata and history remain unchanged. The response is HTTP200 `application/zip` containing JPEG, PSD and TIFF folders, plus `image-processor.json` records with source, file, width, height and format. All outputs prepare before any archive is returned.

Each of `jpeg`, `psd` and `tiff` has `enabled`, `resize`, `width` and `height` fields. Dimensions are1–30,000 pixels, preserving aspect ratio when resize is enabled. Other fields are `jpegQuality` (0–12), `convertJPEGToSRGB`, `includeICC`, `tiffLZW`, `maximizeCompatibility`, `dontEnlarge`, `copyright` (up to4096 UTF-8 bytes), optional loaded `actionID`, and `useFirstImageProfile`. Unspecified values use the native settings defaults. `maximizeCompatibility` must currently be true: standalone PSD output includes its rendered composite. First-profile reuse converts other source profiles; it does not present Camera Raw’s interactive first-image settings. Actions requiring initial clipboard or a master palette are unsupported in this workflow.

`document.imageProcessor.cancel` accepts the current operation UUID exposed in each participating source’s `imageProcessor` state. Stale revisions or busy work reject with409; invalid settings/sources with400; disabled transfers with403; unsupported source/codec/action data with422. Revocation, cancellation and source changes return no archive. Each source is bounded to8MP/512MiB; the whole output ZIP is limited to128MiB. Native file/folder processing supports256 sources and stages all output before publishing unique filenames, without overwriting existing files or following symlinked format folders.

The qualified native increment passes 26 focused and 2623 full optimized tests; see [Image Processor evidence](IMAGE_PROCESSOR_REFERENCES.json). Exact Photoshop encoder/resampling/defaults, all Actions/format contexts, same-source-folder orchestration and interactive first-image raw settings remain open. The pinned Adobe contract has no dedicated Image Processor route; existing edit/execute-actions interfaces remain distinct.

## Video Frames to Layers — step251

POST movie bytes to `/v1/documents/import` with a supported MOV/MP4 Content-Type and optional `X-Photato-Movie-Frames` JSON. Omit the header for the existing one-video-layer import. Include `{}` to create editable raster layers and frame animation using all frames. Fields are `selectedRange` (default false), `start` and `end` in seconds (defaults0 and1), `every` (integer1–10000, default1), and `makeAnimation` (default true). Selected timestamps lie in `[start,end)`; every-N sampling starts at the first eligible frame. Frame delays cover the intervals between retained samples and the selected end. Filtering precedes output allocation, so a short subset of a longer movie can fit within output limits.

The native File > Import > Video Frames to Layers workflow uses the same decoder and options. The response is HTTP201 new shared unsaved document state. Each frame has its own editable raster layer; optional frame animation changes visibility with precise delays. Other documents, history and source bytes remain untouched. The decoder creates SDR sRGB16 layers; omit `X-Photato-Color-Decision` here. Source audio belongs to the ordinary movie/Timeline workflow and is not imported into frame animation.

`GET /v1/capabilities` exposes `movieFramesImportState` with native dialog/loading/importing state and the active `uploadOperationID`. Cancel an upload with `POST /v1/documents/import/movie-frames/cancel` and JSON `{"operationID":"<uuid>"}`. Cancellation, transfer permission revocation, service stop or lifecycle conflicts publish no new document. Existing bearer, transfer permission, share capacity and document lifecycle guards apply. Invalid options return400, disabled permission403, cancelled/conflicting operations409, unsupported media415/422, and capacity/resource limits429/413 or decoder422.

Source containers remain limited to64MiB. Native decoded storage is limited to1GiB with512 layers or256 animation layers; API output remains4MP/64layers/128MiB. Larger/HDR media, exact Photoshop range/default/depth/codec behavior and live/platform qualification remain open. The existing191 typed document commands are unchanged: this operation extends the separately described binary-upload API. No corresponding dedicated endpoint exists in the pinned Adobe v2 contract, and none was invented. The native increment passes 16 focused and 2632 full optimized tests; see [Movie frame import evidence](MOVIE_FRAMES_REFERENCES.json).

## Generic PDF page import — step252

PDF pages use the same native CoreGraphics renderer in File > Open and the optional API. All routes require a current bearer token and document-transfer permission. The existing `/v1/documents/import` single-document result is unchanged; PDF selection has a separate multi-document route. Native page import, HTTP/native output equality, cancellation, permission revocation and invalid/busy/stale behavior pass automated integration checks. The final source passes29 focused and2648 full optimized tests; Photoshop-exact/live/platform qualification remains open.

| Operation | Request | Result |
|---|---|---|
| Inspect | `POST /v1/pdf/inspect`, binary `application/pdf` | Page numbers, rotations, oriented media/crop/bleed/trim/art sizes in PDF points, encrypted flag and optional PNG thumbnails. |
| Import selected pages | `POST /v1/documents/import/pdf`, binary `application/pdf` | HTTP201 `{documents:[shared document state,...],count:N}`. Every selected page becomes a new dirty unsaved document. |
| Cancel | `POST /v1/documents/import/pdf/cancel`, JSON `{"operationID":"uuid"}` | Requests cancellation of the active PDF inspect/import worker; stale IDs return409. |

Optional headers:

- `X-Photato-PDF-Options`: at most4KiB JSON; import only. Supported fields: `pages`(distinct1-based integers), `crop`(`bounding`,`media`,`crop`,`bleed`,`trim`,`art`), `resolution`(1–10000ppi), optional positive integer pixel `width`/`height`(or null), `constrainProportions`, `antialias`, `mode`(`rgb`,`grayscale`,`cmyk`,`lab`) and `depth`(`8 bit`,`16 bit`,`32 bit`). CMYK/Lab32 reject. Unknown fields and invalid types reject400.
- `X-Photato-PDF-Thumbnails`: inspection only; a JSON array of up to32 distinct page numbers. Returned PNGs fit160×160, encoded as base64 in the `thumbnails` object keyed by page number. Omit for metadata only.
- `X-Photato-PDF-Password`: base64-encoded UTF-8, at most1024 decoded bytes. It is not returned in state or persisted in a document/source association. Incorrect or missing required passwords return422.
- `X-Photato-Name`:1–240 printable ASCII characters. Default `Imported PDF`; multiple documents append their source page number.

Defaults are first page, bounding crop,300ppi, constrained proportions, antialiasing and RGB8; exact Photoshop defaults remain unqualified. Without explicit dimensions, pages keep their individual physical size at the chosen resolution. With constrained dimensions, one shared scale fits selected pages into the maximum requested bounds. Unconstrained explicit dimensions stretch each page. Bounding currently uses raster alpha within Trim Box at requested resolution; blank pages retain Trim Box.

The source PDF is limited to64MiB and4096 pages. Native selection supports32 outputs; API output additionally needs one of eight sharing slots per page,4,194,304 pixels/page and128MiB combined output/render memory. Input validation and all page rendering complete before publication. Cancellation, transfer revocation or lifecycle changes publish no documents. CoreGraphics rendering itself can finish its current page before cancellation is observed. Existing documents and source bytes are unchanged. No PDF is silently associated for Save/Revert; choose Save As for the imported pages.

`GET /v1/capabilities` exposes `pdfImport` settings/result schemas and `pdfImportState` (native open/loading/rendering and API `uploadOperationID`). API errors include400 invalid settings,401 authentication,403 disabled permission,409 busy/stale/cancelled,413 source size,415 content type,422 decode/render/password/resource limits and429 share capacity. Full native/API pixel equality is tested on owned fixtures; that does not establish Photoshop byte equality.

Embedded-image extraction, PDF-backed vector Smart Objects, editable Photoshop PDF data, custom import profiles, comprehensive metadata/annotations/forms/large files and exact/live/platform qualification remain open. The pinned Adobe v2 contract has no corresponding desktop PDF-selection endpoint; no Adobe route has been added. [Working evidence](PDF_IMPORT_REFERENCES.json).

## Embedded PDF images — step253

`POST /v1/pdf/images` accepts the same binary PDF/password/name/thumbnail headers as page inspection and returns `{images:[{number,page,width,height,bitsPerComponent,imageMask,colorSpace}],thumbnails:{...}}`. Image IDs are1-based in painted page/Form order; reused XObjects are deduplicated and inline images have separate IDs. Masks attached to an image and unpainted resources are not separate entries. A document without images returns an empty list. This ordering is not yet qualified against Photoshop.

`POST /v1/documents/import/pdf/images` uses `X-Photato-PDF-Options` with `images`(up to32 distinct IDs), `resolution`(1–10000ppi), `mode` and `depth`. Defaults are image1,72ppi,RGB8. Resolution changes print size; intrinsic pixel dimensions are retained. Page crop/size fields and unknown settings reject400. The result and atomic new-document publication match page import. Every image uses the same Swift/CoreGraphics extraction and conversion path as the native Images selector.

Both routes share the existing PDF cancel endpoint, token/transfer permission, busy/stale/lifecycle guards, errors,64MiB input,8 API sharing slots,4MP/API image and128MiB API decoded/output budget. Native rendering uses512MiB; each extracted in-memory image PDF is capped at64MiB. The image graph copier preserves supported palettes, Decode arrays, profiles and mask streams. CoreGraphics stream decoding/rendering cannot be interrupted inside a single framework call; guards check before/after and between scanner callbacks.

`pdfImport.images` exposes endpoint/settings/result discovery, while `pdfImportState.content` reports `pages`, `images` or null for the native chooser. The191 typed document commands and existing Adobe routes are unchanged: the pinned Adobe contract has no corresponding embedded-image extraction endpoint. The final candidate passes40 focused and2660 full optimized tests, including actual native/HTTP matching image output and cancellation/revocation/lifecycle guards. Exact Photoshop image order/dedup/defaults, color/mask/depth semantics, pattern/annotation images, retained-vector Smart Objects, Photoshop editing data and live/platform parity remain open.

Step253 rendering correction: shared page/image rasterization uses a16-bit intermediate before converting to the requested editing depth. Owned probes reveal incorrect image scaling in CoreGraphics Float32 PDF bitmap contexts on this platform. This preserves tested source geometry but leaves Float32 PDF/HDR precision and Adobe-exact rasterization unqualified.


## Placement preferences

Authenticated `GET /v1/preferences/placement` returns the three current desktop placement flags, a `revision` UUID and `canUpdate`. In the native API panel, **Allow placement preference changes** enables authenticated JSON `POST` to this route for the current API session. Send the current revision and one or more of `resizeImageDuringPlace`, `skipTransformWhenPlacing` and `alwaysCreateSmartObjectsWhenPlacing` as booleans. Invalid settings return 400, disabled writes return 403 and stale revisions return 409. The three initial values are true, false and true, respectively.

Each desktop placement snapshots these preferences when file preparation begins. HTTP placement keeps its own defaults. Set `rasterize: true` in `X-Photato-Placement-Options` for an embedded source, or in `X-Photato-PDF-Options` on the retained PDF placement route, to bake a new pixel layer in the same Undo entry. The default is false. `fit` and `transform` still control geometry. Replacement, frame and linked placement require their retained-source behavior. The Adobe-compatible resource jobs continue to use their published contract.

`GET /v1/capabilities` publishes the placement preference request and response schemas. [Development record](PLACEMENT_PREFERENCES_655.md)

### Physical sizing during Smart Object placement

Desktop Place Embedded and Place Linked match the original print size in the destination document. For a raster image, the initial scale is destination ppi divided by source ppi. A PDF page uses points from its selected crop box. If fit is enabled, oversized artwork is reduced proportionally after sizing.

The Photato API uses `sizing: "pixels"` by default. Set `sizing: "physical"` in `X-Photato-Placement-Options`, `X-Photato-PDF-Options` on the Smart Object PDF route, `smartObject.place` parameters, or the `placement` object of `smartObject.linked.place`. Apply any explicit transform after sizing and fit. This option applies to new ordinary layers. Frame placement and replacement use their existing geometry options.

The Adobe-compatible resource jobs keep their existing transform behavior. [Development record](PLACEMENT_RESOLUTION_657.md)

## Retained PDF Smart Objects — step255

`POST /v1/documents/{id}/smart-objects/pdf` accepts an `application/pdf` body for an explicitly shared RGB document, with transfers enabled and required `X-Photato-Revision`. `X-Photato-PDF-Options` is a strict JSON object: `page` (1…4096, default1), `crop` (bounding/media/crop/bleed/trim/art), `resolution` (1…10000, default72), `antialias` (defaulttrue). Placement allows `fit` (defaulttrue). Replacement instead supplies `layerID`, with `preserveSize` and `allInstances` (both defaulttrue). Invalid/irrelevant options reject. `X-Photato-Name` supplies a printable ASCII filename without path separators, up to240 bytes; default Contents.pdf. Success returns HTTP200 target state and one native Undo transaction.

Select an embedded image with `image` (1…4096) instead of `page`/`crop`; combining those selectors rejects with400. Images retain intrinsic dimensions and the original whole PDF. Optional placement-only `transform: {a,b,c,d,tx,ty}` applies a document-coordinate delta after centering/fit, in the same Undo transaction. Singular/invalid transforms reject. Per-document `pdfPlacement` reports native chooser/preparing/transform/committing/idle state; mutating API requests reject while a native draft is open.

The original PDF, selected page or image and fixed point-space crop are retained. Layer state includes `smartObject.pdfSource`; source download returns the original whole PDF. Native downloads must negotiate `X-Photato-Archive-Version: 62`. The shared native/API Rasterize operation bakes the enlarged PDF result without losing its document geometry or mask coordinates.

`GET /v1/capabilities` exposes `pdfSmartObjectOperations`, keyed by shared-document UUID. Cancel with `POST /v1/documents/{id}/smart-objects/pdf/cancel` and `{"operationID":"..."}`. Preparation uses existing document/share/token/revision guards and checks transfer permission again before commit. Actual HTTP busy, wrong-operation cancellation, cancellation and transfer-permission revocation checks pass without publishing document/history changes.

The Adobe-compatible Smart Object resource adapter accepts PDF through existing create-composite/edit file inputs. `autoResize:true` matches the original source dimensions/resolution; false retains the selected default PDF source size. No Adobe route or page-selection field is invented. The actual create-composite PNG resource job matches the native engine output; editable PDF-backed PSD/PSB output currently rejects explicitly.

Native Place PDF selection, Page/Image previews, Return/Cancel, Replace Contents and frame placement are implemented and tested, including failed-transform recovery and in-flight cancellation. Source editing, linked files, PDF Warp, editable PSD/PDF interchange and live/exact/platform qualification remain pending. Native source/render limit is8MP and original PDF limit64MiB; shared-document limits apply before publication. Encrypted originals reject; passwords are not persisted. CoreGraphics uses the existing16-bit intermediate, so Float32/HDR precision and byte-identical Photoshop behavior remain unqualified. See `PDF_SMART_OBJECT_REFERENCES.json` for the current test scope.

## Original-source embedded placement — step257

`POST /v1/documents/{id}/smart-objects/source` accepts an `application/octet-stream` body containing an original raster, native Photato, PSD/PSB or supported camera RAW source. The target must be explicitly shared, document transfers enabled, and `X-Photato-Revision` must match the current revision. `X-Photato-Name` supplies a filename (default Contents.photato; up to240 printable ASCII bytes without path separators). Success returns HTTP200 target state and one native Undo transaction. Source bytes remain embedded and downloadable through the existing Smart Object source route; sources are not silently converted to native archives. PDF selection continues to use the existing `/smart-objects/pdf` route.

`X-Photato-Placement-Options` is a strict JSON object, limited to8KiB:

- New layer: `fit` (default true), `rasterize` (default false) and optional `transform:{a,b,c,d,tx,ty}`. The transform is a document-coordinate delta after centering/fit, committed with placement in one transaction.
- Replace contents: `layerID`, with `preserveSize` and `allInstances` (both defaulttrue). Placement-only fit, transform and rasterize fields reject.
- Replace frame artwork: `frameID` and `frameFit` (`fill`, `fit`, `original`; defaultfill). Replacement-only fields and new-layer transforms reject.
- RAW sources: optional `rawDevelopment` uses the native sensor-development schema, including nested Camera Raw adjustments. Sparse settings start from defaults; decoder capabilities are validated against the actual source. Supplying RAW settings for a non-RAW file rejects. Original sensor data remains unchanged.

`GET /v1/capabilities` reports `embeddedSourceOperations`, keyed by shared-document UUID. Cancel with `POST /v1/documents/{id}/smart-objects/source/cancel` and `{"operationID":"..."}`. Wrong/stale IDs reject. Transfer revocation, stale targets, busy state, cancellation or revoked sharing cannot publish the prepared edit. Per-document `embeddedPlacement` reports preparing/choosingPDF/developingRaw/transform/committing/idle plus source name, media type and pending layer ID where available. The existing `pdfPlacement` state reports PDF activity only. Native RAW placement presents the existing Camera Raw controls before its transform preview.

The existing `smartObject.place` command also accepts an optional `transform` matrix, while retaining shared-source document/revision requirements and native editable snapshot semantics. Command names/count and native archive62 remain unchanged. Existing Adobe file-input/bounds/autoResize contracts use the same SmartObjectIO engine; no Adobe endpoint, initial-transform field or RAW option is invented.

Limits retain64MiB original bytes and8MP/256MiB ordinary decoded Smart Object content; camera RAW keeps its existing36MP native decoder ceiling. Shared-document limits and supported decoders also apply. The source passes70 focused and2690 full optimized native tests, including actual HTTP native/API pixel equality and cancellation/revocation checks. Independent original pixels and offscreen controls are recorded in EMBEDDED_PLACEMENT_REFERENCES.json. Complete PSD/RAW fidelity, linked sources, AI/SVG input, exact Photoshop defaults/output and live/platform acceptance remain open.

## PDF source editing (step259)

Retained PDF Smart Objects can be edited through the same source-update engine used by the native Edit Contents working-copy workflow. The qualified implementation and remaining limits are recorded in `ACTIVE_CHECKPOINT_259.json` and `PDF_SOURCE_EDIT_REFERENCES.json`.

Download original source bytes with `GET /v1/documents/{id}/smart-objects/{layerID}/source`. Upload saved PDF bytes with `POST` to the same path, `Content-Type: application/pdf`, and both `X-Photato-Revision` and `X-Photato-Source-Revision`. The latter is the selected layer's current Smart Object source revision. This requires an explicitly shared document and enabled document transfers. The body must contain 1 byte through 64 MiB; existing PDF render/source budgets still apply. A successful update returns HTTP 200 and the document state. Identical bytes are a no-op; other successful changes update all shared instances in one undoable transaction.

The update preserves the selected page or embedded-image index, crop mode, resolution, antialias setting, original filename, shared source identity and each instance's transforms. Invalid/encrypted PDFs, missing selected pages/images, locked instances and unsupported rendering contexts reject without a partial commit. Permissions reject 403; stale/missing source or document revisions and busy contexts reject 409; wrong media types reject 415; invalid source/rendering requests reject 422; empty or oversized uploads reject 413. Cancellation, sharing/token changes, parent edits and transfer revocation invalidate preparation before commit.

`capabilities.pdfSourceUpdateOperations` maps shared document UUIDs to active `operationID` and `layerID` values. Cancel a matching upload with `POST /v1/documents/{id}/smart-objects/{layerID}/source/cancel` and exactly `{"operationID":"<uuid>"}`. The cancellation request returns 200; the pending upload rejects 409. An expired or mismatched operation returns 409. The cancel route remains available after transfers are disabled.

Document state contains `pdfSourceEditing`, an array of native editor sessions. Each entry contains `sessionID`, `sourceID`, `layerID`, `sourceRevision`, `fileName`, `stage`, `message` and `workingCopyRetained:true`. Stages are opening, watching, reading, waiting, updating, conflict, error and stopped. Local filesystem paths are not exposed. Discover the schema through `capabilities.stateSchemas.pdfSourceEditing` and the Smart Object `sourceEditing` capability. Stop a matching native session with `POST /v1/documents/{id}/smart-objects/{layerID}/source/stop-editing` and exactly `{"sessionID":"<uuid>"}`; the working PDF remains on disk. This cleanup also remains available after transfer permission is revoked. Editor launching is a desktop interaction; remote clients download, edit and upload source bytes.

On the desktop, Edit Contents opens a durable PDF copy in its associated macOS app. Directory and inode observation detect atomic and in-place saves. Updates wait for active edits, dialogs, history and file operations to finish. A changed source, including Undo, requires explicit Apply Saved PDF before overwriting it. Close/revert/Stop Editing cancel work and retain the source copy; Properties can reveal the file or retained-copy folder. Associated-editor acceptance, restart recovery UI, PDF annotation rendering/full vector authoring, linked sources and exact Photoshop/platform behavior remain open.

Adobe-compatible source-file edits continue through the published v2 Smart Object resource contract and shared native PDF engine, preserving that contract's autoResize and instance semantics. No Adobe-specific editor-session route or descriptor is invented. Native source replacement tests and Adobe job comparisons do not establish complete Adobe service compatibility.

## PDF Smart Object PSD/PSB interchange (step260)

Checkpoint260 extends the existing shared document codecs to retained PDF page Smart Objects. Forty focused and2708 full optimized tests pass; bounded independent/live evidence and limits are recorded in `PDF_PSD_INTERCHANGE_REFERENCES.json`. There is no new editing route: native Open/Save/Save a Copy, `POST /v1/documents/import`, `GET /v1/documents/{id}/file.psd`, `GET /v1/documents/{id}/file.psb`, and supported Adobe v2 PSD resource inputs/outputs all use the same implementation. Transfers still require explicit permission. Export leaves document/history state unchanged; unsupported forms reject with the existing 422 error envelope before publishing an output.

`capabilities.smartObjects.pdfPSDInterchange` advertises supported containers, source-byte preservation, page/crop/dimension/resolution/affine handling and the remaining limits. Imported sources appear through the existing `smartObject.pdfSource` state and schema; original PDF bytes remain downloadable from the source route. Native archive62 and the typed command inventory are unchanged.

PDF page exports retain the whole original PDF, selected page, crop choice, source dimensions/resolution and shared source identity; compatibility layer previews use the current vector rendering path. Owned Photoshop2026 files with version8 embedded-source records import through the same path. Photoshop itself may extract a selected page into a new one-page PDF before saving; the importer preserves that embedded PDF exactly. PDF image-index selections, non-default antialias policies, Warp, linked resources, general PDF authoring and exact color/Photoshop/platform parity remain open. Media/page2 PSD and Trim/page1 PSB sources were rerendered successfully in Photoshop2026; the remaining crop codes require live cross-checks. Native round trips alone do not establish Adobe equivalence. Transformed unfeathered raster masks are projected into integer document-space rectangles in the export copy; the native document retains its original mask. Transformed feathered-mask transport remains explicitly unsupported.

### Interactive painting feedback (step262)

`brush` document state now includes a `preview` object: `targetFPS` (60), `publishedFrames`, `displayedSamples`, and `lastRenderMilliseconds`. The last three describe the current/most recent native brush gesture. Render duration measures work through publication of the preview snapshot; it is not physical display presentation time. Capabilities under `brushes.interactivePreview` describe the optimized path and explicitly report `performanceGuarantee: false`.

Ordinary RGB raster brush/eraser previews retain stroke state between input batches, while the existing `paint.stroke` operation remains atomic and creates one Undo step. Its seed, samples, resulting pixels, error validation and stale/busy guards are unchanged. Dual tips, symmetry, auxiliary targets and other special paint tools retain complete stroke preparation. Ordinary canvas previews update changed display-buffer rows and cache an area-filtered image at display resolution; proofing and channel views keep their full presentation path. This is a native preview optimization, not a new network streaming protocol. No corresponding freehand endpoint is defined in the pinned Adobe v2 contract, so no Adobe route is added. Qualification and scoped performance evidence are recorded in checkpoint262.

Qualification: Ordinary brush previews now retain stroke work and update only damaged pixels, with cached canvas display and 60Hz scheduling. All 64 focused and 2721 full optimized tests pass on 2440 frozen inputs. Continuous-input CPU benchmarks preserve all 240 samples and target 60 previews/second; they do not measure physical display presentation. Special tools, large-brush spikes and full platform/Photoshop parity remain open. Linked-source261 is parked. See `INTERACTIVE_PAINTING_REFERENCES.json` for the measured scope and preserved failed attempts.


### Retouch preview diagnostics (step263)

Shared document JSON includes `retouchPreview`: `targetFPS` (60), `active` (boolean), `queuedSamples` (0–100000), `publishedFrames` (nonnegative integer), `displayedSamples` (0–100000), `lastRenderMilliseconds` (nonnegative number), and `performanceGuarantee` (false). Counters describe the current/most recent native retouch gesture and reset when a new gesture begins. `queuedSamples` is the total accepted sample count while active, including already displayed samples; it becomes0 when the gesture ends. Render duration measures CPU work through snapshot publication, not physical display presentation. `brushes.retouchPreviewStateSchema` publishes the result schema; `brushes.interactivePreview.retouching` describes the implementation scope. These diagnostics are read-only through the existing authenticated shared-document route and expose no source pixels.

Clone Stamp, Healing Brush, Spot Healing marker feedback, Dodge/Burn/Sponge and Blur/Sharpen/Smudge now use a single paced preview task. Fixed-grid Clone Stamp and Spot Healing markers retain coverage and reuse damaged display regions. Dodge/Burn/Sponge now retain Float32 working tiles across preview batches, including cropped/transformed raster targets and fixed masks. Interior fixed-grid Blur/Sharpen/Smudge strokes retain neighborhood and pickup buffers. Boundary or expanding-storage Focus strokes, expandable masks, special modes and Healing retain complete command preparation. Final pixel algorithms, atomic history and API busy/stale guards remain unchanged. A60Hz scheduling target does not guarantee60 physical frames per second.

This is a presentation change. General Clone/Healing/Toning/Focus stroke submission is an existing Photato API coverage gap; `paint.stroke` does not imply those operations are supported. Existing `retouch.patch`, `retouch.move` and `retouch.redEye` commands remain distinct. No freehand-retouch endpoint is added to the pinned Adobe v2 interface, and unsupported action descriptors remain unsupported.

### Stroke startup validation (step266)

Native pixel storage retains finite-sample validation across safe edits, so repeated desktop/API document admission no longer rescans unchanged tile samples. Structural checks and untrusted legacy, packed and history tile decoding remain enforced. `brushes.interactivePreview.validation` describes this implementation; existing commands, schemas, error behavior and history semantics remain unchanged. This does not add a retouch-submission command or an Adobe endpoint, and does not guarantee physical60fps.

### Initial viewport presentation (step267)

Initial layout and zoom changes refresh the ordinary minified canvas even while the first image is pending. Artboard fit uses the same zoom path. `brushes.interactivePreview.display` describes this presentation behavior. Working pixels, API preview/export images, revision/transaction rules and191 typed commands are unchanged; no new Adobe endpoint is added. Historical retouch startup reports through266 used a direct zoom assignment and include cold presentation rescaling. The267 benchmark uses the production viewport path and separately reports initial setup and stroke publication latency.

### Canvas input feedback (step268)

The brush capability's `interactivePreview.display` now describes preview-driven painting invalidation and bounded retouch pointer redraws. Magnified damage aligns to source/backing pixel grids; fractional pan or noncommensurate zoom retains full redraw for sampling fidelity. All delivered samples still reach the native engine; commit/history and working/export pixels are unchanged. This is presentation behavior shared by the desktop's existing engine, with no new operation or Adobe route. General retouch stroke API submission, physical display60fps and full Photoshop brush fidelity remain open.

### Opt-in native canvas timing (step269)

Set `PHOTATO_CANVAS_TRACE_DIR` to an absolute local output directory when launching a diagnostic native process. Each brush/retouch gesture writes a JSON v1 report asynchronously after its tail draws. Reports contain tool, UUID, outcome, input sample counts/receipt times, optional AppKit event timestamps, render revisions, preview preparation/acceptance, draw CPU durations and view display-link timestamps/targets. The buffer is capped at20,000 events with explicit dropped-event counts; editing input is never dropped by this recorder. It is disabled by default and includes no artwork, coordinates, document names or source paths. Revisions correlate accepted previews with draws; repeated draws of one revision are not new previews. Receipt-based latency uses system uptime; event timestamps are recorded separately. Draw completion/display callbacks do not prove physical presentation or60fps. Exposed under `brush.interactivePreview.diagnostics` capability metadata; no editing command or Adobe-v2 route is introduced. Existing painting API pixels/history are unchanged.

### Accepted canvas presentation (step270)

The canvas and layer/channel thumbnail refreshes follow accepted presentation revisions rather than render-request revisions. Intermediate preparation no longer requests display of the old pixels, and live Brush/retouch previews do not toggle the document busy indicator. Request/API revisions and stale-request rejection retain their existing semantics. Viewport, selection, crop and retouch-region controls still invalidate their presentation; complete command output, transaction history and both API contracts are unchanged. The display capability records this presentation-only behavior; no command or Adobe-v2 route is added. Native frame diagnostics remain optional and distinguish AppKit draws from physical presentation.

### Navigation focus and active preview (step271)

The native percentage field releases its editor after Return so tool shortcuts reach the workspace. An external zoom/Fit change supersedes an unfinished percentage draft; unrelated render updates retain it. Brush capability display metadata describes this interaction. This is desktop presentation/focus behavior: existing191 Photato commands, revision guards, editing pixels/history and Adobe v2 routes/results are unchanged. No unsupported viewport or Adobe endpoint is claimed.

### Layer opacity pop-up (checkpoint272)

The Layers panel now offers a native opacity slider as well as numeric entry. Slider changes preview a temporary composition; Return or outside dismissal commits one existing `layer.opacity` command, while Escape leaves the document, undo/redo and dirty state unchanged. The slider uses0–100% and the API continues to use0–1. Mutating Photato requests return409 while this desktop draft is open; committed layer state remains authoritative. No command/schema/Adobe route is added. No Adobe endpoint/schema change is introduced; existing compatibility gaps remain tracked separately.

## Semantic retouch strokes (step277)

`retouch.stroke` applies Clone Stamp, Healing Brush, Spot Healing, Dodge, Burn, Sponge, Blur, Sharpen or Smudge through the native Swift commands. Required `tool` is one of `cloneStamp`, `healingBrush`, `spotHealing`, `dodge`, `burn`, `sponge`, `blur`, `sharpen`, `smudge`; required `points` uses the existing tablet/time sample schema (1–4096 samples). Optional `layerID` defaults to the active layer, and `target` is `pixels` (default) or `layerMask`.

`brush` partially overrides that tool's current native CloneBrush: size1–2048 pixels, hardness/opacity/flow0–1, spacing0.01–10, pressureSize/pressureOpacity booleans and blend mode. Toning/Focus require Normal mode. `toning` contains range (Shadows/Midtones/Highlights), exposure0–1, protectTones, spongeMode (Desaturate/Saturate), vibrance. `focus` contains strength0–1, protectDetail, sampleAllLayers, fingerPainting; `foreground` is RGBA0–1. Spot Healing accepts `spotType` (Content-Aware/Create Texture/Proximity Match). Irrelevant fields and unknown nested keys reject with400. Shared-document `retouchTools` reports native defaults for every tool; `retouchStrokes` capability metadata publishes scope and limits.

Clone/Healing require `mapping.source:{x,y}` in document pixels. `mapping.anchor` defaults to the first stroke point; width/height are1–1000 percent, rotation is degrees, and flipHorizontal/flipVertical are booleans. `sourceLayerID` defaults to the target layer for local sampling or the active layer of an explicit external source. `sampling` is Current Layer, Current & Below or All Layers; `ignoreAdjustments` is optional. External `source:{id,revision}` must name a distinct already-shared document. Its revision, availability and sharing are rechecked before commit. Other tools sample the target document. Healing captures destination context with the same sampling policy; mask samples use mask geometry/outside coverage. The API does not read source paths or open unshared files.

A successful stroke creates one native history transaction and can be recorded in Actions21. API busy/stale/revoked requests return409; invalid parameters return400; existing unsupported target/resource limits still apply. Actions store portable layer and source recipes, tool settings and original samples, without pixel buffers. Playback resolves local references in its current document and resamples current pixels. External source UUID matches first; otherwise one uniquely named explicitly supplied source is required. Desktop supplies open sources, API `actions.play.sources` supplies shared id/revision bindings, and Batch supplies its explicit source snapshots. Missing/ambiguous sources fail atomically. Legacy operations without sampling provenance retain an explicit unsupported Action entry.

Photato Actions21 is not Adobe ATN. The pinned Photoshop v2 contract defines no dedicated retouch stroke route; generic Adobe actionJSON brush descriptors remain unqualified and reject. This increment does not claim Photoshop numerical kernels, physical60fps or full preference equivalence.

The step277 preview-ordering repair cancels obsolete queued prefixes and post-commit previews in native brush/retouch workers. Genuinely changed input still rejects. It changes presentation scheduling without adding API commands, parameters or state; final native/API pixels and history remain on the same transaction path.

### One-click wire removal (build 716)

Call `retouch.remove` with `{"operation":"removeWires"}` and the shared document’s current revision. The command captures the active RGB raster, Sample All Layers and Create New Layer settings, and selection. It requires an available target with no pending Remove marks. The same Swift edit runs from Find distractions → Wires and cables. The response includes `removeWiresResult` with `candidateTracks` and `applied`, and `removeTool` exposes `wiresAvailable` and `removingWires`. A successful edit creates one Undo step. An empty or fully protected result retains the document and history. Pending work can be cancelled with the existing `cancel` operation.

The analysis image has a maximum side of 1,536 pixels. Patch samples are reconstructed in native document coordinates. The manual brush and People modes keep their existing limits. Wire removal has no dedicated Firefly Photoshop v2 route, and its Execute Actions descriptor remains unqualified. [Wire removal guide](REMOVE_WIRES.md)


## Large-document extent (step278, qualified sparse foundation)

Logical RGB canvas geometry now targets Photoshop's300,000-pixel limit on each side (90,000,000,000 pixels square). The authenticated sharing/command paths use allocated document bytes instead of a4MP logical-area rejection;64 layers and128MiB of resident document data remain the API admission budget. Individual operations, codecs and resource jobs retain their separate limits. `limits.maxCanvasDimension`, `maxCanvasPixels` and `maxPreviewPixels` report these separately. Existing192 typed commands are retained.

`document.resize` and `document.canvasSize` parameter schemas admit1–300000; resampling and dense colored extensions still reject unsupported large working sets atomically. This geometry range is not a promise that every operation can process a fully populated90GP raster. Native RGB New, sparse painting/history and native tile persistence pass the focused tests and the full optimized suite, with native maximum-size acceptance; disk-backed dense images remain open.

For documents above36MP, ordinary `GET /v1/documents/{id}/preview.png` returns a committed overview of at most2048 pixels per side, preserving aspect ratio. The bounded preview never changes working pixels or export dimensions. Current sparse raster-stack composition preserves native blend arithmetic. Specialized channel/auxiliary/proof/onion presentations and unsupported large layer stacks report their remaining implementation boundary. Native mask-only display, dense selection coverage, full-raster import/export and geometry/filter/mode paths require further tiled processing; lifting their former memory safeguards is not part of this change.

The Adobe v2 interface gains no invented endpoint. Its existing action/resource jobs continue sharing the engine and retain their separately documented transfer, geometry, codec and output limits. Streamed large PSB/native interchange and Adobe large-document jobs remain open; sparse maximum-size fixtures do not establish fully populated Photoshop capacity parity. See `LARGE_DOCUMENT_REFERENCES.json` for current qualification and the remaining storage/composition plan. Older checkpoint-specific4MP statements above describe those recorded implementations; this section supersedes the generic logical-area share limit only.


## Paged raster input and storage accounting (step279, qualified runtime subset)

Authenticated PhotoCraft upload uses the shared native reader. The verified nested fixture opens with eight embedded Smart Object sources. A ninth returns HTTP 422 without publishing a document or changing history. The source files stay embedded and editable through the existing document and Smart Object routes. Imported Arch warps keep the preset geometry saved by PhotoCraft. [Development record](DEVLOG.md#december-4-2026--nested-smart-object-import-on-cooperative-workers)

The local candidate can compose the whole canvas sparsely after `mask.feather` applies to an eligible aligned pixel mask. The compositor uses the mask's projected Feather regions and the document's implicit samples. Native edits and authenticated document exports share this renderer. Existing resource and format limits still apply. [Development record](DEVLOG.md#december-4-2026--whole-canvas-pixel-mask-feather)

Build 588 expands layer-mask Feather to the documented 0–1,000 px range. `mask.feather` requires a layer UUID in `layerID` and a numeric pixel radius in `radius`. It changes a stored layer pixel mask through native history and returns the updated layer `maskFeather` in document state. `adjustmentBrush.edit` also accepts the range for `operation: mask`. The wide regional renderer uses streamed stages. Adobe-compatible resource and format limits stay in effect. [Validation](SOURCE_PUBLICATION_588.md).

Build 587 adds the staged RGB32 Feather filter in the shared regional renderer for pixel layers and masks with integer translations and 3–100 px whole-pixel radii. Capability discovery remains under `documentTransfers.pagedRasterInput.pagedComposition.pixelMaskFeather`. The working range remains 0–100 px. Firefly-compatible job contracts and their existing guardrails remain in effect. [Validation](SOURCE_PUBLICATION_587.md).

Build 586 computes layer pixel-mask Feather in bounded tiles in the shared regional renderer. The `documentTransfers.pagedRasterInput.pagedComposition.pixelMaskFeather` capability describes the existing 0–100 px range and the per-mask sample cache. This supports regional rendering for maximum-size RGB documents. Sparse full-canvas export and exact Photoshop kernels remain open. No new Firefly route is required for this rendering change. [Validation](SOURCE_PUBLICATION_586.md).

The existing upload route and desktop File > Open share bounded raster conversion patches and immutable private mapped tile storage. Logical geometry stays300,000 pixels per side; generic input bytes, native/PSD/PSB output/input budgets and specialized codec/job limits remain separate. API uploads still accept at most64MiB encoded data and64 layers; native archive decoding retains its128MiB decoded-sample admission on that upload route. Generic ImageIO sources above36MP no longer require a complete Float32 RGBA heap conversion raster. ImageIO can retain its own decoded source/cache, and TIFF strip codecs retain their separate512MiB working bound. The direct Float32 provider reader admits at most1GiB of provider data.

Every document state adds `rasterStorage`: `heapEstimateBytes` estimates owned samples and mapped-tile references; `referencedMappedSampleBytes` sums mapped tile sample references, including repeated shared surfaces; `durable` is false for temporary scratch. These are not RSS or physical disk measurements. macOS manages mapped-page residency. `documentTransfers.pagedRasterInput` and `stateSchemas.rasterStorage` expose the policy and result schema. Scratch mappings are read-only after publication, shared across snapshots, and promoted to COW heap tiles when edited. Portable native archives retain the existing sample representation and version.

No new Adobe route is invented. Existing resource jobs use the native decoder and keep their pinned job/input/output budgets. Large PSB/native files beyond the existing limits, hierarchical indexes, durable scratch recovery and complete large selection/mode/filter/layer rendering remain open. Runtime paging is qualified by the owned40MP native/API workflow and full regression suite. Full dense Photoshop capacity and physical60fps remain unqualified.

Step279 qualification: an authenticated owned40MP PNG upload returns observable mapped storage, shares native brush/Undo and rejects a stale revision; the full optimized suite passes. This does not expand Adobe endpoint coverage or prove large-job compatibility. Native archive uploads retain their decoded-data budget, and native reopening restores owned tile arrays until the streamed archive reader is implemented. See `PAGED_RASTER_REFERENCES.json`.


## Paged native persistence (step280, qualified file/input subset)

Desktop native File Open and native `/v1/documents/import` now select an explicitly paged chunked reader. Each unique raster blob retains SHA256/finite-sample validation and decodes once into immutable private scratch; shared tile references keep COW/history and original8/16/32-bit samples. The file path retains regular-file identity/metadata checks and cancellation before publication. State continues exposing owned heap estimates versus referenced mapped samples; `documentTransfers.pagedRasterInput.nativePagedInput` identifies supported chunked versions,128-byte per-reference estimate and remaining limits. API upload remains64MiB encoded/64 layers/128MiB estimated owned heap; metadata buffers, scratch disk capacity and OS-managed page residency are separate. Native chunked pixel samples no longer consume the full decoded-sample budget merely because they are mapped. Legacy inline native input, Core’s existing owned-read methods, history and automatic recovery admission retain their previous budget semantics.

Native Data containers and metadata remain512MiB; file-only Open/Save admits4TiB with64KiB physical I/O. Flat manifests/65536 unique blobs remain, and mode/selection/embedded non-raster data still use their own owned-memory admission. This does not claim full dense90GP, streamed large PSB or complete Adobe large-job support. No new Adobe endpoint is invented; existing resource jobs and contracts keep their separately pinned limits. Focused/full tests and owned native file/input acceptance pass; see `NATIVE_PAGING_REFERENCES.json`.

Step280 qualified file-boundary extension: paged desktop native Open/Save admits up to4TiB through64KiB physical I/O; Data containers and metadata remain512MiB, HTTP import remains64MiB, unique blob index remains65536, and recovery/owned read policies remain separate. `nativePagedInput.nativeFileMaximumBytes`, `nativeDataMaximumBytes`, and native transfer `desktopFileMaximumBytes` expose the distinction. File admission is not proof that a fully populated4TiB document or every large operation is qualified.

The step280 native source-verification path also admits the desktop file ceiling while retaining64KiB hashing, volume/inode/birth/size/time/hash provenance, cancellation and mutation checks. This affects ordinary File Open as well as later recovery-source verification; it does not raise the backup/metadata/Data or recovery-memory budgets. No new command/state schema is needed beyond the reported native file limit.

Step280 supersedes the generic512MiB desktop native-file ceiling and the native-chunked decoded-sample upload admission described in279. Data output/import metadata, legacy inline and automatic recovery policies remain bounded separately; no Adobe endpoint coverage increase is claimed. The earlier suspected thumbnail defect is ruled out by an opaque thumbnail test and screenshot pixel analysis.


### Hierarchical native archive63 (step282, qualified subset)

Native downloads accept `X-Photato-Archive-Version: 63`. Native uploads/File Open share the checked ordinal B-tree and1024-entry tile-page decoder; SHA256 protects manifest, index nodes and each referenced payload. Versions11–62 retain their existing encoding and compatibility. File saving retries atomically in63 if the legacy65536-blob table fills; explicit in-memory63 output retains512MiB Data/metadata limits. File admission remains4TiB, separately from heap/scratch, HTTP and job budgets. A one-bit-per-record use map rejects unused payloads; writer dedup is bounded to1024 hashes, reader index cache8 nodes and tile cache256 entries. Long-distance repeated tiles may be decoded again after cache eviction. Runtime Surface dictionaries/sorted keys and metadata remain resident; this does not establish full90GP/4TiB/PSB/operation/platform parity. No Adobe route is invented; existing Adobe resource jobs share supported decoding and keep their pinned contracts and budgets. New typed editing commands: none. All63 focused and2840 full optimized tests and native sparse maximum/real40MP input/painting/save/reopen pass; separate Preview282 is verified. The chooser limitation and full capacity gates remain open. See NATIVE_INDEX_REFERENCES.json.


### Native tool cursor feedback (step283)

`GET /v1/capabilities` includes `toolCursorFeedback`: version, complete current tool IDs, observed modifier names, workspace coverage and qualification limits. This is local pointer presentation metadata. Editing APIs continue to accept explicit selection modes, retouch kinds/options and existing native commands; modifiers and cursor images are not remote input operations or document state. No document revision, history, native format, command count, authentication or transfer budget changes. Adobe Photoshop v2 has no corresponding pointer-presentation operation in our pinned contract; no route is invented. See [the tool/modifier audit](TOOL_CURSOR_REFERENCES.json) for implemented action feedback and remaining Photoshop differences.

### Paged runtime metadata (step284, qualification in progress)

Document `rasterStorage` adds `referencedMappedIndexBytes`, separately from `referencedMappedSampleBytes` and the conservative `heapEstimateBytes`. These are references to mapped pages and retained runtime metadata; they do not measure physical disk usage or RSS. The current schema/discovery describes both fields, the 1,024-tile paging threshold, 16-byte runtime descriptors, 64 KiB maximum index writes and four bounded COW edit levels. Large mapped native input uses bounded descriptor construction; legacy metadata parsing and key sorting remain resident. Small direct mapped references retain 128-byte admission and the existing working-set accounting. Materialized working surfaces use at most16,384 direct tile values before transitioning to the persistent tree; large mapped bases and their edit paths use separate conservative metadata estimates.

Desktop native Open/Save, image import and both API interfaces share this storage. Native file saving prefers existing format63 for runtime-paged documents; explicit Data/download version requests retain their existing contract. Portable format63/sample bytes and typed command count are unchanged. Adobe Photoshop v2 has no runtime-memory-index endpoint; no route is invented, and its resource/job budgets remain separately pinned. Dense maximum-size/pyramid/all-operation/PSB/recovery and platform parity remain open. See [the runtime-index evidence](RUNTIME_TILE_INDEX_REFERENCES.json).


## Native63 repeated tile ordinals (step285)

`pagedRasterInput.nativePagedInput.tileOrdinalReuse` in capability discovery describes decode-local persistent sample reuse: each distinct raster blob ordinal is integrity-checked, decoded and appended to sample scratch once per paged native63 open. Distant references reuse immutable samples beyond the256-entry front cache. A private sparse8-byte descriptor slot per archive blob ordinal is mapped readonly and updated with checked writes; retained segment metadata is charged to the existing heap admission budget. The descriptor file is unlinked immediately and discarded after decoding; it is not portable document data or durable recovery. Disk/I/O, invalid ordinal, corrupt sample, heap/scratch admission and cancellation failures still abort the import before publication. Owned decoding retains the bounded front cache.

Desktop Open and Photato native document uploads use the same decoder and unchanged format63. No editing command, route, file version, history semantics or state schema changes. Existing Adobe resource jobs keep their published formats and budgets; Adobe defines no native63 ordinal-cache endpoint. This change does not add native-format support to an Adobe endpoint that previously rejected it. General maximum-document, recovery and platform qualification remain open.


## Paged PSD/PSB file workflows (step286, under qualification)

`documentTransfers.photoshopContainers` now distinguishes native file admission (4TiB PSB,2GiB PSD),512MiB Data/retained-metadata bounds, paged RGB storage and bounded merged-preview composition. These are implementation budgets, not claims about PSB's ultimate format size. The shared codec supports RGB8/16/32 raster layers, raster masks and flattened RGB caches through2048×64 patches, private immutable tile scratch and checked raw-plane staging. Layered input reuses at most64 raw rows; flat channel-major input temporarily stages its raw planes. Raw staging and final mapped samples each have their own2TiB bounds and need actual free disk space; mapped pages are not heap/RSS estimates. Other modes and unsupported Photoshop content retain their existing guards.

Native Open, recent-file reopening and coordinated Save/Save As/Save a Copy use file-backed codecs. Final prepared-file copying admits precisely the known staged byte count, fixing a previous512MiB copy bottleneck for native/Photoshop files. Photato binary PSD/PSB uploads use the same paged RGB assembly with the existing128MiB heap admission, a16MiB row/patch workspace reserve,64MiB upload cap and separately bounded sample scratch. `rasterStorage` exposes resulting mapped samples/index pages as before. Data/download and API-local-save output still obey their128MiB response/prepared-output limits; choose ZIP/prediction composite compression for large compressible output, or save natively to a user-chosen file. No transfer is authorized to pick an arbitrary local path.

No new typed command or Adobe route is introduced. Existing Adobe and Photato resource jobs retain their published formats and pixel/input/output budgets; supported PSD/PSB operations keep the shared parser/serializer, and native file-capacity expansion does not remove a job quota. Adobe Photoshop output remains PSD where its contract requires it. Full90GP/dense stress, complete content/mode/PSB fidelity, live Photoshop and supported-platform qualification remain open.


## Paged RGB geometry (step287, under qualification)

The existing `document.resize`, `document.canvasSize`, `document.rotate` and `document.resolution` operations retain their schemas and share the desktop commands/history. `geometry.largeRGB` describes300000-side/90GP logical geometry,2048×64 bounded resampling patches, streamed immutable output/index pages, exact integer grid permutations, source colour-encoding preservation, coloured canvas borders and paged saved-channel transforms. Sparse projected support is bounded; implicit values and shared solid border tiles avoid dense allocation for sparse/constant results. The1024-source-tile value is a fast-path strategy, not a document capacity limit. Sample scratch retains the2TiB admitted store budget; mapped pages/indexes and heap estimates do not measure RSS.

Large preview composition also accepts ungrouped raster/fill stacks with integer-translated raster extents and document-aligned, unfeathered raster masks (including enabled, inverted and density settings). Linear-stored masks use the same encoded coverage view as the existing renderer. General affine placement, groups, clipping, vector/feathered/offset masks and other content retain separate large-render limits. These composition restrictions can still prevent a large document from rendering even when its individual geometry operation is supported.

RGB32 geometry retains linear storage and raw nearest/grid bits, correcting the former encoded-view round trip; interpolation stays in the source working encoding. The public encoded sampler used by other compositors is unchanged. Existing8/16-bit and encoded-sRGB kernels remain subject to strict prior-native regression. Resolution-only edits never resample. Historical step287 nonrectangular coverage had a36MP bound; step288 replaces that selection-storage restriction with paging and checked dense extraction. Unsupported remaining-operation growth fails without changing document/history; Indexed/Bitmap/ink/native-mode limits remain independently advertised. Photoshop resampling/automatic/Preserve Details variants and full physical/platform/frame-rate qualification remain open. No Adobe geometry route is invented; corresponding unimplemented action descriptors remain open, while existing shared Smart Object/job paths retain their contracts and quotas.


## Paged selection geometry (step 288, basic paths software qualified)

The integrated source adds `selection.shape`, `selection.inverse` and `selection.feather`. These share prepared native desktop/history transactions and the existing revision/busy/cancellation rules. `selection.rectangle` and `selection.clear` retain their contracts. Basic selection paths first passed2,903 tests; the bounded presentation continuation passes all 2,912 optimized arm64 tests, 37 focused workflows and 14 translated Intel component tests. Native/remaining-context acceptance is pending; the normal preview and distribution release have not been updated.

`selection.shape` takes exactly one `shape` object: `{ "rectangle": { "x": 10, "y": 20, "width": 80, "height": 60 } }`, the same structure under `ellipse`, or `{ "polygon": [{ "x": 10, "y": 20 }, { "x": 90, "y": 20 }, { "x": 40, "y": 80 }] }`. Coordinates may be negative and coverage is clipped to the canvas. Width/height are1...300000; x/y are within ±1000000. Polygon requests allow3...4096 points. Optional `mode` is `replace` (default), `add`, `subtract` or `intersect`; `antiAlias` defaults true and `feather` defaults0 within the current native0...100 range. `selection.inverse` takes no parameters; `selection.feather` requires `radius` within0...100. Inverse/feather require an existing selection.

**Step404 row/column support:** `selection.shape` additionally accepts `{"row": 20}` or `{"column": 10}` under `shape`, selecting one full-width row or full-height column. Indices are zero-based integers inside the current canvas; out-of-bounds, fractional or mixed shape fields fail400 atomically. Mode, feather, revision/busy checks and Undo/Redo use the existing native prepared selection path. Native pointer drags clamp to the edge, capture mode/feather at pointer-down and commit once on release. No dedicated Adobe v2 marquee route exists in the pinned contract; no new route or unqualified execute-actions descriptor is advertised. Exact Photoshop feather/default/pointer behavior and full S01acceptance remain open.

`selectionGeometry` discovery describes logical limits, backing and presentation policy. Large coverage pages its samples/index and uses native64 persistence; small byte payloads remain compatible. Native Swift callers must use `try mask.bytes` or checked `denseBytes(maximumPixels:)` for array extraction, and `byte(at:)`/`coverage(x:y:)` for allocation-free sampling. The default extraction bound remains36MP. The backing currently uses16-byte RGBA Float tiles for quantized GRAY8 coverage, so logical byte count is not physical storage or RSS. Document heap estimates count actual backing; scratch/index metrics remain separate.

Large marching-ants presentation samples at a bounded viewport grid (maximum2048 cells per side); stored coverage is unchanged. Existing inference/refinement/filter/mode limits and general large-composition restrictions remain independent. Full Photoshop off-canvas selection retention, feather ranges/kernels, compact coverage encoding, frame rate and physical supported-platform equivalence remain open. Adobe's public UXP Selection documentation establishes concepts, while execute-actions is the existing generic contract: corresponding selection descriptors/UXP execution are unqualified, and no dedicated Adobe selection HTTP route has been invented. See [working evidence](PAGED_SELECTION_REFERENCES.json) and [native64 format](NATIVE_ARCHIVE_FORMAT_64.json).


### Bounded channel and pixel-mask presentations (step288 continuation, software qualified; native acceptance pending)

`channel-preview.png` now uses the shared native bounded projection for large RGB component views, saved alpha gray/overlays and Quick Mask. Ordinary `preview.png` still returns committed composite pixels independently of channel/view state. Overviews retain aspect ratio within2048 pixels per side; native viewport buffers contain at most4,194,304 pixels. Stored samples, export dimensions and document/history are unchanged by reading previews. Numeric channel coverage ignores source alpha. Alpha gray quantizes displayed gray before area reduction; overlays reduce composite/coverage separately and mix after display conversion. Exact Photoshop downsampling/filter fidelity is unqualified.

`GET /v1/documents/{id}/layers/{layerID}/mask-gray.png` returns the raw editable pixel mask as grayscale. `mask-overlay.png` at the same layer path returns only its red half-opacity RGBA overlay, for compositing over the ordinary document preview. Both honor mask transform/outside/inversion and ignore mask enablement, density, feather and layer opacity, like native mask viewing. Large mask buffers sample document-space output-cell centers; native-size pixels retain the legacy sampler. They do not expose vector or Smart Filter masks through this resource.

These resources require the usual bearer token and shared document; layer IDs are UUIDs. Success is200 `image/png`; malformed UUID400, unauthorized401, absent mask/share404, changed/revoked state409, model admission413, invalid/unsupported input422, concurrent preview429. Workers are cancellable and discard stale results. No typed editing command or archive format changes. Existing large non-RGB component/proof/onion/general composition restrictions remain. Capabilities expose resource paths and actual bounds. These are Photato resources; the pinned Adobe interface has no corresponding mask-preview route, and no Adobe route or descriptor support is invented.


### Paged layer-stack composition (step290, software qualified; remaining gates open)

Existing desktop and API rendering now evaluate supported large RGB8/16/32 stacks through the same native regional compositor in at most2048×64-pixel output patches. Full-canvas coordinate-independent raster/fill/group/pointwise-adjustment stacks merge ordered allocated tile keys and evaluate their implicit background using actual document-wide opacity facts. Spatial, dithered, translated and affine content keeps complete document-coordinate patch evaluation. Working samples and export dimensions are unchanged.

`documentTransfers.pagedRasterInput.pagedComposition` exposes the131072-pixel patch size, conservative512MiB derived-mask cache ceiling and remaining boundaries. These are working-set controls, not RSS, total scratch or frame-rate guarantees. Source sample aliases, temporary kernel/compositor buffers, mapped pages and document metadata are accounted separately. Styles/effect maps, large enabled vector masks, oversized feather/local raster planes, Smart Filter/Warp preparation and non-RGB modes retain independent limits.

No editing command/schema, menu/shortcut or archive version changes. The195 existing typed operations and preview/export/job routes continue sharing native transactions and renderers. Adobe-compatible jobs retain their pinned contract, input/output and descriptor limitations; no new Adobe endpoint is invented. Native/API overview equality, history/persistence and stale/busy rejection pass46 focused tests and the2919-test full optimized arm64 suite. The strict Intel run retains9 prior-arm64 byte mismatches;24 same-architecture paged/legacy comparisons are exact. Dense90GP/4TiB, exact Photoshop output, physical60fps and supported-platform acceptance remain open. See [composition evidence](PAGED_COMPOSITION_REFERENCES.json).


### Paged vector masks and path coverage (step291, software qualified; remaining gates open)

Existing `path.edit` vectorMask and selection operations share native CoreGraphics coverage on private unlinked file-backed GRAY8,16K coordinate blocks and bounded2048x64 output transfers. The maximum gray virtual extent is90GB plus one guard row (90000300000 bytes), distinct from physical file allocation, owned heap, CoreGraphics internal buffers and OS-managed mapped residency. Simple empty/full rectangles remain implicit. Unfeathered large vector masks retain density, enabled/inverse/empty/boolean geometry and multiply pixel-mask coverage as before. Sparse eligible layer stacks merge vector coverage tile keys and preserve document-wide RGB32 opacity rules. `pagedComposition.unfeatheredVectorMasks` and `vectorCoverageMaximumPatchPixels` expose support and131072-pixel raster patches. GRAY8 values are quantized but currently backed by RGBA Float sample tiles; this is not compact one-byte physical storage.

No typed operation/schema, menu/shortcut, tool or native archive version changes. Corresponding Adobe jobs keep their pinned descriptor/input/output constraints; no path endpoint is invented. Large feathered vectors retain an explicit kernel-preparation boundary; large effects/modes, dense90GP/4TiB/performance, exact Photoshop antialiasing/boolean/default semantics and supported-platform acceptance remain open. Native/API preview/history/persistence/stale/busy checks pass the62 focused and2923 full optimized arm64 tests. All32 prior-native gray vectors match;3 translated Intel module tests also pass. Earlier full Intel failures remain open. See [vector evidence](PAGED_VECTOR_REFERENCES.json).


### Large basic raster filters (step292, software qualified; remaining gates open)

The existing `filter.apply` command and native Filter dialogs now admit large direct RGB raster layers for Gaussian Blur, Box Blur, Motion Blur, Unsharp Mask, High Pass, Add Noise, Mosaic and Average. The public engine uses checked private unlinked Float64 premultiplied scratch, readonly completed planes, full-line legacy reduction order and bounded output patches. Global Noise sequencing, selection coverage, transparency protection, stored depth/encoding, Undo and persistence share the native transaction.

`filters.largeBasicRasterFilters` lists the eight kinds,300000-side/90GP logical geometry,32-byte scratch samples,64KiB physical transfer limit,131072-pixel output patches and4TiB per-plane file admission. This is separate from simultaneous scratch planes, final raster storage, physical disk capacity, native/OS-managed mapped residency and RSS. Exact integer constant proofs avoid raster allocation where demonstrated. Other families, Smart Filters and channel/mode preparation retain their independent common8MP limits; `maximumLayerPixels` still describes that common bound.

No command/schema, menu/shortcut, tool or archive version changes. Existing Adobe basic filter actionJSON reaches the same engine while keeping its independently pinned job/input/output contract limits; no endpoint is invented.48 preserved native results and30 wide band hashes qualify existing arithmetic, not Photoshop pixel equality. Dense90GP throughput/capacity, full Photoshop kernels/defaults, physical60fps and supported-platform equivalence remain open. Native/API dialog/preview/cancel/commit/history/persistence and invalid/stale/busy checks pass59 focused and2930 full optimized arm64 tests;5 translated module tests pass separately. See [filter evidence](PAGED_FILTER_REFERENCES.json).

### Large editable RGB Smart Filters (step293, software qualified; remaining gates open)

The existing `filter.apply`, `smartFilter.set`, filter-mask edits and Smart Object source operations share the paged native RGB workflow. `smartFilters.largeRGBStacks` names the eight supported large basic filter kinds and placed extent; `smartObjects.largeRGBSources` gives independent source limits. Affine placement, filter order, visibility, blend/opacity, selection-derived masks and ordinary mask sampling retain editable originals. Previews, commit/cancel, history and native persistence use the same engine as the desktop. No new tool, typed command, shortcut, archive version or Adobe route is added. The existing Adobe basic-filter actionJSON mapping calls that engine; resource/job, output-format and interchange limits remain independent.

This supersedes step292's large Smart Filter admission restriction for those eight RGB kinds. Other filter families, non-RGB, Warp and large feather kernels retain separate preparation limits. Encoded embedded sources remain at64MiB and owned decoded content at256MiB; PDF/RAW and other formats keep their decoder budgets. The300000-side/90GP logical extent does not establish dense storage, cumulative scratch, RSS, throughput, frame-rate, Photoshop kernel equality or supported-platform acceptance. Cross-depth/profile preparation remains a separate capacity gate. Native/API preview/edit/cancel/commit/history/persistence and invalid/stale/busy checks pass90 focused and2942 full optimized arm64 tests;6 translated module checks pass separately. Results are recorded in `PAGED_SMART_FILTER_REFERENCES.json` and `WORKING_CHECKPOINT_293.json`.

### Streamed editable Smart Filter caches (step295, software qualified; remaining gates open)

Supported RGB PSD/PSB Smart Filter source caches now use row compression and checked section-length backpatching through the existing serializer. File readers keep FEid/FXid section views, skip unused cache planes without copying them, and assemble filter masks into paged numeric storage. Derived cache tags larger than8MiB are decoded from their views instead of retained as opaque metadata; editable sources, descriptors and decoded masks remain in the model. Large embedded RGB source composition explicitly retains pages so a supported compressed input can stay within the existing decoded-heap admission.

The native Save/Open and Photato import, file.psd/file.psb download and local-save paths share these codecs. The existing Adobe basic actions and resource jobs also call the shared codec within their independent limits. No new route, typed operation, tool, shortcut or native archive version is introduced. Transfers remain64MiB, decoded API heap128MiB and embedded sources64MiB each; the local Adobe job canvas remains4MP. Supported descriptors, source/metadata/output limits, mask-option restrictions and full Photoshop/native/platform/dense-capacity/performance gates remain separate. Native/HTTP large import/export, decoded source/filter/mask/pixel/persistence and current Adobe action regressions pass 61 focused and2950 full optimized arm64 tests;5 translated Imaging/Core module checks pass separately. See `STREAMED_FILTER_CACHE_REFERENCES.json` for qualification and remaining limits.

Step295 connection lifecycle: the15-second transport deadline covers request receipt and response delivery separately. It no longer cancels accepted native decoding/encoding. Explicit server stop still cancels work; client timeouts and resource admission remain independent. Focused and full optimized qualification pass; see STREAMED_FILTER_CACHE_REFERENCES.json for exact counts and remaining gates.

### Large isolated resource jobs (step296, software qualified; full parity open)

Both existing Photato action-job and Adobe execute-actions/composite adapters now share the native paged RGB PSD/PSB reader. Supported resources can exceed4MP, with up to300000 pixels/side. The existing195 typed document commands and published job routes/envelopes are unchanged. Resource inputs/individual outputs remain64MiB, aggregate resources/outputs128MiB, document admission128MiB resident data and64 layers; mapped samples and raw staging have independent scratch budgets. These are local implementation budgets, not Adobe hosted limits.

Blank ImageParameters keep the pinned32000-side schema and native mode/profile limitations; RGB implicit storage is no longer rejected solely by area. Nonpaged PNG/TIFF/PhotoCraft inputs, Color Edit analysis and create-artboard flattening retain explicit4MP limits. Other modes, actions, source caches, output formats and profiles retain their own restrictions. Published Photoshop output remains PSD, with its30000-side limit; no PSB output media type is invented. Native Open/Save and Photato document file.psb already provide their separately maintained PSB paths.

PSD output uses the same serializer and exact defaults, with64MiB enforced during writing. Neither successful native tests nor sparse logical maxima establish Adobe's5GB service interoperability, dense90GP capacity, full Photoshop pixel/file/descriptor equality or complete platform/physical performance. See LARGE_RESOURCE_JOB_REFERENCES.json for current qualification.

Step296 export preparation: each streamed RGB PSD output now prepares immutable filter/PDF/warp sources once and reuses global opacity facts across bounded row patches; channel/sample arithmetic and default encoding remain unchanged. The128MiB document budget is model heap/index admission, not a process RSS cap. Actual mapped-page residency, codec buffers and scratch remain independent; physical capacity/performance remains unqualified. The first full run was intentionally stopped after a profile exposed repeated full-layer scans; Source02/full02 passes the full optimized suite; see current evidence for counts and remaining gates.

Step296 qualification: 2954 full optimized arm64 tests/0 failures in614.940s on2894 frozen Source02 inputs; final metadata-only Source03 additionally passes3 focused capability/HTTP checks. The frozen source/difference proof binds the unchanged editing engine and current package separately. No separate new Intel or physical/native acceptance is claimed; the signed candidate remains isolated.

### Modern adjustment layers (step297, software qualified; full parity open)

Existing `adjustment.create`, `adjustment.set` and `adjustment.apply` accept the four modern kinds. Example `adjustment.create` parameters: `{"adjustment":{"kind":"colorVibrance","values":{"temperature":20,"vibrance":35}}}`. All omitted controls use defaults; unsupported keys, booleans, nonfinite/out-of-range values and invalid seeds reject. The kind names and controls are:

| Kind | Values |
|---|---|
| `colorVibrance` | `temperature`, `tint`, `vibrance`, `saturation` |
| `light` | `exposure`, `contrast`, `highlights`, `shadows`, `whites`, `blacks` |
| `clarityDehaze` | `clarity`, `dehaze` |
| `grain` | `grainAmount`, `grainSize`, `grainRoughness` |

An optional integer `seed` in0...4294967295 keeps grain stable in document coordinates. Capabilities expose each range/default and the complete schema. Create derives a mask from the selection or an implicit white mask. Set requires a same-kind live layer and its `layerID`; apply requires an ordinary pixel layer. Existing revision/busy/lock/history and atomic error rules remain. Observable layer state includes `modernAdjustment`. Native downloads require `X-Photato-Archive-Version: 65` for these layers, and semantic recorded actions use Actions22. Older native files/actions remain readable. Modern live PSD/PSB descriptors are unsupported and reject explicitly; retain the native original or explicitly flatten/export a copy. The Properties legacy Brightness/Contrast conversion also uses the existing `adjustmentBrush.edit` operation: `{"operation":"replace","layerID":"<UUID>","kind":"brightnessContrast","settings":{"brightness":0,"contrast":1}}`. It retains the mask/layer properties and shares the native replacement/history path. This conversion selects the existing native work-alike; exact historical Photoshop Light versions remain unqualified.

RGB only; current Light accepts8/16-bit. The other native work-alikes additionally accept32-bit. Active Clarity/Dehaze or Light Highlights/Shadows use the existing8,388,608-pixel neighborhood engine; larger spatial processing remains open. Pointwise layers and coordinate-stable grain share paged regional composition, while direct pixel apply and dense processing retain their independent resource limits. Three documented menu additions extend the captured801 entries to804; precise placement is not yet independently verified. Numerical transfers are the native PhotoCraft Camera Raw work-alike, with Photoshop kernels/defaults/ICC and platform equality still open.

Adobe's pinned v2 contract separately defines Light, color Vibrance/Saturation and effects Clarity/Dehaze in `/v2/edit`. Existing handlers share the native Camera Raw engine. No modern live-layer actionJSON, Grain operation or numeric Temperature/Tint Color field is invented. Both interfaces retain their own schemas and lifecycle. [Evidence](MODERN_ADJUSTMENT_REFERENCES.json).


### Apply Image and Calculations (capacity update 396)

`image.applyImage` blends a retained source into the current editing target, or an explicit pixel/channel/mask target. `image.calculations` combines two single-channel sources (Source1 above Source2) into `newChannel` (default), `selection`, or `newDocument`. Both use the same native preparation/transaction as the desktop sheets. Discovery exposes the source/target schemas, availability and preview state under `channelArithmetic`.

Source objects accept `documentID` (a shared API document UUID), `revision`, `layerID` (omit for Merged), `channel`, `component`, `channelID`, and `invert`. External sources must be explicitly shared and supply their current revision; sharing, current models, revisions and busy state are checked again before mutation. Channels are `composite`, `gray`, `component` (index0–3 as applicable), `alpha`, `quickMask`, `selection`, `transparency`, `layerMask`, `vectorMask`, `duotone`, or `plate`. `alpha`/`plate` require `channelID`; `component` accepts `component`; unrelated channel-specific fields reject. Pixel/vector masks and transparency use the chosen layer. An optional `mask` is an independent source object.

Apply Image accepts `source`, optional `target`, `blending`, `opacity` (percent0–100), `scale` (1–2), `offset` (−255–255) and `preserveTransparency`. Target objects specify `kind` (`pixels`, `layerMask`, `alpha`, `quickMask`, `duotone`, `plate`), relevant layer/channel IDs and optional pixel `components`. Defaults are Multiply/100%, scale1, offset0, Preserve Transparency off. Selection and optional mask constrain Apply Image; Calculations combines its two sources and optional mask independently of the current selection.

Calculations accepts `source1`, `source2`, `mask`, `blending`, `opacity`, `scale`, `offset`, `result` and optional `name`. Channel/selection outputs commit one Undo. A new grayscale document requires document transfers, returns201 with the new shared document state, and leaves source documents/history unchanged. Default source planes are component0/component0. Invalid fields return400; unavailable/unshared sources404; busy/stale/revoked work409; disabled transfers403; shared capacity429. Existing shared document/resident/layer limits apply. Paged RGB/coverage operations, native component Apply Image and grayscale Calculations New Document support the logical300000-side/90GP limit. Native86 stores the larger native output; printing ink, legacy dense exports and shared scratch/resident budgets remain separate. Capability metadata reports maximumNativePixels/maximumDimension and largeNativeArithmetic. Build 396 passes 103 affected cases per architecture, including 13 new cases; full Photoshop/ICC/dense-capacity/platform/liveUI/60fps gates remain open. See [large native arithmetic](LARGE_CHANNEL_ARITHMETIC.md).

Example Apply Image parameters: `{"source":{"channel":"component","component":1,"invert":true},"blending":"multiply","opacity":50}`. Example Calculations parameters: `{"source1":{"channel":"alpha","channelID":"<uuid>"},"source2":{"channel":"component","component":0},"result":"newChannel","name":"Combined"}`.

These are Photato commands. Adobe’s published UXP references establish option semantics, but the corresponding Firefly actionJSON descriptors have not been qualified; no Adobe endpoint or descriptor is invented. Semantic Actions recording, Photoshop numerical/ICC/output equivalence, native visual acceptance and supported-platform qualification remain open. See [the reference record](CHANNEL_ARITHMETIC_REFERENCES.json).


## Linked artwork — step299, in progress

The optional local API now has seven typed linked Smart Object operations. They use the native `LinkedSmartObjectIO` engine and the same prepared history transactions as the desktop. This implementation is not yet a qualified checkpoint; the exact masked PSD/PSB preview comparison remains failing. Package and source-file editing extensions are described below with their individual validation status; complete nested source watching, native acceptance and platform qualification remain open.

Start the API and choose **Authorize Linked Artwork…** in its native window. Select each source file you want API clients to access (up to eight each session). This is separate from opening a document or granting the desktop persistent access. **Clear** or stopping the API revokes the API's asset tokens. Imported native/PSD metadata, remote URLs and arbitrary local paths never grant file access.

Authenticated `GET /v1/linked-artwork` returns `assets`, each with an opaque session `assetID`, `fileName`, `available`, `canWrite`, and, when available, `fingerprint` (lowercase SHA256) and `byteLength`. It does not return filesystem paths, persistent authorization IDs or bookmarks. Reads reject symbolic-link substitution, nonregular files, changing source files and originals outside the current64MiB source budget.

Use the existing `POST /v1/documents/{documentID}/commands` envelope with the shared document's current `revision` and one of:

| Command | Parameters | Behavior |
| --- | --- | --- |
| `smartObject.linked.place` | `assetID`, `fingerprint`, optional boolean `fit` (true) | Place the approved file as linked artwork. |
| `smartObject.linked.relink` | `layerID`, `assetID`, `fingerprint` | Replace the linked source of shared instances while preserving placement and masks. |
| `smartObject.linked.update` | optional `layerID` | Read currently approved linked files and update one source/all its instances, or all linked sources when omitted, in one transaction. |
| `smartObject.linked.embed` | `layerID` | Embed retained original bytes; a missing runtime cache requires session approval for its source. |
| `smartObject.linked.convert` | `layerID`, `assetID`, `fingerprint` | Link an embedded source to an approved existing file with identical original bytes. |

The desktop's **Convert to Linked…** also saves original source bytes through a native Save panel, including user-approved replacement. This command links an already approved identical file. The linked-source route below updates an existing linked original when separately enabled; choosing and creating a new Convert to Linked destination through the API remains unfinished. No route accepts arbitrary client-supplied paths.

Malformed/unknown parameters return400, absent targets404, unapproved assets403, and changed fingerprints, stale document revisions, busy interactions or revoked in-flight authorizations409. A failed transaction preserves document history. Layer masks/component context are retained during linked metadata/source transactions. Runtime hydration of fingerprint-matched cached original bytes does not add history or alter the document's logical revision.

State includes `linkedArtwork` with `hasLinks`, selected/all update availability and per-layer `layerID`, `sourceID`, source status and original-cache availability. Smart Object state distinguishes `embedded`, `linked`, `originalAvailable` and declared `sourceByteLength`; no persistent grant or path is exposed. `GET .../smart-objects/{layerID}/source` returns422 rather than an empty successful download when the original cache is unavailable.

Native66 files retain previews and declarative references but omit the original linked-file bytes. Reopening never reads a document-supplied path by itself. The desktop monitor uses private grants, reports modified/missing sources, hydrates unchanged originals without history, and prepares open-document source changes through one undoable transaction. First reopening highlights changed content rather than automatically replacing it; polling remembers observed file versions so Undo is not immediately reversed by the same update.

Adobe-compatible resource jobs retain Adobe's separately published `smart_object_layer` / `smartObject.isLinked` / `smartObjectFile.source.url` contract in the existing `/v2/create-composite` workflow. Those URL jobs do not receive the Photato private file-authorization API. Direct semantic tests currently pass, but full HTTP/job/Photoshop fidelity acceptance remains open.


### Portable linked paths

PSD and PSB preserve both the last-known absolute locator and the relative path. In the native linked layer panel, **Locate Package Sources…** can authorize files within the folder containing the document, including nested artwork and an eligible filename beside the document. Available files can be authorized while missing sources await relinking.

The linked operation looks for an approved relative file first, then uses an individually approved original path or its local bookmark, then an approved file beside the document. Desktop update, API update, original-source writes and Package use this policy. API source access still requires session approval of the resolved file. If only an older version of the source is approved for the API, the request returns 403.

`GET /v1/capabilities` describes this policy under `linkedArtwork.portableResolution`. Shared document state reports `linkedArtwork.hasRelativePackageLinks`. The Firefly v2 resource adapters continue to use their existing published HTTP locators. [Development record](PORTABLE_LINKED_PATHS_656.md)

### Bulk embedding and package extension — step299, in progress

The Source13 extension adds two typed commands (204 total). All six package and three bulk tests plus87 affected regressions pass; the144-case targeted union retains one case with two strict masked PSD/PSB preview failures. No full-suite/native/platform or complete Package claim is made. These commands share the native desktop preparation and publication paths. Existing exact PSD/PSB preview failures remain open; this is not a completed Package/parity claim.

- `smartObject.linked.embedAll`, with an empty parameters object, embeds every linked source in one history transaction. Retained matching original caches need no extra file read. Missing originals require the existing per-file API session approval. Each existing instance retains its source settings; the native identity rule requires equal PDF/RAW settings within one shared sourceID, while different PDF page/crop selections use distinct sourceIDs. Per-instance stack modes remain retained. Any missing or locked source fails the entire prepared transaction.
- `smartObject.linked.package`, with `name` and `format` (`photato`, `psd` or `psb`), publishes a new named folder inside the native-selected API Save As folder. The document must have been saved once; local saving must be enabled and every original source must have current API-session approval. The open document, its file association and history remain unchanged. The response contains relative `folder`/`document` names, `sourceCount` and `originalDocumentUnchanged=true`.

The package contains the streamed document, a `Links` folder with original file bytes and a `package.json` inventory with source IDs, relative filenames and fingerprints. Filename collisions are resolved without overwriting another source; shared source files are copied once. The native package writer uses bounded64KiB writes instead of assembling the entire document/package in memory. Native logical300000-square canvas support remains separate from PSD/PSB format/representation limits.

Packaged references are relative and have no transferable private authorization IDs. Merely opening a document never authorizes its linked paths. In the native Properties panel, **Locate Package Sources…** explicitly approves that packaged document's actual folder. Private bindings recognize its document identity or filename and must also match the exact approved physical source path beside that document. Approved moved-package bookmarks can follow source moves; copied packages need their own approval. Desktop folder approval does not automatically approve an API session.

This first publication path creates a new named folder and returns409 for an existing destination. The initial Source13 subset required a new folder; Source17 adds explicit in-place updates as described below. Source changes during preparation, cancelled operations or revoked output/source/sharing permission fail before publication. Current/resolved originals are required; stale or unresolved previews must be updated/relinked first. Nested dependencies, audio/video sidecar collection, direct API original-file writes, broader source/editor and live/platform/exact Photoshop behavior remain unfinished. Native format retains the current editable model; no separate media-sidecar equivalence is claimed.

Adobe does not define a local-open-document package command in the pinned contract. Existing Adobe create-composite linked/embedded edits continue to use its published fields and the same native engine; no new Adobe route is fabricated.


### Existing package update and linked file-type extension — step299, Source14 in progress

The `smartObject.linked.package` operation now accepts optional boolean `replace` (default false). Its focused build is running; this extension is not yet qualified. With false, an existing target remains a409 conflict. With true, an existing package directory is updated in place. The native Package panel has the matching **Update Existing Folder** option. No permission is enabled automatically: local saving, output-folder selection, saved/shared document state and per-source API approval are still required.

The merge preserves unrelated file/directory identities, bytes and attributes. It reuses existing byte-identical source files; changed/colliding originals receive new names. It updates the packaged document and a recognized inventory, preserving an unknown `package.json` by selecting another inventory filename. Response metadata adds `manifest` and `updatedExisting`. Existing result fields and the total204 command names remain unchanged.

Sources and inventory are published before the document commit point. Pre-commit failures roll back prior publication steps where their outputs are unchanged. Intervening user edits are retained; if they prevent complete rollback, recovery staging is retained and the operation reports failure. The implementation does not clone, wholesale-replace or delete the existing folder or unrelated entries. Nested dependencies, media sidecars, original-source write APIs, exact Photoshop/live/platform behavior and supported-format breadth remain open gates.

Photoshop linked file-type declarations now use original byte signatures and cached MIME metadata rather than a TIFF default. GIF and PSB declarations are retained across decode/re-encode, unknown data is untyped, and Photato-only linked originals are rejected for Photoshop output with a native-format/conversion explanation. Native packages continue preserving their original Photato bytes. This correction does not establish complete Photoshop interoperability for every source format.


Source15 continuation (qualification running): unknown external cached originals may retain opaque MIME/type metadata and previews without authorizing their paths. This does not allow unknown embedded originals or arbitrary import formats. Merge destination names follow actual filesystem identity, including case-sensitive distinctions; package aliases use no-follow descriptor identity. Recovery failures report409 with `recoveryFolder` (a staging-folder basename within the selected output parent), and native errors identify that retained data. Failed packaging clears its busy/progress state. These additions remain unqualified until the focused build/tests finish.

### Source17 qualification of existing-folder updates

The previously unqualified Source14–16 extension now passes all eight merge and four external-file-type cases, including the authenticated HTTP `replace` path, preservation/reuse/collision checks, no-follow/case identity, rollback and retained recovery data. `replace` defaults to false; explicit true authorizes an in-place update of the chosen destination. Optional result fields `manifest` and `updatedExisting` describe the output. Recovery errors remain409 with a `recoveryFolder` basename when intervening edits require retained staging. The command count stays204; no Adobe local-package route is added.

Opaque external type codes are kept as four raw liFE bytes, including unknown non-UTF8 values. The internal native hint is excluded from PSD layer tags; decoding never reads an external path. Unknown embedded source formats remain rejected. Native Photato-linked originals can be packaged natively but are explicitly unsupported in Photoshop containers. This is not full format or Photoshop interoperability qualification.

All nine cursor regressions and832 tool/modifier combinations also pass on the current source. Existing `/v1/capabilities.toolCursorFeedback` describes local presentation; no editing or Adobe interface changes arise from this audit. Complete alternate Photoshop actions and physical pointer/platform acceptance remain separate gates. See the current linked and cursor reference manifests for exact source/log hashes; the retained masked PSD/PSB preview case still has two strict failures.

### Rich linked placement — step299 Source20, targeted subset qualified

`smartObject.linked.place` keeps its existing `assetID`, current `fingerprint` and optional `fit` parameters, and adds optional `placement`. The file must already be approved in the native API window for this session; no client-supplied path is accepted. Native and API placement now use the same PDF/frame/ordinary source dispatcher. Source20 repairs and expands the initial Source18 implementation. All seven new workflow cases pass; the broader183-case targeted union has182 passes and the retained masked PSD/PSB case/two strict failures. This is not a full-suite or full Photoshop qualification.

Example parameters for a linked PDF page:

```json
{
  "assetID": "<session-approved asset UUID>",
  "fingerprint": "<current lowercase SHA256>",
  "fit": false,
  "placement": {
    "pdf": {"page": 2, "crop": "trim", "resolution": 144, "antialias": false},
    "transform": {"a": 1, "b": 0, "c": 0, "d": 1, "tx": 2, "ty": 3}
  }
}
```

`placement.pdf` accepts page/crop/resolution/antialias or an embedded image index. `image` excludes explicit page/crop. Missing PDF options preserve page1/bounding/72ppi/antialias defaults. PDF options reject non-PDF originals. `placement.rawDevelopment` accepts the existing RAW settings schema and requires a camera RAW file; it cannot be combined with PDF options. Original whole-PDF/sensor/file bytes are retained, along with nondestructive source selection/settings.

For frame placement, use `placement.frameID` and optional `frameFit` (`fill`, `fit`, `original`). Explicit top-level `fit` or an initial transform is rejected with a frame target; transform frame contents through the existing frame controls. A new-layer transform applies after the usual centering/fit. Successful placement returns shared document state and one native Undo entry. Busy/stale, changed-file, revoked-source or sharing requests cannot commit; cancellation of the host operation also preserves the original document/history.

The command count remains204. Adobe's published v2 Smart Object source/isLinked interface is separate: the new `placement` object is a Photato parameter, not an Adobe field or endpoint. Existing Adobe resource jobs continue through their native engine. Direct original-source writes, nested dependencies/media, complete PDF/RAW/PSD interoperability, exact Photoshop defaults/output and live/platform qualification remain open.

Source20 also preserves saved RAW development/decoder settings when automatic native or API refresh replaces the original sensor bytes. Both paths retain shared instances, exact output for unchanged Bayer samples and one undoable transaction. Changed document snapshots reject with409 before preparation can commit, including changes not reflected by the API revision clock. The record retains Source18's incorrect schema-test path and safe-but-wrong422 conflict response, repaired at Source19. External XMP, complete source editing/writes, published-v2 linked-to-embedded semantics and exact/platform/native live gates remain open.


### Approved linked-original editing — step299 Source23, targeted subset qualified

This Photato extension edits an existing approved original; it does not create a destination or convert its format. Source21 failed in its test harness before any tests ran. Source22 repairs that harness; Source23 also corrects the strict-writer fixture to supply physical paths. All 11 original-editing App cases, two strict-writer cases and 107 affected regressions pass. The deduplicated 199-case union retains one failed masked PSD/PSB case/two exact assertions; this is not full-suite or Photoshop parity. The native permission capture is blank and live Mac access is locked, so visual acceptance remains unqualified. Existing cached-source extraction and PDF working-copy upload routes retain their semantics. There are still 204 typed commands; these are separate binary routes. Adobe's published resource/job contracts remain separate, with no invented original-file-write endpoint.

Start the API, explicitly share the parent document, and choose **Authorize Linked Artwork…** for each original. Reading an approved file does not grant writes. Enable **Allow source updates to “filename”** in the native API window for each file you want to edit; switches default off and cannot be enabled through HTTP. Clearing approvals or stopping the API resets them. An unrelated document, bookmark, path or resource URL cannot authorize a write.

| Request | Required headers/body | Result |
| --- | --- | --- |
| `GET /v1/documents/{id}/smart-objects/{layerID}/linked-source` | Existing bearer authentication and individually approved linked source. | Current original bytes as `application/octet-stream`, with a strong quoted lowercase SHA256 `ETag`. This reads the file rather than the parent's retained cache and does not add history. |
| `POST` to the same route | `Content-Type: application/octet-stream`, current `X-Photato-Revision`, `If-Match` containing the downloaded strong ETag, and 1 byte through 64 MiB of validated same-format original data. Native per-file write switch must be on. | HTTP 200 with `fileWritten`, `documentUpdated`, `sourceFingerprint`, `state`, and the saved fingerprint in `ETag`. Identical file/document bytes are a no-op. |
| `POST .../linked-source/cancel` | JSON object containing only the current UUID `operationID`. | HTTP 200 with `operationID` and `cancellationRequested:true`. Cancellation before publication preserves the original and parent; publication already completed is reported explicitly. |

`GET /v1/linked-artwork` exposes each session asset's `canWrite` state. Capability discovery exposes `linkedArtwork.originalEditing` and `smartObjects.linkedSourceEditing`. `linkedSourceWriteOperations` maps shared document IDs to the current `operationID`, `layerID` and stage (`preparing`, `saving` or `refreshing`). Cancellation must identify the same shared document, layer and operation; an expired operation returns 409.

The shared native preparer validates every source ID using the same approved original in the parent before file publication. It retains PDF page/image/crop/resolution settings, RAW development/decoder settings, transforms and masks through the existing source replacement engine. The replacement preserves the original source MIME type and PSD versus PSB container version. Existing decoder, source and shared-document budgets apply; the 64 MiB transport allowance is not a promise that every source format or dense document can be processed at that size.

The writer stages and atomically publishes a regular file at the approved physical path without following substituted symbolic links. The original signature, authorization and parent state are rechecked; simultaneous saves using the same approval receive 429 until the earlier worker really finishes, including cancellation/revocation cleanup. A read-back establishes the saved fingerprint/date before updating all affected instances in one parent Undo transaction. Parent Undo/Redo changes the document and its cached artwork, not the external file. The source monitor acknowledges the saved file version so that the same automatic refresh does not immediately reverse Undo.

| Failure | HTTP status and effect |
| --- | --- |
| No native write permission or file approval | 403; no write. Missing/revoked shared parent or layer returns 404. |
| Missing `If-Match` | 428. A malformed, weak, wildcard, multiple or unquoted ETag returns 400. |
| File fingerprint/signature changed before publication | 412; preserve the intervening file. |
| Stale/missing parent revision, changed parent/permissions, busy state or cancellation before publication | 409; preserve the original and parent. Unsupported editing context/decoder/content can return 422. |
| Wrong content type or changed source format | 415; no write. Empty or oversized body returns 413. |
| Same approved original already being saved | 429; retry after the operation finishes. |
| Cancellation, permission change, parent/file change or finalization failure after the original was published | 409 with `fileWritten:true`, `documentUpdated:false`, `sourceFingerprint` and an error. The saved original remains; no filesystem rollback is claimed. Refresh/reconcile before retrying. |

A failed preparation never publishes its staged file. If a client loses the connection after publication, use a fresh download/ETag and parent state to establish what completed. The API preserves existing same-origin/bearer rules and does not add cross-origin access or a PUT alias. Full associated-editor/relink lifecycle, new-file output, nested dependencies/media/XMP, independent Photoshop exactness, all-format capacity and native/platform qualification remain open.


## Rich original PhotoCraft import — step300 Source03, functional workflows tested

The existing `POST /v1/documents/import` accepts supported original PhotoCraft v1 ZIP projects as `application/vnd.photocraft.project`, or `application/octet-stream` with `X-Photato-Open-Format: pcraft`. Document transfers and normal bearer authentication remain required. Native Open also accepts directory projects; HTTP uploads are ZIP data. Imports create editable documents without a writable association to the original; native Save As and API native downloads retain the migrated model. The original project is not overwritten.

The expanded importer retains solid, gradient and pattern fill layers, fill opacity and document-owned RGB/grayscale patterns. Gradients use native Classic, zero-smoothness controls to preserve the source's piecewise-linear ramp: color stops/midpoints, alpha or opacity stops, five geometry styles, angle/scale/offset/reverse/alignment/dither. Source pattern scale fractions become native percentages; source identity/name fallback resolves an embedded document pattern, and its visible sample bits/hidden RGB are retained. `documentOpening.pcraft` describes the actual supported and rejected scope. Existing layer style/opacity/history commands apply; dedicated direct gradient/pattern-control operations remain a pre-existing API gap.

No arbitrary preview substitution or unsupported-field dropping occurs. Dual nonopaque color-alpha plus independent opacity curves, unresolved/duplicate patterns, nondefault samples outside a pattern's frame, linked pattern-mask anchoring, unsupported color models/parameter ranges and other rich content/metadata reject the whole import. Existing source/body/decoded/shared-document budgets apply before publication; the current native pattern limit is16MP and30000 per side, independently of document capacity. These are open parity limits, not Photoshop-wide capacity claims.

Existing Photato `/v1/action-jobs` source decoding shares this migration. Adobe v2 continues rejecting `.pcraft` input because that format is not part of the implemented published contract; no Adobe route is invented. Typed command count stays204. All three native/API workflow cases pass on Source03, including exact native/API document/pixel/history/download checks. The168-case focus has166 passes and two exact source endpoint cases/18 assertions;21 additional Source02 baseline checks pass on identical production. The remaining full source migration, native/live/platform, output/ICC/precision and Photoshop requirements stay open.


The resource test keeps the same original F32 fill project for every output request. Float TIFF succeeds and matches native output bytes. Editable PSD currently rejects a translucent solid-color fill because that source alpha is not represented by the PSD color descriptor writer; the error is asserted rather than the source alpha being dropped. Unconverted RGB32 PNG jobs also reject explicitly to preserve precision. These format limitations remain open; the tested TIFF is raster output, while native Photato archives retain editable layers and patterns. The source-only endpoint oracle differs by two Float32 last-stop words and one Linear RGBA8 channel byte in the fixture. Those strict comparisons remain failing; they do not establish which behavior matches Photoshop.

## Exposure controls — step302, functional workflows tested; fidelity open

`adjustment.create`, `adjustment.set` and `adjustment.apply` accept `{"kind":"exposure","exposure":0.5,"offset":0.01,"gammaCorrection":1.2}`. Ranges are EV -20…20, linear Offset -0.5…0.5 and Gamma Correction 0.01…9.99. Defaults are 0/0/1; typed Set replaces the settings of the same kind. Desktop preview/apply and editable controls share the native transfer, selection mask and history. State exposes all three values; schemas reject unknown keys, boolean numbers and invalid ranges. No typed command or route is added.

Full-control layers require `X-Photato-Archive-Version: 67` for native download; new semantic recipes require Actions23. Existing feature documents keep their previous minimum version. Legacy gain-only Exposure content remains readable with its original operation. Adjustment Brush accepts the full controls; existing legacy EV-only brush edits retain gain-only behavior. New/retyped API brushes without the new fields retain gain-only behavior; include Offset or Gamma Correction to select full controls. Existing full-control layers retain their model during partial edits. Source03 HTTP checks pass for both forms.

RGB8 and RGB16 use the measured RGB working grid and the document’s supported scalar profile exponent. The same Swift transfer runs for editable layers, destructive edits, and Photato and Adobe-compatible jobs. Normal Exposure combines raster mask coverage with layer opacity on the working grid and preserves the underlying alpha. Destructive Exposure uses the selection byte ratio before rounding the adjusted sample. RGB32 Exposure uses stored linear samples and retains signed shadows and extended highlights. Native archives preserve the earlier bounded transfer on imported PhotoCraft layers. PSD and PSB preserve the standard Exposure controls. Exact output across all profiles, non-RGB modes, masks and blend combinations is still open. See [Exposure references](EXPOSURE_REFERENCES.json) and [Adobe API compatibility](ADOBE_API_COMPATIBILITY.json).

Eligible flat RGB8 and RGB16 previews reuse the same document-profile transfer and opacity calculation, including the default white mask. Spatial masks continue through the shared compositor. The behavior also applies to eligible preview requests after an API edit. [Verification](EXPOSURE_REFERENCES.json)

### Published Adobe Exposure layers

`POST /v2/create-composite` dispatches `edits.layers` with `adjustments: {"type":"exposure","exposure":{"exposureValue":0.5,"offset":0.01,"gammaCorrection":1.2}}` through the native transfer. V2 uses `exposureValue`; the V1 `exposure` parameter rejects. Explicit add/edit operations, unique names/PSD ids, all five documented placements, partial control updates, visibility/clipping/protection and supported dropShadow are represented. Added controls default to 0/0/1; edits retain omitted values. Unknown/unrepresented fields reject.

Jobs remain isolated and asynchronous with existing resource/format/mode limits. Editable RGB PSD/PSB expA output retains settings; no new Adobe route, proprietary kernel or unqualified actionJSON descriptor is invented. Full service/Photoshop/ICC/default/native/platform and other adjustment-type coverage remain open. See `exposureAdjustments` capabilities and EXPOSURE_REFERENCES.json.

Source03 validation: all native/API, source migration, editable PSD/PSB and old/new action/brush workflow cases pass. The strict independent Exposure RGB8 merged control matches all 27,648 bytes; RGB16/RGB32 comparisons fail and remain explicit gates. Wider Source02 PSD/native evidence uses identical production; no full-inventory, physical/platform or full Photoshop qualification is claimed.


## Editable source vector shapes (step305)

Native Open and the existing `POST /v1/documents/import` `.pcraft` path retain source shape paths, optional live primitives, open/compound/inverted contours, paints, independent stroke opacity, width-relative dashes, original cache samples and opaque vector metadata. A pristine cache stays authoritative until an actual shape-definition change. Accepting unchanged Properties or submitting an unchanged `shape.edit` configuration preserves samples and does not add history. Other layer blending/placement continues through the existing engine; complete transform, mode, capacity and Photoshop qualification remains open.

`shape.edit` adds `operation:"path"`, required `layerID` and complete `path` in document coordinates. It uses the desktop path-to-shape configuration transaction, preserves placement/masks, converts edited live geometry to an exact regular path, invalidates obsolete cached appearance, and supports ordinary undo/redo. `path.configure` accepts `layerID` to select a shape path; it is mutually exclusive with `pathID`. State reports `paths.target:"shape"` and the selected layer UUID. Existing Pen, Direct Selection and Path Selection tools share this target. Shape edits are admitted while that shape path is selected; channel/mask/protection/busy/stale/revocation guards remain in force.

Definition/component schemas add optional `pathOverride`, `pathReferenceTransform`, `inverted`, `inversionBounds`, `paintFrame`, and stroke `opacity`, `pathContours`, `widthRelativeDashes`. The exact path reference retains original Double coordinates while live controls remain editable. Stroke opacity defaults to one; original native dash units stay pixels. Custom geometry accepts bounded open/empty paths. See capability schemas for bounds and required fields. Each layer's `shapeSource` is null or metadata containing cache presence/pristine status, frame and retained vector-record byte count; it does not embed image buffers in state.

These extended fields/source appearance require native68 (`X-Photato-Archive-Version: 68`) and Actions24. Traditional shapes remain native33/Actions5; Exposure keeps native67/Actions23. Native/API editing, save/download and recorded-action encode/decode/replay use the shared Swift model. Existing Photato resource jobs encode tested PNG/TIFF outputs identically to native output. Unsupported editable PSD output fails explicitly; no new Adobe route or proprietary actionJSON descriptor is claimed. The pinned Adobe v2 public contract has no dedicated source-shape operation.

The local candidate reconstructs missing previews for eligible unfilled solid contour strokes using the shared PhotoCraft importer. The generated pixels use the existing shape cache state and native archive format. Native Open, authenticated document upload and Photato resource jobs use the same source data. An actual shape edit invalidates the cache through the existing transaction. [Development record](DEVLOG.md#december-4-2026--reconstruct-missing-photocraft-stroke-previews)

Source04's current 166-case selection passes 162 cases. All 13 new functional cases pass. Exact original caches match 811,008 sample words, and uncached integer rectangles match 73,728. The strict uncached curve case retains 107/167/357 differing sample words by depth; earlier Exposure and two gradient strict cases remain failing. Existing shape rasterization limits (8,388,608 pixels, 32768 per dimension), API sharing/transport limits, complete source/PSD/mode/ICC behavior, full inventory and native/platform acceptance remain open. See `PCRAFT_SHAPE_REFERENCES.json` for exact evidence and provenance.


## Rich source text migration (step308, tested subset)

The native text model now represents imported PhotoCraft Unicode character/paragraph runs, source font identity/traits, manual/optical/off kerning, caps and synthetic faces, paragraph last-line alignment and automatic leading, finite negative indents, fractional text frames, orientation, antialias modes, warp and original cached appearance/type records. Import remains a supported subset: nondefault document named-style libraries and unrepresented metadata reject the whole source project. The original source file is never a save target. Native69 preserves extended type/cache data; Actions25 preserves semantic type edits. Earlier nil/default text models retain their earlier required archive versions.

Use the existing `text.create` and `text.set` commands and complete type descriptions. The `style.characterFormatting` object accepts `weight` (100–900), `italic`, `fauxBold`, `fauxItalic`, `kerning` (`metrics`, `optical`, `off`), `manualKerning` (thousandths of an em), `caps` (`normal`, `smallCaps`, `allCaps`), `ligatures` and `discretionaryLigatures`. Optional source identity/weight/italic/style-sheet/linear-color metadata round-trips with the description; `fontOptions` still carries OpenType features, variation axes and language. Source identity is retained when an imported font is missing; a native editing fallback is used only where its requested options can be represented. It does not download or impersonate an Adobe font. An ordinary uninstalled font remains an explicit error.

`paragraph.formatting` carries `lastLine` (`left`, `center`, `right`, `justified`) and `autoLeading` (0.1–10). The original paragraph fields remain in points at document resolution; first/start/end indents may be negative. `sourceFrame` is nullable and contains `kind` (`point` or `box`), `x`, `y`, `width` and `height` in fractional local pixels. Point frames use baseline coordinates; box frames retain their own local bounds while `width`/`height` at the text root remain integer raster/container extents. `antialiasMode` retains `none`, `sharp`, `crisp`, `strong`, `smooth`, `windows` or `windowsLCD`, alongside the legacy boolean. Native source rendering currently distinguishes none from antialiased output; distinct Adobe raster policies and exact pixels remain unqualified.

`layers[].text` exposes the complete editable description. Nullable `layers[].textSource` reports `cachePresent`, `cacheIsPristine`, cache coordinates/extents, `typeRecordBytes`, `originalTextTransform` and `missingFonts`. The original cache/type-record bytes are read-only through this state, not accepted as arbitrary text parameters. `capabilities.text.layerSourceSchema`, `extendedTypeVersion:69` and `extendedTypeActionVersion:25` describe the same native state/format requirements. Accepting unchanged text preserves the original cache and adds no undo item. A real edit leaves the cache using its retained logical transform and one native history transaction; Undo restores the original cached appearance.

The existing native transfer header negotiates `X-Photato-Archive-Version: 69` for extended documents; requesting68 fails explicitly when extended type is present. Photato resource jobs consume the same supported `.pcraft` subset and generate tested PNG8 or TIFF32 output through the same encoder. `.pcraft` remains outside Adobe's published input format contract. Extended editable PSD/PSB type output currently rejects rather than discard data; native save/reopen preserves it.

The existing Adobe `text_layer` adapter is expanded against the pinned v2 `CharacterStyle`, `ParagraphStyle` and `Text` schemas: `syntheticBold`, `syntheticItalic`, `capsOption:all_caps`, `antiAliasing:sharp/crisp/strong`, and `alignment:justify/justify_center/justify_right` map to the native fields above. Legacy normal/small-caps, none/smooth and justify-left behavior retains its existing format admission. Adobe Origin/Bounds coordinates remain integers as published; the Photato fractional extension does not alter that contract. `all_small_caps`, opaque `fontColor`, external fonts, unimplemented transforms/placement and full composer/raster equivalence remain open. No new Adobe route is invented. Source06 passes all16 new functional cases, with139/144 selected cases passing and five strict comparison cases remaining open. [Evidence](PCRAFT_TEXT_REFERENCES.json).

Native live caps/optical/caret/affine behavior, named style libraries, complete PSD/source metadata, mode/ICC fidelity, 16MP type-rendering capacity, full inventory, physical60fps and Intel/macOS14+ acceptance remain open. Original cached samples and native workflow tests do not prove uncached source or Photoshop output equality. Strict uncached text currently differs at every tested depth; those assertions remain enabled.


## Command-worker regression repair — step311

The existing native command engine now routes primitive edits through eight smaller out-of-line handlers. This fixes cooperative-worker stack exhaustion in Photato Smart Object copy and the Adobe text/composite job; transaction validation/history and all90 moved command bodies retain their behavior. No route, parameter/result schema, executable capability, Adobe descriptor or version contract is added by this repair.

All24 final Source02 checks pass, including both formerly crashing API paths and native63 download/import/history, complete reader discovery1…70, baseline downloads64…70 and unknown71 rejection. Source02 changes only the stale version test; all868 production Swift files and the app binary match Source01's complete3,105-case failing inventory. Six pre-existing strict cases/28 assertions remain open. Native70 came from the in-progress309 representation; this repair does not enable source Smart import, qualify every extended API context or claim complete Photoshop compatibility. See COMMAND_DISPATCH_REFERENCES.json and WORKING_CHECKPOINT_311.json.

## Auxiliary spot channels — checkpoint 328

Source03 passes all102 affected cases, including native/API equality, invalid/busy/stale requests and version76 saving. These scoped tests do not establish complete Photoshop prepress parity.

The existing `channel.edit` route adds two action variants. Both use native channel commands, document revisions and history. Spot creation without `value` uses the active selection, or empty paper when there is no selection. Optional `value` is uniform initial ink density, not painting gray.

```json
{"command":"channel.edit","parameters":{"action":"createSpot","name":"Varnish","spot":{"color":[0.2,0.6,1.0],"solidity":0.5}}}
```

Configure an auxiliary UUID atomically with optional name, overlay options and spot metadata. Omitted `spot` retains the current kind; null converts to alpha. Conversion preserves editing gray. Ordinary fill/stroke values remain editing gray: black0 adds spot ink, white1 removes it. Changing color/Solidity leaves the numeric separation unchanged.

```json
{"command":"channel.edit","parameters":{"action":"configure","target":"<channel UUID>","name":"Proof ink","spot":{"color":[1.0,0.0,0.5],"solidity":0.25}}}
```

State exposes each channel's `kind` (`alpha`/`spot`) and `spot` object or null. Existing `channel.view` selects an individual gray/overlay presentation, and preview resources share the desktop path. Spot-bearing native downloads require `X-Photato-Archive-Version: 76`; requests for75 or older reject422. Invalid/unknown metadata rejects400; busy/stale requests reject409. Existing transfer/document budgets apply. Simultaneous saved alpha/spot visibility is available in build397. Semantic channel Actions, Merge Spot, ink libraries, PSD/PSB separation and full Photoshop-output qualification remain open. There is no dedicated published Adobe v2 spot endpoint implemented here; existing unsupported action descriptors remain unsupported.

## Ordinary-mode PSD/PSB auxiliary planes — checkpoint 329

Existing document import, PSD/PSB downloads and desktop saveAs operations use the shared codec for saved alpha/spot channels and Quick Mask. No extra channel endpoint or Adobe descriptor is invented. Discover the exact supported subset in `auxiliaryPhotoshop` and `alphaChannels.photoshopInterchange`: ordinary RGB/Grayscale8/16/32, CMYK/Lab8/16, both containers and all four channel codecs. Existing native-mode preparation, transfer/file/heap/scratch budgets remain distinct.

Channel state adds `psd` metadata with `identifier`, `retainedDisplay`, `retainedFloat32SpotGray` and `quickMaskInitiallyEmpty`. These identify inert retained data; the original bytes remain in native files and are used only by the shared serializer. Imported unchanged Float32 spots retain original gray words, including signed zero and finite extended-range samples. A genuine depth conversion quantizes coverage and discards the old gray-domain plane while retaining names/IDs/display metadata. Same-depth conversion retains it.

Such retained metadata requires native archive77. A `file.photato` request with `X-Photato-Archive-Version: 76` or older rejects422 when the document needs77;77 remains accepted for older feature subsets. PSD/PSB source samples and resource records do not require a custom native header. Source channels stay separate from process-image transparency; a writer never truncates extra channels to fit56. At the boundary it omits merged transparency only for a verified opaque composite, otherwise rejects. Unsupported private color-book records and TIFF additional-plane mapping still reject rather than substituting or dropping channels. Flat raster copies retain their separate process-composite contract. Exact unchanged imported gray words do not imply arbitrary native-to-PSD float inversion, complete printing, full Photoshop output or current full-suite parity.


Checkpoint329 Source06 qualification: all177 affected cases and14 new cases pass, including native77 negotiation, ordinary PSD/PSB alpha/spot/Quick Mask transfers, metadata state, history and stale/busy/invalid requests. Independent format checks verify81 programs/1,226,640 raw auxiliary words in each overlapping import/output scope. Native77/Actions30/206 commands remain distinct; no Adobe channel endpoint or semantic Action descriptor is invented. These checks do not establish full Photoshop/API/prepress or physical-capacity parity.


## Document guides — checkpoint 330

`guides.edit` supports add, replace, update, delete, clear (canvas), clearAll (canvas and artboards), and row/column/margin layout. Records contain UUID, axis, position in document pixels and RGBA color. Schema validation, invalid/busy/stale handling and the native engine/history are shared with the desktop. `guides.view` sets visible, locked, snap and enabled without changing image pixels. State exposes items, selected IDs and current view/edit availability. Discovery describes100,000-guide/±1,000,000-pixel admission, integer Move snapping precision,8-view-point proximity and Command suppression on macOS.

Typed guides require native archive78; requests for older readers reject422. Source .pcraft guide floats and ordinary/restricted/Multichannel PSD/PSB resource1032 are supported within their existing mode/budget contracts. Older native opaque guides promote at shared admission before edits; empty grid headers retain earlier native negotiation. Edited PSD coordinates quantize to1/32 pixel; unchanged resources retain bytes/order/grid header. PSD/PSB rejects custom guide colors until modern colored-guide records are implemented. Adobe-compatible file/job paths share the serializer, with no invented guide route or descriptor. Guide Actions remain explicitly unsupported.

Source07 passes all297 affected cases and18 new cases, including desktop/API/history/lock/view/stale/busy/native78 and source/PSD/PSB transfer checks. Both interfaces retain their independently documented limits. There are208 typed Photato commands and Actions30. Full Photoshop/UI/platform/capacity/performance and current-full-inventory qualification remain open.


### Checkpoint332: window presentation and layered-TIFF recovery

The API still exposes208 typed commands. App-owned windows and panels now present without opening/closing transitions so suspended WindowServer animations cannot exhaust the worker queue needed by document I/O and recovery. `capabilities.recovery.windowPresentation` describes the policy. Editing, history, formats, state schemas and request/busy/stale behavior keep their existing contracts. No Adobe window/recovery endpoint is invented.

The shared TIFF decoder now distinguishes externally supplied TIFF composite pixels from PSD/PSB merged-plane channel counts. This restores valid layered TIFF Open/recovery/Save across desktop and supported API transfers without discarding auxiliary planes or weakening malformed PSD checks. Consumers of native archives75–78 continue to be supported; unknown-version requests still fail. The affected selection passes346 cases at332 Source03; this is not full Photoshop/API/platform qualification. See `WINDOW_PRESENTATION.md` and `TIFF_LAYER_REFERENCES.json`.

Source04 extends that affected selection to370 passing cases and qualifies a fresh13-case viewport process. App startup installs its custom controller before other UI creates a default AppKit controller. Panorama cancellation/revocation tests use an internal worker-preparation barrier; the production preparation function, endpoint schemas, operation IDs and late-cancel409 behavior are unchanged. No new external capability or Adobe route is introduced by this testability seam.

Checkpoint332 qualification finishes with all 370 affected cases passing. The complete Source04 inventory covers3,242 unique cases (12 failed cases retained); Source05 repairs one obsolete version-admission assertion with11 passing affected cases. These results do not qualify all API operations, supported platforms or Photoshop parity. No route, schema, permission, typed command, native78 or Actions30 version is added by the archive build-number update. Window-presentation recovery capability metadata remains descriptive; the count is208 typed commands.

## File Info — checkpoint334

The typed file.info command reads when parameters are empty and patches supplied title, author, authorTitle, description, keywords, copyright, copyrightStatus and copyrightUrl fields otherwise. All fields are optional; keywords is a string array and status is unknown/copyrighted/publicDomain. Revisions, sharing permission, busy/stale rejection, document limits and ordinary transport budgets apply. Reads and no-op values do not edit history. Successful edits use the same native File Info transaction and undo/redo path. State.fileInfo exposes availability, workspaceOpen, fields or a parse error; capabilities.fileInfo documents preservation, bounds and unimplemented scope. Count209. No new Adobe route or metadata actionJSON implementation is added. Native78/Actions30 remain unchanged. See FILE_INFO.md and FILE_INFO_REFERENCES.json for the actual qualification status.

File Info qualification completes on334 Source04:161 affected/14 new cases pass; six independent PSD/PSB outputs retain48 values and named-resource bytes. Repeated edits match full native documents/archive bytes after fixing binary-plist nondeterminism. Typed commands209; native78/Actions30 unchanged. No full-current/platform/Photoshop or Adobe metadata-descriptor parity is claimed.


## Composite selection colour settings (step368)

Loading `{"kind":"composite"}` through `channel.edit` now uses the captured document RGB profile and working Gray profile, matching native Load Selection and Command-Option-2. It no longer uses fixed RGB luminance weights. `selectionChannels.workingGrayProfile` reports the effective Gray profile name. Null working Gray resolves to Dot Gain20% at8/16-bit and the existing linear profile at32-bit; custom ICC preferences remain supported.

The standard sRGB/Dot Gain20% RGB8 Relative Colorimetric/BPC pair uses a verified numerical transform covering every RGB8 input colour. Other profile pairs/settings use the general ICC path and retain separate Photoshop fidelity qualification. A preference change while selection preparation is running rejects the HTTP edit with409 and leaves the document/history unchanged; native preparation uses the same captured settings and commit guard. Read [the implementation and reference scope](SELECTION_LUMINOSITY.md) before interpreting this as all-profile equivalence. Command identities, archive85 and Actions44 are unchanged. Adobe channel actionJSON remains unsupported; no new Adobe endpoint is claimed.


## Quick Mask overlay visibility (step369)

`channel.view` accepts optional `visible: true|false` only with `target: "quickMask"`. Quick Mask must already exist; the command selects that target when necessary, then changes its overlay visibility. Hiding the overlay keeps Quick Mask editing active and leaves its pixels, selection and document Undo history unchanged. Native eye controls call the same visibility setter. `quickMaskVisible` reports the session flag, false without an active mask. The flag belongs to the current document and temporary mask identity; creating a new mask starts visible. It is presentation state, not native file data.

`channel-preview.png` follows that visibility; `preview.png` and ordinary exports remain the image composite. Existing document revision/busy/share guards apply. A wrong target or non-boolean flag returns400; a missing Quick Mask returns422. No new Photato command or Adobe route is added; Adobe channel actionJSON remains unsupported. Simultaneous display of several auxiliary channels and component/mask combinations remains in C01.


The owned Photoshop369 reference additionally rejects a brush stroke when the Quick Mask eye is hidden. Native gesture entry and routed brush commands therefore reject without allocating a stroke or changing mask/history. `channel.edit` with `action: "stroke", target: "quickMask"` returns422 while that mask is hidden; show the mask with `channel.view` before painting. Brush settings and existing modifier cursors remain available. Fill/filter/other hidden-target contexts still need their independent reference qualification; this brush observation is not extrapolated to them.

## Quick Mask hidden commands and pixel Invert (step371)

Quick Mask visibility now gates brush strokes, Fill and Invert separately from filters. Hidden channel.edit fill/invert, pixels.fill and pixels.stroke return422 without committing pixels or history; malformed parameters remain400. Gaussian Blur and the supported channel-filter path remain permitted while hidden. Both direct and prepared native/API commits check current visibility. Pixel-paint state adds canCommitFill/canCommitStroke booleans; available still includes the Fill dialog, which Photoshop permits opening before rejecting a hidden-target commit.

Image → Adjustments → Invert now uses factory CommandI for supported auxiliary or RGB raster targets and retained mode-component paths. It changes pixels, not layer count. For RGB composite API use adjustment.apply with `layerID` and `adjustment: {"kind": "invert"}`; channel clients keep channel.edit action invert. The new literal accepts no extra settings and is excluded from adjustment.create/set. Mask/ink/remaining RGB8 individual-component Image Invert contexts remain unavailable here and are retained in C01/general gaps; this is not complete Image Adjustments parity. No command count, native85 or Actions44 version change. The Adobe v2 interface has no new channel route: existing actionJSON/job contracts are unchanged, and no unqualified descriptor is added.

The step371 Source02 follow-up also covers paint.stroke and the separate paint.tool representation. PreparedEdit exposes the real immutable painting request; hidden Quick Mask painting rejects before worker allocation and again before commit. Existing filters remain permitted. RGB Invert uses the observed Undo title Invert; its192-byte RGB8 Photoshop reference is separately recorded. Source01’s new HTTP filter test accidentally supplied native archive JSON and was rejected correctly. The repaired test sends the strict public kind/radius fields; no decoder validation is relaxed. Adjustment creation now checks the current8000-layer API admission boundary before preparing; the old64-layer test is updated to LayerLimits.maximumLayers without reducing capacity.

Qualification371 Source02: all eight new cases pass per architecture. ARM583/584 and translatedIntel582/584 affected pass; strict original-source comparisons remain. Native/HTTP and independent512-byte Photoshop export checks are recorded in QUICK_MASK_HIDDEN_COMMANDS_371.json. No complete Adobe/Photoshop or full current-suite claim.

## Checkpoint372 — retained Quick Mask and independent target

All six new channel-transition cases and all 293 affected optimized cases pass on Apple Silicon and translated Intel, with0 failed assertions,0 unexpected errors and0 crashes. The exact same ordered case IDs run on both architectures. All7089 frozen inputs and1010 production Swift files remain unchanged. A temporary Quick Mask can remain visible while RGB/components or a saved alpha is selected. Command2 and the numbered component/alpha/temporary-mask rows share the native target router. `channel.view` target RGB, `channel.target` and `mode.channel.select` select image targets without removing Quick Mask; `channel.view` target quickMask without visible selects it. Supplying visible changes only its eye, retaining the current target. `alphaChannelTarget` reports the actual auxiliary target. No command/route/archive/Actions version is added;239 commands/native85/Actions44 remain. No corresponding Adobe channel route or actionJSON support is invented. S05 remains in progress against its full scope; C01 remains next after completion and testing. Full independent channel visibility, remaining channel/filter contexts, general profile/HDR/preview fidelity, the full current suite, physical supported-platform coverage, dense maximum capacity and sustained 60 fps stay open. The prior371 broader strict original-source failures remain open and were not rerun by this focused selection. Installed preview283, private source backup370 (source369) and store archive332 are unchanged. [Evidence](QUICK_MASK_TARGET_TRANSITIONS_372.json).

## Auxiliary paint colors — checkpoint373

`brush.configure` keeps its existing typed Pixel `color`/`backgroundColor` object fields. A complete patch is validated before updating the current native foreground/background. It edits the selected image or auxiliary color context, without changing document pixels/history. `brush.colors` reports context (`image`/`auxiliary`), active and retained image/auxiliary pairs; the brush capabilities expose `paintColorStateSchema`. Quick Mask/alpha entry selects the auxiliary pair, initially black/white; RGB restores image colors. Switching targets or X/D retains the other pair. Native background and included-color preset changes now agree with Brush.backgroundColor. An absent legacy preset background retains the current native background. No new Photato command or Adobe endpoint is added;239 commands/native85/Actions44 remain. Complete app-global palette sharing, mask/component/custom-gray fidelity and full S05 acceptance remain open. [Evidence](AUXILIARY_PAINT_COLORS_373.json).

## Large standalone selection files — checkpoint374

Existing `POST /v1/documents/import`, PSD/PSB downloads, `document.saveAs` and native85 reopening share the paged auxiliary decoder. `photoshopInterchange.standaloneSelections` reports depths8/16, maximumPSDside30000, maximumPSBside300000, the shared Surface maximumPixels, storage and printingPlateMaximumPixels8388608. Geometry admission is subject to the existing transfer, heap and scratch budgets; it is not a dense physical-capacity guarantee. The New Document selection capability names paged storage and retains all-depth native85 support.

Channel names, identifiers, display records and raw numeric mask words are retained. Invalid/truncated inputs and budget failures reject before publishing a document; real HTTP tests retain those atomicity checks. The existing published Adobe create-composite executor preserves the supported auxiliary selection on input/output without a new actionJSON channel operation. No new route, command or archive version:239 commands/native85/Actions44. Printing-plate capacity, active Quick Mask and32-bit mode7 interchange remain unavailable or unqualified; owned Photoshop rejected the ZIP PSB probes. [Evidence](LARGE_SELECTION_FILES_374.json).

## PSB tagged blocks — checkpoint375

Existing `encodingOptions.photoshopTaggedBlocks` metadata describes PSD8BIM/four-byte lengths and wide PSB8B64/eight-byte lengths. Ordinary PSB blocks retain8BIM/four-byte framing. This applies to supported layer-depth, saved paths, mask display, linked embedded data, filter caches and retained Multichannel metadata. Native Save/Copy, Photato downloads/jobs and published Adobe output share the same serializer. PSD output from the published composite contract retains four-byte framing; no PSB-only Adobe field or route is invented. No new command/parameter/archive version:239 commands/native85/Actions44. Correct framing does not establish general descriptor, compression, capacity or Photoshop byte equivalence. [Evidence](PSB_TAGGED_BLOCKS_375.json).

## Shared paint colours — checkpoint376

`brush.configure`, included-colour presets and native controls update the image or auxiliary pair shared by documents in one application controller. Existing `brush.colors` and its schema retain their keys. `brush.sharedPaintColors` capabilities describe ownership, persistence, revision, history and coordinate limits. Size/settings remain local. Q/alpha transitions select the auxiliary pair; RGB selects the image pair. X/D affect only the selected pair. Removing a document detaches a snapshot; new documents inherit the live controller palette. Normal startup restores a bounded version1 application preference; isolated UI sessions and test controllers use independent memory. Native document archives do not contain tool colours.

A shared pair change advances brush-dependent revisions for every attached document. Refresh other shares before another command; their old revisions reject409 without mutation. Prepared API edits retain their existing revision checks and can reject after shared colours change. Native held strokes keep their captured Brush. Invalid/busy configuration does not publish a partial pair. Existing Pixel coordinates are preserved; complete cross-profile/CMM/custom-gray/mask/component equivalence remains unqualified. No new command, parameter or Adobe palette route:239 commands/native85/Actions44. [Evidence](SHARED_PAINT_PALETTES_376.json).


### Active Quick Mask in Multichannel files — checkpoint379

Existing imports, PSD/PSB downloads, document.saveAs and published create-composite input/output use the shared codec for8/16-bit auxiliary-only/printing Multichannel documents with an active Quick Mask. The temporary plane remains distinct from saved channels, retaining names, display settings, numeric samples, identifiers and initially-empty metadata. Existing capability `photoshopInterchange.standaloneSelections.quickMask` is true. Native85,239 commands and Actions44 are unchanged; no dedicated Adobe channel operation is invented. Stale/busy/malformed transfers retain atomic rejection. All nine new cases and all494 affected optimized cases pass on Apple Silicon and translated Intel, with0 failed assertions,0 unexpected errors and0 crashes. Both architectures execute the same ordered case IDs. All7125 frozen inputs and1011 production Swift files are unchanged. S05 remains in progress against its full scope; C01 follows after completion and testing. Cross-profile/custom-gray/layer-mask/component palette semantics, Photoshop restart defaults, full interoperability, current full suite, exact all-input output/settings/shortcuts, supported physical Macs, dense maximum capacity and sustained 60 fps remain unqualified. Prior371 broader strict comparison failures remain open. Native Float32 standalone selection storage remains supported;32-bit mode7 output remains unavailable after the observed Photoshop save failure. Printing plates retain their separate dense capacity limit. Prior ZIP PSB rejection is not cleared by native/independent decoder passes. [Evidence](MULTICHANNEL_QUICK_MASK_379.json).


### Mask paint-colour contexts — checkpoint 380

`channel.view` accepts `target: layerMask` or `smartFilterMask` with the owner `layerID`. Missing/invalid IDs reject 400, unknown owners 404, unavailable masks 422, busy/stale requests 409; `overlay` and `visible` do not apply to these mask-edit targets. Existing RGB/auxiliary/Quick Mask requests remain supported; layerID applies only to the two new target choices. Selection changes no pixels/history. `maskEditingTarget` reports kind/owner or null.

`brush.colors` keeps image and auxiliary pairs and adds mask plus context=mask. Layer and Smart Filter masks share that third application palette. D uses white/black there; image and auxiliary defaults remain black/white. X and brush.configure affect the selected pair. Version2 preferences retain three pairs and read legacy version1 image/auxiliary values without overwriting their original record. Tool colours are not document data. API brush/channel preparation retains valid current masks. Existing explicit paint targets still use the captured current Brush; select the intended target before configuring its colours.

All 545 affected optimized tests pass on Apple Silicon and translated Intel, including eight new mask-palette workflow cases. There are no failed assertions, unexpected errors or crashes. Both architectures run the same ordered cases. The run uses 7,126 unchanged frozen inputs and 1,011 production Swift files. No new command, archive or published Adobe route: 239 commands/native85/Actions44. General grayscale/profile/CMM/physical UI/output scope remains open. [Evidence](MASK_PAINT_PALETTES_380.json).

The [mask-target result and conditional channel.view parameter schema](contracts/photato-mask-target.schema.json) describes null or the mask kind/owner object, and requires layerID for the two mask targets. It preserves existing RGB, Quick Mask eye and auxiliary target variants. The schema identifier does not claim a hosted endpoint.


### Image-target lifecycle — checkpoint 381

Returning from a Smart Filter mask through existing `channel.view` RGB selection clears the mask mode as well as its owner. `maskEditingTarget` becomes null and `brush.colors.context` returns to image; native/API image command availability follows the actual target. `layer.merge` then completes through the shared native prepared transaction and creates one Undo step. Busy selection rejects without discarding a valid mask. Supported prepared mask edits still restore their validated target and viewing state. Existing schemas, 239 commands, native85 and Actions44 remain; no new Adobe route or action is invented.

All 698 affected optimized tests pass on Apple Silicon and translated Intel, including six new mask-target lifecycle cases. There are no failed assertions, unexpected errors or crashes. Both architectures run the same ordered cases. All 7,127 frozen inputs and 1,011 production Swift files remain unchanged. Independent literal red8x8 checks verify1,024RGBAbytes across native/API and both architectures, with actual HTTP status/state checks. Current live UI and broader parity remain open. [Evidence](MASK_TARGET_LIFECYCLE_381.json).


### Current regression inventory — checkpoint 382

All 3,845 discovered tests execute on each architecture in 21 fresh bounded groups. Apple Silicon: 3779 pass, 66 fail, 0 skip, 37 unexpected errors and 0 crashes. Translated Intel: 3771 pass, 74 fail, 0 skip, 37 unexpected errors and 0 crashes. This is a complete execution with failures, not a passing full suite. Application build 381,239commands/native85/Actions44, route/parameter/result schemas and published Adobe coverage are unchanged. Current native-version inventory, decoding, lifecycle and other contract failures remain listed in the complete record; no failed assertion is waived. [Evidence](CURRENT_TEST_INVENTORY_382.json).


### Lifecycle regression checks — checkpoint383

All 740 affected optimized tests pass on Apple Silicon and translated Intel, including the new all-depth indexed Background recovery case. There are no failed assertions, unexpected errors or crashes. Both architectures run the same ordered cases. In this focused run, 43 previously failing full-baseline cases pass per architecture. The full current inventory has not been rerun. Current software build381,239commands/native85/Actions44 and all schemas/routes are unchanged. Tests preserve native Background restrictions, exact saved/recovered model and backup bytes, native/API permission/stale/busy checks and Undo/Redo. Native85 and Actions44 inventories now match the current documented protocol. Indexed positive round-trips extend through85;86 rejects. Existing minimum-version and corruption/resource guards remain. This is corrected regression setup and contract qualification, not new Adobe compatibility. [Evidence](LIFECYCLE_REGRESSION_REPAIRS_383.json).


### Animated layer-style transactions — checkpoint384

`layer.style` replacement and null-clear, and `layer.style.patch`, now capture the current Style key or selected Frame Animation composition before validating the candidate. Replacing a key at the current time preserves its ID and interpolation; other frames retain their styles. The desktop panel uses the same path, with private preview, Cancel and one committed Undo. Existing JSON style/key state and schemas remain; additive `layerStyles.temporalEditing` capability text describes this behavior. Busy, stale and invalid requests reject without document/history changes.

All 476 affected optimized tests pass on Apple Silicon and translated Intel, including 6 new temporal-style regression cases. Both architectures run the same ordered cases with no failed assertions, unexpected errors or crashes. Independent checks cover 36 PNGs and 3,456 RGBA8 channel values. The full current test inventory has not been rerun. No command, parameter, route, archive or Actions version changes. There is no dedicated Adobe v2 Timeline endpoint; generic animation descriptors and temporal transport remain unqualified. [Evidence](TEMPORAL_STYLE_TRANSACTIONS_384.json).


### Fit Image — checkpoint385

`document.fitImage` is a whole-document edit with required integer `width` and `height` pixel bounds (1–300,000) and optional boolean `dontEnlarge` (false) and `method` (`nearest`, `bilinear`, `bicubic`). It preserves proportions, rounds the dependent dimension half up with a minimum of one pixel, retains PPI and delegates actual resizing to Image Size. Omitted method uses nearest for Indexed/Bitmap and bicubic otherwise. Existing mode/storage budgets remain; frame animation/video resizing is unsupported. These are explicit Photato working settings; Photoshop Fit Image defaults, half-pixel rounding and Automatic kernels are unqualified.

Example command parameters: `{"width":1920,"height":1080,"dontEnlarge":true,"method":"bicubic"}`. Send the existing current revision with the command through `/v1/documents/{id}/commands`. A changed document creates one Undo; an unchanged fit creates none. Both may record the original bounding-box constraint for later mixed-aspect Actions/Batch. Resolution, IDs, saved channels and masks follow native Image Size; the current component/auxiliary/mask editing target is retained. Native Actions files containing Fit Image require version45; existing versions1–44 remain readable. Native document format85 is unchanged. Image Processor now uses this same constraint per format.

`fitImage` document state and `stateSchemas.fitImage` expose availability, `dialogOpen`, valid `pendingOptions` (or null) and `sourceChanged`. Geometry capability metadata describes defaults and limitations. Invalid fields/types/ranges/methods reject before mutation; busy/stale requests retain existing409 behavior. Sharing revocation, token, source revision and generation are checked before prepared commit. No-op fits retain document/history exactly while permitting semantic Action recording.

All 220 affected optimized tests pass on Apple Silicon and translated Intel, including 10 new Fit Image cases. Both architectures execute the same cases with no failed assertions, unexpected errors or crashes. Independent checks cover 30 PNGs and 2,032 exact RGBA8 channel values. The current full inventory has not been rerun. No dedicated Adobe v2 Fit Image endpoint or unqualified actionJSON descriptor is invented. Full Adobe conformance and Photoshop/default/live/platform gates remain open. [Evidence](FIT_IMAGE_AUTOMATION_385.json).


### Find and Replace Text — checkpoint386

`text.find` takes required string `find` (1–100,000 UTF-16 units), optional `layerID`, booleans `caseSensitive` and `wholeWord` (false), `start` (0) and match-page `offset` (0) / `limit` (100;1–10,000). Omitted layerID searches eligible type layers in top-to-bottom document order; explicit ID selects one. Nonzero start requires an explicit layer and a scalar boundary in that text. Only visible, image-unlocked type layers are eligible; ancestor eyes/locks apply, while opacity alone does not hide text. The result's `textSearchResult` has `matches` (layerID/layerName/location/length), full `total`, `offset`, and `hasMore`. Positions/lengths use UTF-16. Queries retain document/history; source generation, sharing/token and request revision are checked after worker completion.

`text.replace` takes required `find` and `replacement`, the same layer/case/word/start options, and `replaceAll` (true). Empty replacements delete; bounded multiline and long content are accepted. False replaces only the next match. It returns ordinary document state plus `textReplacement` counts (`occurrences`, changed `layers`). Paging applies only to queries, never truncates Change All. Replacements are literal, retain untouched rich runs, inherit the first replaced character's formatting and remove obsolete glyph overrides. Existing native shaping preserves logical text anchors/masks and updates imported caches. Each command is one Undo; no matches/same text retains document/history while allowing reusable Action recording. Native Actions containing this policy require46; existing1–45 remain readable and Fit Image still requires45. Native document format85 is unchanged.

Example replacement parameters: `{"find":"Old name","replacement":"New name","wholeWord":true,"replaceAll":true}`. Send the current revision through the existing `/v1/documents/{id}/commands` route. Strict types/unknown fields, busy/stale requests and sharing revocation reject without a partial edit. `textFind` state and `stateSchemas.textFind` report native availability, workspace/busy/replacing, sourceChanged, pendingOptions and currentMatch. Capability metadata includes query/replacement result schemas, defaults and explicit qualification limits.

All 16 new Find/Replace cases pass on Apple Silicon and translated Intel. Of 211 affected cases per architecture, 210 pass and one retained imported-text comparison fails with three assertions; there are no unexpected errors or crashes. A previous385run of the195existing cases reproduces that one failure with identical word counts. Independent checks cover 10 owned text/state outputs with 31 exact literal checks. The affected run fails; the current full suite has not been rerun. Exact Photoshop Unicode/case/word matching, ordering, factory/remembered settings, on-canvas selection, typography/pixels, live UI and supported physical platforms remain unqualified. Existing native/API budgets remain. No Adobe v2 Find/Replace endpoint or unqualified action descriptor is invented; the public schema link currently returns404 and full current conformance remains open; existing published text-layer edits retain their native shaping path. [Evidence](TEXT_FIND_REPLACE_386.json).


### Numeric ink storage — checkpoint387

Ink-channel capability metadata now exposes shared raw4096sample blocks, four copy-on-write levels and implicit uniform fills under `storage`. The document/ink parameter and result contracts, native85/Actions46 and242commands remain unchanged. `maximumPixels` remains8,388,608; the internal300000square numeric-plane foundation does not make larger printing documents executable through the API. Native desktop and API paths share InkPlane, including legacy exact bytes and Undo. See [numeric storage](COMPONENT_PLANE_STORAGE.md). No Adobe route or unqualified descriptor is invented.


### Native component backing — checkpoint388

Document-mode capability metadata now exposes raw4096sample blocks, four copy-on-write levels, implicit fills and the unchanged8,388,608pixel application limit under `storage`. Existing native conversion, channel read/write/edit, history and file routes share NativeModeRaster. Native85/Actions46/242commands and parameter/result contracts are unchanged. TIFF emits exact raw words; ink preparation requests just the needed plane. See [native component blocks](NATIVE_COMPONENT_BLOCKS.md). This is not a new large-document API or Adobe endpoint; full component/codec capacity remains open.


### Independent channel eyes (build 397)

[Channel visibility](CHANNEL_VISIBILITY.md) describes the shared native/API behavior. Existing channel.view accepts visible:true|false with target RGB, a saved alpha/spot UUID, or quickMask. This changes the eye without selecting an editing target. Supplying no visible flag retains row selection; selecting an image row clears saved alpha/spot eyes while Quick Mask keeps its temporary visibility. This supersedes the earlier Quick-Mask-only visible-parameter restriction and single-auxiliary presentation limits above.

State and capabilities include auxiliaryVisibility: imageVisible, visibleAlphaIDs, orderedTargets, quickMaskVisible, grayscale and sweepActive, with stateSchemas.auxiliaryVisibility. Saved masks follow document order; Quick Mask is last. Canvas and channel-preview.png share bounded numeric presentation, including large mode/ink views. Ordinary preview.png, history, dirty state, archives and exports ignore eye state. Existing process visibility operations may hide all image components when auxiliary rows exist; no-auxiliary documents retain a process channel. Session view resets on reopen/revert/document-mode replacement and retains deleted-channel view memory for Undo. Busy/native-sweep/stale guards reject conflicts; no-op eyes retain revisions. Isolated mask viewing keeps its separate override/eye guard.

Neutral component layer.fill now supports a finite alpha in 0...1 through the same component primitive used by desktop Fill; explicit desktop opacity multiplies alpha. Nonneutral colour conversion remains rejected. Existing supported semantic Actions and both asynchronous job interfaces use this shared route. No archive, Actions or command count changes: native86, Actions46 and242commands. No dedicated Adobe channel endpoint or unqualified actionJSON descriptor is invented.


## Liquify last mesh reuse (checkpoint450)

Document state now exposes `filterRecall.lastLiquifyMesh` and `lastLiquifyMeshError`. Replay the reported settings with the existing `filter.apply` Liquify payload; native draft loading and API application share the existing filter engine/history path. Successful native and prepared API publication updates the independent cached program. State/schema/discovery and opaque revisions cover cache changes. There is no new command ID, native/Actions format or Adobe Liquify descriptor. [Usage and qualification limits](LIQUIFY_LAST_MESH.md).

## Camera-linked Lens Correction defaults (checkpoint 452)

`filter.lens.defaults` saves or removes a correction for the shared document's exact camera/lens/focal-length/aperture metadata. The existing native API preference-change permission, current revision, idle-document and revocation checks apply. Set takes `operation:"set"` and Lens Correction `settings`; remove takes only `operation:"remove"`. Neither alters document pixels/history. `lensCorrection.defaults` reports capture identity, saved settings, Previous Conversion, availability and separate warnings. Revisions reflect shared preference changes. Apply the resolved settings explicitly through existing `filter.apply` for native/API history and output equivalence. Explicit Smart Filter, Last Filter and Actions payloads remain independent of later defaults. There is no new Adobe route/descriptor, native archive or Actions version. [Usage, storage, startup correction and qualification limits](LENS_DEFAULTS.md).

## Custom Filter Gallery textures (checkpoint 453)

`filter.gallery.texture` converts canonical base64 PSD/PSB data and an optional display name into an embedded texture snapshot. The command is read-only and returns the unchanged revision plus `texture`. Conversion runs off the main actor, with authentication/current-sharing/revision/busy/cancellation and completion checks. Apply the returned object through existing `filter.apply` at `artistic.effects[].texture`; five supported effects share the native renderer, Smart Filter, Actions and Undo path. State adds `filterGallery.workspace.textureLoading` and `textureError`, with discovery and schema metadata. Texture-bearing editable documents require native88 and Actions54; ordinary Gallery36/8 minima remain. The bounded native command body limit increases to89,544,024bytes for these payloads, other route limits unchanged. There is no new Adobe route or supported Gallery descriptor. [Usage, processing policy, limits and validation](GALLERY_TEXTURES.md).

## Brush texture pattern selection (checkpoint 454)

`brush.configure` adds optional `texturePatternID` alongside its existing required `brush` patch. It resolves a `pattern.library` ID into embedded brush samples and enables Texture, atomically applying the patch only after cancellable preparation and source/settings/library/sharing authorization. No image history changes. Following `paint.stroke`, saved presets and Actions retain samples independently of later library changes. `brush.textureLoading` reports preparation. Typed command count260, native88 and Actions54 are unchanged. [Usage, conversion and limits](BRUSH_PATTERN_TEXTURES.md). Exact Photoshop brush texture numerics and full descriptor interoperability remain unqualified.

## Eraser modes (checkpoint456)

`brush.configure` adds optional `eraserMode` to configure the native Eraser; its required `brush` patch and older behavior remain. `paint.stroke` adds explicit `eraserMode` and optional captured `zoom`, resolving Brush/Pencil/Block to the existing captured stroke engine. Omitting the mode preserves legacy brush.erase semantics. Native mode/state, schemas, discovery, cursor availability, cancellation/history and portable brush snapshots are documented in [Eraser modes](ERASER_MODES.md). Typed commands260/native88/Actions54 are unchanged; no Adobe route is invented. Erase to History remains unavailable.


## Blur, Sharpen and Smudge blend modes (checkpoint457)

Existing retouch.stroke now supports brush.mode Normal, Darken, Lighten, Hue, Saturation, Color and Luminosity for blur/sharpen/smudge. Native defaults remain visible at retouchTools.<tool>.brush.mode; explicit stroke overrides do not change them. A conditional command schema and discovery expose the supported modes and alpha/target policy. Full/incremental/native/API/Actions share the same processed-color blend and history path. Non-Normal focus Actions require55; ordinary retouch21, native88 and260typed commands remain. No Adobe endpoint/descriptor is invented. [Usage, evidence and limitations](FOCUS_BLEND_MODES.md).

## Content-Aware Apply and new fill selections (checkpoint458)

Existing contentAware.fill supports optional selectionMode New/Add/Subtract/Intersect on selection strokes. Omission retains legacy add. Invalid sampling-target modes reject. Repeated requests use the same prepared/history path as native Apply; each request uses a fresh revision and does not drive a busy native modal workspace. Expanded contentAwareFill state and its formal discovery schema expose canApply/canFinish/appliedFillCount/sourceLayerID/previewBusy/committing. Native unchanged OK adds no duplicate edit; Cancel retains prior Applies. Typed260/native88/Actions55 remain; existing Content-Aware recording/Adobe descriptor limitations remain. [Usage and qualification](CONTENT_AWARE_APPLY.md).


### Eyedropper sampling (checkpoint 459)

`color.sample` uses the native Eyedropper engine. `operation: "sample"` requires document coordinates `x`/`y`; optional `size` is1,3,5,11,31,51or101 and `source` is Current Layer, Current & Below, All Layers, All Layers no Adjustments, or Current & Below no Adjustments. Optional `layerID` requires a current/current-and-below source. Defaults come from the shared Eyedropper settings; overrides do not change them. `target` defaults to `none` for read-only sampling; `foreground`/`background` update the active shared paint context without document dirty/history changes. Reply includes current revision, opaqueRGBA color, average coverage, clipped document-coordinate region, visited/contributing pixel counts and eyedropper state. An area without visible color is rejected. Channel/mask/nonRGB targets sample the displayed preview and reject explicit source/layer overrides.

`operation: "configure"` patches at least one of `size`, `source` and `showRing`. It requires the existing native preference-change permission. Changes are shared across controller documents and production persists them; equal patches are no-ops. Sampling rejects busy interaction, stale revision, revoked sharing, cancellation or changed document/session/palette/settings/display state before publishing. Exact Photoshop averaging/profile/alpha/source/default equivalence remains unqualified. Persistent Color Sampler points and external-desktop sampling are not supported. No dedicated Adobe v2 route or script/plugin support is implied.

Discovery includes complete Eyedropper state/settings/region schemas and separate configuration and sampling reply shapes. Both actual HTTP reply types pass schema checks. The same 45 focused tests, including 19 new methods, pass Debug and normal optimized Apple Silicon/translated Intel; exact Photoshop output and full B07 acceptance remain unqualified.

### Mask and channel clipboard (checkpoint 460)

Existing `clipboard.copy`, `clipboard.cut` and `clipboard.paste` now accept explicit `target` objects: alpha/channelID, quickMask, layerMask/layerID or smartFilterMask/layerID. IDs must identify existing content. Cut optionally accepts numeric `backgroundValue` (0–1). Paste uses `payloadBase64`, centered/inPlace and optional center. These calls reject layerIDs/merged/backgroundColor/colorDecision overrides, use the shared native prepared transaction and never access the Mac clipboard. New Document accepts the grayscale payload with the existing transfer permission, even when an auxiliary target is selected.

Discovery exposes target/state schemas, current copy/write availability, operation identity and current transport limits under clipboard.targetedPlanes and document clipboard.targetedPlane. Copy returns the existing payload result; Cut adds updated state; Paste returns updated document state. Numeric gray and independent opacity retain precision/origin. Native-only full-size transport omits oversized standard fallbacks; API2MiB/decoded4MP/native512MiB limits remain. Recorded targeted Actions, scalar Into/Outside, RGB component-set/path and external layered/vector/PDF clipboard are unfinished. No dedicated Fireflyv2route, actionJSON execution or plug-in compatibility is claimed.

All 45 selected Debug and the same 45 optimized methods per architecture pass, including 20 new methods and real HTTP/native agreement across12depth/target cases. Native cancellation/stale/publication failures and API invalid/busy/revision cases are tested. Separate synchronized post-await API revocation/cancellation, actual live native menus/focus and independent Photoshop conversion/output remain unqualified. [Guide](TARGETED_CLIPBOARD.md) · [Evidence](TARGETED_CLIPBOARD_460.json).

### Channel blending (checkpoint 461)

Existing `layer.style` and `layer.style.patch` accept `restrictedChannels`, an optional array of distinct RGB channel IDs: 0 = Red, 1 = Green, 2 = Blue. Supply excluded IDs; `[0]` preserves the backdrop's Red component, while `[]` explicitly enables all channels. Null clears channel exclusions. A new or replacement style with this field omitted uses the legacy representation; omitting the field from a style patch preserves the existing value. Non-RGB exclusions reject. Current all-off and alpha/effect/group behavior is a candidate implementation pending an independent Photoshop reference.

State returns the field in each layer style. Discovery exposes its schema and separates pointwise channel capacity from the existing effect-map budget. The same model supplies native controls, private previews, Cancel, Undo/Redo, style copy/paste and portable style operations. Channel choices are categorical at timeline keys. Native downloads containing the setting require `X-Photato-Archive-Version: 89`; Actions libraries require version 56. Earlier feature minima remain unchanged, with version 89 accepted by older-feature download negotiation.

There are still 261 typed commands. The pinned published Firefly v2 `BlendOptions` schema contains blend mode and opacity, with no channel-exclusion field. No dedicated Adobe route, descriptor execution or plug-in runtime was invented. All selected native/API/history/storage tests pass; live controls and independent Photoshop output remain unqualified. [Guide](CHANNEL_BLENDING.md) · [Evidence](CHANNEL_BLENDING_461.json).

### Saved layer styles (checkpoint 462)

`style.library` provides list/create/inspect/group.create/rename/move/duplicate/delete/apply. Every request uses the document revision; operations other than list also require libraryRevision. Create takes name, optional source layerID/style override, includesEffects/includesBlending and parentID. Apply takes preset nodeID and target layerIDs. Inspect returns bounded full descriptors; routine document state includes metadata. Structural operations use explicit node IDs, parent and before targets. All share the native library and prepared image transactions.

Library edits do not change image history. Apply embeds all pattern dependencies and remaps conflicts, including portable replay. General blending captures opacity/mode/clipping-group/pass-through; effects-only retains target blending. Existing style gradient/pattern schemas now use concrete fill contracts. Native89 remains current; new resources/options require Actions57. Corrupt persistence is preserved, and stale/cancelled/busy/revoked work rejects before commit. Internal library persistence is not ASL. No corresponding Firefly preset-library endpoint, descriptor runtime or plug-in compatibility is invented. ASL, full defaults/output/platform/live/normal462 and original L04 remain open. [Guide](LAYER_STYLE_PRESETS.md) · [Evidence](LAYER_STYLE_PRESETS_462.json).

### Smart Object Convert to Layers (checkpoint463)

`smartObject.convertToLayers` accepts one to8,000 unique `layerIDs` with the normal document revision. It restores editable source layers/selected source Layer Comp, groups multiple layers and discards the outer source transform, warp/projection, Smart Filters and stack mode. Patterns and nested sources are remapped without replacing unrelated destination assets. Existing document/result schemas expose restored content; capability metadata records context, validation, history and remaining limits. Native menu/context and API share one prepared transaction and Undo/Redo. Parent source/session/lifecycle/revision/cancel and API authorization guards apply; archived linked paths are not read.

Unavailable originals or unsupported mode/profile, temporal, PDF/RAW, source-artboard/variable and capacity contexts reject atomically. Portable Actions replay is unsupported; native89/Actions57 stay current. No dedicated Convert to Layers endpoint exists in the pinned Firefly v2 contract; no route, UXP runtime or Adobe descriptor support is invented. All15new methods pass;55selected includes an older linked-preview byte failure and an older API signal10, both reproduced462. Full L05/independent defaults/output/live/platform/normal qualification remains open. [Guide](SMART_OBJECT_CONVERT_TO_LAYERS.md) · [Evidence](SMART_OBJECT_CONVERT_TO_LAYERS_463.json).

### Smart Filter stack and mask transfer (checkpoint 464)

`smartFilter.transfer` requires UUID `sourceLayerID`, UUID `targetLayerID`, `part` (`stack` or `mask`), boolean `copy` and the normal shared-document revision. It uses the native prepared operation, history, authorization, cancellation and applicability checks. Existing layer and Smart Filter result schemas expose the changed state. A stack transfer appends the whole program in application order. Existing destination mask/enable state is retained; a new stack inherits the source state. Mask transfer replaces exact samples and document-space properties. Move clears only the transferred source payload.

The same auxiliary-target handling preserves a selected copied mask or reconciles one moved away, including layers with both ordinary and filter masks. Portable named-source/destination replay requires Actions 58; earlier feature minima and native format 89 remain unchanged. There are 264 typed commands. Transfers require the same RGB document, with existing 32-filter and renderer limits. Cross-document and complete Photoshop support remain open. The pinned Firefly contract has no dedicated transfer endpoint; no descriptor/runtime compatibility is claimed. [Guide](SMART_FILTER_TRANSFER.md) · [Evidence](SMART_FILTER_TRANSFER_464.json).

### Magic Wand averaged sampling (checkpoint 465)

`selection.wand` uses `operation:configure` with a nonempty tool-settings patch, or `operation:select` with document `x`/`y` and optional settings/source overrides. It shares native preparation and one selection Undo. Configuration changes window-local settings without history; select overrides leave defaults unchanged. The document's `magicWand` state and capability schemas expose availability, target, size, tolerance, connectivity, antialiasing, all-layer sampling and selection mode. Point Sample is 1; averages are 3, 5, 11, 31, 51 and 101. Source layers/masks remain intact, including locked read-only sources. No dedicated Adobe route or descriptor runtime is claimed. Actions recording, restart settings persistence and exact Photoshop/dense/platform/live qualification remain open. [Guide](MAGIC_WAND_SAMPLING.md).

With build 558, `selection.wand` uses the shared paged color matcher on large documents. The request fields, source selection, tolerance and modifier semantics are unchanged. Tested maximum-size sparse selections retain coverage, Undo and matching desktop and HTTP results. Dense writeback time and scratch use depend on the selected area, layer geometry and available storage. The Paint Bucket uses the same matcher through its native entry point.

### Paint Bucket

`paint.bucket` uses `operation:configure` for a nonempty native settings patch, or `operation:fill` with document-space `x` and `y`. Optional settings are `mode`, `opacity` from 0 through 1, `tolerance` from 0 through 255, `contiguous`, `antiAlias`, `sampleAllLayers`, and `source` as `foreground` or `pattern`. Optional `placement` fields are `scale`, `angle`, `phaseX`, and `phaseY`. Configuration has no document history entry. A fill captures its overrides without changing defaults.

Fill also accepts `layerID`, `target` as `content` or `layerMask`, and either an explicit RGBA `color` or a document or library `patternID`. Omitted source parameters use the current foreground or Pattern setting. An explicit color or pattern ID chooses its respective source when `source` is omitted. When the target is a mask the native tool samples that mask. `mode:Clear` reduces alpha on an unlocked 8- or 16-bit pixel layer subject to opacity and selection coverage. Pattern alpha also weights the removal. State and capabilities expose accepted values and target availability. The pinned Adobe Photoshop API v2 contract has no dedicated Paint Bucket endpoint.

### Selection sources and Magic Wand Subject (checkpoint 466)

Existing Object Finder, People and object/point selection preparation now uses current type, shape or fill content when Sample All Layers is false. Raster/Smart Object sources retain their existing path. Groups/adjustments currently require explicit composite sampling; unsupported sources reject rather than silently reading unrelated layers. Capabilities disclose this boundary. Existing `selection.subject` underlies the new Magic Wand Options button and captures `magicWand.settings.sampleAllLayers` independently of Object/Quick or Properties/Menu settings. Subject eligibility remains raster/Smart Object. Shared preparation/history/cancellation/revision/authorization fences are unchanged; typed265/native89/Actions58 remain unchanged. Firefly HTTP compatibility is separate from UXP, CEP and native Photoshop plug-in compatibility, which remain open under AUT03. [Source policy](SELECTION_SOURCE_POLICY.md).

### Smart Object Select and Mask (checkpoint467)

Existing `selection.refine` accepts Smart Object layer IDs. Selection/Layer Mask retain the original editable source; copy outputs use the existing shared renderer to produce raster results. Decontamination changes only rendered copy pixels. All six outputs retain existing history, transfer permission, cancellation, source/revision and lifecycle behavior. Prepared raster projections are internal and cannot be injected through parameters. Source masks are ordinary layer masks; Smart Filter masks are excluded and Focus Area stays ordinary-raster-only. Shared PSD/PSB import also honors complete known missing-composite declarations when decoded layers are authoritative, while protecting required auxiliary planes and retaining ordinary exact cache checks. Known PSD Anno metadata now survives shared document import/export and native archives opaquely; no annotation editing API is claimed. Native89/Actions58/typed265 unchanged. No dedicated Adobe route/runtime descriptor invented. [Guide](SMART_OBJECT_REFINEMENT.md).

### Layer and Smart Filter mask filtering (checkpoint468)

`filter.apply` now accepts optional `target`: `pixels` (default), `layerMask` or `smartFilterMask`. Explicit targets are independent of the selected thumbnail, and the existing mask thumbnail target is retained after publication. The eight common filter kinds listed in `filters.maskTargets` share native scalar preparation, selected mask placement/depth/properties, Preview/Cancel/commit/Repeat, one Undo and existing authorization/revision/cancellation checks. Color pixels, SmartObject/filter data and other masks are unchanged by mask filtering. `filter.repeat` uses the current captured native target. Unknown/malformed targets reject400; missing/locked/unavailable masks or filters reject422; stale/busy requests reject409. No new command count or format: native89/Actions58/265typed operations. Mask-filter semantic Actions recording is explicitly unsupported; no Adobe HTTP route or action descriptor is invented. Wider filters, exact Photoshop borders/defaults/output and full S06 remain open. [Guide](MASK_FILTER_TARGETS.md).

### Large auxiliary-channel filters (checkpoint469)

The existing `channel.edit` action `filter` accepts alpha/auxiliary spot UUIDs and `quickMask`. Its eight basic kinds now use sparse/paged preparation beyond the old8MPcap, sharing native numeric coverage, selection, preview/Cancel/Repeat and prepared Undo/Redo. `channels.filtering` exposes supported kinds, geometry, scratch resource limits and the retained bounded API-only Liquify path. Native dialog eligibility remains limited to eight basic kinds; printing plates use ink channels. Names/IDs/options/spot/source-gray metadata, image pixels and other channels remain intact. Hidden QuickMask filtering retains existing behavior. Invalid filter values still return422; stale/busy requests409. Native89/Actions58/265commands unchanged; channel-filter semantic Actions and unverified Adobe descriptors remain unsupported. Logical300000geometry is separate from dense physical capacity/performance. [Guide](CHANNEL_FILTER_CAPACITY.md).

### Split Channels (checkpoint470)

`channel.split` takes no parameters and requires document-transfer and document-closing permissions. Its current-revision request prepares numeric grayscale documents, validates final resources/ownership/session/settings/lifecycle and replaces the source share with all output shares together. HTTP201returns`sourceShareID`, `sourceDocumentID`, `sourceClosed`, and `documents` with channel descriptors/full shared states. The original closes without saving only after all results register; its file is unchanged. Final sharing capacity remains8including other leases. Native separation has no8document cap. Revocation/cancel/stale/permissions/session/lifecycle cannot publish late results. `channelSeparation` exposes availability/reason/outputCount; `channels.separation` exposes schemas/semantics.403permissions,409stale/busy/cancel,429slots,422context,400unknown parameters. All74selectedDebug/same74normal eacharchitecture/all15new pass. Native89/Actions58 unchanged,266typed commands. Multi-document Actions and unverified Adobe descriptors remain unsupported; no dedicated Firefly Split route is invented. [Guide](CHANNEL_SEPARATION.md).

### Large soft proofs (checkpoint471)

Existing `proof.configure`, `proof.settings.read` and `/v1/documents/{id}/proof-preview.png` now support sparse/paged proof preparation beyond8MP, through native canvas logical geometry. Source/profile/native numbers are proofed by the existing kernel before area reduction. `proofing.maximumPixels` describes logical capacity; `proofing.largeDocuments` exposes patch/preview geometry and resource/qualification limits. Native viewports retain4194304pixels/APIoverview2048side. Normal preview/export pixels, history and dirty state remain unchanged. Existing invalid/busy/stale/revoked errors and committed-settings policy remain. Large onion-skin and printing retain independent limits; no HDR/EDR or exact Photoshop gamut claim. Native89/Actions58/266commands unchanged; no dedicated Firefly display route or unverified descriptor/runtime invented. [Guide](LARGE_SOFT_PROOF.md).


### Checkpoint 472 — large image-stack statistics

Existing `document.imageStack`, cancellation, `smartObject.stackMode` and supported Adobe stack descriptors share sparse/file-backed preparation. Logical geometry follows native canvas limits. Native sources use the document layer target; HTTP retains two–seven shared sources and an output share. Alignment, Smart Object encoded/owned/nesting, composition, profile conversion and scratch budgets remain separate. No command count, schema, file-version or endpoint change. [Capacity and qualification](PAGED_IMAGE_STATISTICS_472.json).


### Checkpoint 473 — embedded originals in source projects

Existing PhotoCraft import can recover currently decodable originals from retained PSD linked-data IDs through the same native reader. HTTP upload/source/native downloads, editing and Undo share the model. Discovery adds `linkedEmbeddedOriginals`; external/alias/missing/duplicate/malformed sources remain rejected without path I/O or preview fallback. No new command/endpoint/schema/version; Adobe proprietary-input boundary is unchanged. [Qualification and limits](PCRAFT_LINKED_ORIGINALS_473.json).

## Checkpoint486: Classic RGB16 Gradient Map

Existing `adjustmentBrush.edit` and settings/state paths share the corrected native Classic RGB16 interpolation and ordinary history. Capabilities describe the arithmetic, bounded qualification and remaining gaps. No new route, command, schema, Actions/native version or Adobe descriptor was introduced. All three new tests pass on both optimized architectures; the broader Intel batch retains the reproduced build485 Legacy-vector170 failure. [Evidence](CLASSIC_RGB16_BOUNDARIES_486.json).

### Clear in Edit Fill and Stroke

Build 560 adds `"mode": "Clear"` to the existing `pixels.fill` and `pixels.stroke` commands. Clear requires an ordinary 8- or 16-bit RGB pixel layer with editable transparency. `pixelPaint.canClear` reports whether the active native target can use it. Use the existing matching `layerID`, revision and sharing requirements.

Solid Clear accepts omitted `color`. Pattern Clear in Fill accepts a `patternID` and optional placement and uses pattern alpha. Stroke retains its required `width` and optional `location`. The engine uses coverage and opacity to reduce alpha and preserves the layer extent and selection. Requests combining Clear and `preserveTransparency: true` return 400. Unsupported targets return 422. Normal color modes retain their existing inputs.

The edit uses one Undo. Clear recordings require Photato Actions 66. The Adobe compatibility endpoint set stays the same. [Validation](SOURCE_PUBLICATION_560.md).

### Paint Bucket Action recording

In build 561, a successful `paint.bucket` fill that changes pixels can add a Paint Bucket step to an active recording. Configuration, rejected edits, and fills with no pixel changes add no step. Use the existing `actions.manage` and `actions.play` commands. The playback state advertises `semanticPaintBucket`.

Action version 67 stores the seed in document pixels, a portable layer or mask target, bucket settings, and an optional embedded pattern and placement. Playback samples the destination after earlier steps and uses the destination selection. The entire Action is one prepared edit. A missing target, unusable seed, or changed document rejects the edit without partial results. [Validation](SOURCE_PUBLICATION_561.md).

### Brush Actions on masks and saved channels

Build 562 adds playable Brush steps for Smart Filter masks and saved alpha and spot channels. The existing `paint.stroke` route and Brush through `paint.tool` record their own semantics, including automatic raster-layer creation for a prepared stroke over nonraster content. Use `actions.manage` and `actions.play`. Playback state exposes `semanticTargetedBrush`.

The Action stores document-coordinate samples and Brush settings. Replay resolves the layer or saved channel in the destination and uses its selection, sample interpretation, and mask geometry. Saved channels use name and occurrence and must match the recorded alpha or spot type. The entire Action is one prepared edit. An invalid target rejects the transaction. Action version 68 covers the new records. [Validation](SOURCE_PUBLICATION_562.md).

### Quick Mask Actions

Build 563 records Quick Mask entry and exit through `channel.edit`, strokes through `paint.stroke` and Pencil through `paint.tool`, and temporary mask options, Fill, Invert, and filters. Use the existing `actions.manage` and `actions.play` commands. The playback state describes these operations and indicates when playback can start from Quick Mask.

Action version 69 retains the operation, options, and document-coordinate samples. Entry uses the destination selection. Exit converts the plane back to selection coverage. Paint, Fill, and Invert reject a hidden existing plane. A fresh plane created by an earlier exit and entry is visible. Filters remain available while hidden. A failed Action publishes no steps or history. Batch and Image Processor use the captured visibility of an open source. [Validation](SOURCE_PUBLICATION_563.md).

### Brush Actions for process and ink channels

Start and stop recording with `actions.manage`. Use `mode.channel.edit` with `action: stroke`, `paint.stroke` with selected process components, or `ink.channel.edit` with `action: stroke`. The stroke becomes a portable Action step in file version 70. Replay with `actions.play` or send the same recipe to Batch.

Process recipes capture the layer reference, document color mode, and component indices. Duotone uses the gray source. Multichannel resolves each plate by name and its occurrence among plates of that name. For an explicit editing target, all enabled strokes must resolve to that target. The service checks the captured target again at commit. A mismatched mode or missing destination returns HTTP 422, and a target change during execution returns HTTP 409. The worker uses the destination’s existing selection and commits one Undo. Shared-document Action state includes `canPlayColorChannelBrush` and `playback.colorChannelBrush`. [Validation](SOURCE_PUBLICATION_564.md).

Compatibility with Firefly v2 Action-file execution remains open for these strokes. This increment uses the Photato Action file and the existing Photato API commands. [Photoshop API v2 GA](https://developer.adobe.com/firefly-services/docs/photoshop/getting-started/v2-ga/).

### Allow Tool Recording

Send `actions.manage` with `operation` set to `toolRecording` and a Boolean `enabled`. The setting is a shared application preference and defaults to off. Shared document state reports `allowToolRecording`, `canConfigureToolRecording`, and the active recording’s captured setting in `recordingAllowsTools`. The last field is null when no recording is active. Changing the preference advances the shared API revision.

Configure the preference before starting a recording on the shared document. Changing it on that document during recording returns HTTP 409. Other active recordings keep their captured setting. Tool edits still commit and have normal Undo and Redo behavior while capture is off. Saved Actions can play regardless of this preference. This setting belongs to the Photato recorder; Firefly v2 Action jobs retain their existing upload and execution contract. [Qualification](SOURCE_PUBLICATION_565.md).

### Gray32 Background in PSD and PSB

Build 566 writes the exact stored grayscale samples to the merged image when the only layer is a visible, opaque 32-bit grayscale Background. The file has no merged transparency channel in this case. Any saved channels follow the grayscale plane.

The serializer is shared by the native Save family, authenticated Photato `file.psd` and `file.psb` downloads, and PSD resource outputs in both job interfaces. The Photato `photoshopContainers.gray32BackgroundComposite` capability describes the behavior. [Qualification](SOURCE_PUBLICATION_566.md).

### Same-mode 32-bit precision promotion

Send the existing `document.convertMode` command with the current RGB or grayscale mode and `depth: 32`. The shared Swift path promotes integer samples through their ICC transfer curves. It uses a 15-bit working domain for nonlinear curves and stores a linearized version of the source profile. Sampled curves use a 4,097-point Float32 table. Power and the tested parametric curve use the measured direct or interpolated path. Explicit different destination profiles, other intents, and unsupported curves retain the existing ColorSync path.

The `documentModes.sameModeSDRToHDR` capability describes the operation. The existing action conversion adapter uses the same Swift path. Read the stored samples with `mode.channel.read`. [Qualification](SOURCE_PUBLICATION_567.md).

### Gray32 raster stacks and gamma 0.5

Native Save, authenticated Photato PSD/PSB downloads, and the compatible resource encoders compose supported Gray32 raster stacks directly from their stored samples. Normal and opaque-base Multiply are included. Eligible documents with a visible, opaque Background omit merged transparency. Saved channels still follow the merged image. See `photoshopContainers.gray32MergedComposite`.

The existing `document.convertMode` command and compatible conversion adapter also use the measured gamma 0.5 calculation when promoting an unchanged RGB or grayscale mode to 32 Bits/Channel. [Qualification](SOURCE_PUBLICATION_568.md).

### Linear Gray32 and fixed gamma

The existing `document.convertMode` command and compatible conversion adapter use the measured RGB primaries for supported 32-bit documents when converting to the default linear Grayscale profile with relative colorimetric intent. Straight HDR colors and independent alpha remain available through `mode.channel.read` and the native channel storage. See `documentModes.linearRGBToGray` and `documentModes.sameModeSDRToHDR`. [Qualification](SOURCE_PUBLICATION_569.md).

## Local Generative Fill

Configure LaMa512 for blank prompts and the Runway Stable Diffusion inpaint model for text prompts in the native Generative Fill sheet. The document state reports platform support, configuration and selection eligibility for each model, and the active operation ID. [Model setup](LOCAL_GENERATIVE_FILL.md)

Send `generativeFill.apply` to the existing document commands route with the current revision. Empty parameters use LaMa512 for a single result. For a prompt use `{"prompt":"a blue ceramic mug","seed":472122,"variationCount":3}`. Both `seed` and `variationCount` are optional. Seeds range from 0 through 4,294,967,295. Seeds advance for each variation and wrap at the upper limit. The API defaults to one result. A prompted request can generate up to three.

The response's document state includes `generativeFill.selectedVariations` when a supported variation set is selected. Read the layer ID and the available entries with their comp IDs and seeds. Send `smartObject.layerComp` with `layerID` and `compID` to choose a different result. Generation adds an editable masked layer above the visible stack with one Undo step. The color correction near the selection edge retains the original coverage.

Send `generativeFill.apply` with `targetLayerID` equal to the selected Generative Fill layer’s UUID to add results to that layer. The response reports `selectedVariations.canGenerateMore` and each entry’s prompt. Omit `prompt` to reuse the active variation’s prompt and omit `seed` to continue at the next unused seed range. An explicitly supplied seed range must be new to the layer. Each request adds up to three results, with up to 64 stored within the Smart Object limits. The first new variation is selected, and Undo restores the preceding batch and selection.

Add `referenceVariationID` to a request with `targetLayerID` to generate similar results from an existing variation in that layer. For example, send `{"targetLayerID":"<layer UUID>","referenceVariationID":"<variation UUID>","variationCount":1}`. The reference variation supplies the prompt when `prompt` is omitted. State includes `selectedVariations.canGenerateSimilar` and each result’s reference variation ID.

Send `generativeFill.cancel` with `operationID` to cancel an active API operation. Both models run on Apple Silicon with macOS 26 or later. Adobe’s Generative Fill Execute Actions descriptor and job remain to be qualified. [Adobe model reference](https://developer.adobe.com/firefly-services/docs/photoshop/guides/photoshop-v2/v1-to-v2/guides-v2/execute-actions-models)

### Fill from a reference image

Use `generativeFill.apply` with `referenceImage` containing `scope`, `intent`, and `dataBase64` instead of `prompt`. Enable document transfers before supplying the reference. Set `scope` to `object` or `wholeImage` and `intent` to `swap` or `place`. Optional `seed` and `variationCount` apply to the reference model. The result keeps the editable selection mask and stores the prepared reference for later batches. Use `generativeFill.referenceFill` to discover availability. [Reference model and workflow](GENERATIVE_FILL_REFERENCE.md)

## Prompt to Edit

Use `promptEdit.apply` to edit the active visible pixel layer with a whole-image instruction and the optional local InstructPix2Pix model. `sourceLayerID` can constrain a new edit to its expected active source. Set `variationCount` to one through three and optionally supply an unsigned 32-bit `seed`. The result preserves the original layer and its mask, hides the original, and adds an editable variation layer above it with one Undo step. The current selection remains in place.

Use `targetLayerID` to append to a selected saved Prompt Edit layer. Omit `prompt` to reuse the stored instruction. Supply `referenceVariationID` to continue from an existing result. Discover availability through `generativeFill.promptEdit`, and use `smartObject.layerComp` to switch the options in `generativeFill.selectedVariations`. `generativeFill.operationID` and `generativeFill.cancel` apply to the running job. [Prompt to Edit guide](PROMPT_TO_EDIT.md)

## Generate Image

Use `generativeImage.apply` on a still RGB document with the local prompt model configured. The request creates a new editable Smart Object above the original layers and leaves the selection in place. For a new image, supply `prompt`, with optional `seed` and `variationCount`. A request produces one to three choices with one Undo step.

For a new image with an optional local guide, send `referenceImage: {"use":"style","dataBase64":"<encoded image>"}` or use `composition`. Enable document transfers first. The same still-image size and format limits as the Apple Intelligence image upload apply. The source is normalized and embedded in the generated layer, so later batches reuse it. `generativeFill.localImage.referenceModels` shows which models are configured. `generativeFill.selectedVariations.referenceUse` returns the mode or null. [Reference setup](GENERATE_IMAGE_REFERENCE.md)

To append, set `targetLayerID` to the selected Generate Image layer. Omit `prompt` to reuse the selected variation’s prompt. Set `referenceVariationID` for Generate Similar. Use `generativeFill.localImage.canGenerate` to discover availability, and `generativeFill.selectedVariations` for the active result and saved choices. `smartObject.layerComp` switches variations. `generativeFill.operationID` and `generativeFill.cancel` apply to the running job. [Generate Image guide](GENERATE_IMAGE.md)

## Harmonize

Send `harmonize.apply` with an optional `foregroundLayerID` matching the selected pixel subject and an optional `variation`. The variation is `subtle`, `balanced` (default), or `ambient`. A separate editable group is created and the original is retained. Use `harmonize.variation` with `groupID` and `variation` to change the visible result. Both commands use the normal revision and Undo workflow. The `harmonize` state returns the active eligible subject or the selected result group and its choices. [Harmonize guide](HARMONIZE.md)

## Manual Background Replacement

Use `background.color` with `color` set to three normalized working RGB values. It adds an editable fill below the active masked subject. Supply `foregroundLayerID` to pin the intended subject, or supply `layerID` to edit an unlocked Solid Color layer. Document state reports the eligible foreground, available commands and selected editable fill under `backgroundReplacement`.

With document transfers enabled, POST the original bytes to `/v1/documents/{id}/smart-objects/source`. Send the current `X-Photato-Revision` and an `X-Photato-Placement-Options` header such as `{"background":{"foregroundLayerID":"<active subject UUID>","fit":"fill"}}`. Choose `fill`, `fit` or `original`. The result retains the original bytes and the subject mask. Both operations return shared document state and use one native Undo step.

## Local Generate Background

Select the layer content of a visible, masked RGB subject and configure the same on-device prompt model used by Generative Fill. Send `generativeBackground.apply` with the current document revision. `foregroundLayerID`, when supplied, must match the active subject. Use `prompt`, an optional unsigned `seed`, and `variationCount` from one to three. A blank prompt uses a general lighting and perspective prompt.

The result appears as an editable layer below the unmodified subject. State is available in `generativeFill.localBackground`. Use `smartObject.layerComp` to choose a result, or `generativeFill.apply` with `targetLayerID` and optionally `referenceVariationID` to create another result after reopening. Progress and cancellation use `generativeFill.operationID` and `generativeFill.cancel`. [Local model setup](LOCAL_GENERATIVE_FILL.md#generate-a-background)

## Local Generative Expand

Send `generativeExpand.apply` to the document command route with the current revision. Give the new frame in original document coordinates. For a 1,024 × 768 canvas, `{"x":-64,"y":0,"width":1152,"height":768}` adds 64 pixels to both sides. The frame must enclose the original canvas. Optional `prompt`, `seed` and `variationCount` follow the rules for an initial Generative Fill. Blank prompts use LaMa512 and return one layer.

The crop and editable generated layer are one Undo step. API progress and cancellation share `generativeFill.operationID` and `generativeFill.cancel`. Borders beyond the single-patch area or side limit use overlapping generation windows. The mask remains editable. Prompted expansion reuses one isolated worker across the editing job. Existing revision, progress and cancellation handling applies to the entire job. Use `smartObject.layerComp` for prompted alternatives, including tiled results. Use `generativeFill.apply` with `targetLayerID` for a prompted expansion that saved its original context. This includes tiled results created by build 708 or later. Pass `referenceVariationID` for Generate Similar. The command retains the current outer mask, earlier alternatives and their identifiers. [Model setup](LOCAL_GENERATIVE_FILL.md#extend-the-canvas)


## Camera Raw Sky mask

Pass `automaticMask.region: "sky"` to `raw.develop` for an embedded RAW Smart Object.

```json
{"command":"raw.develop","revision":"CURRENT_REVISION","parameters":{"layerID":"RAW_LAYER_UUID","automaticMask":{"region":"sky"}}}
```

Photato runs its bundled Core ML model on the uncropped RAW frame. Pass a
`targetMaskID` and an `operation` to refine an existing group. Send
Sky requests without an Objects guide. Detection failure preserves the
document and undo history. The native archive and Photato XMP retain
sampled coverage. `raw.synchronize` recomputes it on each recipient.


## Camera Raw Landscape masks

To list the features detected in this photo, call `raw.inspect` with
`detectLandscape: true` alongside its `layerID`. The response includes
`landscapeFeatures` and leaves the document revision and history untouched.

Send `automaticMask.region: "landscape"` with `features` containing one or more
distinct category names. The available names are `sky`, `snow`,
`architecture`, `vegetation`, `water`, `naturalGround`, `artificialGround`
and `mountains`.

```json
{"command":"raw.develop","revision":"CURRENT_REVISION","parameters":{"layerID":"RAW_LAYER_UUID","automaticMask":{"region":"landscape","features":["sky","water"],"separateMasks":false}}}
```

By default, the request creates a separate mask per detected feature. Supply
`separateMasks: false` to create one mask with separately editable components.
To refine an existing mask, send its `targetMaskID` and an optional `operation`
instead of `separateMasks`. Intersect uses the union of the requested features.
An unavailable feature leaves the document and history intact. The native
archive and Photato XMP retain the feature selections for synchronization.

### Camera Raw People masks

Call `raw.inspect` with `detectPeople: true` and a RAW `layerID` to list the detected people and the available `peopleFeatures` across those people. The request preserves the document revision and Undo history. Each person result has a `personIndex` and a display `title`. Indices follow the positions in the oriented photo.

Pass `automaticMask.region: "people"` to `raw.develop` and supply one or more distinct `features`. Supported values are `entirePerson`, `facialSkin`, `bodySkin`, `eyebrows`, `eyeSclera`, `irisAndPupil`, `lips`, `teeth`, `hair`, and `clothes`. Choose `entirePerson` on its own. Omit `personIndex` to target all detected people. Skin, hair, and clothing require the local PeopleParts model. For example, apply editable lip and teeth components to the first detected person in a single Undo step.

```json
{"command":"raw.develop","revision":"CURRENT_REVISION","parameters":{"layerID":"RAW_LAYER_UUID","automaticMask":{"region":"people","personIndex":1,"features":["lips","teeth"]}}}
```

Set `separateMasks: true` to create one group per selected feature. Combined is the default. Refine a group with `targetMaskID` and `operation` set to `add`, `subtract`, or `intersect`. An intersection uses the union of the selected features. Inspect `automatic.peopleRecipe` for the stored subject and feature selection. The archive schema is 108. Photato XMP and embedded DNG settings preserve the recipe and coverage within the packet budget.

`raw.synchronize` runs local detection on the destination photo. A mask made for the only person in a photo synchronizes as All People, and its saved recipe carries `synchronizeAll: true`. Masks selecting one person from a group start with the first detected face in the destination. Hair, body skin, clothing and whole-person masks can use a silhouette when no face is detected. The recipe retains the original requested index and reports the destination index as `matchedPersonIndex` when they differ. A photo without suitable coverage retains the synchronized component with `unavailableCoverage: true`. It contributes zero coverage, including when inverted. Archive version 109 retains fallback indices and unavailable components. The published Adobe Photoshop v2 contract has no People masking endpoint for Camera Raw.

Desktop Camera Raw Masking preferences let Y show or hide coverage and V show or hide pins and tool guides independently. Mask Overlay Options includes a tint, opacity, affected or unaffected areas and six inspection modes. Discovery lists the keys and modes under `localMasking.desktopMaskPreview`. Read `maskOverlay` at `GET /v1/preferences/camera-raw`. A revision-checked `POST` accepts `mode`, `rgb` (24-bit sRGB integer), `opacity` (0–1), `unaffected`, `guides` and optional `unselectedPins` in the `maskOverlay` object. Omitting `unselectedPins` keeps its saved value. The initial value is false. It uses the existing Camera Raw preference update permission. Y applies to the active preview session.

The `maskPins` field in `raw.inspect` describes available gradient, Brush and positioned range pins for the committed RAW recipe. Each record contains a `maskID`, `componentID`, `kind`, normalized developed-image `position` and `enabled` flag. Coordinates use the same crop, geometry and orientation as the desktop. Pins outside the developed photo and components without anchors are omitted. The list is independent of the user’s pin visibility preference. Clicking a pin in the desktop workspace selects its component without editing the recipe or adding an Undo step. Adobe’s published Photoshop v2 API has no Camera Raw pin endpoint.

The same `maskOverlay` object also accepts optional `automaticToggleOverlay`. It defaults to true. Camera Raw then shows coverage for a mask with neutral local adjustments and hides coverage when a local adjustment becomes nonzero. Y overrides visibility until you switch masks or cross that neutral boundary. Changing Amount leaves automatic visibility tied to the stored local settings. Older requests that omit `automaticToggleOverlay` keep its current saved value.

Camera Raw Filter accepts `renderedMasks` inside its `cameraRaw` settings for rendered RGB layers. Pass that object to `filter.apply` or retain it in an editable Camera Raw Smart Filter. Coordinates are normalized to the target layer or the active Smart Filter input. The rendered mode of `cameraRaw.settings.convert` imports and exports supported XMP mask recipes. The Photato XMP extension carries other supported native recipes. Native archive version 112 is required to preserve masks in a Camera Raw Smart Filter. Detector creation on rendered layers and Adobe pixel equivalence remain open.

Pass `maskGroupEdit: {"maskID":"<mask-uuid>","action":"invert"}` to `raw.develop` to invert the whole editable group. Use `duplicate` or `duplicateAndInvert` to make a separate correction adjacent to the original. The group UUID changes for a copy and the component UUIDs remain local to each group. This request is the sole edit input for the command and uses the ordinary revision and Undo behavior. A native file with reused component IDs uses archive 110. Portable groups keep their component IDs in Camera Raw XMP and embedded DNG settings. Use Mask Actions or Option-X in the desktop workspace.

Pass `maskComponentCopy` to `raw.develop` to duplicate a component inside its existing group. Supply `maskID` and `componentID`. The optional `displaySize` object takes the displayed photo's `width` and `height` in points. Omitting it uses the developed image at 100%. Gradient and Brush copies move 56 preview points right and down, and sampled or detected masks keep their source coverage. The copy receives a new component ID. The group ID, local adjustments, shape settings and the original component are preserved. Native Camera Raw uses Component Actions > Duplicate Component. Undo restores the group in one step.

Pass `maskComponentDelete: {"maskID":"<mask-uuid>","componentID":"<component-uuid>"}` to remove a component. The group retains its name, settings and position. Removing the last component leaves an empty group with zero coverage. Add a component to reuse its settings, or send `maskGroupEdit: {"maskID":"<mask-uuid>","action":"delete"}` to remove the group. Each request is one undoable edit. A native file with an empty group uses archive version 111. Photato’s XMP extension retains the empty group, and an Adobe-compatible masking packet with `MaskDeleteOption=1` and no correction list clears the current masks. Adobe’s published Photoshop v2 API has no Camera Raw mask deletion endpoint.

In desktop Camera Raw Masking, N starts a new mask using the selected component type. Editable-mask settings and automatic requests use the existing `raw.develop` command. `raw.inspect` exposes the active document’s mask components. No separate HTTP request is needed for the desktop shortcut.

### Camera Raw Filter automatic masks

Use `cameraRaw.mask.detect` with a rendered RGB `layerID` and an `automaticMask` request. Subject, Sky and Background use the same on-device detectors as the Camera Raw workspace. Objects takes the normalized Brush or Rectangle Select guide. Landscape and People accept the same feature names and component operations as `raw.develop`. Pass `settings` to extend an existing rendered mask recipe or `filterID` to target the input of an existing Camera Raw Smart Filter. The response includes the updated settings, group and component IDs, and current revision. Apply the returned settings using `filter.apply` or `smartFilter.set`. Detection samples the layer in its local coordinates and preserves document pixels, selection and history. The native server rejects the result when the document revision or share changes during analysis.

### Copy and paste Camera Raw settings on RGB layers

`cameraRaw.settings.copy` returns a portable `recipe` for the given `layerID`. Select `groups` to include Masking. The `cameraRaw.settings.paste` command accepts that recipe and a recipient `layerID`. Supply `maskMode` as `merge` to retain existing mask groups or `replace` to replace them. Paste accepts Adobe Camera Raw XMP text in `xmp` in place of `recipe`. Its supported detector recipes are Subject, Sky, Background, seven observed Landscape categories and rectangular Objects guides. Other Adobe detector recipes remain unsupported. Without a `maskMode` override, XMP merges incoming masks if `MaskMergeOption` is 1 or absent and keeps the existing masks when it is 0. A preset that explicitly clears masks applies the clear with either mode. Matching sync identifiers update the existing group in place. The optional `filterID` reads an existing Camera Raw Smart Filter. Either command accepts an explicit `settings` object for an unsaved recipe.

Pasting recalculates automatic coverage using the recipient layer. Photato retains the names, edits and component operations when a feature is absent, with empty coverage and a warning. Commands return a recipe or prepared settings without writing the system clipboard, changing pixels or creating a history entry. Apply the returned settings with `filter.apply` or `smartFilter.set`. Edited Smart Filters with unavailable automatic coverage require native archive version 113.

To export a preset for Adobe Camera Raw, use `cameraRaw.settings.convert` with `mode: "rendered"`, a `settings` object and `portableDetectorRecipes: true`. The XMP retains the supported mask names, group and component IDs, operations and adjustments. It stores recipes so the recipient can calculate new coverage. People, brush Objects, combined Landscape feature components, and unsupported color sample models require Photato settings. The default XMP conversion retains Photato’s own interchange behavior.

Camera Raw can apply supported RGB layers and compatible Smart Filter stacks up to 65,000 pixels per axis and 536,870,912 pixels total through `filter.apply` and `smartFilter.set`. Large raster previews are reduced for display. Small selections on large RGB8 and RGB16 layers limit pointwise Exposure, Temperature, and Tint to the selected area. Spatial adjustments retain their full input. Apply writes at the original resolution and honors document selection and transparency locks. The desktop overview caches the placed input and preceding stages for eligible large affine raster Smart Objects. The shared area reducer divides populated preview rows into independent bands with the same accumulation order. Camera Raw RGB8 and RGB16 previews can evaluate compatible exposure, temperature and tint stages together while keeping the normal stored precision, blend modes and group mask. Camera Raw mask detection and settings paste use the full placed layer. `cameraRaw.settings.copy` reports that layer’s dimensions without rendering it for these Smart Objects. The generic filter limit stays separate.

The local Exposure adjustment uses the same calibrated RGB8 and RGB16 sRGB renderer in the editor, `filter.apply` and `smartFilter.set`. The positive-exposure calibration improves the measured Adobe color responses. The API settings and result schema stay the same.

### Camera Raw Lens Blur optical models

Prepared Lens Blur recipes include the optional opticalModel field with value `nonlinearDefocus`. The narrower aperture is used by the native workspace, the Camera Raw filter and authenticated API operations. Requests and saved recipes that omit opticalModel use the original aperture. Copy, paste and filmstrip synchronization carry the model and retain the recipient's depth and brush refinements. Editable native files that contain the model require archive version 118.

### Arbitrary canvas rotation

Send `document.rotateArbitrary` to the authenticated Photato command route with signed `degrees` between −359.99 and 359.99. Positive angles turn clockwise. An optional opaque `backgroundColor` array provides four RGBA components, each between 0 and 1. Its default is white. It fills newly exposed pixels of a Background layer. Ordinary layers retain transparency.

The command uses the same expanded-canvas geometry and prepared Undo transaction as Image Rotation > Arbitrary. The existing orthogonal `document.rotate` requests remain available. Oblique transforms require the active document’s guides and artboards to be representable in the rotated coordinates. Bitmap and Indexed rotation retain their existing nearest-neighbour geometry. Rotation is available in native recorded Actions format 82.

Opaque RGB16 PNG imports through `/v1/documents/import` share the desktop PNG working sample conversion. The supported Adobe-compatible action input still accepts RGB8 PNG. [RGB16 qualification](SOURCE_PUBLICATION_894.md).

RGBA16 and grayscale 16-bit PNG through `/v1/documents/import` share the desktop sample and transparency rules. [RGB16 and grayscale qualification](SOURCE_PUBLICATION_895.md).

### Keyboard shortcut sets

`GET /v1/preferences/keyboard-shortcuts` returns **revision**, **settings**, **targets**, and **canUpdate**. Each target has a stable **id**, **assignmentID**, name, group, scope, factory shortcut, and any factory aliases. The shortcut sets cover implemented application menu commands, Layers and Channels panel commands, native tools, and supported taskspace commands. The editor is available from **Edit → Keyboard Shortcuts…**.

Send `POST /v1/preferences/keyboard-shortcuts` with the current revision and a complete settings object. The native API window must allow editing preference changes. Send an empty `sets` array to remove custom sets or set `selectedSetID` to `null` to use defaults without deleting saved sets. Each named set has an **id**, **name**, **assignments**, and **shiftCyclesTools**. Assignments map target IDs to a shortcut object with **key** and **modifierBits**, or `null` to clear the shortcut. An omitted assignment uses the factory shortcut for that target.

Menu shortcuts accept Command and Control chords and function keys. Tool assignments use one letter. A conflict rejects the whole update. To move a shortcut, clear its original assignment in the same update. A stale revision returns HTTP 409. The desktop editor and API share the same validation and persistence, and updates leave document history intact.

In the **Panel Menus** scope, commands such as `panel:channels:newChannel` have their own assignment. `panel:layers:newLayer` shares the `Layer > New > Layer…` assignment. Use the `assignmentID` as the stored key. POST also accepts the displayed target ID. Two different shortcuts for one assignment reject the request with HTTP 422. A successful update returns the canonical assignment IDs.

Targets in the **Taskspaces** scope use IDs such as `taskspace:selectMask:refineEdge` and `taskspace:contentAwareFill:lasso`. Their group names identify the active workspace. Reuse a binding in another workspace or in the main editor. Choose a letter, bracket, function key, or a chord with Command or Control. Workspace dispatch uses the focused canvas. This is a Photato desktop preference.

[Shortcut editor validation](SOURCE_PUBLICATION_896.md) · [Taskspace validation](SOURCE_PUBLICATION_897.md) · [Panel shortcut validation](SOURCE_PUBLICATION_898.md).

### Application menu appearance

`GET /v1/preferences/menus` returns **revision**, **settings**, **targets**, and **canUpdate**. Each target has a stable **id**, **title**, and **group**. The targets list contains the static commands shown in **Edit → Menus…**. Colors are listed in the `menuAppearance` section of `GET /v1/capabilities`.

Send `POST /v1/preferences/menus` with the latest revision and all settings. Turn on preference changes in the native API window before updating. Settings have **sets**, **selectedSetID**, and **showColors**. Each set has an **id**, **name**, and **items**. An item maps a target ID to **hidden**, plus an optional **color**. Use `null` for **selectedSetID** to show defaults while preserving named sets. An omitted item inherits default visibility and color.

An old revision returns HTTP 409, unsupported items return HTTP 422, and a successful request returns the persisted settings and new revision. These changes leave document history intact. [Menu qualification](SOURCE_PUBLICATION_899.md).

### Rasterize fill content (build 929)

Use `layer.rasterize` with the selected `layerID` and `fillContentOnly: true` to rasterize an editable Solid Color, Gradient or Pattern Fill. The operation preserves pixel and vector masks and is one native Undo step. [Qualification](SOURCE_PUBLICATION_929.md).

### Create pixel masks (build 928)

Use `mask.manage` with `target: layerMask` and `operation` set to `revealAll`, `hideAll`, `revealSelection`, `hideSelection` or `fromTransparency`. Selection-based operations retain the selected rectangle in document coordinates and match native Undo back to the active selection. [Qualification](SOURCE_PUBLICATION_928.md).

The native Apply Layer Mask command and authenticated `mask.manage` with `operation: apply` share the aligned pixel-mask arithmetic. The tested Feather and Density settings keep the stored alpha, visible colors and undoable edit consistent across both entry points. Photoshop-file output also retains the verified RGB32 preview rounding. The resulting raster may be cropped to its surviving samples. A fully hidden layer remains available for `paint.stroke` and saves to PSD or PSB with empty bounds. [Apply Mask qualification](DEVLOG.md#december-4-2026--apply-an-off-canvas-pixel-mask)

The shared PSD and PSB import keeps the tested legacy Drop Shadow editable. Use `layer.style.patch` for the existing effect index. Downloading PSD or PSB writes the current effect settings and refreshes a supported legacy copy. [Drop Shadow qualification](DEVLOG.md#december-4-2026--open-psds-with-legacy-drop-shadow)

### Rasterize Vector Mask (build 927)

Use `mask.manage` with `target: vectorMask`, `operation: rasterize` and a layer UUID. This runs the same undoable operation as Layer → Rasterize → Vector Mask. [Qualification](SOURCE_PUBLICATION_927.md).

### Saved Photoshop vector-mask coverage (build 925)

PSD/PSB import, export and native archive 121 preserve the optional Photoshop RGB8 vector-mask coverage alongside the editable path. Whole-pixel movement retains this plane. Edits that deform the path regenerate it. [Qualification](SOURCE_PUBLICATION_925.md).

### Opening Photoshop layers with warped vector masks (build 924)

PSD/PSB import through the desktop and the Photato and Adobe-compatible routes keeps the editable mask when Photoshop marks the old live shape controls invalid. [Qualification](SOURCE_PUBLICATION_924.md).

### RGB8 layer-mask Feather (build 923)

The existing pixel-mask Feather controls and PSD/PSB exports share the measured 2.5-pixel RGB8 renderer. [Qualification](SOURCE_PUBLICATION_923.md).

### Whole-pixel Custom Warp nudges (build 922)

An unprojected, grid-aligned `layer.warp` mesh with a whole-pixel offset preserves stored raster and linked pixel-mask samples. The linked vector path follows the layer. [Qualification](SOURCE_PUBLICATION_922.md).

### Unlinked vector masks during Warp (build 921)

`layer.warp` keeps an unlinked vector mask in document coordinates on supported RGB pixel layers and Smart Objects. Editable Smart Object Warp with a vector mask requires native archive version 120. [Qualification](SOURCE_PUBLICATION_921.md).

### Circular Arch Warp (build 920)

New `layer.warp` Arch settings default to `archGeometry: circular`. Use `archGeometry: legacy` for earlier Photato geometry. An editable circular Arch Smart Object requires native archive version 119. [Qualification](SOURCE_PUBLICATION_920.md).

### Continuous Warp preview (build 919)

The native workspace finishes preview frames while accepting newer controls. `layer.warp` still prepares and commits the requested Warp settings through the shared edit implementation. [Qualification](SOURCE_PUBLICATION_919.md).

### Regional preview for warped Smart Objects (build 918)

Free Transform on supported warped Smart Objects renders the visible region during native interaction. The geometry command still commits the full document through the existing transaction. [Qualification](SOURCE_PUBLICATION_918.md).

### Export older rotated feathered masks (build 917)

PSD export uses the native PSD writer for eligible earlier documents that store the linked rotation as metadata. The mask keeps its Feather property and can be written to PSD or PSB. [Qualification](SOURCE_PUBLICATION_917.md).

### Grid-aligned linked raster masks (build 916)

Photato `layer.transform` shares the native grid-aligned mask transform and retains eligible linked mask samples after rotation. The mask keeps its Feather property and can be written to PSD or PSB. [Qualification](SOURCE_PUBLICATION_916.md).

### Paged linked raster mask scaling (build 915)

Photato `layer.transform` uses the native paged Bicubic sampler for eligible linked RGB8 masks. The mask keeps its Feather property and can be written to PSD or PSB. [Qualification](SOURCE_PUBLICATION_915.md).

### Linked feathered raster mask scaling (build 914)

Photato `layer.transform` uses the same Bicubic grid as native Free Transform for eligible linked RGB8 masks. The mask keeps its Feather property and can be written to PSD or PSB. [Qualification](SOURCE_PUBLICATION_914.md).

### Mapped viewport crops (build 913)

The Photato transform API and native viewport share the mapped tile-row crop. The existing state and transform fields apply. [Qualification](SOURCE_PUBLICATION_913.md).

### Free Transform viewport performance (build 912)

Close previews use the same visible-region sampler and row-copy path for desktop and Photato API transforms. The existing transform requests and preview response fields apply. [Qualification](SOURCE_PUBLICATION_912.md).

### Masked Free Transform preview (build 910)

The Photato layer collection state can report a `previewRegion` for eligible masked rasters, groups and resolved undeformed Smart Objects. The transform and state fields remain compatible with build 909. [Qualification](SOURCE_PUBLICATION_910.md).

### Close Free Transform preview (build 909)

Photato `layers.transform` reports the current document-coordinate preview rectangle as `previewRegion` in the layer collection state. The value is null when the editor has no regional frame. The native editor and authenticated edits use the existing commit path. [Qualification](SOURCE_PUBLICATION_909.md).

### Sparse Bicubic layer scaling (build 908)

Photato `layer.transform` accepts the existing affine delta and commits it through the native raster engine. The shared sampler also accepts eligible edited sparse RGB8 layers with a visible implicit fill at the maximum extent. Authentication, revision validation and Undo retain their existing behavior. [Qualification](SOURCE_PUBLICATION_908.md)

### Bicubic layer scaling (build 907)

Photato `layer.transform` accepts the existing affine delta and commits it through the native raster engine. Eligible positive axis-aligned RGB8 scales with a whole-pixel origin use separable Bicubic sampling. Authentication, revision validation and Undo retain their existing behavior. [Qualification](SOURCE_PUBLICATION_907.md)

### Whole-pixel raster moves (build 906)

Photato layer.move and layer.transform use the same commit path as the native layer commands. Whole-pixel transform deltas preserve editable raster and component samples. Blur More handles whole-pixel offsets in older files through the same raster engine. Adobe-compatible operations already bound to these native commands inherit the same behavior. No REST routes or request fields were added. [Qualification](SOURCE_PUBLICATION_906.md)

### Saved alpha with layered PSD and PSB (build 905)

Desktop Open and the supported document import routes share the decoder for merged transparency followed by saved alpha. The PSD and PSB encoders preserve the named transparency metadata when writing saved channels. [Qualification](SOURCE_PUBLICATION_905.md)

### Blur More (build 904)

Use `filter.apply` or `smartFilter.set` with `blurMore`. The operation takes no filter settings. The PSD and PSB interchange list includes Blur More, and the local Adobe-compatible Execute Actions endpoint accepts `blurMore` and `$BlrM`. Both interfaces use the same RGB8, RGB16 and RGB32 pixel operation and keep compatible Smart Filter stacks editable. The native capabilities document advertises `largeBlurMore`, the three supported RGB depths and `integerOffsetRasterSelection`. The RGB raster command can sample beyond the canvas and apply a selection where the resulting layer storage stays within the 300,000-pixel axis limit. [Qualification](SOURCE_PUBLICATION_904.md)

### Blend If ranges in Layer Style

`layer.style` accepts `style.blendIf` and `layer.style.patch` accepts `patch.blendIf`. Use `gray`, `red`, `green`, or `blue`. Each channel can set `thisLayer` and `underlyingLayer` independently. Set `blackStart`, `blackEnd`, `whiteStart`, and `whiteEnd` to ascending integers from 0 to 255. The defaults are `0, 0, 255, 255`. Use `null` to clear one channel or the whole setting. Other channels are preserved by a patch. Non-RGB documents and unsupported layer combinations reject the edit before it commits.

Built-in RGB adjustments can use the same ranges. Their ranges mix adjusted color into the composite while preserving the backdrop alpha. Native document transfers use archive version 127 and the Actions library uses version 83 when it contains ranges. Editable PSD and PSB use the existing Photoshop layer blending-ranges record. The native values are available in the layer style response. Use Photato’s native style commands for direct Blend If edits.


### Knockout in Layer Style

Use `layer.style` with `style.knockout` to replace a style, or `layer.style.patch` with `patch.knockout` to update the mode in place. The allowed values are `shallow`, `deep`, and `none`. A patch with `null` also clears the mode. Undo, Redo, canvas preview, and exports use the same style. Knockout works in eligible RGB pixel and vector layer contexts. The authenticated capability field `layerStyles.knockout.blendModes` reports the `rgb8`, `rgb16` and `rgb32` lists. These lists are shared with the native style validator. Normal RGB8, RGB16 and RGB32 layers support Knockout with a non-default `blendIf` on the same layer. The capabilities response lists the supported mode, depths and ranges in `layerStyles.knockout.combinedBlendIf`. The combination requires Normal and a layer without active effects.

Native transfers use archive version 128 when the document contains an active Knockout. The Actions library uses version 84 for actions that store the mode. PSD and PSB store Knockout in the layer’s `knko` block. Adobe-compatible layer manifests report `blendOptions.knockout` as `none`, `shallow`, or `deep`. Use Photato’s layer-style endpoints for direct Knockout edits. [Adobe v2 manifest](https://developer.adobe.com/firefly-services/docs/photoshop/guides/photoshop-v2/manifest-response-reference)
