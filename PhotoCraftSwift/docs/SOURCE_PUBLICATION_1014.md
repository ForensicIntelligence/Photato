# Build 1014

December 1, 2026 · America/Vancouver

## Changes

Resume the advanced blending work from the public 1013 checkout. Three unpublished studies on the 1011 code line already held independently authored Photoshop PSDs and integrated rendering changes. Their local study numbers are retained in the filenames. Build 1014 integrates that work with the current published source and keeps the feedback and OpenRouter changes in 1012 and 1013.

The integration checked every incoming source and fixture hash against the retained study manifests. Each replaced source file also matched the common ancestor. The change imports 354 source and test inputs. The style validator and authenticated capability lists use the same depth-specific Knockout modes. Color ordering shares the Photoshop-measured Blend If gray calculation, preserving the RGB16 half ties and signed RGB32 arithmetic. The native, Actions and PSD/PSB versions remain unchanged. Photato exposes both values through the existing fields in its Adobe-compatible document manifest.

- [Knockout blend mode and clipping study](KNOCKOUT_BLEND_MODES_1012.md)
- [Palette and Fill Opacity study](KNOCKOUT_PALETTE_1013.md)
- [Darker Color and Lighter Color study](KNOCKOUT_COLOR_ORDER_1014.md)
- [Adobe Photoshop Knockout guide](https://helpx.adobe.com/photoshop/desktop/create-manage-layers/apply-layer-effects/create-texture-effects-with-knockout.html)

## Verification

All 77 selected XCTest cases passed in Apple Silicon Debug, optimized Apple Silicon, and optimized Intel under Rosetta. Each run checked 392 Photoshop-authored merged composites exactly and compared an independently rendered viewport against the corresponding full image. For 154 of those documents, the test exported both editable PSD and PSB, reopened them to check blend mode and Knockout, then compared the saved composite planes common to both files. The other suites cover shared desktop and API changes, Undo and Redo, Blend If, layer comps, OpenRouter, document windows, Levels, and menus. The final pre-integration study passed a broader selection of 1,104 checks per architecture on its earlier source snapshot.

Live checks opened the same RGB16 fixture in Photoshop 2026 and an isolated Photato Debug app. Both displayed Darker Color, 44% Fill and Shallow Knockout. In Photato, a new Deep setting persisted after applying it and Undo restored Shallow. The OpenRouter settings displayed a secure key field and fetched a live model catalog. An editing-capable model was selectable without submitting an inference request.

## Universal preview

The ad-hoc signed Universal preview contains arm64 and x86_64 executables and targets macOS 14.0. The extracted app passed strict signature validation and an offscreen launch on each architecture. The ZIP is 104,587,005 bytes, with SHA-256 `37fa672c05e6def7d810ceac1fa5527e0f9d84cf092bb45d9b5f1c425f7ea25c`. [Qualification record](SOURCE_PUBLICATION_1014.json)

## Remaining work

Combined Knockout with Blend If, active layer effects, wider nesting, and modes outside the depth-specific allowlists remain open. On-canvas editing performance across these combinations remains unqualified. The project stays at an estimated 55% of Photoshop 2026 desktop workflow parity.

For the next step, a fixed integer formula fitted to a variable-alpha matrix also matched a separate opaque-backdrop matrix. It matched 196,608 working pixels across 48 Photoshop composites with Normal blend mode, RGB8 or RGB16 and Red-channel Blend If. The first comparison tried to read flattened opaque controls as layers. The corrected comparison reads their saved merged planes. Combined Knockout and Blend If still requires implementation and qualification in the Swift renderer.

Recorded development time is 26d 2h 34m 53s.
