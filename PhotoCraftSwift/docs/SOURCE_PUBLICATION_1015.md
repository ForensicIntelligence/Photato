# Build 1015

December 2, 2026 · America/Vancouver

## Changes

Photato starts in an empty workspace. Opened images default to separate windows, with a tabs preference available in Settings. Shared controls keep the active floating canvas visible. The image window owns its dialogs. Live adjustments, Layer Style, and filters use movable panels. Applied layer effects stay editable under their layers.

The workspace uses the macOS scroll direction. Liquify, Select and Mask, and Content-Aware Fill clip zoomed artwork to the viewport. Layer moves and Sky Replacement retain completed previews during drags. The local generation worker serializes model sessions on Macs with 16 GiB of memory or less.

The Photato API describes window presentation and low-memory scheduling through capability discovery. Existing document IDs, revisions, and edit contracts apply in both tabs and floating windows. The Adobe-compatible interface continues to use the same editing engine.

[Second beta report and fixes](BETA_FEEDBACK_2026-12-02.md) · [UI audit and test follow-up](UI_PRESENTATION_AUDIT_2026-12-02.md)

## Verification

The Apple Silicon Debug run passed all 157 original audit tests plus 19 tests for Filter Gallery textures and image-generation references. The repaired Sky, proofing, and Liquify cases also passed individually. Earlier beta testing exercised the empty workspace, floating PSD, editable Drop Shadow, and Reduce Noise in the running app.

The ad hoc signed Universal preview targets macOS 14.0. The extracted app passed strict signature and resource checks and offscreen launches on Apple Silicon and Intel under Rosetta. The ZIP is 104,824,381 bytes. Its SHA-256 is `d83d91d3ba5506d93122c12dadea140ab90e636d1ccb90f87b32b59ff7c52e84`. It retains the separate preview bundle identifier used by the repository download.

[Machine-readable qualification](SOURCE_PUBLICATION_1015.json)

## Remaining verification

Physical wheel and trackpad checks, sustained layer dragging at 60 fps, multi-display placement, native Intel hardware, and macOS 14 runtime behavior remain open. Local model memory usage still needs an M2 Mac mini measurement. The earlier editable variation PSD round-trip discrepancy remains open.

Recorded development time is 26d 2h 38m 49s. The estimated Photoshop 2026 desktop workflow parity remains 55%.
