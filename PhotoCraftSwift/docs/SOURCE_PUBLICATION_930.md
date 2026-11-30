# Preserve empty and painted Photoshop mask channels

Editable PSD and PSB saves preserve Photoshop’s empty and painted pixel masks beside a linked Reveal All vector mask. The first brush stroke stores just its affected region.

Each export matched all 2,226 samples in each of the two mask channels, all 19,200 editable RGBA pixels and all 19,200 merged RGB pixels for the painted-mask reference. The empty and painted mask records also match. Photoshop reopened the PSB and exposed both editable mask controls.

Both optimized Mac slices passed 890 selected tests. The signed Universal macOS 14+ app passed signature and offscreen launch checks. The ZIP SHA-256 is `272e8fe3ccdb48516ea65c16d485b2c801b801c834bb5e8d1740c21c2125f3b7`.

**Development progress.** 24d 23h 39m 21s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

An empty user-mask channel remains distinct from a genuine one-pixel mask. Photato keeps that distinction through its native archive and writes Adobe’s empty channel declarations for the qualified mask pairing. Desktop and API PSD and PSB exports share the same codec.

The reference qualifies interchange of the saved brush samples. The Photoshop brush kernel and mixed files with cropped non-neutral vector coverage require separate evidence. The output ledger records 149 passing cases and 37 below threshold across the measured controls.

[Qualification receipts](SOURCE_PUBLICATION_930.json) · [Adobe PSD file format](https://www.adobe.com/devnet-apps/photoshop/fileformatashtml/)
