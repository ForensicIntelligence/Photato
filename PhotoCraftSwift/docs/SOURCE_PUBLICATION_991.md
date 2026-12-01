# Match more saved RGB32 vector feather settings

Photato now applies the measured Float32 feather and density arithmetic at additional radius settings for saved RGB32 vector masks.

Both optimized builds preserved 62,469 saved coverage samples. Across 21 Photoshop references, 209,715 of 210,000 RGBA pixels matched exactly. The 12.25 px case at 72% density improved from zero to 9,998 of 10,000 exact pixels.

Five translated viewports on a 300,000 × 300,000 document reproduced all 50,000 samples. Editable paths without a saved mask plane and the remaining feather sample differences are open.

Both Mac architectures passed 998 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `44959c3ed9e60d18a3b5ce633f8053a90a217961e0531b198c2435145f86542a`.

**Development progress.** 25d 17h 11m 44s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_991.json) · [Output audit](OUTPUT_PARITY_AUDIT.md)
