# Preview grouped and clipped layers during Shape Blur

Shape Blur now previews eligible groups and clipping layers before Apply.

The early viewport shows nested isolated and Pass Through raster groups with their masks, group opacity, and clipping order. The AppKit tests compare the preview with Apply at all three RGB depths. The RGB32 test also checks a mask outside the viewport that changes the visible result.

Grouped preview output was checked against Photato Apply. Photoshop output for the grouped operation remains open. Both optimized architectures still match all 12,590,081 pixels in the separate Photoshop concave L reference.

Both optimized Mac slices passed 988 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `40106784c615901aa96cf953727417345838e647bf148917db38f1530a7814fd`.

**Development progress.** 25d 15h 37m 28s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_986.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
