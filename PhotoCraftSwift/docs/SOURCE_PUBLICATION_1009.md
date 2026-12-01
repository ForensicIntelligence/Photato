# Add editable Blend If ranges to layers

Photato can edit Blend If for pixel and adjustment layers through Blending Options and the authenticated API. Gray and RGB ranges remain editable in PSD and PSB files.

A separate range for This Layer and Underlying Layer controls how the current layer blends into the artwork below. The Layers filter finds active ranges. The adjustment renderer preserves existing transparency, and 16-bit Posterize uses the corrected boundary calculation.

Both optimized architectures passed 1,096 selected checks. The tested Photoshop references matched all 249,856 RGB8 and RGB16 raster pixels and 65,536 adjustment pixels in every saved channel. Four clear-backdrop RGB32 files also matched 16,384 alpha words.

Full 32-bit Blend If compositing, knockout, layer effect interactions and other advanced blending cases still need qualification. These comparisons cover the documented fixtures.

[Qualification receipt](SOURCE_PUBLICATION_1009.json) · [Reference notes](BLEND_IF_1009.md)
