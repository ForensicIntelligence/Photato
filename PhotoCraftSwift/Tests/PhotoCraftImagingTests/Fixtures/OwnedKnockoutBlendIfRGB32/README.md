# RGB32 Knockout with Blend If reference files

These 64 × 64 test documents use deterministic color and alpha patterns authored for Photato. The project distributes the inputs and reference samples under MIT OR Apache-2.0. Photoshop 2026 version 27.2.0 saved both reference sets.

Sixteen files have a locked Background and exercise Shallow and Deep Knockout with Normal mode at zero and 123/255 Fill. Eight files have variable alpha in the source and backdrop, a Pass Through folder and Fill up to 255/255. Both sets exercise the Red ranges for This Layer and Underlying Layer alone and together. The zero-range controls in the opaque set check the pre-existing Knockout path.

The locked Background cases use the saved merged RGB channels in each PSD. The variable-alpha cases use little-endian Float32 straight RGBA channels independently decoded from a separate Photoshop Merge Visible save. The SHA-256 manifest identifies each PSD and decoded sample file. The output pixels in these captures have nonzero alpha. Individual input samples include zero alpha.

Other channels, clipped combinations, additional blend modes, non-Normal groups, fully transparent output, extended HDR excursions and Intel Photoshop behavior require independent reference captures.
