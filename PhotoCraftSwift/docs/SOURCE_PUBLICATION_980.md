# Preview Shape Blur inside a flat Normal raster stack

Shape Blur now previews the selected layer together with the layers above and below it in eligible flat Normal stacks.

The preview respects each layer’s opacity and the active selection. It evaluates the visible region while the complete composite runs. The RGB32 path retains the full-document opacity facts that can affect visible samples. Both optimized architectures exactly matched the 12,590,081 editable pixels in the saved Photoshop concave L case.

An independent Photoshop RGB16 trapezoid at radius 9 matched 57 of 303 affected pixels on both architectures, with a maximum difference of eight stored sample units. This case remains below the output threshold. Masked, grouped and clipped layers and non-Normal blend modes still use the completed composite in this build.

Both optimized Mac slices passed 977 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `835af88b67388a2cfd93b81cee615746b7474d81c8dac66ecaea6d63ff10fb45`.

**Development progress.** 25d 13h 43m 8s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_980.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
