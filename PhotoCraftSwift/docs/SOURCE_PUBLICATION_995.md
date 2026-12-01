# Recover curved masks on placed RGB32 layers

Photato can recover the saved coverage of an editable curved vector mask on a placed RGB32 pixel layer. The layer offset, opacity and original pixel alpha stay independent.

Each optimized architecture matched 179,308 of 179,520 reference pixels across ten Photoshop documents and all 47,880 recovered mask samples. Nine documents matched every pixel through opening and rasterization. Independent reads matched 646,272 pixels across 36 editable or rasterized PSD and PSB exports.

A clipped-path control still differs at 212 pixels. The saved preview also leaves 40 coverage samples unobservable in the transparent-edge holdout. Both cases retain their editable paths.

Both Mac architectures passed 1,002 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `c2342fec61f8ba3d1eb1b4996ff56a6bbb98d377050ea5ec522237fc092797ef`.

**Development progress.** 25d 18h 37m 57s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_995.json) · [Output audit](OUTPUT_PARITY_AUDIT.md)
