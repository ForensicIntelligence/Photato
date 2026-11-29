# Camera Raw Lens Blur settings transfer

Camera Raw adds Lens Blur to Copy Selected Edit Settings and the RAW filmstrip’s Synchronize Settings dialog. The group starts unchecked. It transfers Blur Amount, Bokeh, Cat Eye, Bokeh Boost, and the manual focus range. Each photo retains its own depth map and refinements. A recipient with no depth can use the configured on-device model on supported Macs. Eligible RAW originals can also supply aligned device depth. If a recipient cannot supply depth, the paste reports the error and a RAW batch leaves all recipients as they were.

An explicit copy of the Lens Blur group from a photo with no Lens Blur clears the effect when pasted. Selecting other groups leaves destination Lens Blur alone. RAW filmstrip changes have one Undo step, and original files remain intact until the existing Save Settings or Done workflow writes them.

## Automation

`cameraRaw.settings.copy` accepts `"Lens Blur"` in `groups`. It returns the six portable controls under `recipe.lensBlur` when the effect is present. The recipe omits donor depth and brush data. `cameraRaw.settings.paste` prepares destination settings, which the caller can commit with the normal Camera Raw filter command.

`raw.settings.copy` returns the same portable field. To apply it, pass the recipe fields with `targetLayerIDs` to `raw.synchronize`. A request using `sourceLayerID` derives the portable controls from that source layer. All targets are prepared before a single history entry commits the batch.

## Qualification

The native Xcode Debug build passed with the existing development build flags. Seven core and imaging tests, four native and authenticated Lens Blur workflow tests, and three existing mask transfer regressions passed. The Lens Blur cases verify that settings transfer leaves recipient depth, brush refinements, orientation, and unrelated adjustments intact. They also cover clearing Lens Blur, invalid recipes, unavailable local depth, atomic RAW history, and preservation of the original DNGs.

A local Apple Depth Anything V2 Small Core ML run estimated a fresh 518 × 392 depth map for the supplied 1,024 × 1,024 Photato image when the destination lacked depth. The pasted focus range and aperture survived and the rendered output changed.

The draft covers manual focus range transfer. Per-recipient Subject Focus as a copy option and direct Adobe Camera Raw comparison remain open. The native Debug build and 14 focused checks passed. All 684 selected optimized checks passed on each architecture, including 88 recent checks. The Intel tests ran under Rosetta. The Universal macOS 14+ ZIP passed signature, extraction and both launch checks. It contains 104,819,477 bytes with SHA-256 `3cdb4822045101d1c3a1ceeb7d7ccd6e1ae246e3504240e1452059d33bc04a03`.

[Adobe Camera Raw settings](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/camera-raw-settings.html) · [Adobe Lightroom Classic Lens Blur](https://helpx.adobe.com/lightroom-classic/desktop/process-and-develop-photos/lens-blur.html)

The first Adobe Camera Raw neutral HEIC comparison had zero exact RGB pixels out of 614,400 at 16-bit sRGB. This measures source decoding before Lens Blur. A separate native VideoToolbox prototype lowered the mean RGB16 difference from 241.44 to 33.76 on the same chart. Exact pixels remain below the 99% acceptance floor. Matched Adobe exports with Lens Blur enabled and manual desktop validation of the refinement brushes remain open.

**Development progress.** 24d 2h 18m 51s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Package, imaging and test receipts](SOURCE_PUBLICATION_888.json).
