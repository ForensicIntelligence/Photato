# Owned CMYK and Lab flattening and ink conversion controls

Photato generated these small PSD input files from numeric arrays. They contain synthetic pixels and no embedded ICC profiles. The same captures with the system ICC profiles embedded produced identical process words. Each file contains a hidden layer and a Normal overlay with graded alpha at either 100% layer opacity or 173/255. The opaque inputs have a full-canvas Background. The paper inputs use a partly transparent base and a translated overlay extending above the canvas.

Photoshop 2026, version 27.2.0, opened an independent copy for each operation. The captured operations were a recomposed layered save, Flatten Image, conversion to Multichannel, and Delete on the first process channel. All captures used Maximum Compatibility. An independent PSD parser checked the stored flattened and Multichannel plane words and checked that Delete retained the same ordered planes after the first.

`Expected.json` holds the raw big-endian PSD plane words as integers, dimensions, depth and source/output SHA-256 digests. CMYK and Multichannel PSDs encode the inverse of ink density. Lab PSDs store the numerical Lab component directly. The fixture contains no Adobe source code or assets.
