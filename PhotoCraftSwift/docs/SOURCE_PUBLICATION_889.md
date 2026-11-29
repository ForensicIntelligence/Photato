# Copy Lens Blur with Subject Focus

Copy Selected Edit Settings and RAW filmstrip synchronization now offer Focus on Subject under Lens Blur. Selecting it uses local subject detection on each recipient and calculates a focus range from that photo's own depth. The other optical controls and the recipient's brush refinements survive. Copying the group with Focus on Subject off continues to copy the manual focus range.

The authenticated `cameraRaw.settings.copy` and `raw.settings.copy` accept `focusOnSubject: true` with the Lens Blur group. The returned portable `lensBlur` record carries the request to paste, without a donor depth map. `raw.synchronize` also accepts the option with a source layer and explicit groups. If a recipient has no detectable subject or usable subject depth, synchronization reports the failure before it commits the batch.

The Focus on Subject control follows Adobe’s published Lightroom Classic behavior for Lens Blur copy and paste. Direct Camera Raw interaction and comparison of final output against Photoshop remain open.

## Verification

The native Xcode Debug build passed with the existing development build flags. All 15 focused tests passed. They include seven core and imaging tests, five Lens Blur workflows, and three mask-transfer regressions. The two-recipient RAW batch landed on opposite depth bands. A missing subject in the second recipient returned an error and left the entire document and its history intact.

The supplied Photato illustration was pasted with adaptive focus using Apple Vision and the optional local Depth Anything V2 Small model. Depth estimation produced 518 × 392 values. The focus interval moved from 0.72–0.94 to 0.016–0.323. It included 5,464 of 6,013 high-confidence subject samples. The donor interval included none. The rendered output changed.

The test suite exercises the desktop models and API paths. Live interaction with the new controls and exact Adobe comparison remain open.

[Adobe Lightroom Classic Lens Blur](https://helpx.adobe.com/lightroom-classic/desktop/process-and-develop-photos/lens-blur.html) · [Adobe Camera Raw Lens Blur](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/sharpening-and-noise/lens-blur.html)

The native Debug build and 15 focused checks passed. All 685 selected optimized checks passed on each architecture, including 89 recent checks. The Intel tests ran under Rosetta. The Universal macOS 14+ ZIP passed signature, extraction and both launch checks. It contains 104,845,040 bytes with SHA-256 `37b1b3c7f00bf19b2e75a886e7d850a6066382c0fcb85e8a5400b20555d63718`.

**Development progress.** 24d 2h 30m 34s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Package and test receipts](SOURCE_PUBLICATION_889.json).
