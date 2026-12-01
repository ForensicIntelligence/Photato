# Blend If development verification

December 1, 2026

Build 1009 reads and writes Gray, Red, Green, and Blue blending ranges in editable PSD and PSB files. The native Blending Options sheet has separate ranges for This Layer and Underlying Layer, keyboard-entry fields, sliders, and a reset for the selected channel. The Layers filter detects active ranges. The authenticated `layer.style` and `layer.style.patch` commands edit the same data, and the document response returns the active values. Native archives use version 127 and Actions libraries use version 83 when they contain Blend If settings.

The Apple Silicon and Intel Debug tests each opened 49 project-authored documents saved by Photoshop 27.2.0. Both architectures produced the same comparison results. All samples matched in 46 files. Across the whole set, 197,466 of 200,704 pixels matched in every saved channel, including alpha. The remaining three files had both ranges active over a translucent layer. The RGB32 comparisons below qualify coverage on a clear backdrop. Other RGB32 compositing cases still need sample-level qualification. The comparison covers these test documents and gives no project-wide accuracy estimate.

Five portable regression fixtures pin the editable layer records and saved Photoshop composited samples. Tests also exercised partial-region rendering, native archive and PSD/PSB round trips, malformed range records, an aligned sparse 300,000 × 300,000 document, and native and authenticated editing. The direct Mac walkthrough opened Blending Options from the Layer menu, found the imported Gray controls, changed Black End from 104 to 112 by keyboard, and confirmed that Escape restored 104.

In a separate Photoshop experiment, eight posterize adjustment files tested This Layer and Underlying Layer against opaque and translucent artwork. The saved alpha matched the original in every file. The observed This Layer tones came from the adjusted RGB. For the opaque combined case, all 4,096 pixels matched when the source gate was applied first and a rounded product of underlying gate and layer opacity was applied to that result. Translucent adjustment results still differed. The follow-up below adds the adjustment renderer. Effects, Pass Through folders, independent clipping bases, and non-RGB ranges still need implementation and qualification.

[Adobe blending options](https://helpx.adobe.com/photoshop/desktop/create-manage-layers/apply-layer-effects/use-advanced-blending-options.html) · [Photoshop file format](https://www.adobe.com/devnet-apps/photoshop/fileformatashtml/#50577409_19840)

## Adjustment layers and deeper color comparisons

Built-in RGB adjustment layers now evaluate This Layer against the adjusted, unblended color and Underlying Layer against the existing composite. Their Blend If coverage changes color while preserving the backdrop alpha. The desktop sheet and native style API use the same layer transaction. The native walkthrough opened a Photoshop Posterize adjustment and displayed the imported endpoints, including This Layer Black End 94 and Underlying Layer Black End 80. The automated workflow verified preview, commit, and HTTP editing. The computer-use session reset before the manual Cancel check finished.

Across 16 RGB8 and RGB16 Photoshop Posterize files, every alpha sample matched. Ten files matched in every saved channel. The combined result was 64,586 of 65,536 pixels exact. The six remaining mismatches all involve an active Underlying Layer range over translucent content. Exact RGB compositing of that combination remains open. Adjustment clipping bases and source-specific adjustments require separate support.

Four RGB32 documents use Gray and Red ranges, colored input, and values just outside split endpoints. Photato matched all 16,384 saved Float32 alpha words on Apple Silicon and Intel. The renderer uses a rounded green luminance product followed by fused red and blue products. Split endpoints extend by one 32,768th before interpolation. The RGB32 PSB test preserved the editable range and its resulting alpha. Full RGB32 color output over partially transparent or opaque artwork remains a separate comparison.

The adjustment holdout exposed a shared RGB16 Posterize bin error at exact boundaries. Dividing by the 32,768-unit working range corrected it. Four Photoshop documents without Blend If, using 4, 5, 7 and 13 levels, then matched all 49,152 RGB channel words. The RGB8, existing PSD, Threshold, and editor/API regressions also passed on both architectures. In the broad raster Blend If set, the previous 46 of 49 files and 197,466 of 200,704 exact pixels were preserved.

The focused checks preceded the optimized release run. The recorded regressions describe the measured cases. They leave the overall project estimate at 55%.

## Translucent integer layers

Both ranges on a Normal RGB8 or RGB16 pixel layer now preserve the intermediate source composite. The underlying range and layer opacity determine how much of that intermediate is mixed back into the backdrop. The integer renderer rounds the two alpha contributions separately before calculating the color weight. This ordering fixes the three residual raster cases above.

All 49 initial RGB8 and RGB16 raster files now match the saved Photoshop composites in every channel. The 12 independent translucent holdout files also match, covering varied source pixels, source alpha and layer opacity with Gray and RGB ranges. The two groups contribute 249,856 exact pixels. RGB8 and RGB16 adjustments now recover their straight-color interpolation weight from the rounded fraction of backdrop alpha. This fixed the six adjustment cases above. All 65,536 pixels in the 16 Posterize workflow references match in every channel.

The focused rerun passed 29 checks on each architecture, including layered PSD and PSB import and export, native and HTTP edits, the RGB32 alpha matrices and the independent RGB16 Posterize boundaries. RGB32 combined ranges over translucent content remain open. These cases leave the overall project estimate unchanged.
