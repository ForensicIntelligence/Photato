[Latest entries](../DEVELOPER_DIARY.md) · [Archive index](README.md) · [Previous page](part-09.md) · [Next page](part-07.md)

## 2026-11-20 — Step 687 — Keep Pattern Overlay editable in PSD and PSB

Photato now opens and saves supported Photoshop Pattern Overlays as editable layer effects with embedded tiles.

The Photoshop-authored document retained all 13 layers, six editable overlays, and all 196,608 merged RGB bytes in unchanged PSD and PSB exports. Changes to all six overlays reopened with their revised settings. The four exports were byte-identical across build configurations.

446 of 449 selected tests passed in each configuration, including Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Three failures repeated on build 686 with the same assertions. Both signed macOS 14+ preview slices launched offscreen. The Photoshop color comparison covers the authored linked Normal overlays at 200% and 50% opacity. The existing style renderer still limits canvas area to 8,388,608 pixels. Other blend modes, rotated and fractional placement, and live Photoshop 2026 reopening require further comparison.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-687) · [Details](../PhotoCraftSwift/docs/EDITABLE_PATTERN_OVERLAY_687.md).

## 2026-11-20 — Step 686 — Match sampled Photoshop legacy pattern scales

Legacy RGB8 shape patterns now use rounded half-size tiles and quantized corner interpolation in supported cases.

At 25%, 50%, 56%, and 200% the regenerated layer colors matched all 9,309 sampled opaque interior pixels per case. Four other pattern-placement cases matched the same number of pixels each. The edited and untouched exports were byte-identical across build configurations. The native saves and both Photoshop formats reopened with editable patterns.

All 351 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both signed macOS 14+ preview slices launched offscreen. The comparisons cover the authored tiles and placements. Rotated and transparent tiles, odd-size reductions, other depths, and full shape-edge output still require comparison. Preparing a synthetic 4,000 × 4,000 sparse tile at 25% took 0.75 seconds on this test Mac. Live Photoshop 2026 reopen remains unverified.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-686) · [Details](../PhotoCraftSwift/docs/LEGACY_PATTERN_SCALING_686.md).

## 2026-11-20 — Step 685 — Improve RGB8 shape opacity and legacy pattern placement

Plain Normal RGB8 shape layers round effective and accumulated alpha at each layer. Supported legacy pattern shapes retain editable phase and the original reference point in PSD and PSB.

All 310 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the signed macOS 14+ preview launched offscreen. Scaled pattern repaint at 200%, 56%, and 25% still differs. Independent sampling matched the 200% fixture with a half-pixel coordinate shift and the 25% fixture with two rounded 2 × 2 reductions. Masked, styled, transformed and other depth or blend cases have separate acceptance requirements. Reopening in a live Photoshop 2026 session remains unverified.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-685) · [Details](../PhotoCraftSwift/docs/SHAPE_EDGE_COMPOSITING_685.md).

## 2026-11-20 — Step 684 — Keep patterns and straight lines editable in PSD and PSB

Supported RGB8 and RGB16 PSD and PSB shape layers keep their embedded pattern fills and strokes editable. Arrowless straight lines retain their endpoints and weight.

All 302 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the signed macOS 14+ preview launched offscreen. The regenerated merged preview differs in 331 color-channel bytes across 224 antialiased pixels, with a maximum difference of 1 in RGB and exact alpha. The 56% polygon pattern sample supports a document-origin phase. Its scaled sampling still differs. The 60° gradient diagnostic did not establish a universal half-pixel placement correction. Arrowheads and live Photoshop 2026 reopen and repaint checks remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-684) · [Details](../PhotoCraftSwift/docs/EDITABLE_SHAPE_PATTERNS_684.md).

## 2026-11-20 — Step 683 — Keep shape gradients editable in PSD and PSB

Supported RGB8 and RGB16 shape layers retain their editable gradient fills and strokes in PSD and PSB. An unchanged import keeps its source descriptors and pixel cache.

All 300 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the signed macOS 14+ preview launched offscreen. The original file containing patterned shape paint and the original file containing unsupported pattern layer effects still reject. The derivative fixtures isolate shape metadata and leave pattern paint, line controls, seeded dither and whole-file compatibility open. An equivalent-angle native repaint differed in alpha by up to three 8-bit levels throughout a 32 × 32 interior sample. Its RGB values matched. A separate diagnostic shifted the gradient center by half a pixel and matched all 1,024 alpha samples in that window. Reopening the new files in a live Photoshop 2026 session remains unverified.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-683) · [Details](../PhotoCraftSwift/docs/EDITABLE_SHAPE_PAINT_683.md).

## 2026-11-20 — Step 682 — Render gradients and strokes on large editable cutouts

Gradient, pattern, and stroke paint on a large shape cutout now renders over the visible area. Panning retains the full shape’s paint coordinates and antialiasing.

All 297 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the signed macOS 14+ preview launched offscreen. Gradient and pattern shape paint remain editable in native files. Editable Photoshop file transport for this paint and a live Photoshop comparison are still open. Whole-document materialization uses the available scratch storage. Full editing frame rate remains a separate measurement.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-682) · [Details](../PhotoCraftSwift/docs/BOUNDED_SHAPE_PAINT_682.md).

## 2026-11-20 — Step 681 — Keep the shape exterior attached to the canvas

Moving a cutout now moves its contour while the fill reaches the current canvas edges. Canvas Size and Crop update the exterior, and supported PSD and PSB files retain the editable shape.

All 292 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the signed macOS 14+ preview launched offscreen. The owned live Photoshop comparison timed out. Adobe’s public vector-mask and canvas documentation informed the expected behavior. Exact Photoshop live-shape output, transformed exteriors and very large styled fills remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-681) · [Details](../PhotoCraftSwift/docs/EDITABLE_SHAPE_CANVAS_681.md).

## 2026-11-20 — Step 680 — Subtract the first component of a shape layer

A leading Subtract cuts a hole in the shape layer’s canvas fill. The contour remains editable in Photato and in supported PSD and PSB files.

All 287 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the signed macOS 14+ preview launched offscreen. Sparse full-canvas rendering has been qualified for an integer-aligned solid fill on a 300,000 × 300,000 document without a visible stroke. The exterior currently retains the canvas frame set when it was created. Canvas resizing, moved or rotated exteriors in PSD, large gradients and strokes, and a direct Photoshop comparison of live shape data remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-680) · [Details](../PhotoCraftSwift/docs/SHAPE_SUBTRACTION_680.md).

## 2026-11-20 — Step 679 — Reorder, combine and merge path components

Move selected path components forward or backward, change how they overlap, or merge their closed outlines. Merged vector shapes remain editable in supported PSD and PSB files.

All 263 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the signed macOS 14+ preview launched offscreen. Live Photoshop comparison and Adobe-authored byte equality remain open. Merge requires closed contours and a mergeable overlap region. The unbounded exterior of a leading subtraction on a shape layer remains open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-679) · [Details](../PhotoCraftSwift/docs/PATH_COMPONENT_OPERATIONS_679.md).

## 2026-11-20 — Step 678 — Align and distribute components on an editable path

Select several whole components on one path and align their edges, distribute their centers, or space them evenly. Supported compound shape layers remain editable in PSD and PSB.

All 256 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the signed macOS 14+ preview launched offscreen. Live Photoshop layout comparison, exact Adobe-produced file bytes, arbitrary live origins and shapes outside the supported PSD paint and stroke settings remain open. Native Photato archives retain the edited curves.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-678) · [Details](../PhotoCraftSwift/docs/PATH_COMPONENT_LAYOUT_678.md).

## 2026-11-20 — Step 677 — Isolate a path’s layer while editing

Double-click a selected shape path or vector mask with either path selection tool to isolate its layer in the Layers and Paths panels. Double-click away from the path, turn off layer filtering, or choose another filter to exit.

All 225 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the signed macOS 14+ preview launched offscreen. Live Photoshop comparison and physical Intel and macOS 14 testing remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-677) · [Details](../PhotoCraftSwift/docs/PATH_ISOLATION_677.md).

## 2026-11-20 — Step 676 — Switch between path Warp and Free Transform

Switch between Warp and Free Transform while editing paths, masks or shape contours. The mesh follows later placement changes, and the whole edit applies in one Undo.

All 202 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the signed macOS 14+ preview launched offscreen. Photoshop-authored path output, exact guide and mode behavior in Photoshop, and physical canvas speed remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-676) · [Details](../PhotoCraftSwift/docs/PATH_WARP_SWITCH_676.md).

## 2026-11-20 — Step 675 — Warp editable paths on the canvas

Warp saved paths, vector masks and shape contours in the main canvas. Switch from Free Transform and apply both changes in one Undo. The same edit works in the Photato API and Actions.

All 198 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the signed macOS 14+ preview launched offscreen. Photoshop-authored warp output, switching from edited Warp back to Free Transform, and physical canvas performance remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-675) · [Details](../PhotoCraftSwift/docs/PATH_WARP_675.md).

## 2026-11-20 — Step 674 — Transform editable paths across layers

Select saved paths, vector masks and shape contours across layers and transform them together with Command-T. The Photato API and native Actions support the same atomic edit.

All 192 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the signed macOS 14+ preview launched offscreen. Live Photoshop comparison, native path isolation, and editable Warp for paths remain open. Direct edits to shape contours can replace live primitive controls with editable cubic geometry.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-674) · [Details](../PhotoCraftSwift/docs/CROSS_LAYER_PATHS_674.md).

## 2026-11-20 — Step 673 — Select path anchors with a Direct Selection marquee

Direct Selection now previews and selects anchors inside a dragged marquee. Shift adds to the selection. The same operation is available through the Photato API.

All 186 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the signed macOS 14+ preview launched offscreen. The marquee operates on the active path. Simultaneous path selection across layers and exact Photoshop hit testing, modifiers and cursor comparisons remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-673) · [Details](../PhotoCraftSwift/docs/DIRECT_SELECTION_MARQUEE_673.md).

## 2026-11-20 — Step 672 — Transform selected paths, contours and anchors

Command-T now transforms a saved path, vector mask or shape contour independently of its layer. Select whole contours or individual anchors and apply the same edit through the Photato API or an Action.

All 156 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the signed macOS 14+ preview launched offscreen. Shape contours remain editable as Bézier geometry. A contour edit can replace the live primitive controls. Direct Selection marquee, path selection across layers, path Warp, and live Photoshop comparisons of partial projective transforms remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-672) · [Details](../PhotoCraftSwift/docs/PATH_TRANSFORM_672.md).

## 2026-11-20 — Step 671 — Keep vector masks editable in Perspective and Distort

Perspective and Distort now move linked vector masks with the artwork and keep unlinked masks fixed. Masks remain editable after native, PSD and PSB saves.

All 131 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the signed macOS 14+ preview launched offscreen. The original PDF was placed by Photoshop. Photato applied the reference transforms. Exact Photoshop anchors and pixels, independent Free Transform on a selected path, and vector masks with non-neutral Warp remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-671) · [Details](../PhotoCraftSwift/docs/PROJECTIVE_VECTOR_MASKS_671.md).

## 2026-11-20 — Step 670 — Keep PDF Smart Object perspective editable

Embedded and linked PDF pages keep editable Perspective and Distort placement in PSD and PSB. Photato renders the source PDF at a density suited to the projected detail and retains the saved corners.

All 109 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the signed macOS 14+ universal preview launched offscreen. Photoshop 2026 reported version 27.2.0, then timed out on its read-only document query. The original test PDF was placed by Photoshop. The projected test variants were generated by Photato. Live Photoshop perspective comparisons and maximum dense source capacity remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-670) · [Details](../PhotoCraftSwift/docs/PDF_PERSPECTIVE_670.md).

## 2026-11-20 — Step 669 — Keep PDF Smart Object Warp editable

Embedded and linked PDF Smart Objects retain editable Warp in PSD and PSB. The renderer resamples the original PDF when the Warp magnifies the artwork. The page, crop and layer controls stay editable.

All 88 selected tests passed in Apple Silicon Debug, optimized Apple Silicon and optimized Intel under Rosetta. Both slices of the signed macOS 14+ universal preview launched offscreen. The running Photoshop scripting interface timed out. The independent Photoshop-authored PSD supplies the original PDF page and crop. A Photoshop-authored PDF with Warp, live Adobe rendering comparisons and full dense PDF capacity remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-669) · [Details](../PhotoCraftSwift/docs/PDF_SMART_OBJECT_WARP_669.md).

## 2026-11-20 — Step 668 — Wrap editable Smart Objects around a cylinder

Cylinder Warp curves artwork around a product mockup in the native Warp sheet. PSD and PSB keep the editable shape when a Smart Object is reopened, replaced or relinked.

All 134 selected tests passed in Apple Silicon Debug, optimized Apple Silicon and optimized Intel under Rosetta. The prior Intel RGB32 difference reproduced in a separate run. Both slices of the signed macOS 14+ universal preview launched offscreen. The installed Photoshop document query timed out. The Cylinder renderer uses published measurements. A Photoshop-authored Cylinder PSD, live mouse interaction and byte-identical Photoshop rerendering remain unverified.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-668) · [Details](../PhotoCraftSwift/docs/CYLINDER_WARP_668.md).

## 2026-11-20 — Step 667 — Keep Smart Object Warp editable in PSD and PSB

PSD and PSB now reopen supported Smart Object Warp presets, cubic meshes and nonuniform split grids as editable settings. Relinking a missing original restores its live Warp.

1,537 selected tests passed in Apple Silicon Debug, optimized Apple Silicon and optimized Intel under Rosetta. One additional RGB32 test passed on Apple Silicon and reproduced the prior Intel result. Both slices of the signed macOS 14+ universal preview launched offscreen. The installed Photoshop document query timed out. Unchanged saved samples and Photato-regenerated pixels were checked separately. An independent reader compared the encoded merged image planes in both outputs against Photoshop’s stored preview. In each format, 24 of 1,048,576 component bytes differ by one level, including three alpha bytes. Live Photoshop rerendering, Cylinder, PDF Warp and pre-Warp reconstruction of saved pixel masks remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-667) · [Details](../PhotoCraftSwift/docs/EDITABLE_SMART_OBJECT_WARP_667.md).

## 2026-11-20 — Step 666 — Relink perspective artwork after reopening PSD and PSB

PSD and PSB preserve the image preview, location and four-corner placement of a linked Smart Object when its original is missing. Free Transform uses the saved artwork frame. Relinking restores source-based perspective editing.

1,511 selected tests passed in Apple Silicon Debug, optimized Apple Silicon and optimized Intel under Rosetta. One additional RGB32 test passed on Apple Silicon and reproduced the prior Intel result. Both slices of the signed macOS 14+ universal preview launched offscreen. Photoshop's live document query timed out. The file and pixel comparisons use Photato and owned fixtures. Live Photoshop interchange, linked PDF perspective and non-identity Warp descriptors remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-666) · [Details](../PhotoCraftSwift/docs/LINKED_PROJECTIVE_SMART_OBJECTS_666.md).

## 2026-11-20 — Step 665 — Reopen perspective Smart Objects and continue editing

Embedded Smart Objects with perspective placement keep their original bytes and editable corners in PSD and PSB. Free Transform starts from the saved artwork frame.

1,507 selected tests passed in Apple Silicon Debug, optimized Apple Silicon and optimized Intel under Rosetta. One additional RGB32 test passed on Apple Silicon and reproduced the previous Intel result. Both slices of the signed macOS 14+ universal preview launched offscreen. Live Photoshop document scripting timed out after the read-only version query. Projective linked files, projective PDFs and editable non-identity Warp still need Photoshop-file coverage. Intel tests ran under Rosetta.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-665) · [Details](../PhotoCraftSwift/docs/PROJECTIVE_SMART_OBJECT_ROUNDTRIP_665.md).

## 2026-11-20 — Step 664 — Export thumbnail and Smart Object assets from Photoshop manifests

Photoshop document manifests can include JPEG or PNG layer previews and exact copies of embedded Smart Object originals. The assets use Photato's authenticated local download URLs.

1,502 selected tests passed in Apple Silicon Debug, optimized Apple Silicon and optimized Intel under Rosetta. One additional RGB32 test passed on Apple Silicon and reproduced the previous Intel result. Both slices of the signed macOS 14+ universal preview launched offscreen. Direct Adobe-hosted comparison of thumbnail geometry, defaults and bytes remains open. The native encoder chooses its progressive JPEG scan count. Intel tests ran under Rosetta.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-664) · [Details](../PhotoCraftSwift/docs/ADOBE_MANIFEST_ASSETS_664.md).

## 2026-11-20 — Step 663 — Inspect Photoshop templates through the Adobe-compatible manifest

The Adobe-compatible manifest reports Photoshop document and layer metadata. Use the returned layer IDs to edit the same PSD or PSB through create-composite.

1,498 selected tests passed in Apple Silicon Debug, optimized Apple Silicon and optimized Intel under Rosetta. One additional masked RGB32 test passed on Apple Silicon. On Intel, eight PSD composites matched the previous build byte for byte and reproduced its existing differences from the Photoshop fixtures. Both slices of the signed macOS 14+ universal preview launched offscreen. Layer thumbnails, original Smart Object extraction, full layer descriptors and comparisons with Adobe's hosted results remain open. Intel tests ran under Rosetta. The preview binaries declare macOS 14.0 as the minimum system version.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-663) · [Details](../PhotoCraftSwift/docs/ADOBE_DOCUMENT_MANIFEST_663.md).

## 2026-11-20 — Step 662 — Fit replacement artwork inside Smart Object frames

Fit or fill replacement artwork inside an existing embedded Smart Object frame. The new ingredient remains editable as a nested Smart Object, including artwork outside the visible frame. Both the Photato and Adobe-compatible APIs expose content placement.

All 1,493 selected tests passed in Apple Silicon Debug, optimized Apple Silicon and optimized Intel under Rosetta. Both slices of the signed macOS 14+ universal preview launched offscreen. The installed Photoshop did not respond to read-only AppleEvent or Accessibility window checks. Independent Adobe output and the hosted service remain unverified. Intel ran under Rosetta and the signed binaries declare macOS 14.0.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-662) · [Details](../PhotoCraftSwift/docs/SMART_OBJECT_CONTENT_PLACEMENT_662.md).

## 2026-11-20 — Step 661 — Smart Object templates get editable masks and blending

Smart Object template jobs can set opacity, blend mode and editable pixel masks when they place or replace artwork. Photato exposes the supported fields in its API capabilities.

The 1,482 selected cases passed across qualification and replay in Apple Silicon Debug, optimized Apple Silicon and optimized Intel under Rosetta. Each initial run passed 1,481 cases. After updating the obsolete mask assertion, all 142 replay cases passed in each configuration. The application inputs and signed binary stayed byte-identical. Both slices of the signed macOS 14+ universal preview launched offscreen. Adobe's hosted service was not run. Exact Adobe mask edge, placement and color output remain unverified. The Intel runtime used Rosetta, and the macOS 14 minimum was verified in the signed binary.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-661) · [Details](../PhotoCraftSwift/docs/SMART_OBJECT_TEMPLATE_APPEARANCE_661.md).

## 2026-11-20 — Step 660 — Free Transform follows Smart Object artwork

Free Transform handles follow an affine Smart Object's saved corners. Side and corner drags scale along the artwork's axes, and the angle field reads its current rotation. The Photato API exposes the frame and commit delta.

All 1,477 selected tests passed in Apple Silicon Debug, optimized Apple Silicon and optimized Intel under Rosetta. Both slices of the signed macOS 14+ universal preview launched offscreen. The installed Photoshop session timed out. Exact Adobe handle behavior, displayed scale percentages and output fidelity remain unverified. The Intel runtime used Rosetta, and the macOS 14 minimum was checked in the signed binary.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-660) · [Details](../PhotoCraftSwift/docs/ORIENTED_SMART_OBJECT_TRANSFORM_660.md).

## 2026-11-20 — Step 659 — Read the original transform of linked Smart Objects

Properties and Free Transform now use the original geometry of linked artwork when a reopened PSD or PSB has only a cached preview. The Photato API reports the same source transform, rotation and bounds.

All 1,472 selected tests passed in Apple Silicon Debug, optimized Apple Silicon and optimized Intel under Rosetta. Both slices of the signed macOS 14+ universal preview launched offscreen. The installed Photoshop session timed out. Exact Adobe Properties values, rounding, handle orientation, physical Intel, a macOS 14 runtime and full assistive-technology behavior remain unverified.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-659) · [Details](../PhotoCraftSwift/docs/LINKED_SMART_OBJECT_GEOMETRY_659.md).

## 2026-11-20 — Step 658 — Custom Smart Object geometry for template jobs

The Adobe-compatible template API can set Smart Object size, position, rotation, skew and anchor. Jobs can place artwork relative to other layers and change the geometry of a linked PSD without supplying its original artwork again.

All 1,468 selected tests passed in Apple Silicon Debug, optimized Apple Silicon and optimized Intel under Rosetta. Both slices of the ad hoc–signed macOS 14+ universal preview launched offscreen. The installed Photoshop session timed out. Exact Adobe hosted-service pixels, unobserved geometry defaults, physical Intel and a macOS 14 runtime remain unverified.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-658) · [Details](../PhotoCraftSwift/docs/ADOBE_SMART_OBJECT_TEMPLATE_658.md).

## 2026-11-20 — Step 657 — Place Smart Objects at their source print size

Place Embedded and Place Linked now size artwork from its print resolution and the destination ppi. Resize Image During Place fits oversized artwork after converting to document pixels. The Photato API exposes the same geometry through an explicit physical sizing option.

All 1,463 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the ad hoc–signed macOS 14+ universal preview launched offscreen. The live Photoshop comparison remains open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-657) · [Details](../PhotoCraftSwift/docs/PLACEMENT_RESOLUTION_657.md).

## 2026-11-20 — Step 656 — Recover linked Smart Objects after moving a folder

PSD and PSB files now keep both linked-file locations. Locate Package Sources can find approved artwork in nested folders after a document moves. Desktop and API operations use the same lookup when updating or packaging the document.

All 1,457 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the ad hoc–signed macOS 14+ universal preview launched offscreen. The live Photoshop comparison remains open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-656) · [Details](../PhotoCraftSwift/docs/PORTABLE_LINKED_PATHS_656.md).

## 2026-11-20 — Step 655 — Add General placement preferences

General settings now control automatic fit, the placement transform preview and whether new embedded artwork becomes a Smart Object or a pixel layer. Command–K opens the native General pane. The Photato API exposes the three persistent preferences and explicit pixel-layer placement for new embedded and PDF artwork.

All 1,452 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the signed macOS 14+ universal preview launched offscreen. The direct Photoshop comparison is still open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-655) · [Details](../PhotoCraftSwift/docs/PLACEMENT_PREFERENCES_655.md).

## 2026-11-20 — Step 654 — Place and update gigabyte-scale linked Smart Objects

A 1.18 GB linked PSB passed native and approved API placement, background refresh, repeated packaging, relink, embedding and Undo. Linked native, PSD and PSB outputs matched across both compiled architectures.

All 1,446 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the signed macOS 14+ universal preview launched offscreen.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-654) · [Details](../PhotoCraftSwift/docs/LARGE_LINKED_ORIGINALS_654.md).

## 2026-11-20 — Step 653 — Preserve Smart Object placement identifiers

Apple Silicon and Intel under Rosetta wrote identical 1,182,448,710-byte PSBs from the same nested edit. Duplicate Smart Filter masks and copied linked previews survive save and reopen.

All 1,407 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the signed macOS 14+ universal preview launched offscreen.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-653) · [Details](../PhotoCraftSwift/docs/PLACED_LAYER_IDENTIFIERS_653.md).

## 2026-11-19 — Step 652 — Keep gigabyte-scale originals in Undo and Redo

Spilled history states share the existing file-backed original. Undo and Redo keep the bytes, and insufficient disk space rejects the edit atomically.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-652) · [Details](../PhotoCraftSwift/docs/GIGABYTE_SMART_OBJECT_HISTORY_652.md).

## 2026-11-19 — Step 651 — Keep gigabyte-scale originals through Edit Contents

A 1.18 GB PSB retains its exact original and editable samples through placement, a nested edit and reopen. Native files use archive version 97 for these originals.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-651) · [Details](../PhotoCraftSwift/docs/GIGABYTE_SMART_OBJECTS_651.md).

## 2026-11-19 — Step 650 — Retain large embedded originals on disk

Large PSB originals remain editable in native projects, PSD and PSB. The 275.7 MB test retained two shared instances, and the 525.1 MB file retained its original bytes.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-650) · [Details](../PhotoCraftSwift/docs/FILE_BACKED_SMART_ORIGINALS_650.md).

## 2026-11-19 — Step 649 — Place and reopen larger Photoshop originals

PSD, PSB and chunked native Smart Object sources have a local 256 MiB budget. The two previously rejected PSBs retained exact bytes and editable contents, and a 262.5 MB reference passed native and PSB round trips.

All 1,372 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the signed macOS 14+ universal preview passed an offscreen launch. The Debug save-sheet check passed on an isolated rerun after the sheet missed the suite's deadline.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-649) · [Details](../PhotoCraftSwift/docs/LARGE_EMBEDDED_ORIGINALS_649.md).

## 2026-11-19 — Step 648 — Keep large embedded sources once

A three-source native save dropped from 201.8 MB to 100.9 MB. The parent PSB and the three original sources kept identical bytes.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-648) · [Details](../PhotoCraftSwift/docs/EMBEDDED_SOURCE_RECORDS_648.md).

## 2026-11-19 — Step 647 — Keep large generated Smart Object sources editable

Two large deep-colour Smart Objects keep editable child data in PSD and PSB. Independent checks matched all 134,316,048 child samples.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-647) · [Details](../PhotoCraftSwift/docs/EMBEDDED_SMART_SOURCE_647.md).

## 2026-11-19 — Step 646 — Speed up large editable Smart Filter files

The 9-megapixel editable Smart Filter test dropped from 164.4 to 7.2 seconds on optimized Apple Silicon. Three PSD and PSB exports matched the previous Photato codec byte for byte.

All 1,357 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Both slices of the signed macOS 14+ universal preview passed offscreen launch checks.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-646) · [Details](../PhotoCraftSwift/docs/PSD_SMART_FILTER_PAGING_646.md).

## 2026-11-19 — Step 645 — Keep Gradient Overlay editable

Standard Gradient Overlay keeps its stops and placement through PSD and PSB. Six exports of three Photoshop 27.4 RGB8 files matched all 737,280 merged RGBA samples.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-645) · [Details](../PhotoCraftSwift/docs/PSD_GRADIENT_OVERLAY_645.md).

## 2026-11-19 — Step 644 — Match linked raster previews to saved mask samples

Supported linked RGB8 and RGB16 previews apply the separately quantized Photoshop layer and mask samples. Six file comparisons confirmed the tested output.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-644) · [Details](../PhotoCraftSwift/docs/LINKED_PREVIEW_644.md).

## 2026-11-19 — Step 643 — Open nested Photoshop Smart Objects

An iterative decoder opens nested editable Smart Objects without exhausting the worker stack. The eight-level round trip and the previously failing Execute Actions workflow passed.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-643) · [Details](../PhotoCraftSwift/docs/PSD_NESTED_SOURCES_643.md).

## 2026-11-19 — Step 642 — Read older solid shapes and their pixel masks

Older live solid-fill shapes open as editable layers and keep the separate pixel mask. Both unchanged exports matched the reference layer, mask and preview samples.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-642) · [Details](../PhotoCraftSwift/docs/PSD_LEGACY_SHAPES_642.md).

## 2026-11-19 — Step 641 — Keep rounded rectangles and dashed ellipses editable

PSD and PSB retain supported solid fills, rounded corners and dotted or dashed ellipse strokes. Six independently checked exports retained the tested layer samples and shape records.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-641) · [Details](../PhotoCraftSwift/docs/PSD_ROUNDED_ELLIPSE_641.md).

## 2026-11-19 — Step 640 — Keep Photoshop rectangles editable

Supported axis-aligned RGB rectangles open as editable layers. Photoshop-format tests verified the rendered samples and the retained rectangle descriptors.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-640) · [Details](../PhotoCraftSwift/docs/PSD_LIVE_RECTANGLES_640.md).

## 2026-11-19 — Step 639 — Keep vector outlines when printing

Include Vector Data preserves eligible outline shapes and text in native print and PDF output. An independent PDF check verified the vector paths and raster backdrop.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-639) · [Details](../PhotoCraftSwift/docs/VECTOR_PRINT_639.md).

## 2026-11-19 — Step 638 — Save document print settings with the artwork

Native documents retain committed print settings and hard-proof conditions. Editable PSD and PSB update supported Photoshop Print Information and Print Style fields.

All 1,171 selected tests passed in Apple Silicon Debug, optimized Apple Silicon and Intel under Rosetta. Both slices of the extracted macOS 14+ universal archive passed signature and offscreen launch checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-638) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_638.md).

## 2026-11-19 — Step 637 — Remember print defaults and restore supported Photoshop settings

Photato remembers accepted native print defaults and restores supported Print Information and Print Style fields when opening Photoshop files.

All 1,171 selected tests passed in Apple Silicon Debug, optimized Apple Silicon and Intel under Rosetta. Both slices of the extracted macOS 14+ universal archive passed signature and offscreen launch checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-637) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_637.md).

## 2026-11-19 — Step 636 — Fit and clip large prints at their original sample resolution

Photato fits high-resolution photos to paper while retaining original samples, and can prepare just the visible region of a much larger document printed at a fixed scale.

All 1,168 selected tests passed in Apple Silicon Debug, optimized Apple Silicon and Intel under Rosetta. Both slices of the extracted macOS 14+ universal archive passed signature and offscreen launch checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-636) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_636.md).

## 2026-11-19 — Step 635 — Print a selection from a large document

The desktop and authenticated PDF route can prepare a small selection from a sparse document at the maximum canvas dimensions.

All 1,166 selected tests passed in Apple Silicon Debug, optimized Apple Silicon and Intel under Rosetta. Both slices of the extracted macOS 14+ universal archive passed signature and offscreen launch checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-635) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_635.md).

## 2026-11-19 — Step 634 — Print native CMYK and saved spot separations

Print and the authenticated PDF download create named process and spot pages for eligible CMYK, Duotone and Multichannel artwork.

All 1,163 selected tests passed in Apple Silicon Debug, optimized Apple Silicon and Intel under Rosetta. Both slices of the extracted macOS 14+ universal archive passed signature and offscreen launch checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-634) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_634.md).

## 2026-11-19 — Step 633 — Return standard Multichannel plates to editable CMYK

Returning a standard ordered process set to CMYK keeps extra plates as editable spots. Eligible PSD and PSB files retain the merged process values through the round trip.

All 1,139 selected tests passed in Apple Silicon Debug, optimized Apple Silicon and Intel under Rosetta. Both slices of the extracted macOS 14+ universal archive passed signature and offscreen launch checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-633) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_633.md).

## 2026-11-19 — Step 632 — Keep native CMYK and Lab components when flattening to Multichannel

Eligible layered CMYK and Lab documents preserve their numerical components through the Multichannel conversion and Delete Channels, including independent black ink.

All 1,136 selected tests passed in Apple Silicon Debug, optimized Apple Silicon and Intel under Rosetta. Both slices of the extracted macOS 14+ universal archive passed signature and offscreen launch checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-632) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_632.md).

## 2026-11-19 — Step 631 — Preserve spot inks in Multichannel Photoshop files

Multichannel PSD and PSB output preserves saved spot inks as printing plates, including their density, swatch, Solidity and identifier.

All 1,133 selected tests passed in Apple Silicon Debug, optimized Apple Silicon and Intel under Rosetta. Both slices of the extracted macOS 14+ universal archive passed signature and offscreen launch checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-631) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_631.md).

## 2026-11-19 — Step 630 — Keep Workflow Guide highlights visible across controls and dialogs

The Workflow Guide moves clear of a covered target. Its lessons highlight specific dialog fields and buttons and accept Show Me to replay the cue.

All 1,130 selected tests passed in Apple Silicon Debug, optimized Apple Silicon and Intel under Rosetta. Both slices of the extracted macOS 14+ universal archive passed signature and offscreen launch checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-630) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_630.md).

## 2026-11-19 — Step 629 — Keep saved masks and printing plates in one Multichannel order

The Channels panel can place masks before or between printing plates. Photato archives, PSD and PSB preserve the same sequence.

All 1,129 selected tests passed in Apple Silicon Debug, optimized Apple Silicon and Intel under Rosetta. Both slices of the extracted macOS 14+ universal archive passed signature and offscreen launch checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-629) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_629.md).

## 2026-11-19 — Step 628 — Drag channel rows and keep menu cues aligned

Drag an individual channel to duplicate, copy, reorder or delete it. The Workflow Guide follows the actual popup row once AppKit has positioned the menu.

All 1,125 selected tests passed in each configuration. The two signed macOS 14+ archive slices also passed offscreen launch checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-628). [Development notes](../PhotoCraftSwift/docs/CHANNEL_DRAG_628.md).

## 2026-11-19 — Step 627 — Integrate Workflow Guide cues with the expanded Channels panel

The validated source combines menu and dialog cues, process-channel deletion, and isolated Sky Replacement wheel input.

A repaired Debug candidate passed 44 targeted cases. A remaining intermittent popup placement issue was resolved before the 628 source qualification.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-627). [Development notes](../PhotoCraftSwift/docs/CHANNEL_GUIDE_INTEGRATION_627.md).

## 2026-11-19 — Step 626 — Delete process channels through the Channels panel

Deleting selected RGB, CMYK or Lab components converts the retained separations into editable Multichannel plates. Layered input requests merge consent.

All 29 selected development cases passed, including shared native and HTTP validation.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-626). [Development notes](../PhotoCraftSwift/docs/PROCESS_CHANNEL_DELETION_626.md).

## 2026-11-19 — Step 625 — Merge spot ink into the supported process channels

The shared spot-merge command keeps the expected component layout and performs one undoable document edit.

All 29 selected development cases passed. Exact comparison against Adobe-authored physical printing samples remains open.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-625).

## 2026-11-19 — Step 624 — Duplicate channels into the current image or another document

Duplicate Channel uses native numerical samples and the dimensions, depth and channel rules of the destination. The app and API share that path.

All 25 selected development cases passed, including ownership, cancellation and document history.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-624).

## 2026-11-19 — Step 623 — Convert layerless ink documents back to editable image modes

Mode conversion can use the retained native separations and preserves supported large ink rasters. The Image Mode menu and Photato API share the conversion.

The development runs covered exact native component samples, mode round trips and large workspaces. The publication gate is the combined 628 matrix.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-623).

## 2026-11-19 — Step 622 — Resize and crop editable Multichannel plates

Canvas Size, Crop and supported nearest-neighbour geometry retain editable sparse printing plates and saved channel data.

The development run covered native and API geometry plus sparse file round trips. The public cumulative qualification is recorded in 628.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-622).

## 2026-11-19 — Step 621 — Follow native menus and dialogs in the Workflow Guide

The guide follows menu rows and submenus as they open. Supported dialog controls flash automatically, with Show Me available to replay the cue.

The repaired preview passed 11 selected cases, including Duplicate Layer, Save As and an unrelated sheet. A later matrix exposed a popup placement issue repaired in 628.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-621). [Development notes](../PhotoCraftSwift/docs/WORKFLOW_GUIDE_HIGHLIGHTS_621.md).

## 2026-11-19 — Step 620 — Keep maximum-size Multichannel printing plates editable

PSB can retain sparse editable spots and masks up to 300,000 × 300,000 pixels. Large Photato archives use format 93.

All 1025 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and Intel under Rosetta. Both slices of the extracted macOS 14+ universal archive passed signature and offscreen launch checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-620) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_620.md).

## 2026-11-19 — Step 619 — Rank Workflow Guide suggestions and highlight each step

Open Photato > Settings > Workflow Guide to control visibility, launch behavior and the suggestion limit. Choose Show Me while a guide is open to repeat its highlight. Preferences are stored locally.

All 972 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and Intel under Rosetta. Both slices of the extracted macOS 14+ universal archive passed signature and offscreen launch checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-619) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_619.md).

## 2026-11-19 — Step 618 — Save deep RGB Photoshop files without a merged preview

The File Handling preference and explicit Photato API setting apply to eligible native saves, Image Processor output, and file downloads. Adobe v2 continues to write its existing merged preview.

All 970 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and Intel under Rosetta. Both slices of the extracted macOS 14+ universal archive passed signature and offscreen launch checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-618) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_618.md).

## 2026-11-19 — Step 617 — Add the optional Workflow Guide

Open Window > Workflow Guide to browse suggestions for the selected layer, tool or other editor context. The guide runs locally and links to the development diary. The authenticated Photato capability catalogue exposes the same lessons.

All 968 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and Intel under Rosetta. Both slices of the extracted macOS 14+ universal archive passed signature and offscreen launch checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-617) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_617.md).

## 2026-11-19 — Step 616 — Write native Photoshop separations and Gray32 previews from stored blocks

A two-layer 1,531 × 5,491 Gray32 control matched all 34,060,421 bytes from build 615. Restoring the same sparse layers and writing the file took 274.9 milliseconds in the paired Apple Silicon Debug run, down from 44.80 seconds.

All 964 selected tests passed in Apple Silicon Debug, optimized Apple Silicon, and Intel under Rosetta. Both slices of the extracted macOS 14+ universal archive passed signature and offscreen launch checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-616) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_616.md).

## 2026-11-19 — Step 615 — Keep large Grayscale, CMYK and Lab Photoshop planes sparse

The native file reader opened an independently authored 300,000 × 300,000 Grayscale/16 PSB and matched all 18,432 checked gray and alpha words. The Apple Silicon Debug run took 2.61 seconds and retained 24 KiB of mapped component samples.

Build 614 exhausted a 384 KiB scratch limit on the smaller 1,531 × 5,491 control. Build 615 opened it under that allowance and matched all 19,842 checked words. All 963 selected tests passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-615) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_615.md).

## 2026-11-19 — Step 614 — Read large ZIP-compressed Photoshop layers and masks as sparse rasters

The native file reader opened an independently authored 300,000 × 128 RGB8 PSB with a ZIP-compressed layer, translated mask and saved alpha. All 36,864 checked component words matched. The Apple Silicon Debug run took 5.48 seconds.

Build 613 reached the 768 KiB scratch limit on the same control. Build 614 read the editable layer, mask and saved alpha into six tiles using 384 KiB of mapped storage. All 962 selected tests passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-614) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_614.md).

## 2026-11-19 — Step 613 — Import large flattened RGB PSD and PSB without staging all process planes

The native file reader opened a 300,000 × 300,000 flattened RGB8 PSB with transparency and saved alpha in 13.58 seconds in one Apple Silicon Debug run. All 36,864 checked RGBA and 1,024 saved alpha words matched the independent input.

Build 612 reached a 768 KiB scratch limit on the 1,201 × 30,001 control. Build 613 opened it with three RGBA tiles and one saved-alpha tile. All 961 selected tests passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-613) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_613.md).

## 2026-11-19 — Step 612 — Save large PSD and PSB channels with repeated rows

The file writer and reader round-tripped a 300,000 × 300,000 RGB8 PSB with an editable fill, a saved alpha, a spot channel and Quick Mask. All 15,360 stored alpha and spot samples matched. The 15.48 GB file took 6.95 seconds to write and 16.77 seconds to reopen in one Apple Silicon Debug run.

Independent executions saved the same 1,201 × 30,001 document on 611 and 612. All 7,924,054 output bytes matched. One Debug run took 38.41 seconds on 611 and 37.3 ms on 612. All 960 selected tests passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-612) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_612.md).

## 2026-11-19 — Step 611 — Import large PSD and PSB saved channels into sparse tiles

The native reader opened a synthetic 300,000 × 300,000 grayscale PSB in 4.22 seconds in one Apple Silicon Debug run. All 9,216 stored alpha samples and both editable grayscale layer samples matched the authored input. The saved alpha used 192 KiB of mapped sample storage.

A smaller 1,201 × 30,001 PSB retained all 10,593 checked alpha samples within a 768 KiB scratch allowance. Build 610 exceeded that allowance. The test set covers RGB8 Raw and PackBits and RGB16 and RGB32 PackBits. All 958 selected tests passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-611) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_611.md).

## 2026-11-19 — Step 610 — Read saved Photoshop channels without a merged preview

A synthetic sparse 300,000 × 300,000 PSB opened with the exact editable raster in 3.5 ms on Apple Silicon Debug. The reader skipped 270 GB of unused logical raw preview data.

The native reader matched all 4,016 editable-layer and saved-channel sample words across 80 independently assembled PSD and PSB controls. A loopback regression covered Photato import, truncated-input rejection, and both job interfaces. All 957 selected tests passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-610) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_610.md).

## 2026-11-19 — Step 609 — Set PSD and PSB file compatibility

Always includes a merged preview. Ask prompts during eligible desktop saves. Never skips the preview for RGB8 documents without saved channels. Unattended Ask saves include the preview by default.

All 1,974 PSD and 1,732 PSB placeholder bytes matched across five Adobe controls. Native saves, copy and cancellation passed, along with loopback API saves and downloads for all three settings. All 954 selected tests passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-609) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_609.md).

## 2026-11-19 — Step 608 — Save full-width sparse raster edits to PSB

The 300,000 × 300,000 RGB8 PSB with paint across the first row saved in 9.20 s on Apple Silicon and 10.40 s under Rosetta. It reopened in 1.78 s and 2.86 s respectively. All authored raster bits matched.

An independent encoder matched all 8,445,600,024 bytes of RLE tables and payloads on each architecture. Separate Apple Silicon RGB16 and RGB32 checks preserved both raster layers and their mask. All 941 selected tests passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-608) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_608.md).

## 2026-11-19 — Step 607 — Choose sparse Photoshop layer samples across the canvas

The editable 300,000 × 300,000 RLE PSB with paint across its first row reopened in 1.72 s on Apple Silicon and 2.70 s under Rosetta. All raster bits matched. Its 4,690 retained tiles occupied about 293 MiB.

The raw and mixed-compression controls each went from 8,911 mapped tiles to 21. Row inspection preserved the live cursor and continued to reject malformed input in both PSD and PSB. All 940 selected tests passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-607) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_607.md).

## 2026-11-19 — Step 606 — Reopen sparse editable PSB raster layers

Photato reopened the 8.45 GB, 300,000 × 300,000 RGB8 PSB in 1.65 s on Apple Silicon and 2.61 s under Rosetta. Every raster bit matched and six tiles used 384 KiB of mapped sample storage. The independent decoder checked 900,000 layer and 900,000 merged row lengths per architecture, plus 72 sampled channel values.

The 300,000 × 131 RGB8 file went from 14,064 mapped tiles to four. RGB16 and RGB32 PSBs and RGB8 and RGB16 PSDs reopened with every raster bit preserved in the tested deep and legacy fixtures. All 938 selected tests passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-606) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_606.md).

## 2026-11-19 — Step 605 — Stream repeated rows in sparse PSB files

Photato saved the 11.26 GB editable solid-fill PSB at 300,000 × 300,000 pixels in 3.22 s and reopened it in 2.12 s. An independent reader checked all 1,200,000 merged row lengths and 140 sampled channel values. These were single runs on the same Mac.

The 300,000 × 131 RLE file was byte-identical to build 604. Save time went from 10.97 s to 0.30 s on Apple Silicon and from 17.54 s to 0.34 s under Rosetta. All 932 selected tests passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-605) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_605.md).

## 2026-11-19 — Step 604 — Reuse wide vector Feather profiles at canvas edges

At 110.25 px Feather, the rounded 300,000 × 300,000 control went from 5,632 rendered patches to 119. Apple Silicon went from 110.45 s to 13.47 s. Under Rosetta it went from 171.10 s to 25.76 s. All 226,872 sampled RGBA words matched the build 603 whole render on each architecture. These are single runs on the same Mac.

All 307,518,180 RGBA words in four complete renders matched build 603 on each architecture. The controls include RGB8, RGB16, RGB32, an inverted group mask, and independent raster and pixel-mask edits. All 924 selected tests passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-604) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_604.md).

## 2026-11-19 — Step 603 — Reuse exact composited tiles under solid vector Feather

The 300,000 × 75 control went from 39 rendered patches to 15. The RGB16 wide-Feather control went from 156 to 111.

The full 300,000 × 300,000 rounded-mask control completed in 6.47 s on Apple Silicon and 13.10 s under Rosetta, with 28 rendered patches. The maximum-size ellipse completed in 64.16 s on Apple Silicon and 113.97 s under Rosetta, with 9,804 rendered patches. The rounded mask at 110.25 px Feather completed in 110.45 s on Apple Silicon and 171.10 s under Rosetta, with 5,632 rendered patches. Across the three composites, all 745,024 RGBA words in 26 sampled regions matched build 602 viewports on each architecture. These are single runs on the same Mac.

All 922 selected tests passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-603) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_603.md).

## 2026-11-19 — Step 602 — Skip solid pieces of dense feathered vector masks

At 1,000 px Feather, the interior viewport of the maximum-size document needed no scratch transfer, down from 51,595,425 source pixels. The whole 49,155 × 73 wide-Feather control transferred 18,434,046 source pixels, down from 36,890,622.

Whole-mask preparation for the 300,000 × 300,000 control at 110.25 px Feather took 10.39 s on Apple Silicon and 14.14 s under Rosetta. The four checked regions matched all 42,286 coverage words against build 601 viewport output on each architecture. These measurements are single runs on the same Mac.

Ten mask controls matched build 601 across all 10,873,881 Float32 coverage words per architecture. Two additional whole-canvas RGB32 layer stacks matched all 28,706,520 RGBA words per architecture. The controls cover both mask polarities, short and wide Feather through 1,000 px, Boolean holes, partial cells, and near-edge viewports on a 300,000 × 300,000 document. All 920 selected tests passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-602) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_602.md).

## 2026-11-19 — Step 601 — Render sparse curved Feather from stored coverage

The sparse inverted rectangle control rendered in two patches, down from 36. The distant curved mask on a 300,000 × 300,000 canvas used 46, down from 92. Both controls matched the complete build 600 render.

All 918 selected tests passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-601) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_601.md).

## 2026-11-19 — Step 600 — Prove RGB32 raster-base opacity with rectangular Feather

The 37.8 MP opaque-base test with 2 px Feather went from 52.80 s to 0.02 s on Apple Silicon and from 69.40 s to 0.02 s under Rosetta. These are single runs on the same host.

The 300,000 × 300,000 opaque-base test at 1,000 px completed in 1.27 s on Apple Silicon and 1.79 s under Rosetta. The narrow and wide opaque controls and the distant inverted-hole control each matched 9,248 sampled Float32 words on each architecture against the corresponding build 599 37.8 MP controls.

All 916 selected tests passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-600) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_600.md).

## 2026-11-19 — Step 599 — Reuse wide vector-mask Feather windows

The 300,000 × 300,000 stress case with an inverted 1,000 px Feather mask completed in 35.71 s on Apple Silicon and 49.08 s under Rosetta. Build 598 exceeded the 200-second cutoff on Apple Silicon. The new whole-canvas output matched all 11,560 sampled Float32 words of the previous viewport output on each architecture.

All 914 selected tests passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-599) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_599.md).

## 2026-11-19 — Step 598 — Render whole-canvas rectangular vector masks

A 300,000 × 300,000 document with a rectangular vector mask and a sparse raster edit rendered in 197 tiles in the regression test. The tile index reuses the rendered samples across the canvas. On a 37.8 MP RGB32 control, median whole-canvas render time went from 3.912 s to 0.103 s on Apple Silicon and from 8.245 s to 0.194 s under Rosetta. Each median uses three alternating runs on the same host.

All 912 selected tests passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-598) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_598.md).

## 2026-11-19 — Step 597 — Reuse window sums during wide mask Feather

Wide Feather reuses the second filter pass’s window sums when they fit a bounded cache. The 1,000 px vector viewport went from 1.001 s to 0.933 s on Apple Silicon. The RGB32 pixel-mask control went from 0.180 s to 0.135 s and the oversize Smart Filter mask from 0.867 s to 0.821 s. These are medians of three alternating runs on the same host. All 1,155 sampled Float32 coverage or output words matched build 596 bit for bit on each architecture across eight vector, raster and Smart Filter cases.

All 909 selected tests passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-597) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_597.md).

## 2026-11-19 — Step 596 — Reuse source bands during wide mask Feather

Wide Feather reuses source row bands for vector, pixel and Smart Filter masks. The 1,000 px vector viewport went from 1.343 s to 0.995 s on Apple Silicon. The oversize Smart Filter mask control went from 1.483 s to 0.862 s. These are medians of three alternating runs on the same host. All 1,155 sampled Float32 coverage or output words matched build 595 bit for bit on each architecture across eight vector, raster and Smart Filter cases.

All 908 selected tests passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-596) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_596.md).

## 2026-11-19 — Step 595 — Prepare vector-mask Feather around the viewport

Large-canvas vector-mask Feather limits broad coverage preparation to the viewport and its filter margin. On Apple Silicon, the 15 × 7 viewport through a 24,576 px mask at 1,000 px Feather took 8.506 s in build 594 and 1.367 s in build 595. The 250 px curved control took 6.063 s and 0.206 s.

All 907 selected tests passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-595) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_595.md).

## 2026-11-19 — Step 594 — Match measured short vector-mask Feather responses

The 1.5 px and 2 px vector-mask Feather settings now reproduce the measured Photoshop step and corner responses. Dense rendering, paged whole-canvas rendering and tiled viewports produced identical alpha words at the tested coordinates.

All 905 selected tests passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-594) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_594.md).

## 2026-11-19 — Step 593 — Bound vector mask Feather on large canvases

Vector masks accept Feather through 1,000 px and keep their paths editable in native documents, PSD and PSB. The maximum sparse canvas test used four patches, and the native and HTTP settings share the same 1,000 px range.

All 904 selected checks passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-593) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_593.md).

## 2026-11-19 — Step 592 — Bound Smart Filter mask Feather on large documents

Smart Filter masks accept Feather through 1,000 px and render projected mask regions on sparse large documents. The maximum sparse canvas test updates two distant mask regions. The Properties controls and Photato API use the same limit and retain an editable mask on save.

All 887 selected checks passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-592) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_592.md).

## 2026-11-19 — Step 591 — Match measured fractional RGB32 Feather schedules

Aligned 32-bit raster masks now use Photoshop’s measured filter schedules at 14 fractional Feather settings. The comparisons cover texture, lines and edges. Apple Silicon matched every sample. The Intel texture comparison found five differences, each one Float32 step.

All 861 selected checks passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-591) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_591.md).

## 2026-11-19 — Step 590 — Match integer raster-mask Feather stages

Aligned RGB8 and RGB16 raster-layer masks now use integer-rounded Feather stages in rendering and clipping merges. The 34 Photoshop control files cover points, textures and translated masks. An independent reader checked 51,578 native PSD colour words in each test configuration. All matched the saved Apple Silicon Photoshop references.

All 858 selected checks passed in Debug, optimized Apple Silicon, and Intel under Rosetta. The independent Photoshop Rosetta capture remains pending.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-590) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_590.md).

## 2026-11-19 — Step 589 — Apply Feather in raster clipping merges and stamps

Merge Clipping Mask, Stamp Group, and eligible Merge Down and Stamp Down commands now use Feather on contributing raster clips. Saved RGB32 layer output matches five Photoshop cases at 250 or 1,000 px on both architectures. The tests also exercise sparse 300,000 × 300,000 documents and verify Undo through the desktop model and HTTP.

All 856 selected checks passed in Debug, optimized Apple Silicon, and Intel under Rosetta. The lower-radius Intel comparisons still have differences of up to two Float32 steps.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-589) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_589.md).

## 2026-11-19 — Step 588 — Support layer-mask Feather through 1,000 px

Layer-mask Feather now accepts 0–1,000 px in the native controls, Photato API and editable files. The renderer streams the wide filter. The saved 250 and 1,000 px RGB32 controls match exactly on both tested architectures, and the editable 1,000 px setting survives native, PSD and PSB round trips.

All 850 selected checks passed across the suite and focused recheck in Debug, optimized Apple Silicon and Intel under Rosetta. Fractional settings and other mask geometries still need exact Photoshop comparisons.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-588) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_588.md).

## 2026-11-19 — Step 587 — Match staged RGB32 pixel-mask Feather

Aligned RGB32 layer masks use a staged square filter at whole-pixel Feather radii from 3 to 100 px. It follows the canvas and stored mask edges, including masks that extend outside the canvas. In the app tests, 34,975 coverage samples matched the 21 saved Apple Silicon references exactly. All 844 selected tests passed in Debug, optimized Apple Silicon and Intel under Rosetta.

Photoshop's 250 and 1,000 px textured controls also match the model. The current app range is 100 px. Fractional radii, a few Intel rounding cases, and the wider control are still in development.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-587) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_587.md).

## 2026-11-19 — Step 586 — Bound pixel-mask Feather rendering

Pixel-mask Feather now renders requested regions on 300,000 × 300,000 documents without preparing a full padded mask. Existing Feather output is preserved across the tested depths and transforms. All 842 selected tests passed in Debug, optimized Apple Silicon and Intel under Rosetta.

Separate Photoshop tests reproduced the saved 100, 250 and 1,000 px line samples. The two-dimensional Intel results still need investigation before widening the control.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-586) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_586.md).

## 2026-11-19 — Step 585 — Add three arithmetic clipping blend modes

Linear Dodge (Add), Subtract and Divide now work in supported raster clipping merges and stamps at 8, 16 and 32 bits per channel. The HDR checks include masked clips, mixed opacity and translated Divide layers.

All 787 selected tests passed in Debug, optimized Apple Silicon and Intel under Rosetta. The tests compare 96 saved Photoshop results per architecture.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-585) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_585.md).

## 2026-11-19 — Step 584 — Preserve pixel masks in clipping merges and stamps

Supported clipping merges and stamps preserve the editable base pixel mask and apply contributing masks at 8, 16 and 32 bits per channel. The tests cover disabled masks, integer offsets, Density and partial clip opacity. Stamp Group and Stamp Down retain the contributing mask on its own layer.

All 782 selected checks passed in Debug, optimized Apple Silicon and Intel under Rosetta. Feather on a contributing mask remains in development.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-584) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_584.md).

## 2026-11-18 — Step 583 — Add four clipped blend modes

Multiply, Darken, Lighten and Difference now participate in supported raster clipping merges and stamps at 8, 16 and 32 bits per channel.

The saved Photoshop comparison matched 62,736 stored sample words per architecture. All 776 selected checks passed in Debug, optimized Apple Silicon and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-583) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_583.md).

## 2026-11-18 — Step 582 — Preserve independent clipping in merges and stamps

Supported raster clipping merges and stamps preserve Blend Clipped Layers as Group, the base blend mode, and its opacity. The saved pixels for the tested Multiply cases matched with the underlying backdrop visible or hidden.

The native editor and both local API families share the updated behavior. All 773 selected checks passed in Debug, optimized Apple Silicon, and Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-582) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_582.md).

## 2026-11-18 — Step 581 — Merge and stamp adjacent clipped layers

Merge Down and Stamp Down now work between adjacent Normal raster clips in the same clipping stack. Merge Down keeps the destination clipped and removes the upper layer. Stamp Down keeps both rows and the upper selection.

The stored raster matches the tested 8-, 16- and 32-bit Photoshop outputs. The first ActionJSON expansion found a stack overflow. Reusing the raster-output helper repaired it, and all 769 selected tests passed on each configuration.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-581) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_581.md).

## 2026-11-18 — Step 580 — Match Screen clipping and unchanged stamp history

Screen clips now participate in supported RGB8 and RGB16 merges and stamps. In-place stamps create an Undo step even when the stored pixels stay identical.

The saved-layer comparisons cover 36 Photoshop results. The 12 larger results account for 93,264 exact stored samples. The native editor and both local API families use the same implementation. All 765 selected checks passed in each configuration.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-580) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_580.md).

## 2026-11-18 — Step 579 — Add in-place Stamp Down and Stamp Group

Option-Command-E now stamps into an existing raster when one eligible layer is selected. Stamp Down updates the layer beneath it. Stamp Group updates the base of a supported clipping stack. Both commands preserve the selected layer and the rest of the stack.

The updated raster matched saved 8-, 16- and 32-bit Photoshop references. The native menu, local API, Actions and Undo share the two operations. All 761 selected tests passed in each of the three configurations.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-579) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_579.md).

## 2026-11-18 — Step 578 — Add contextual Merge Clipping Mask

Selecting the base of a supported raster clipping stack now makes Command-E run Merge Clipping Mask. The command combines visible clips into the base and removes the consumed clips. Hidden clips contribute no color. The base keeps its opacity, blend mode and stored geometry, including transparent or off-canvas samples.

The save-and-reopen tests compare 8-, 16- and 32-bit Photoshop reference layers. Undo, Actions and both local Adobe-compatible job routes are covered. All 757 selected checks passed on each of the three build configurations.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-578) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_578.md).

## 2026-11-18 — Step 577 — Preserve stored RGB32 pixel masks when merging and stamping

Normal 32-bit layer output now uses stored pixel masks. The comparison covers saved binary coverage and feathered selections, including transparency and the Intel rounding at tiny alpha values. A small translated mask in a 300,000 × 300,000 document used two render patches.

All 752 selected tests passed in Debug and in both optimized configurations. Both slices of the extracted local validation archive passed their offscreen checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-577) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_577.md).

## 2026-11-18 — Step 576 — Match stored RGB32 Normal merge and stamp samples

Merging and stamping 32-bit Normal layers now matches the saved Photoshop samples in the tested raster stacks. These tests cover very low alpha, transparent pixels, partial layer opacity and an opaque Background. A fresh Intel capture also confirmed that its saved alpha differs from Apple Silicon on one older fixture.

The new tests compare the stored layer before and after reopening a PSD. All 750 selected tests passed in each of the three build configurations. Both slices in the local universal archive passed their offscreen checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-576) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_576.md).

## 2026-11-18 — Step 575 — Render sparse stamps at maximum canvas size

Stamp Layers and Stamp Visible now skip large empty areas of a sparse document. A 300,000-pixel-square test document with two separated layers used two render patches. The tests covered raster stacks, simple groups, a translucent canvas background and both stamp operations at 8, 16 and 32 bits per channel.

Both ActionJSON job routes matched saved Photoshop layer samples for tagged and untagged files. All 749 selected tests passed in all three build configurations. Both slices of the local universal archive passed their offscreen checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-575) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_575.md).

## 2026-11-18 — Step 574 — Add Stamp Layers and Stamp Visible

Stamp Layers combines selected artwork on a new layer. Stamp Visible does the same for visible artwork. Both preserve the original layers and can be undone in one step. Photato exposes the shortcuts in the Layer menu and supports the same operation in recorded Actions and through the API.

The saved Photoshop references match at 8, 16 and 32 bits per channel. The test documents include locked layers, clipping, hidden layers and selections across different groups. All 745 selected tests passed in each of the three configurations. Both slices of the universal validation archive passed their offscreen workspace checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-574) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_574.md).

## 2026-11-18 — Step 573 — Match HDR Normal rounding at the Float32 underflow boundary

On Intel, very small color contributions can disappear during 32-bit Normal compositing. Photato now matches the measured rounding, including products just below the smallest normal Float32 value. The Apple Silicon build keeps its fused calculation.

The new tests compare 57,504 straight color and alpha words with separately saved Photoshop results on each architecture. An ordinary opaque source that covers the canvas retains its original colors over uniform backdrop alpha. Grouped clipping can preserve those colors even when the base alpha varies. All 708 selected tests passed in all three configurations. The local universal archive passed both offscreen workspace checks. The translucent test also exposed a difference in Merge Visible that remains open.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-573) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_573.md).

## 2026-11-18 — Step 572 — Match Intel HDR Normal layer and group compositing

Photoshop's Intel build rounds the multiply and add separately when compositing 32-bit Normal layers. On Apple Silicon it uses a fused operation. Photato now follows those results for color, alpha and the opacity of supported groups. The tests use separately captured Photoshop results for each architecture.

The tested results match 264,192 Photoshop sample words on each architecture. That includes the masked Display P3 conversion that differed on Intel in build 571. All 705 selected tests passed in each configuration. Independent HDR clipping still differs.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-572) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_572.md).

## 2026-11-18 — Step 571 — Fix HDR PSD and PSB compression for Photoshop

Photoshop was reading plain ZIP as predicted ZIP on 32-bit layers. This could corrupt HDR colors when opening a PSD or PSB exported by Photato. New exports use the prediction expected for those layers. ZIP requests for the merged preview write raw data because Photoshop refused ZIP in that section. Photato still reads its older files.

Photoshop opened the tested files on Apple Silicon and Intel under Rosetta. The saved 32-bit grayscale samples match across both formats and save encodings. All 694 selected tests passed in each of three build configurations. The local universal archive passed both offscreen workspace checks. A separate mismatch remains in the Intel masked merge.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-571) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_571.md).

## 2026-11-18 — Step 570 — Preserve the working profile when merging before conversion

Merging eligible RGB layers before an Image Mode change now uses their working-profile samples. If the composite is already a single full-canvas layer, the conversion uses its original color and alpha planes. The existing Normal merge routine handles integer rounding for supported RGB stacks before promotion to 32 Bits/Channel.

All 35,840 words in the three valid Photoshop references match on each optimized architecture. All 678 selected tests passed in each build configuration. The two external HDR merge cases still need readable references.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-570) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_570.md).

## 2026-11-18 — Step 569 — Match HDR grayscale conversion and ICC gamma boundaries

32-bit RGB documents now convert to the default linear gray space using the measured source primaries. Promotion to 32 Bits/Channel uses the measured boundaries for fixed-point ICC gamma curves.

All 8,510,976 samples in 257 tested precision promotions and 194,560 samples in 38 RGB32-to-Gray32 cases match Photoshop on each architecture. All 661 selected tests passed in Debug, optimized Apple Silicon, and optimized Intel under Rosetta.

Follow-up testing measured 4,410 rounding thresholds for 16-bit grayscale. Separate Float32 luminance products ordered all of the samples correctly. A 4,096-interval curve fits the measured thresholds, but its exact endpoint calculation remains open. Build 569 continues to use ColorSync for this conversion.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-569) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_569.md).

## 2026-11-18 — Step 568 — Match half-gamma promotion and Gray32 PSD layer stacks

RGB and grayscale gamma 0.5 profiles now promote to 32 Bits/Channel using the measured rounding on each architecture. PSD and PSB use native gray samples for supported 32-bit layer stacks.

All 2,142,336 stored samples from 59 tested conversion cases match the corresponding Photoshop files on each architecture. Five Gray32 layer stacks match all 960 merged words under each of four compression modes in PSD and PSB. All 657 selected tests passed in Debug, optimized Apple Silicon, and optimized Intel under Rosetta.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-568) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_568.md).

## 2026-11-18 — Step 567 — Use the source tone curves for 32-bit RGB and Gray

Promoting an 8-bit or 16-bit RGB or grayscale document to 32 bits now uses the supported tone curves from its current ICC profile.

All 1,976,832 samples from 54 supported cases match the files saved by Photoshop 2026 byte for byte on both tested architectures, using a separate Photoshop run on each architecture. Photoshop itself returned different values across architectures for 13,057 samples from the gamma and parametric cases. The Swift conversion matches the rounding observed on each architecture. All 651 selected tests passed in Debug, optimized Apple Silicon, and optimized Intel under Rosetta. The desktop conversion and the authenticated Photato command produce the same stored samples and both Undo correctly. Both universal app slices passed offscreen checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-567) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_567.md).

## 2026-11-18 — Step 566 — Preserve opaque Gray32 merged samples in PSD and PSB

PSD and PSB exports now preserve all 32-bit grayscale samples when the document contains one visible, opaque Background. The writer uses the stored grayscale samples for the merged image and leaves out the redundant transparency plane. Saved auxiliary channels still follow the grayscale plane.

An independent reader checked every sample of the 16 × 12 test image against a raw PSD saved by Photoshop 2026 at checkpoint 511. All 192 merged samples match byte for byte in PSD and PSB in all four compression modes. The comparison covers the grayscale plane and the channel count. All 629 selected tests passed in Debug, optimized Apple Silicon, and optimized Intel under Rosetta. The tests also cover a saved auxiliary channel, hidden Background, both API encoders, and authenticated Photato downloads. Both universal app slices passed offscreen checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-566) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_566.md).

## 2026-11-18 — Step 565 — Add Allow Tool Recording to Actions

The Actions menu now controls whether a new recording captures Brush and other supported painting and retouching gestures. Tool gestures still edit pixels and appear in Undo when the setting is off.

All 608 selected tests passed in Debug, optimized Apple Silicon, and optimized Intel under Rosetta. In 52 channel-stroke sequences, both recording settings produced the same raw samples as direct editing and the same per-architecture output as build 564. Forty older Brush step encodings also matched. Both universal slices passed offscreen checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-565) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_565.md).

## 2026-11-18 — Step 564 — Record Brush Actions for color channels

Photato Actions can record Brush strokes on process color components, Duotone gray, and Multichannel ink plates. Playback resolves the recorded target against the current document, respects its selection, and takes one Undo to reverse.

All 583 selected tests passed in Debug, optimized Apple Silicon, and optimized Intel under Rosetta. On each architecture, 52 tested channel strokes replayed to the same samples as direct editing and matched build 563’s raw planes. Forty legacy Brush step encodings also matched. Both slices of the macOS 14+ validation archive passed offscreen checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-564) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_564.md).

## 2026-11-18 — Step 563 — Record and replay Quick Mask Actions

Enter Quick Mask, edit the selection with Brush or Pencil, and exit in one Action. Replay starts with the new document’s selection and can be undone in one step.

All 558 selected checks passed in Debug, optimized Apple Silicon and Intel under Rosetta. On both architectures, 24 Quick Mask sequences and 24 older Fill Action encodings matched build 562 byte for byte. Both slices of the macOS 14+ universal archive passed offscreen checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-563) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_563.md).

## 2026-11-18 — Step 562 — Record Brush Actions for masks and channels

Brush strokes on Smart Filter masks and saved channels now play back in Actions. A stroke above a shape can still create an ordinary pixel layer.

All 531 selected tests passed in Debug, optimized Apple Silicon and Intel under Rosetta. The 96 direct and prepared Brush output buffers and 12 older Action encodings matched build 561 byte for byte on each architecture. Both slices of the macOS 14+ universal archive passed offscreen checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-562) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_562.md).

## 2026-11-18 — Step 561 — Record Paint Bucket Actions

Paint Bucket clicks can now be saved in an Action. Playback uses the new document’s layer, mask, or visible composite. A recorded pattern stays with the Action.

All 527 selected tests passed in Debug, optimized Apple Silicon and Intel under Rosetta. The 240 color-region masks and 18 direct bucket buffers matched build 560 byte for byte on both architectures. Both slices of the macOS 14+ universal archive passed offscreen checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-561) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_561.md).

## 2026-11-18 — Step 560 — Add Clear to Edit Fill and Stroke

Choose Clear to erase pixels within a selection, along an outline, or across a whole pixel layer. Clear uses the existing Fill and Stroke API commands and can be recorded as a Photato Action.

All 522 selected tests passed in Debug, optimized Apple Silicon and Intel under Rosetta. On each architecture, 264 existing Fill, Stroke, and Path Clear pixel buffers and the legacy settings JSON matched build 559 byte for byte. Both slices of the macOS 14+ universal archive passed offscreen checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-560) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_560.md).

## 2026-11-18 — Step 559 — Paint Bucket Clear and automation

Clear removes alpha from the color region you click. The Photato API can configure the Paint Bucket or fill a region using the same options. Separated sparse fills and full solid fills also update much larger canvases without a whole-canvas write loop in the tested cases.

All 486 selected tests passed across three builds. The 624 actual dense and paged writeback comparisons matched on each optimized architecture. Live Photoshop output comparisons remain open.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-559) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_559.md).

## 2026-11-18 — Step 558 — Large Paint Bucket and Magic Wand regions

Magic Wand and Paint Bucket now page large color selections. The tested sparse cases work on 300,000-pixel-square canvases, and a uniform opaque fill can update the whole canvas without allocating pixel tiles.

All 481 selected tests passed across three builds. Existing coverage and bucket buffers matched build 557 byte for byte. Dense maximum-size timing, other fill modes and exact Photoshop comparisons remain open.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-558) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_558.md).

## 2026-11-18 — Step 557 — Brush and Pencil blend-mode shortcuts

On the canvas, Shift-plus and Shift-minus cycle paint modes. Shift-Option-Q selects Behind and Shift-Option-R selects Clear on Brush. The shortcut changes the next stroke, so you can switch modes without interrupting the stroke underway.

All 454 selected tests passed across three builds. They cover direct shortcuts, focus, the cursor, Undo and the Photato API. Live Photoshop keyboard comparisons remain open.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-557) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_557.md).

## 2026-11-18 — Step 556 — Behind and Clear

The Brush Mode picker now has Behind and Clear. Behind puts paint underneath existing pixels. Clear removes their alpha and also works with Pencil. You can hold the grave-accent key to use Clear for a Brush stroke.

All 418 selected tests passed across three builds. They check pixel math, transparent and locked layers, Undo, replay and the Photato API. Exact Photoshop pixel comparisons remain open.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-556) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_556.md).

## 2026-11-18 — Step 555 — Brush keyboard controls

Braces change brush hardness. The arrow keys rotate the tip, and holding Shift makes a larger turn. Option and number keys set smoothing. The test for an active stroke confirms that keyboard changes apply to the next stroke.

All 413 selected tests passed across three builds. The desktop and HTTP settings produced matching stroke pixels. Live Photoshop key behavior and exact stroke placement still need checks.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-555) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_555.md).

## 2026-11-18 — Step 554 — Round brush hardness

The four factory Round presets now change smoothly from soft feathering to an opaque core with a narrow edge. The aligned nonzero-hardness samples improved from a worst alpha difference of 161 to 12 of 255 levels. The two hard dabs from a separate document were within 2 levels. Older recorded settings still replay with their original profiles.

All 411 selected tests passed across three builds. The next measurements cover exact pointer placement, intermediate hardness settings and continuous strokes.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-554) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_554.md).

## 2026-11-18 — Step 553 — Wider Soft Round tip

Soft Round and Soft Round Pressure Opacity now paint with a wider falloff at zero hardness. Across six saved Photoshop dabs, the new renderer was within 3 alpha levels after lining up the centers. The three held-out sizes were within two levels. The previous renderer was off by up to 35. Older Actions still replay with their original brush settings.

The 409 selected tests passed in Debug and both optimized builds. The next brush checks cover exact pointer positions, harder tips and continuous strokes.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-553) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_553.md).

## 2026-11-18 — Step 552 — Brush opacity and flow number keys

With the canvas focused, number keys set opacity and Shift-number keys set flow. Airbrush swaps which modifier controls each value. Two digits set an exact percentage. This shares the existing settings used by the Options bar and the API.

The tests passed in Debug and both optimized builds. A closer look at 28 saved Photoshop dabs showed that every one extends beyond the current brush footprint. Exact brush pixels and a live shortcut check remain open.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-552) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_552.md).

## 2026-11-18 — Step 551 — Faster paint output for wide brushes

Photato calculates independent brush output tiles in parallel and installs them in their original order. The 5,000 px brush on a 24 MP workspace reached its first offscreen AppKit draw in 181 ms, down from 315 ms. All 338 checked buffers match build 550 on each architecture.

All 401 selected tests passed in Debug and both optimized builds. Physical display cadence and exact Photoshop brush output remain open.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-551) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_551.md).

## 2026-11-18 — Step 550 — Faster drawing on large canvases

Photato composes eligible tone stacks and packs the changed display rows in parallel. The 5,000 px brush on a 24 MP workspace reached its first offscreen AppKit draw in 304 ms, down from 460 ms. All 192 checked buffers match build 549 on each architecture.

All 400 selected tests passed in Debug and both optimized builds. Physical display cadence and exact Photoshop brush output remain open.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-550) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_550.md).

## 2026-11-18 — Step 549 — Faster coverage for large brush strokes

The brush calculates wide-dab coverage in parallel. The 5,000 px example on the 24 MP workspace reached its first AppKit draw in 457 ms, compared with 502 ms in the paired build 548 trials. All 146 tested buffers matched build 548.

All 398 selected tests passed in each configuration. Wide brushes still need faster output and physical display testing. The 24 saved Photoshop brush cases still differ.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-549) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_549.md).

## 2026-11-18 — Step 548 — Faster first draw for wide Normal brushes

The brush prepares its Normal ink once per stroke. The 5,000 px example on the 24 MP workspace reached its first AppKit draw in 505 ms, compared with 679 ms in the paired build 547 trials. All 121 tested outputs matched.

All 397 selected tests passed in each configuration. Large-tip editing still needs faster coverage work and physical display testing.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-548) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_548.md).

## 2026-11-18 — Step 547 — Reuse work during a wide brush stroke

Wide raster brushes keep their coverage between pointer samples. On the 24 MP trial, nine prefixes of a 5,000 px stroke took 4,749 ms with the complete painter and 1,872 ms with retained coverage on Apple Silicon. All 60 saved painting outputs matched.

All 395 selected tests passed in each configuration. The cost of a new wide dab and physical editing cadence remain open.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-547) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_547.md).

## 2026-11-17 — Step 546 — Faster canvas updates

Changed pixels now go directly into the display buffer. At 12.5% zoom, Apple Silicon display conversion for the 5,000 px brush fell from 357 to 103 ms on the 24 MP test image. All 80 saved outputs match build 545 on each architecture.

All 392 selected tests passed in the three configurations. Large brushes still need faster preparation to reach the display target.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-546) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_546.md).

## 2026-11-17 — Step 545 — Faster composition under tone layers

The renderer combines a raster and eligible tone layers in one pass through its tiles. On Apple Silicon, the 5,000 px first-dab software composition fell from 1,628 to 124 ms on the 24 MP test image. The hosted AppKit first draw took 896 ms in the paired runs.

All 64 output comparisons were exact and all 390 selected tests passed in each configuration. Large-tip display cadence remains open.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-545) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_545.md).

## 2026-11-17 — Step 544 — Faster wide brushes

The renderer prepares the brush tip once per dab. Wide brushes now start their first canvas preview from the initial pointer sample. The 24 MP hosted test measured first draw at 2,343 ms for a 5,000 px soft brush, compared with 2,442 ms in build 543.

All 64 output comparisons were exact and 388 selected tests passed in each of the three configurations. Large-tip display cadence remains open.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-544) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_544.md).

## 2026-11-17 — Step 543: reuse gradient samples

Large gradients reuse identical colour samples, and fill rendering writes a tile at a time. On Apple Silicon the 2,048 × 2,048 Perceptual raster fell from 351 to 49 ms. All 84 test images matched build 542 byte for byte.

All 372 selected tests passed in Debug and both optimized builds. The three saved Photoshop Gradient Map differences remain.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-543) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_543.md).

## 2026-11-17 — Step 542: get the same gradient pixels on Apple Silicon and Intel

Linear and Perceptual gradients now round the nonlinear part of sRGB the same way across the two builds. All 18 Gradient Map buffers that differed in build 541 now match, and the 32 tested Brush buffers are byte-identical to the prior build.

All 370 selected tests passed. The same three RGB8 Gradient Map fixtures still differ from Photoshop by at most one RGB8 level.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-542) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_542.md).

## 2026-11-17 — Step 541: faster feedback with large brushes

The brush preview and flat compositor now write changed pixels one tile at a time. In the 24 MP hosted workspace, the 1,800 px brush showed its first preview in 489 ms, down from 802 ms. The 5,000 px brush took 2.50 seconds, down from 3.61.

All 266 selected tests passed. The compiled builds reproduced all 32 brush outputs and 144 composite buffers from build 540 on each architecture. The larger brushes still need further responsiveness work.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-541) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_541.md).

## 2026-11-17 — Step 540: get the same linear Brush pixels on Apple Silicon and Intel

A single-precision power calculation in the sRGB transfer caused six Brush cases to disagree across the two builds. The transfer now calculates that step at higher precision and rounds to Float32. All 32 tested Brush outputs agree across architectures. The compiled transfer also agrees on every nonnegative finite Float32 input, and all 251 selected tests passed.

The 5,000 px Brush still takes 3.70 seconds to draw its first preview in the 24 MP hosted test. The smaller 64 px Brush drew 119 times during two seconds of input.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-540) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_540.md).

## 2026-11-17 — Step 539: render large brush dabs faster

The 5,000 px color-dynamics test took 0.52 seconds on Apple Silicon, down from 1.99. Brush rendering now updates one tile at a time.

All 205 selected tests passed. The optimized Apple Silicon and Intel builds reproduced the same bytes for both full-size brush tests. Live editing cadence still needs measurement.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-539) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_539.md).

## 2026-11-17 — Step 538: use a 5,000 px brush

Set a primary Brush diameter up to 5,000 pixels from the native controls or API. Large strokes process small regions before committing, with the same Undo and recorded Action behavior.

All 204 selected checks passed. The optimized Apple Silicon and Intel versions rendered the same bytes for a full-size dab and the 24 earlier Brush samples. Wide strokes still need performance work.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-538) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_538.md).

## 2026-11-17 — Step 537: record Pencil strokes in Actions

The Pencil now plays back in Actions. A recorded stroke keeps the points, brush settings and destination. Auto Erase checks the first pixel in the playback document, so the same step can switch between foreground and background on different images.

All 199 selected tests passed in Debug, optimized Apple Silicon and Intel under Rosetta. A new 24-dab Photoshop comparison measured the Brush's edge softness across six sizes. Exact brush pixels still differ.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-537) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_537.md).

## 2026-11-17 — Step 536: Shift-click with Brush and Pencil

Paint a point, then Shift-click to draw a straight connection. The pointer shows when there's a point to connect to. One Undo removes the connection.

All 178 selected tests passed in Debug, optimized Apple Silicon and Intel under Rosetta. The desktop and API produced the same Photato document for both tools. A Brush Action also replayed the connection. Photoshop's brush left different alpha samples in the test sheet, so exact Brush output still needs work.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-536) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_536.md).

## 2026-11-17 — Step 535: set the ordinary Brush to 10% smoothing

The Brush opens at 10% smoothing. You can still set it to 0%, and your choice follows the workspace across document tabs. Saved Actions and presets use their recorded settings.

All 167 selected tests passed in Debug, optimized Apple Silicon and Intel under Rosetta. For the tested corner stroke, the new default produced the same native pixels from the desktop, HTTP and recorded replay. Exact Photoshop brush pixels and physical display timing still need verification.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-535) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_535.md).

## 2026-11-17 — Step 534: start the Brush worker during input

Photato now queues work for the first mark during input. The worker starts a median 0.23 ms after input. Across two rounds of the 24-megapixel test, the median time through the first AppKit draw was 27.52 ms to 20.77 ms.

All 114 selected tests passed in Debug, optimized Apple Silicon and Intel under Rosetta. The preview and the committed stroke matched the complete native command. Undo restored the original. Physical editing cadence and Photoshop Brush pixel comparisons remain open.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-534) · [Measurements](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_534.md).

## 2026-11-17 — Step 533: start the first Brush frame sooner

On a ready canvas, Photato starts preparing the first Brush mark when the input arrives. The following frames still collect every sample. In the 24-megapixel AppKit test, median time from input to preparation fell from 18.12 ms to 0.20 ms. The median time through software drawing was 29.45 ms to 29.14 ms.

All 100 selected checks passed in Debug, optimized Apple Silicon and Intel under Rosetta. The measured stroke matches the full native command before and after commit, with one Undo. Physical display timing and Photoshop Brush pixel comparisons remain open.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-533) · [Measurements](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_533.md).

## 2026-11-17 — Step 532: reuse tiles after recompositing

A small edit used to write every pixel in the composited patch back into the canvas. Photato can now reuse complete tiles and copy just the affected rows at an edge. On the 24-megapixel Brush test, p95 for installing the patch fell from 0.96 ms to 0.16 ms. The composite and preview hashes matched build 531.

All 99 selected tests pass in Debug, optimized Apple Silicon and translated Intel. The retained Photoshop 2026 files cover 20 owned RGB32 examples. Their represented merged pixels match. The first input driver showed a longer delay before preparation. The independently scheduled test recorded a lower end-to-end p95. Physical display timing and the broader Photoshop workflows still need verification.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-532) · [Measurements](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_532.md).

## 2026-11-17 — Step 531: find the tiles a stroke changed

An edit to one part of a large canvas used to sort tile keys for the whole image. The damage check now skips tiles that share the same pixel storage as the previous frame. In the 24-megapixel test, p95 for a single-tile damage check fell from 1.58 ms to 0.33 ms. The complete preview, reduced preview and working sample hashes matched build 530.

All 90 selected tests pass in Debug, optimized Apple Silicon and translated Intel. The hosted AppKit tests time the application through drawing. Physical 60 fps and Photoshop comparisons remain open.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-531) · [Measurements](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_531.md).

## 2026-11-17 — Step 530: send ready previews straight to AppKit

When a preview is ready, Photato now asks the attached AppKit canvas to draw. On the hosted Brush test, the median wait between the preview being ready and the draw beginning fell from 6.49 ms to 1.46 ms. In the same test, input-to-draw p95 fell from 14.36 ms to 9.86 ms.

All 59 selected tests pass in Debug, optimized Apple Silicon and translated Intel. The original 1200 × 800 fixture provides the before-and-after comparison. A separate 24 MP layered test verifies the new AppKit path and exact brush pixels. Physical display timing still needs testing.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-530) · [Measurements](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_530.md).

## 2026-11-17 — Step 529: test a different way to store canvas previews

I tried sharing unchanged memory between brush previews on large canvases. The previews matched the old bytes, but the 24-megapixel benchmark became slower. The separate memory test also rose from about 106 MB to 199 MB with two frames retained. I kept the results and restored build 528.

A follow-up using an AppKit test window found that the Brush preview often waited around 11 ms between being ready and the draw beginning. That delay is the next place to look. The test measures AppKit callbacks. Physical display timing still needs testing.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-529) · [Measurements](../PhotoCraftSwift/docs/CANVAS_PREVIEW_EXPERIMENT_529.json).

## 2026-11-17 — Step 528: open JPEG XL still images

Photato can open JPEG XL stills through File > Open and the optional API on systems with an ImageIO reader for the format. The two lossless fixtures, one RGB8 and one RGBA16, match all 280 authored sample values. The imported image remains separate from its original file and can be saved as a native document.

ImageIO presented a two-frame test file as one image. Photato now checks the codestream before it decodes the file and rejects animations with an explicit message. JPEG XL export and wider color and HDR checks remain open. The installed Photoshop Open dialog was reached, but it did not open the fixture folder through automation.

[Workflow](../PhotoCraftSwift/docs/JPEG_XL_IMPORT.md) · [Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-528).

## 2026-11-17 — Step 527: avoid repeat save format scans

The Save As panel and API now reuse their writable-format decisions. JPEG and OpenEXR with transparency disabled use the existing exact opacity check. Once the raster is known to be opaque, another check can use that result until an alpha edit invalidates it.

All four new tests pass. Two broader runs hit an inherited channel-separation HTTP connection error, also reproduced on build 526. That test passed with the rest of its class in isolation on both builds. The timing evidence covers opacity checks on 24 and 36 megapixel images.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-527).

## Source update — 16 November 2026, builds 525–526

Selections now retain their exact contour during ordinary painting previews. Rectangular and elliptical marquees can be moved with Space while being drawn, then resized again after Space is released. Polygon vertices no longer start a drag of the old selection.

All 86 selected tests pass in Debug, optimized Apple Silicon and translated Intel, including 15 new tests. The universal package passes its checks. Native launch and window title are verified; live editing and save/reopen remain unqualified because the automation controls stalled in macOS's file chooser. Full functionality and physical 60 fps remain open.

[Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_526.md) · [525 record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-525) · [526 record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-526).

<a id="dev-step-526"></a>

## 2026-11-16 — Step 526: reposition a marquee while drawing

Hold the mouse button while drawing a rectangular or elliptical selection, press Space and move it, then release Space to resize again. The draft retains its combine mode, anti-alias and feather settings. Escape, tool/focus/source changes and busy-state changes discard it. An unfinished polygon also keeps ownership of its later clicks, including clicks inside the previous selection.

The new tests cover both marquee tools and all 16 modifier combinations, final mouse-release movement, cancellation, history, Actions, archive and the existing HTTP selection.shape command. The first polygon cursor assertion confused the toolbar icon with the existing lasso cursor; that test-only correction and the interrupted broad run are retained. No production binary or prior test assertion changed for the repair.

All 86 selected tests and all 15 new tests across builds 525–526 pass in each tested configuration. The universal app launches with Photato - Untitled-1. Native automation then stalls in the system file chooser, so live editing/save/reopen/normal Quit are not marked passed. Full Photoshop cursor/default behavior, temporary Command pixel movement and off-canvas committed selection coverage remain open.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-526) · [Workflow](../PhotoCraftSwift/docs/SELECTION_INTERACTION.md) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_526.md).

<a id="dev-step-525"></a>

## 2026-11-16 — Step 525: retain selection contours during painting

Painting previews used to rebuild the selection outline by scanning the entire dense canvas, even when coverage had not changed. The contour now scans only the selection bounds and is retained for unchanged coverage/view settings. Ordinary pixel, mask and Adjustment Brush previews keep a matching outline on screen while their next image is prepared. Changed or cancelled requests cannot publish a stale or partial contour.

For a small selection on 24/36MP canvases, the optimized contour takes about 0.041ms on Apple Silicon and 0.061ms under Intel translation. The frozen native-524 traversal, recompiled in the same test binaries, takes 217/330ms and 372/563ms. Every contour segment matches. This measures contour preparation; it is not a Photoshop comparison, whole-stroke latency or physical display frame rate.

The initial 22 focused Debug tests pass. Final combined qualification is recorded under build 526. Earlier temporary checkouts had disappeared, so the exact public source and 13 unchanged local model/fixture inputs were restored into a persistent workspace. The older dirty checkout remains untouched. All original scopes and failures remain tracked.

[Detailed record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-525) · [Contour preparation](../PhotoCraftSwift/docs/SELECTION_CONTOURS.md).

## Source update — 2026-11-09, build 524

Selection borders support dragging and arrow keys; replacement feedback starts on press. Canvas Size retains zoom/pan. Debug and normal optimized ARM/translated Intel each pass 65 selected methods, including all 13 new methods. Universal package checks pass; live UI inspection is unavailable this session.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-524) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_524.md).

## Source update — 2026-11-09 UTC, build 523

Layer-mask and Adjustment Brush previews now retain stroke coverage. The owned model workload processes about 60 accepted previews/s; physical display FPS remains unverified. Debug 52/52 and optimized ARM/translated Intel 69/69 selected methods pass. Native mask/adjustment history, Properties, save/reopen/Quit and universal package checks pass.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-523) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_523.md).

## Source update — 9 November2026 UTC, build 522

Masked adjustment previews improve about 23× in the controlled workload. All 30 selected tests pass on optimized ARM and translated Intel, including eight methods since public 520. Actual optimized universal paint/history/Properties/save/reopen/Quit and static package checks pass. Processing remains near 27/s for masks; physical 60 fps and live Sky scrolling remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-522) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_522.md).

## Source update — 9 November 2026 UTC, build 520

Color and vibrance now works with Adjustment Brush through native painting, editable Properties, masks, history, archive, Actions 61 and the optional API. Debug and each optimized architecture pass 46 selected methods/all 12 new. Actual native save/reopen/normal Quit and universal static checks pass. Independent Photoshop output still differs; full B08/A04 and all earlier failures remain open. Next: Q03, major stillneeded.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-520) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_520.md).

## Source update — 9 November 2026 UTC, build 519

Large Sky selection/replacement now retains working-resolution masks/output and visible full-detail previews. Scrolling/zooming imagery stays inside the viewport. Legacy previews, true 100% zoom, existing View shortcuts and read-only API viewport state are tested. Current Debug passes 15 focused checks/all 9 new viewport-display methods; optimized Apple Silicon and translated Intel each pass 63/all 34 new increment methods. Universal static checks pass; actual Sky sheet verification remains open after native inspection disconnected. Full AI09 and earlier failures remain open. Next: B08, major stillneeded.

[519 — Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-519) · [Workflow/API](../PhotoCraftSwift/docs/LARGE_SKY_WORKSPACE.md) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_519.md).

## Source update — 9 November 2026 UTC, build 518

Video keyframes now support multi-selection, an immutable clipboard and atomic paste, delete, move, duplicate and interpolation edits through native controls and the optional API. All 46 selected tests and 12 new tests pass in Debug, optimized Apple Silicon and translated Intel. Actual native group editing, save/reopen and universal static checks pass. Photoshop 2026 supplied the observed menu and single-layer timing/value reference; full SP01 and earlier failures remain open. Next: AI09, major stillneeded.

[518 — Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-518) · [Workflow/API](../PhotoCraftSwift/docs/KEYFRAME_GROUP_EDITING.md) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_518.md).

## Source update — 9 November 2026 UTC, build 517

Generated-image alternatives now remain in one native layer, with a Properties thumbnail chooser, deletion, Undo/Redo and offline save/reopen. All54 selected tests and9 new tests pass in Debug, optimized Apple Silicon and translated Intel. Actual native UI and universal static checks pass. Test images are owned synthetic fixtures; no actual provider generation or Photoshop-output equality is claimed. Full AI07 and prior failures remain open. Next: SP01 timeline/video, major stillneeded.

[517 — Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-517) · [Workflow/API](../PhotoCraftSwift/docs/GENERATED_VARIATIONS.md) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_517.md).

## Source update — 9 November 2026 UTC, build 516

Editable RGB PSD/PSB artboards now retain geometry, backgrounds, presets, children, origins and scoped guides. Debug and optimized Apple Silicon pass 74/74 selected tests; translated Intel passes 73/74, with the same older nine-assertion paging failure reproduced on retained public515. All 11 new methods and exact owned Photoshop merged references pass in every configuration. Native save/reopen, Photoshop reopen and universal static checks pass. Full I04/L07, prior failures and full parity remain open.

[516 — Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-516) · [Workflow/API](../PhotoCraftSwift/docs/PSD_ARTBOARDS.md) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_516.md).

## Source update — 9 November 2026 UTC, build 515

Original artboard projects now open with editable bounds, backgrounds, presets and children. Reframing/export preserves saved source appearances. All 46 selected tests and all 10 new methods pass in Debug, optimized Apple Silicon and translated Intel. Native Properties, Cancel, history, Save As/reopen and normal Quit pass, as do universal static checks. Full I03, editable PSD/PSB artboard interchange and earlier failures remain open.

[515 — Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-515) · [Workflow/API](../PhotoCraftSwift/docs/PCRAFT_ARTBOARDS.md) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_515.md).

## Source update — 9 November 2026 UTC, build 514

Auto-Blend now keeps visible editable source layers when seamless blending is enabled and transparent-area fill is off. Photomerge also retains the photograph names. Fill adds a merged layer; translucent sources still use the documented isolation fallback.

Debug and optimized ARM pass 37/37 focused tests, including all nine new methods. Intel passes 36/37 and eight of nine new methods; its exact linear-RGB comparison remains failed. Native commit, Undo/Redo and saved PSD reopening were checked. The Intel difference is isolated to the same color-transfer behavior in the retained build 513; the stored component comparison is unchanged. The original assertion remains required. Full blending fidelity, large-photo capacity, all prior failures and Photoshop parity remain open.

[514 — Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-514) · [Workflow/API](../PhotoCraftSwift/docs/EDITABLE_PHOTO_BLEND.md) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_514.md).

## Source update — 9 November 2026 UTC, build 513

Legacy Macintosh RGB proofing is now available in the native app and API. Shared Apple RGB profiles also work for document creation and output. Native controls, cancellation, Command-Y and saved/reopened PSD components were checked.

All seven new tests pass in Debug and both optimized architectures. Broader runs pass 54/55 on Apple Silicon and 52/55 on translated Intel. The remaining Gray-profile and frozen-proof failures reproduce on the actual retained build 512 binary; they remain open. The universal package passes static checks and is unlaunched. Full color-proofing and Photoshop parity are unfinished.

[513 — Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-513) · [Workflow/API](../PhotoCraftSwift/docs/APPLE_RGB_PROOF.md) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_513.md).

## Source update — 9 November 2026 UTC, build 512

Merge Channels now works through the native Channels panel and the optional API. Assign grayscale images to RGB, CMYK, Lab or Multichannel output. The result opens as a new document; only the chosen sources close.

All 15 new tests pass in Debug and both optimized architectures. The broader run passes 68/69, with the same legacy Multichannel failure reproduced on public build 511. Actual RGB16 and Multichannel16 saves reopen correctly and match all 960 Photoshop reference component values. Full parity and the recorded cleanup work remain open.

[512 — Merge Channels](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-512) · [Usage/API](../PhotoCraftSwift/docs/MERGE_CHANNELS.md) · [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_512.md).

## Source update — 8 November 2026, build 511

Photoshop rejected our Gray32 PSD exports even though Photato could reopen them. The writer omitted HDR toning metadata for grayscale. That is fixed in the shared native and API export path.

All 32 selected tests pass in Debug and both optimized architectures. Photoshop opens all eight tested PSD/PSB compression variants. A separate Float32 merged-preview difference remains. Merge Channels reference work is recorded, but that command is still in progress.

[511 — Gray32 Photoshop file export](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-511) · [Validation and remaining work](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_511.md).

## Source update — 8 November 2026, build 510

The diary now includes reviewed adjustment values, language/plugin audits and editable gradient profile conversion. The current workflow passes all14new tests in Debug and both optimized architectures, plus a native save/reopen check. The broader run has a known Intel failure, independently reproduced on public506; it remains required.

- [507 — Reviewed adjustment values](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-507)
- [508 — AI, language and plugin acceptance](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-508)
- [509 — Plugin host requirements](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-509)
- [510 — Editable gradient profiles](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-510)

[Validation and remaining gaps](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_510.md).

## Source update — 8 November 2026, build 506

Photato now has a local learned upscaling workflow. Image > Generative Upscale creates a separate 2× or 4× document using an optional BSD-licensed Real-ESRGAN model. The original stays unchanged. Native progress, cancellation and API create/cancel share the same preparation.

All 46 selected methods pass in Debug, optimized Apple Silicon and translated Intel; 19 archive-tool checks pass. The diary includes the failed compiles, Intel half-precision repair and inherited archive path-guard correction. This remains an unfinished development alpha.

- [506 — Local learned upscaling](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-506)
- [Workflow and API](../PhotoCraftSwift/docs/LOCAL_SUPER_RESOLUTION.md)
- [Validation and remaining gaps](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_506.md)

## Source update — 8 November 2026, build 505

Generated backgrounds now prepare bounded references from larger masked subjects. The image workspace also offers an explicit request to edit a reference image on eligible Apple Silicon Macs running macOS 27 or later. Ordinary editing still targets macOS 14+.

All 81 focused methods pass in Debug, optimized Apple Silicon and translated Intel, including 20 new methods from 504–505. The records include failed attempts, the unresolved native AI-sheet connection failure and the limits of the model checks.

- [504 — Background generation on large documents](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-504)
- [505 — Edit a reference image](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-505)

[Source delivery and remaining gaps](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_505.md). Standalone website promotion remains pending.

## Source update — 8 November 2026, build 503

People selection now works beyond the former small-image admission limit. Apple text-service readiness explains missing device, system, model or signed-capability requirements. The Remove tool can mark background people for review before an explicit apply.

The current source passes 114 focused methods in Debug and each optimized architecture, including all 31 new 501–503 methods. The diary records the failed attempts and the portrait-classification correction. Full Photoshop functionality and output parity remain unfinished.

- [501 — Select People on large documents](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-501)
- [502 — Report Apple text-service availability](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-502)
- [503 — Review people before removal](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-503)

[Source delivery, validation and remaining gaps](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_503.md). The standalone website and canonical historical-evidence pipeline remain separately pending.

## Source update — 8 November2026

Build500 passes its42 focused Debug tests and the same42 optimized tests on Apple Silicon and translated Intel. Actual sandboxed export, Cancel/history and normal Quit checks pass. This source snapshot includes the work through500; it does not establish full Photoshop parity or a full-suite pass.

- [487 — Share the person-selection model](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-487)
- [488 — Image styles and canvas size](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-488)
- [489 — Native Remove tool](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-489)
- [490 — Generated backgrounds](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-490)
- [491 — Reference images for generation](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-491)
- [492 — Reviewed edit plans](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-492)
- [493 — Profile changes on large documents](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-493)
- [494 — Directory durability](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-494)
- [495 — Paged Warp](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-495)
- [496 — PSD vector path semantics](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-496)
- [497 — Untagged files and sandboxed copies](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-497)
- [498 — Large colour-mode files](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-498)
- [499 — Paths to Illustrator](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-499)
- [500 — Repair native asset export](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-500)

The detailed private attempt records remain retained. The canonical history-index and website refresh are still pending; [delivery details](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_500.md).

# Photato development diary

<!-- process-note:start -->
## Source code and compatibility testing

Photato is a native Swift image editor targeting Photoshop 2026 functionality. The open-source PhotoCraft Rust project provides inspiration and licensed implementation material. Photoshop 2026 defines the behavior we need to reproduce. Ported code keeps its MIT/Apache licensing and credits. We record the source and license of dependencies and test fixtures.

For Photoshop compatibility, we use public Adobe documentation and Photoshop’s normal interface with our own test artwork. We record controls, defaults, shortcuts and results, and examine saved files. Some compatibility facts come from installed metadata and script definitions; Adobe’s script code is not incorporated into Photato.

We port licensed PhotoCraft code where suitable and write independent Swift code for the editor, macOS interface and APIs. We have not decompiled or disassembled Photoshop executables, extracted proprietary algorithm code, or copied Adobe’s proprietary implementation into Photato.

Tests compare results with the original Rust implementation, public file specifications and Photoshop-generated test files. They cover editing, previews, cancellation, undo/redo, saving and APIs. Byte-identical results are claimed only for tested cases. Mismatches and untested behavior remain in the record, along with source/build hashes, commands, failed attempts and repairs.

This is independent implementation with black-box compatibility research. Research and implementation happen within the same project, so this is not a claim of formal clean-room separation. Observing behavior and examining saved files are part of the process; the diary does not claim that no reverse engineering of any kind occurred. The restriction on decompiling, disassembling or copying Photoshop’s proprietary implementation remains explicit.

<!-- process-note:end -->

**Release policy — updated 6 November 2026:** Photato will be a free and open-source release under MIT OR Apache-2.0, without tips, donations, in-app purchases, subscriptions or paid feature unlocks. The repository is now public at the maintainer’s request; application releases remain manually approved. Earlier entries describe the former purchase experiment as history; step237 records its removal.

<!-- current-status:start -->
<!-- current-status-step:1072 -->

Build 1072 is published on `main` and `development` with **6,656 passed, 0 failed, and 16 skipped** across all 6,672 optimized Apple Silicon tests (0 missing, 0 crashes) and a verified Universal (`arm64` + `x86_64`, `99.05 MiB`) preview archive. Closes and hardens all **17 tracked near-exact cases** across Waves 4, 6, 6b, 8, and Wave 9+ Angle Gradient (**4 newly passing `>= 99.0%` both**, including **2 new literal `100.000%` bit-exact** cases `outer_glow_precise_s6_rgb8` & `auto_color_rgb8` plus `grad_overlay_angle_rgb8` & `gradfill_angle_rgb8`, lifting Wave 9+ to **20 / 24 = `83.3%`** and all **17 / 17** tracked cases to `100.000% <= 1` step), raising combined Waves 1–9+ live Photoshop `27.2.0` parity to **241 / 273 (`88.3%`) >= `99.0%` exact** (**217 / 273 bit-exact**, **254 / 273 `<= 1` step**).

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1072) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1072.md)
<!-- current-status:end -->

## The brief and the decisions that shaped the project

The original brief was to inspect PhotoCraft, plan the port, implement it module by module, and test each module. The target became Photoshop 2026 functionality in a fully native Swift application for macOS 14 and later, with a universal application for Apple Silicon and Intel. Optional Apple AI belongs behind platform and availability checks. The maintainer clarified at step335 that Rust is a source of inspiration, not a required first parity milestone. Missing Photoshop workflows determine the work, regardless of whether Rust implements them.

The maintainer then made several decisions that continue to govern development:

- Use Photoshop's interface, menu structure and factory shortcuts by default. A visible menu item does not establish that its function is implemented.
- Allow Apple's Private Cloud Compute as well as eligible on-device features, and describe which service is actually used.
- Release the work as an open-source fork with clear PhotoCraft attribution. Name the application **Photato**, and use the supplied icon.
- The earlier optional App Store tip experiment was removed at step237. The current release is free and open source, with no purchases or paid feature unlocks.
- Include a native Xcode project alongside the package-based build and test workflow.
- Maintain both the Photato API and an interface compatible with the published Adobe Photoshop API wherever that contract defines the operation. Desktop and API operations share the native engine.
- Record every development change, including failures and removals, from the beginning.
- Follow the current seven-pass order: **major quick wins, major still needed, minor quick wins, minor still needed, major cleanup, minor cleanup, final settings/checks**. UI, menus, shortcuts, APIs and focused tests stay with each delivered function. Full original acceptance still governs package closure.

These decisions were made at different points. The dated account below preserves those changes instead of rewriting the past as though the final requirements existed from day one.

## 7 October 2026

### Establishing the native application

The first audit inventoried 24 Rust crates and 626 unique source menu identifiers. The Swift project separated the editing model, imaging and PSD support, optional AI, and native application. Early implementation covered sparse raster storage, blending, documents, commands and history, basic tools, native storage, and a deliberately limited PSD reader and writer. The initial milestone recorded 40 passing tests and a universal build targeting macOS 14. It also recorded repairs to canvas redraw, preview tone mapping, imported-file protection, gesture history, and signing affected by Desktop synchronization. The initial sequence was later expanded retrospectively; it is not a recovered edit-by-edit transcript. [Initial source audit and port](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-001)

A professional-workflow plan distinguished source parity from Photoshop parity. Inspection of the source corrected several earlier descriptions of supposedly missing Rust functionality, so those implementations remained part of the porting obligation. Inspection of the running Photoshop interface then guided a native workspace with grouped tools, document tabs, options, layers, adjustments, rulers and scrollers. Unsupported tools stayed visibly unavailable. [Workflow plan](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-002), [first workspace](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-003)

### Correcting the AI policy

An early platform policy excluded Image Playground where it would use cloud computation. At the maintainer's request, that exclusion was removed and Private Cloud Compute was re-enabled subject to Apple's actual availability checks. The UI was changed so cloud-generated results would not be described as on-device. Local prompt refinement remained a separate capability. At that checkpoint the services were unavailable or still preparing on the test machine; live generation was not claimed. [Private Cloud Compute change](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-004)

### Geometry, selections, masks and editable documents

The port gained Free Transform, image and canvas sizing, resolution handling, resampling and undoable whole-canvas geometry. Selections expanded to coverage masks, ellipses, freehand and polygon tools, combinations, inversion and feathering. Direct pixel-mask editing, independent mask transforms, density, feather, enable/link state and PSD mask interchange followed. Independent Photoshop files exposed ordering and mask details that native round trips could not reveal. [Geometry](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-005), [selection coverage](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-006), [independent masks](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-007)

PSD support expanded to compressed channels and higher bit depths. Photoshop comparisons revealed that float PSD samples require linear-light handling, leading to corrections in storage and composition. Layer groups, clipping, editable paths and vector masks followed. Further work covered editable solid fills, edge feathering, mask commands, the clipboard and more compact native raster archives. The entries preserve measured residual errors rather than calling the whole format equivalent. [High-depth PSD](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-009), [groups](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-010), [paths and vectors](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-011), [solid fills](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-012), [mask and clipboard sequence](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-015), [archive changes](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-018)

### Attribution, support and the Photato name

Open-source attribution, bundled licenses and optional project/support links were introduced first. The App Store requirement then changed the support design: external donation destinations were replaced with StoreKit consumable tips, the external funding template was removed, and legacy donation metadata was ignored. Simulated StoreKit tests covered purchase and transaction recovery paths, while production registration, prices and release qualification remained open. The application was renamed Photato without removing upstream PhotoCraft credit or silently renaming every internal module. [Fork and attribution](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-008), [tips and removals](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-013), [Photato branding](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-014)

### Adjustments and independent references

The adjustment sequence added manual Levels, histograms and automatic correction, Curves, Hue/Saturation, Desaturate and Color Balance. The work included editable adjustment layers, destructive preview/apply paths, masks, history and PSD records. External Photoshop-produced fixtures exposed Hue/Saturation and Colorize differences that required corrections. The diary keeps source-algorithm agreement separate from Photoshop-output agreement. [Levels](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-019), [histograms](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-020), [Curves](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-021), [Hue/Saturation](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-022), [Color Balance](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-023), [reference-driven correction](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-024)

[Latest entries](../DEVELOPER_DIARY.md) · [Archive index](README.md) · [Previous page](part-09.md) · [Next page](part-07.md)
