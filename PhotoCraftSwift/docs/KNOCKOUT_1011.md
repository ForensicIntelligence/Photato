# Layer Knockout development log

December 1, 2026

The 51 project-authored PSDs in the test suite cover Shallow and Deep with a locked Background, a regular opaque lower layer, and a partly transparent lower layer. The matrix also covers Pass Through and isolated groups, grouped clipping, and different layer and fill opacities at RGB8, RGB16, and RGB32. Photoshop 27.2.0 saved each reference. An independent decoder and standalone Swift program reproduced all 208,896 saved pixels on both architectures before editor integration.

The editor adds a native Knockout picker under Advanced Blending, plus a searchable Help article. The shared renderer carries group entrance and Background boundaries through composition. The grouped clipping path blends the knockout in the clipping base’s straight colour and preserves that base’s coverage. Opacity detection uses the full source raster so a regional preview uses the same RGB32 arithmetic as the full output. Native archive version 128 and Actions version 84 keep the mode editable. PSD and PSB use the three-mode `knko` block.

The first integrated Debug run matched all 48 active Knockout references. The three neutral controls revealed that including a zero-fill raster in the flat Normal compositor selected a different arithmetic path for the lower layers. The renderer now omits zero-fill style-only layers from that path when they contribute no pixels. The original reference data and assertions are preserved.

The second integrated Debug run matched all 51 Photoshop composites at stored sample precision on Apple Silicon and translated Intel. It also checked regional output and 12 editable holdouts through both the PSD and PSB write and read paths. The native workflow test checked preview, Cancel, commit, Undo and Redo, Actions recording, advanced layer filtering, and authenticated HTTP patch and clear. The 33 related Debug regression tests on each architecture covered Adobe-compatible document manifests, advanced styles, Blend If, and RGB32 composition.

The running native Debug app opened an owned PSD with Shallow selected. The accessible popup exposed None, Shallow, and Deep. Down and Return selected Deep, Escape cancelled back to Shallow, OK persisted Deep, and Command-Z restored Shallow. The archived fixture used for the walkthrough stayed byte-identical.

The Adobe-compatible response includes the documented `blendOptions.knockout` field. Direct editing is available through Photato’s `layer.style` and `layer.style.patch` commands. Adobe's v2 manifest and maintained request schema were checked independently.

Optimized qualification passed on both architectures. The signed Universal ZIP and extracted signature were checked. The comparisons cover the recorded fixture and workflow scope. Non-Normal modes, combinations with active effects or Blend If, independent clipping, wider nesting, frames and masks, and maximum-size canvas performance require separate evidence.

The first optimized build compiled for both architectures. Apple Silicon passed six of the seven Mask Removal workflow tests. The seventh asserted that the Actions library stopped at version 83. The shared test expectation in `AutomationTests.swift` now checks version 84. Blend If keeps version 83, and downgrading a Knockout action to 83 still fails as tested. All runtime source and reference files from the first optimized build remain unchanged. The original logs, input list and source differences are retained. A second optimized run uses a new source receipt and the updated Actions assertion.

[Adobe Knockout](https://helpx.adobe.com/uk/photoshop/using/knockout-reveal-content-layers.html) · [Adobe v2 manifest](https://developer.adobe.com/firefly-services/docs/photoshop/guides/photoshop-v2/manifest-response-reference)


The first and second optimized Photato executables have identical SHA-256 values on both architectures. The repaired test executables are separate. The ARM and translated Intel focused suites passed after the Actions expectation was corrected, and the broader qualification also passed.

Both optimized architectures passed 1,100 selected checks. The Knockout matrices matched every stored composite sample in 51 owned Photoshop files, covering 208,896 pixels per architecture. Twelve holdouts passed editable PSD and PSB round trips.
