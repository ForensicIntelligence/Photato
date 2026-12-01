# Match RGB16 custom Shape Blur arithmetic and layer bounds

Photato uses Photoshop’s measured RGB16 arithmetic for custom Shape Blur.

Both optimized slices matched every editable and merged sample on the four owned concave L captures with opaque, transparent and sparse transparent inputs. The measured five-pixel preset also preserves editable layer bounds and hidden-colour handling. The native chooser, authenticated filter command, PSD and PSB output and Undo use the same operation.

The seven-pixel trapezoid is exact in 193 of its 196 affected editable pixels. It remains below the 99% affected-region threshold. The earlier strict RGB8 and RGB32 triangle references still differ. This build’s selected suite keeps those two strict references tracked separately. Opaque merged PSD channel counts also differ from the measured Adobe files.

Both optimized Mac slices passed 963 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `3133855a5f078f309a71e42623b29b6c0161dd8df512687bb1e52cff16c73861`.

**Development progress.** 25d 11h 26m 16s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_972.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
