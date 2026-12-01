# Preserve live settings for paired folder masks

Photato preserves separate live density and feather settings for both masks on a Pass Through folder in PSD and PSB.

Across both Mac architectures, all 60 editable folder-mask records and the corresponding stored mask channels matched Photoshop. The audit also matched 144 group-end records across the 72 PSD and PSB comparisons.

Merged pixels matched exactly in 38 of 72 comparisons. Each remaining comparison differed by one sample value at up to two merged RGB pixels and two alpha samples. The lowest affected folder-mask result after baking a vector property was 99.644%. Rasterized child masks reached at least 99.824% exact agreement in the affected area, with a largest individual byte difference of 14.

Both optimized Mac slices passed 937 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `ef770c867525d4f7f4da03008f426d5fd7758f63476664ebb1cfccfd93657bbd`.

**Development progress.** 25d 7h 36m 19s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_959.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
