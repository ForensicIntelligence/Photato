# Preview RGB32 pixel masks during Shape Blur

Shape Blur now shows editable pixel masks in the early viewport for eligible large RGB32 Normal stacks.

The preview preserves the mask characteristics and full-layer alpha facts used for compositing. A single nonwhite mask sample outside the viewport can affect the visible result. The new comparisons checked stored and displayed samples for dense and sparse documents against the finished Photato composite. Both optimized architectures also matched the saved Photoshop concave L case across all 12,590,081 editable RGB16 pixels.

The Photoshop radius-nine trapezoid still matches 57 of 303 affected pixels exactly. Dissolve still differs in the independent 50% opacity comparison. Feathered and vector masks, groups, clipping, and non-Normal modes use the completed composite in this build.

Both optimized Mac slices passed 979 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `b5d02e564a406f55cf23a52531dea3309759c5616015df612edfb438ee158b88`.

**Development progress.** 25d 14h 21m 1s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_982.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
