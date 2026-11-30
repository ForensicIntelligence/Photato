# Keep linked feathered masks editable when scaling

Axis-aligned Bicubic Free Transform now stores eligible linked RGB8 masks on the resized raster layer grid. The scale keeps Feather editable and can be saved to PSD and PSB. The zoomed preview uses the same mask phase as commit.

Two owned Photoshop 27.2.0 desktop captures reproduced all 11,542 stored mask bytes, 9,648 editable RGBA pixels and 66,816 merged pixels on both optimized architectures. The affected region accounted for 13,256 of the merged pixels. The native and authenticated API workflows agreed and Undo restored the originals.

Both architectures passed 857 selected tests. The output audit recorded 106 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 e24a425ad02a400b7991e459982d6d68fce01a779311b1bf178d912e05ea296e.

**Development progress.** 24d 18h 39m 54s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

The two Adobe captures used black and white mask exteriors and different layer offsets. The resampled mask uses the stored grid of the committed layer. The saved files retained the original 3.5 px Feather setting.

The verified workflow covers eligible positive RGB8 Bicubic scales with linked raster masks inside the dense processing budget. Large paged masks, unqualified transforms, and other interpolation modes still need independent evidence.

[Qualification receipts](SOURCE_PUBLICATION_914.json) · [Adobe Free Transform](https://helpx.adobe.com/photoshop/desktop/crop-resize-transform/resize-adjust-resolution/transform-images-shapes-and-paths.html)
