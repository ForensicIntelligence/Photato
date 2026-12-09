# Photato build 1033 (Steps 1021–1033)

The complete optimized Apple Silicon regression ran all **6,615** tests: **6,599 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions (682.4s). Builds 1021 through 1033 clear **all 163 remaining pending Photoshop 2026 commands** end-to-end across Core/Imaging, native desktop menus/dialogs/panels, and the authenticated Photato `/v1` Automation API (30 new API commands bringing `AutomationCommand.definitions` from 319 to **349**), reaching **657 partial / 0 pending** out of 657 cataloged commands in `COMMAND_PARITY.csv`. GitHub's `main` and `development` branches both carry build 1033. Estimated desktop workflow parity is 75%.

## Implemented command milestones (Steps 1021–1033, 163 commands)

- **Step 1021 (10):** `Layer > Matting` (`Remove Black Matte`, `Remove White Matte`, `Defringe…`, `Color Decontaminate…`), `Image > Trap…`, `Edit > Fade…` (`Shift+Cmd+F`), destructive & non-destructive `Brightness/Contrast…`, `File > Scripts > Flatten All Layer Effects`, and `Layer > Layer Style > Create Layer`.
- **Step 1022 (11):** `Edit > Transform > Again` (`Shift+Cmd+T`), Warp split commands (`Split Warp Horizontally / Vertically / Crosswise`, `Remove Warp Split`), all 5 `Layer > Combine Shapes` boolean/merge operations, and `Select > Convert to Shape`.
- **Step 1023 (23):** `View > Extras` (`Cmd+H`), all `View > Show` overlays & `Show Extras Options…`, all `View > Snap To` targets, and Slices (`Layer > New Layer Based Slice`, `View > Lock Slices`, `View > Clear Slices`).
- **Step 1024 (15):** All 9 `View > Pixel Aspect Ratio` presets + Custom/Delete/Reset + `Pixel Aspect Ratio Correction`, `View > 32-bit Preview Options…`, `View > Pattern Preview`, `Pixel Art Preview`, and linear-sRGB Viénot-Brettel `Protanopia` & `Deuteranopia` color-blindness soft proofing.
- **Step 1025 (16):** All 16 `Window > Arrange` multi-document tiling/cascade layouts, `New Window`, and `Match Zoom` / `Match Location` / `Match Rotation` / `Match All`.
- **Step 1026 (18):** Built-in `Window > Workspace` presets (`Photography`, `Painting`, `Graphic and Web`, `Motion`, `Pixel Art`), 9 floating utility panels (`Histogram`, `Info` (`F8`), `Navigator`, `Notes`, `Measurement Log`, `Character Styles`, `Paragraph Styles`, `Tool Presets`, `Modifier Keys`), and `Window > Options` / `Window > Tools` toggles.
- **Step 1027 (15):** `Type > Anti-Alias` (all 7 modes on `TextTypography.antialiasMode`), `Type > Font Preview Size`, and `Type > Language Options`.
- **Step 1028 (8):** `Type > Create Work Path` and `Type > Convert to Shape` (CoreText `CTFontCreatePathForGlyph` glyph outlines), `Type > Update All Text Layers`, `Manage/Replace All Missing Fonts`, `Paste Lorem Ipsum`, and `Load/Save Default Type Styles`.
- **Step 1029 (11):** All 10 `Layer > Video Layers` frame/footage/restore/reload/rasterize operations plus `Layer > Rasterize > Video`.
- **Step 1030 (6):** All 6 `Image > Analysis` commands (`Set Measurement Scale`, `Select Data Points`, `Record Measurements` (`Shift+Cmd+M`), `Ruler Tool`, `Count Tool`, `Place Scale Marker…`).
- **Step 1031 (16):** Unified 16-tab `Photato > Settings…` window (`PhotatoSettingsStore` + `PhotatoSettingsView`) plus `settings.configure` API.
- **Step 1032 (6):** `Edit > Search` (`Cmd+F`), `Edit > Check Spelling…` (`NSSpellChecker`), `Edit > Toolbar…`, and `Edit > Presets` (`Preset Manager…`, `Migrate Presets`, `Export/Import Presets`).
- **Step 1033 (8):** `File > Automate` (`Create Droplet…`, `Conditional Mode Change…`, `Lens Correction…`), `File > Export > Save for Web…` (`Alt+Shift+Cmd+S`), `Generate Image Assets` (`ImageAssetsGenerator`), `File > Import` (`Notes…`, `Images from Device…`), and `File > Scripts > Browse…`.

## Universal preview verification

- **Archive:** `downloads/Photato-universal.zip` (`103,220,378` bytes, SHA-256 `b8e6e487cd1e42df866ccbc034e097a23ae20bf2a7040a2fb2ea97d1b319335b`)
- **Universal binary:** `Photato Preview.app/Contents/MacOS/Photato` (`144,343,872` bytes, SHA-256 `2bb6852b068c8ce9c94f2e2e7d1ab4018d4b31d26cb1c30a29e977f5b18597fe`, slices `arm64` + `x86_64`, `minos 14.0`)
- **Signing:** ad hoc (`codesign --verify --deep --strict` passed)
- **Offscreen workspace launches (`--snapshot`):**
  - Apple Silicon (`arm64`): passed (SHA-256 `a21203d8933206baf99619144421c77a7a4a6c9845070fca2b5ea682d019daaf`)
  - Intel under Rosetta (`x86_64`): passed (SHA-256 `7d0370ccde9abeeb30dd71a4d4ff32087e6583716123a6bbe51bde01c96174d9`)

## Qualification boundaries

- **Full regression:** 6,599 passed, 0 failed, 16 skipped (14 optional on-device CoreML diffusion/upscaling tests + 2 large-corpus responsiveness tests), 0 missing, 0 interruptions on Apple Silicon (`arm64`).
- **Unverified on this host:** physical Intel hardware execution, macOS 14 runtime execution (built with `minos 14.0` on macOS 26/27 SDK), the 16 skipped optional-model/corpus cases, and pixel-for-pixel Photoshop 2026 acceptance across newly added commands.
