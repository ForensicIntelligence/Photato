# Photato build 1042 (Steps 1034–1042 — Phase 1 Complete)

The complete optimized Apple Silicon regression ran all **6,632** tests: **6,616 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions (696.6s). Builds 1034 through 1042 complete **Phase 1**: all **9 remaining interactive toolbar tools** (`65 / 65` toolbar tools natively mapped, `0` unported) and all **62 remaining local desktop menu commands** (`718 / 732` live menu commands, leaving only 14 Adobe-cloud/account-only placeholders), with `MENU_PARITY.csv` synchronized directly from `PhotoshopMenuTests`. GitHub's `main` and `development` branches both carry build 1042. Estimated desktop workflow parity is 80%.

## Implemented Phase 1 milestones (Steps 1034–1042)

- **Step 1034:** Interactive **Perspective Crop** tool (`PerspectiveCropQuad`, exact 3×3 projective homography solver & bilinear rectifier, 3×3 perspective grid canvas overlay, draggable corner handles, and W/H/Resolution Options Bar).
- **Step 1035:** Interactive **Slice** tool (`SliceToolEngine`, drag-to-create/select/divide/delete/lock slices on canvas, and `SliceAssetExporter` PNG batch export).
- **Step 1036:** Interactive **Color Sampler** (up to 10 persistent `#1`–`#10` RGB/CMYK/Lab/HSB/Hex pins with N×N averaging), **Ruler** (distance, angle, Option-drag protractor, Straighten Layer), and multi-group **Count** canvas tools.
- **Step 1037:** **History Brush** & **Art History Brush** (`HistoryBrushEngine`, painting and 8 stylized artistic dab modes directly from any selectable state in `HistoryPanel`).
- **Step 1038:** **Type Mask** (horizontal & vertical CoreText antialiased glyph selection mask with Quick-Mask preview) and **Rotate View** (non-destructive viewport rotation with 15° Shift snap and compass rose HUD) — **65 / 65 toolbar tools natively mapped**.
- **Step 1039:** `Layer > Copy CSS`, `Layer > Copy SVG`, `Layer > Smart Objects > Rasterize`, `Layer > Rasterize > Type / Layer Style / Generative / 3D`, `Edit > Paste Special > Paste without Formatting`, `Edit > Transform > Convert warp anchor point / Toggle Guides`, `Edit > Adobe PDF Presets…`, `Edit > Remote Connections…`, and `Edit > OpenColorIO Settings…`.
- **Step 1040:** All 7 remaining `Type > OpenType` tags (`jalt`, `jp78`, `expt`, `trad`, `palt`, `hkna`, `ital`), all 4 `Type > Convert to Dynamic Text` modes (`Block`, `Circle`, `Arch`, `Bow`), `Type > Match Font…` (`FontMatcherEngine`), and all 12 `Type > Language Options` CJK/Middle-Eastern toggles & Arabic/Hindi/Farsi numeral transforms.
- **Step 1041:** `Filter > AI Denoise…` (edge-preserving bilateral luma/chroma), `Filter > AI Sharpen…` (halo-suppressed adaptive deconvolution), `Filter > Neural Filters…` (6 local modes: Skin Smoothing, Colorize, Super Zoom 2×, Style Transfer, Depth Blur, JPEG Artifacts Removal), `File > Scripts > Load Multiple DICOM Files…` (`DICOMParser`), `File > Automate > PDF Presentation…` (`PDFPresentationExporter`), `File > Open as Smart Object…`, and `File > Import from iPhone or iPad`.
- **Step 1042:** Remaining 4 `Photato > Settings…` tabs (`Notifications`, `Image Processing`, `Technology Previews`, `Product Improvement`), `View > Actual Size`, `Plugins > Plugins Panel`, `Window > Canvas HUD`, `Comments`, `Materials`, `Version History`, `Application Frame`, `Contextual Task Bar`, `Help > What's New…`, `System Info…`, `GPU Compatibility…`, `MENU_PARITY.csv` sync (`718 / 732`), full release verification, and Universal Build 1042.

## Universal preview verification

- **Archive:** `downloads/Photato-universal.zip` (`103,720,107` bytes, SHA-256 `26240f28558738957891af88b625c7cf7cb92b19a11f364a92f41ce5a590015f`)
- **Universal binary:** `Photato Preview.app/Contents/MacOS/Photato` (`145,522,848` bytes, SHA-256 `995c4d42d3fbfbc67ef8ab36855b8daee06ddff01ef9b16678e41c1ce49e09cb`, slices `arm64` + `x86_64`, `minos 14.0`)
- **Signing:** ad hoc (`codesign --verify --deep --strict` passed)
- **Offscreen workspace launches (`--snapshot`):**
  - Apple Silicon (`arm64`): passed (SHA-256 `a21203d8933206baf99619144421c77a7a4a6c9845070fca2b5ea682d019daaf`)
  - Intel under Rosetta (`x86_64`): passed (SHA-256 `7d0370ccde9abeeb30dd71a4d4ff32087e6583716123a6bbe51bde01c96174d9`)

## Qualification boundaries

- **Full regression:** 6,616 passed, 0 failed, 16 skipped (14 optional on-device CoreML diffusion/upscaling tests + 2 large-corpus responsiveness tests), 0 missing, 0 interruptions on Apple Silicon (`arm64`).
- **Unverified on this host:** physical Intel hardware execution, macOS 14 runtime execution (built with `minos 14.0` on macOS 26/27 SDK), the 16 skipped optional-model/corpus cases, and pixel-for-pixel >99% Photoshop 2026 acceptance across newly added tools and commands.
