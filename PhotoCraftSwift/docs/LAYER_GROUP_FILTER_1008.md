# Group and Advanced Blending filters

December 1, 2026

An owned Photoshop 27.2.0 RGB8 document measured 128 × 96 pixels. It contained three root folders, including an empty one, one nested folder, four grouped pixel layers, and four ungrouped pixel layers. In Group mode Photoshop excluded the four root pixel layers and included hidden children and empty folders. The root disclosures opened and closed together. A nested disclosure could close independently of the root folders. Clicking Beta Child selected the child. Collapsing the root siblings selected Beta Folder.

The Advanced Blending test started with a Normal layer, a Multiply layer, a layer with 63% opacity and one with 72% fill. None matched until an advanced option changed. Disabling Blend Clipped Layers as Group, enabling Blend Interior Effects as Group, excluding Red, and disabling Transparency Shapes Layer each made its target match. No Adv. Blending returned the remaining layers through closed folders. Restoring Transparency Shapes Layer removed that layer from the match.

The project-authored fixture `Tests/PhotoCraftAppTests/Fixtures/Adobe-Layers-Filter-1008.psd` preserves the three compatible advanced options and all twelve named layers. Its SHA-256 is `f6bf55cc05bdca9afed6fd2407c122e3990b168a6554f9820e979d3fd9fd737a`. Photoshop saved the fixture from the owned test document. The extended fixture with the unsupported Transparency Shapes Layer change remains local.

Photato uses the shared document filter for both the native controls and the authenticated API. Group mode respects the existing document disclosure state. It moves a selection hidden by a collapse to a visible ancestor. Other attribute filters can expose matches through closed folders. The first cross-format test exposed duplicate-generation paths for imported blend records. The writer uses the existing pass-through for interior and mask-effect flags and emits the RGB channel-restriction block from the editable style alone. Clearing the exclusions removes the block on both PSD and PSB export.

Complete rendering of the retained flags, Blend If, knockout and the disabled Transparency Shapes Layer setting remain open. Artboard-specific Group interactions and broader nested-sibling cases need more behavior measurements.

[Adobe’s description of the blending options](https://helpx.adobe.com/photoshop/desktop/create-manage-layers/apply-layer-effects/use-advanced-blending-options.html)

## Local verification

The Apple Silicon Debug run passed all 36 native and HTTP workflow tests and all eight channel-blending tests. Both Xcode Debug architectures built and their signatures verified. The editable round-trip test opened the Photoshop PSD, preserved filter membership across the native archive, PSD and PSB, and confirmed the restriction remained cleared after exporting both Photoshop formats.

The isolated signed Apple Silicon build opened the owned PSD in a 1380 × 952 window on macOS 27.2.1. The native picker showed Group, the list hid ungrouped pixel layers, sibling disclosure opened together, and collapsing a selected child moved selection to its folder. The Advanced Blending predicate and inverse passed the automated native and authenticated checks. Its manual picker walkthrough stopped after the computer-use session reset.

The first development compiler runs hit the existing Swift Debug stack fault. The Debug XCTest retry used the documented workaround for that compiler pass. The optimized build used the normal compiler settings. Apple Silicon and Intel each passed all 1,067 selected checks. The signed Universal download was extracted, verified and launched for both architectures.
