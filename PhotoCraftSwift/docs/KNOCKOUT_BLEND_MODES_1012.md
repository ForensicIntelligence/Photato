# Knockout with other blend modes

December 1, 2026

Photoshop 27.2.0 wrote 48 primary and 48 holdout references from project-authored 64-by-64 PSDs. The primary matrix compared Normal, Multiply, Screen, Overlay, Linear Dodge, and Color with a clear knockout target, a Shallow Pass Through entrance, and a Deep Background. Six RGB32 Screen and Overlay inputs were rejected at open. Their error messages and authored sources are preserved. The holdout covers partial opacity at the Pass Through entrance, a transparent Deep target, and grouped clipping. It uses different opacity and fill values.

For clear targets, all 13 non-Normal primary cases matched their Normal controls at every stored sample. All 26 grouped non-Normal cases differed from their Normal controls. Those two observations separate the knockout boundary from the current composite as the blend input.

An independent arithmetic probe matched all 20 opaque-target files for Multiply, Screen, Overlay and Linear Dodge at the sampled depths. RGB8 and RGB16 Multiply, Screen and Overlay round the mode’s result before interpolating by Fill Opacity. Linear Dodge scales the source by Fill before adding it and clipping at integer depth. RGB32 Multiply forms a fused source multiplier and then multiplies the backdrop. RGB32 Linear Dodge uses a fused source contribution with the backdrop. The same opaque recipes matched 10 non-Normal grouped clipping holdouts, retaining the base layer’s coverage.

The partially transparent Shallow path needs more work. The closest integer Multiply, Screen and Overlay alternatives matched 3,310 to 3,440 of 4,096 pixels per case. Alpha often matched independently of the RGB mismatch. The remaining tests will distinguish the order of interpolation and rounding around fractional backdrop alpha. RGB32 Color and the other combinations remain unqualified.

The primary comparison script initially misidentified the Normal control for Linear Dodge because the mode name contains a hyphen. The repaired lookup uses the explicit depth field to find the control. Both logs are preserved with the capture receipts. The updated RGB32 probe also preserves the opaque-stack alpha value before testing alternative Multiply formulas.

The study uses saved PSD pixels and an independent decoder. The arithmetic is exploratory and has yet to be integrated into the editor and API. [Adobe Knockout reference](https://helpx.adobe.com/photoshop/desktop/create-manage-layers/apply-layer-effects/create-texture-effects-with-knockout.html)


A second capture isolated the Fill stage with a full-strength opaque source over a backdrop spanning every alpha byte. Photoshop saved 32 layered references and 32 single-layer Merge Visible copies. The copies expose straight RGB samples. The layered and merged composites agree. The experiment proved an exact two-stage integer formula for Multiply, Screen, Overlay, and Linear Dodge. It prepares the blend at full backdrop coverage and then mixes in the remaining source color. RGB8 rounds the uncovered source ratio before taking its complement. The isolated RGB32 Multiply and Linear Dodge references match when the alpha stage uses reciprocal-expanded Fill and the blend stage uses the canonical Fill fraction.

The 1012 editor draft now uses these operations in the shared Knockout renderer and the grouped-clipping path. The native style validator and optional API derive available blend modes from the same depth-specific list. Existing native archive and Actions versions cover the extra contexts. The Adobe manifest uses its existing `blendMode` and `knockout` fields. Regressions compare 104 Photoshop references, including regional previews and holdout PSD/PSB saves, and cover the native and API edit paths. These tests are running. Color mode and the six Photoshop-rejected RGB32 combinations remain study inputs.


The first integrated Apple Silicon Debug run found one stored-byte difference in the new references and differences in two existing RGB32 fill-zero fixtures. A standalone Swift comparison traced the new difference to Multiply on a sampled zero-alpha backdrop at pixel (0, 16). Photoshop’s straight blue sample is one floating-point step below the source there. The renderer now distinguishes a sampled transparent pixel from an absent knockout target, preserving the sampled-color blend arithmetic. It retains the existing interpolation at zero Fill. The new editor/API workflow initially used an incorrectly ordered group fixture. The test setup now puts each child before its group in the canonical layer sequence. The expectations, fixtures, and first-run logs are preserved.

The palette capture also produced 56 additional layered and merged Photoshop references. They cover the remaining integer modes and the RGB32 modes Adobe lists for HDR. The first comparison matched several additional modes and identified fill-specific arithmetic for some others. The palette captures remain independent research inputs for a subsequent expansion.


The second Apple Silicon Debug run passed all 104 new reference comparisons and the 51 original references, including the viewport and editable-save checks. The new workflow test reached the editor and both API interfaces. Its remaining assertion inspected the group at the end of the layer list. The third run locates the original layer by UUID and verifies the depth-specific mode lists through the authenticated capabilities route. The first-run shell helper also attempted to assign zsh’s reserved `status` variable after the failing imaging suite. The original editor/API test log came from a separate invocation of that same binary. The later launcher uses a dedicated result variable.


The final Debug run passed five selected tests on Apple Silicon and translated Intel. Both architectures matched all 155 Photoshop files across the two suites, including reopened PSD/PSB holdouts and region comparisons. The workflow verifies the editor preview and commit, matching authenticated edits and Undo, Adobe-compatible manifest data, and the published mode capability at each depth. The production executables are byte-identical to the preceding Debug attempt on each architecture.

A standalone Swift replay renders a 28-by-28 region near the far edge of a sparse 300,000-by-300,000 document. Multiply and Linear Dodge at three depths match all 4,704 pixels from the same artwork on a small canvas on each architecture. Each regional result allocates one tile. The first probe failed to compile because the new Surface initializer arguments were reversed. Its corrected invocation used the same production binaries. Full-canvas performance for these styles remains open.

The optimized qualification uses 10,596 pinned inputs and includes both new test methods. The public release remains on the previously qualified checkpoint while the optimized and Universal gates run.

Both optimized architectures passed all 1,102 selected tests for 1012. Later full Fill Opacity references exposed RGB32 differences in Multiply and Linear Dodge outside that test matrix. This draft was held back from publication and the corrections continue in 1013. [Endpoint record](KNOCKOUT_PALETTE_1013.md)
