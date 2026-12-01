# Preserve authored RGB32 previews and independent clipping

Photato preserves verified RGB32 preview arithmetic in eligible flat and grouped Photoshop documents. Normal clipping with Blend Clipped Layers as Group disabled now matches the measured Photoshop output at an empty stack start, inside an isolated Normal group, or over an opaque backdrop.

Each optimized Mac architecture matched all 70,200 source pixels from two flat references and 36,864 from nine clipping references. The 22 PSD and PSB exports matched 214,128 stored pixels per architecture. Both action APIs and native saves use the same Swift engine.

Independent root and Pass Through clipping over partially transparent backdrops still differs. These comparisons check the stored preview planes in the named fixtures. Full Photoshop workflow and whole-file parity remain open.

Both Mac architectures passed 1,023 selected checks. The signed Universal macOS 14+ preview passed both offscreen checks.

**Development progress.** 25d 21h 1m 19s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_1007.json) · [Output audit](OUTPUT_PARITY_AUDIT.md)
