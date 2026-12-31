# Third-Party Notices & Clean-Room Licensing

Photato (Swift + Metal) is licensed under **MIT OR Apache-2.0**.

## Clean-Room Implementation Guarantee
- **Camera Raw & Linear RAW Pipeline**: Clean-room Bayer RCD and Fujifilm X-Trans linear 32-bit float demosaicing (`RawLinearDemosaic.swift`), clean-room DNG Specification v1.7 `.dcp` camera profile parser (`DNGCameraProfile.swift`), clean-room `.lcp` / Lensfun XML lens optics parser (`OpenLensOpticsProfile`), clean-room Linear-RAW Denoise & 2x Super Resolution (`RawEnhanceEngine.swift`), and clean-room Linear DNG export (`RawLinearDNG.swift`).
- **Prepress & Color Management**: Native macOS ColorSync 3D CLUT CMYK transforms and clean-room PDF/X-1a:2001 & PDF/X-4 exporter (`PDFXPrepressExport.swift`).
- **Typography & Video**: Native macOS CoreText HarfBuzz-grade OpenType / BiDi shaping and AVFoundation multi-track video/audio composition.
- **Zero Proprietary Bundled Assets**: Photato does **not** bundle any Adobe `.dcp` camera profiles, `.lcp` lens profiles, Creative Cloud binaries, or Adobe Firefly models. Users may optionally load their own `.dcp`, `.lcp`, Lensfun XML, `.icc`, `.cube`, or `.xmp` files from disk at runtime.
