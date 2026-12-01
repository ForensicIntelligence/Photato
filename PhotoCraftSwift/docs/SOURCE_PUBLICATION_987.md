# Preview feathered and independently positioned masks during Shape Blur

Shape Blur now previews pixel masks with their own integer position and feather settings.

The early viewport keeps mask bounds, density, inversion, and outside coverage. The tests compare the early viewport samples with Apply at all three RGB depths. A separate RGB32 case checks how feathered mask samples outside the viewport affect blending.

The preview tests compare against Photato Apply. Adobe comparisons for the positioned feathered operation remain open. Both optimized Mac slices still match all 12,590,081 pixels in the separate Photoshop concave L reference.

Both optimized Mac slices passed 991 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `1b20c1762e4a05a72a83b367000ead4475757e8a20c95f28ccf7cdafa6077386`.

**Development progress.** 25d 15h 57m 31s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_987.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
