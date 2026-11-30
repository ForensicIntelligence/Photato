# Keep Warp previews moving during a drag

During a Warp drag, the workspace now finishes the render in progress and keeps the newest pending controls. The canvas can update while the pointer is moving, and Commit applies the latest completed edit.

Three focused Xcode Debug tests covered continuous controls, the final preview, Commit, Undo and the authenticated Photato API. Both optimized architectures passed the focused Warp tests.

Both architectures passed 864 selected tests. The output audit still records 112 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 59d4ffc334609a0c1470ead1892ccbb6f511c3f3a6cf028d9862ead3b48936a9.

**Development progress.** 24d 19h 55m 10s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

The live panel used to cancel each frame and wait 80 ms after every control change. The workspace now replaces queued values while a worker finishes its frame. Cancel retires the worker, and the native and API commands share the same edit implementation.

The RGB8 Photoshop Arch 35% capture matched 559 of 6,071 affected merged pixels in a separate Debug comparison. Physical display pacing, exact Warp sampling and linked-mask geometry remain open.

[Qualification receipts](SOURCE_PUBLICATION_919.json) · [Adobe Transform Warp](https://helpx.adobe.com/photoshop/desktop/effects-filters/artistic-stylize-filters/reshape-and-distort-images-with-transform-warp.html)
