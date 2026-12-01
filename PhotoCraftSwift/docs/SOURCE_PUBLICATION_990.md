# Vector mask coverage in PSD and PSB

Photato now retains Photoshop’s stored vector-mask coverage when opening supported RGB16 and RGB32 pixel layers in PSD and PSB.

Both optimized slices preserved all 1,216 stored RGB16 mask samples and matched all 4,096 unfiltered pixels. After Shape Blur, alpha still matched at all 4,096 pixels. The color result matched 3,852 complete pixels, with a maximum difference of eight stored sample units.

Both optimized slices preserved all 24,966 stored RGB32 mask samples. Five owned PSDs matched all 50,000 RGBA pixels. The unfeathered path without a saved plane matched 9,809 of 10,000 pixels. A separate 12.25 px feather case kept the raw mask samples and still differed in the merged result.

Both optimized architectures passed 997 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `f8197ad90b53485fbd9c2aeb29f3ac607166023ea8b6e84005e5b7d507163924`.

[Qualification receipt](SOURCE_PUBLICATION_990.json) · [Output audit](OUTPUT_PARITY_AUDIT.md)
