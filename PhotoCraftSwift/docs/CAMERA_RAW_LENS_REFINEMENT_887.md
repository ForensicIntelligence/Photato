# Camera Raw Subject Focus and refinement

Subject Focus reuses the existing on-device Apple Vision subject detector. It samples known depth under the visible subject, limits outliers by weighted percentiles, and moves the focus band in the uncropped source coordinate space. RAW orientation and crop are accounted for separately from rendered RGB and Smart Filter inputs.

The Lens Blur panel adds Focus and Blur refinement brushes with Amount, Size, Feather, Flow, and Auto Mask. The native canvas displays the active stroke as it is painted. The renderer applies ordered strokes at the source resolution, preserves alpha, and keeps the original depth samples. Reset Refinements clears all strokes in one local undoable edit. Native archive version 117 protects edits containing saved refinement strokes. A document using the original depth recipe alone still requires version 116.

The authenticated Camera Raw depth command accepts Subject Focus, one refinement stroke, and a reset of refinements. The calls return an updated recipe. Submission through the normal edit route commits document changes. Subject detection uses the current shared document revision and can use an RGB layer, a Smart Filter input, or the original RAW sensor layer.

## Qualification

The native Xcode Debug build succeeded using the existing local build flags. Seven core and imaging checks and two authenticated HTTP workflows passed. The new cases cover subject selection and rotated coverage, crops without visible subject depth, compact brush support, alpha, ordered Focus/Blur edits, editable 116 and 117 archives, byte-identical dense and file-backed refinement output, and matching native and HTTP recipes for Subject Focus, refinement, and reset.

The supplied Photato illustration was also run through the actual Apple Vision foreground detector and the optional local Depth Anything model. The focus range kept 5,464 of 6,013 high-confidence foreground samples in focus. The median relative depth was 0.131 for foreground samples and 0.923 for background samples. The 1,024 × 1,024 illustration produced a 518 × 392 depth map. The optical rendering changed the image.

Two independently generated HEIC charts recovered five depth bands each. For four active optical settings on each chart, all 122,880 pixels in the selected band retained their original RGB16 values. Out-of-focus bands responded to amount and aperture. The RGB16 comparison decoder also preserved every word of a synthetic packed PNG test.

Corresponding Adobe reference exports and a live desktop check of refinement painting and visualization remain outstanding.

[Adobe Camera Raw Lens Blur](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/sharpening-and-noise/lens-blur.html)
