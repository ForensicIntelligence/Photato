# Photoshop selection masks on a layer with a vector mask

These files contain a synthetic coordinate gradient made for Photato and exercised in Adobe Photoshop 27.2.0. They contain no third-party artwork. The 166 × 140 RGB8 document has one editable 83 × 47 raster layer at document origin (37, 43), an enabled linked vector mask with 80% density and 2.5 px feather, and original vector coverage saved by Photoshop.

| File | Photoshop workflow | SHA-256 |
|---|---|---|
| Vector-Before.psd | Save the raster with the editable vector mask | a2a7d328a293b79663849c0be24206708076dc3c6e33286a869ff4211a5b057f |
| Adobe-Reveal-Selection.psd | Reveal the rectangle at (52, 50) with size 56 × 36 and save both masks | 54a3e0e84ae23c741a1d6f73e93a90d7120532fd33324a0eebc9cd546189c6a9 |
| Adobe-Hide-Selection.psd | Hide the rectangle at (51, 49) with size 58 × 38 and save both masks | cb4aa60110046b33bed32f915edee6af44906952b53ac37fccaccd3011673dea |

Coordinates and dimensions come from the actual saved mask records. In the Hide Selection fixture the generated channel has the vector coverage footprint (34, 43, 79 × 43). Its samples are zero inside the black pixel mask and match the original generated coverage everywhere else in that rectangle. The editable channel holds the full 58 × 38 black mask and a white exterior. Photoshop ends the vector block with two zero padding bytes.

`Adobe-Rasterized-Reveal-Selection.psd` records Photoshop’s Rasterize Vector Mask operation on the revealed selection with SHA-256 `b0e2406ffebc0bc26e553c47894caf745112f1dc62c5d5aa63ca3fb08392ab27`. It retains one editable pixel mask and the original raster layer.

`Adobe-Rasterized-Hide-Selection.psd` records Photoshop’s Rasterize Vector Mask operation after reopening an exact copy of the authored Hide Selection PSD. Photoshop rendered a 166 × 140 pixel mask at the document origin. It saved a separate canvas-sized mask when the same operation was run on the live source before reopening, but that mask was located at its earlier (−10, −2) session offset. The reopened reference SHA-256 is `c2dad7b529007b01d36453a8892de716c4373a7e45cfb0d33bcf479534bf68b5`.

A second owned document has a hidden 166 × 140 underlay and a visible 9 × 7 marker at (143, 112). Photoshop 27.2.0 saved this source as `Adobe-Disjoint-Masks.psd` (SHA-256 `33f728d6802a874955b91f32081fecc1ca71dab92fee3794c82f15a561f1a7dc`). Photoshop’s Rasterize Vector Mask command on the middle layer produced `Adobe-Rasterized-Disjoint-Masks.psd` (SHA-256 `31d582889d9cfa5adb4137bfa6d17c1bb701dff895a830d52b18f33353bbed00`). Both untouched layers retain their original pixels and visibility.

`Adobe-Overlap-Masks.psd` uses a visible 27 × 24 pixel sibling at (41, 41) with alpha samples 0, 64, 128 and 255, over the same masked gradient. A full-canvas underlay is hidden. Photoshop 27.2.0 saved the editable pair and then rasterized the vector mask in a separate copy, `Adobe-Rasterized-Overlap-Masks.psd`. The source SHA-256 is `ec4cf294126d569141b22ddf727329555a8a3c80628042811cb5285d3a595774`. The rasterized reference SHA-256 is `7c099d241c08c4d3388b49fa19d44073e2871df2fd705fcee2884f034c78e35b`.

`Adobe-Masked-Normal.psd` is a second, independent masked raster reference. Photoshop 27.2.0 changed the upper layer’s opacity from 57% to 58% and saved the file. Its 43 × 37 document has a translucent lower raster and a colored upper raster with independent transparency and a translated grayscale layer mask. The saved SHA-256 is `eecbde772b7551e4d233233db358e1bb77d90ff548e6b6ab99fb7395e62f7afb`.

`Adobe-Stacked-Masks.psd` puts three translucent rasters around the same masked gradient, with one underneath and two above. Photoshop 27.2.0 changed the top layer opacity from 44% to 43% and saved the editable document. Photoshop reopened it, applied Rasterize Vector Mask to the gradient and saved `Adobe-Rasterized-Stacked-Masks.psd`. The saved SHA-256 values are `e1ea792e360ebdccadd290d8f8a730c66a0ef76e8a8b210be153a0ec876f1b08` and `961d13e75a50a2d93a5a0674de39d88aa15e8460d17a78d033e89a2f59dec2c1`, respectively.

`Adobe-Translucent-Masks.psd` gives the gradient in the four-layer test independently varying raw alpha, including fully transparent pixels. Photoshop 27.2.0 set the gradient's layer opacity to 82% and saved the editable document. Photoshop reopened the saved file, rasterized the gradient's vector mask and wrote `Adobe-Rasterized-Translucent-Masks.psd`. Their SHA-256 values are `ed0a9b18cca0a52674d3f01b780c194ec2f3a9452c537f5f92610c102b1d1093` and `a36bb1a37a4c6fff51e9a06a51280f1f624cd77fa8d101bcdb60041a5533f30b`, respectively.

`Adobe-Adjacent-Masks.psd` puts separate translated grayscale masks on the uppermost and lowest rasters of the 82%-opacity gradient stack. One mask reveals its exterior and the other hides its exterior. Photoshop 27.2.0 set the upper layer to 47% opacity, saved, reopened the document and rasterized the center vector mask in `Adobe-Rasterized-Adjacent-Masks.psd`. Their SHA-256 values are `a4ae70829767616cbfb0d9cf6f132fbea4022a5ec79baa961e114756caa51e7f` and `cdf5b664d6142cb68dd765d8f5088f4a3c9b67ded2f78c08429a5825f1e2268a`, respectively.

`Adobe-Filtered-Siblings.psd` adds 73% density to the uppermost pixel mask and 2.5 px feather to the lowest pixel mask of the adjacent-mask stack. Photoshop 27.2.0 applied both settings, saved the document and reopened it before rasterizing the gradient's vector mask in `Adobe-Rasterized-Filtered-Siblings.psd`. Their SHA-256 values are `cff5e285ea4b9af004eeeaedc1d26ea2b4f002292dbfde73ae3ec72e7db451c2` and `e0bf7aef221e6fe5c5e42f1f7ffe1aab1bca3faece2f08b8b82b8edf114a694d`, respectively.

In the opaque-backdrop fixtures, Photoshop 27.2.0 opened the owned editable stack over a coordinate grid, saved a PSD, then saved a separate copy after running Rasterize Vector Mask on the middle layer. The partial grid leaves a transparent border and a merged alpha plane. The full grid makes the document opaque and Photoshop saves only three merged RGB process planes.

| Reference | SHA-256 |
| --- | --- |
| Adobe-Opaque-Full.psd | `144393c807811a62dd4625e105a641e9ba2925f283fc63bb42a06b84f5581636` |
| Adobe-Opaque-Partial.psd | `bd5a992b9c5a05c7659a235a5840ed95b45a751974952194d30d0bc0a3262381` |
| Adobe-Rasterized-Opaque-Full.psd | `2e90d96241d8ee49e97d61f1c46b7857eef2890997b009976d49b6f06f2746bf` |
| Adobe-Rasterized-Opaque-Partial.psd | `ad2e7923516351e890898ddf3a92b58a15dd29567f588316e75c514403240612` |

Photoshop 27.2.0 reopened four owned RGB8 stacks containing two editable vector masks over the same opaque coordinate grid. The second raster overlaps the first, extends beyond the right edge, extends beyond the left and top edges, or extends beyond the bottom edge. Photoshop saved editable copies, then captured the lower mask, the upper mask and both masks rasterized. Each one-mask operation leaves the other vector mask editable.

| Reference | SHA-256 |
| --- | --- |
| Adobe-Paired-Bottom.psd | `d770cf33c62bafa741f4bf90a46edb2b986d76b0835f94decfc3abed566a0d35` |
| Adobe-Paired-Negative.psd | `1ff2d293092aacddd623b4786c2642b019e491f82bc8089ff2e4c16d88afbf86` |
| Adobe-Paired-Offset.psd | `02834d0a663523ebb22b02261f9c9249aafd953f73e9e48151591430891cf1a1` |
| Adobe-Paired-Overlap.psd | `5fc02e33c1a1c38ceec3f0bff75120f2a742d3032625ae817557c6ee509bbf0d` |
| Adobe-Rasterized-Both-Bottom.psd | `256b44524b909789d5a7b77c7f55227931ee69dfe78631acc2b2863f4663237b` |
| Adobe-Rasterized-Both-Negative.psd | `78d406efded20b1a80dfd3dcf429886033da3d8e66d4ea4f020ebae6f037f0d1` |
| Adobe-Rasterized-Both-Offset.psd | `7c1708c874267d176a4fcbc007bf81620902b9f0aec191c32f9198d084dfc88d` |
| Adobe-Rasterized-Both-Overlap.psd | `ed5b4e88505095bb0e7e3b084596e8f28024fff09327fd0980f90e3309e26882` |
| Adobe-Rasterized-Lower-Bottom.psd | `77b1b9519c73c071d0bd0db7ef81de01697f7d5e1950be2784ea80d637682b44` |
| Adobe-Rasterized-Lower-Negative.psd | `8e6d4d27522c9d506dcd0ff76bf35dceacf1c4f4ef7883078e09dffdc783bbad` |
| Adobe-Rasterized-Lower-Offset.psd | `ed87fbbbb363f63e7c10b036ee848f16872a85fd85610df1d2b84b6238f46dfc` |
| Adobe-Rasterized-Lower-Overlap.psd | `d9a79b1b2f22ee78a3a277ce6e860c02f281b8b125295b5182fd10b03031cff1` |
| Adobe-Rasterized-Upper-Bottom.psd | `5f1c4d00ab6709a5aa7a60724244ce0c6cd8d478dd72626bb7e29627a7727c0d` |
| Adobe-Rasterized-Upper-Negative.psd | `63cc1d71a96727f2d129b20cb7fa0250bba994124ff5038f0449b07b3c927cbb` |
| Adobe-Rasterized-Upper-Offset.psd | `e48fc29a658c201f5870a4302711d8e7b7ca8be7db42bf1e1ee92004a869101c` |
| Adobe-Rasterized-Upper-Overlap.psd | `7afa1432aee32eff1f6e2835346eff43aca1c1b3ba4223781ac3bdcf3a4302b9` |

Photoshop 27.2.0 saved the two editable mask layers over three variations of their underlay. NoBackdrop hides the colored grid. Translucent gives the grid varying pixel alpha. Mixed leaves half the grid opaque and uses the same varying alpha on the other half. The previews all contain a merged alpha plane. Photoshop reopened each document and saved the lower-only, upper-only and both-mask rasterizations.

| Reference | SHA-256 |
| --- | --- |
| Adobe-Paired-Mixed.psd | `a0e2489fcb6d713e742cf8829e291b959f9d30a8bd29dfe2a12ed1fd12fa1e9b` |
| Adobe-Paired-NoBackdrop.psd | `d307c4f653b0131f26726dda152601ec80ec91600008f931cadc9cb402b01a22` |
| Adobe-Paired-Translucent.psd | `9dd57be23f3193f2b8746f6572607243df44e7a36b0df18c08e2736cefb5bbcf` |
| Adobe-Rasterized-Both-Mixed.psd | `8c7e609d8e439db1cd25d70e2f78ce99446ac43e6728370401327a8010002649` |
| Adobe-Rasterized-Both-NoBackdrop.psd | `b4c09c640ec9010332e01c9aa06d9b6c519695b3a61a2c5f22a09696871c905c` |
| Adobe-Rasterized-Both-Translucent.psd | `98aff6dd9e30794794de3169d98513324717dd4d34d8587c166b90a71911afae` |
| Adobe-Rasterized-Lower-Mixed.psd | `4685605b38586a72f512365c885530ab9f7ec93a69167da8861dbf03784a6293` |
| Adobe-Rasterized-Lower-NoBackdrop.psd | `c6fa9a45453624bd843a15b9d5a871f54b5135254b59f57c471f42f4e00f65a9` |
| Adobe-Rasterized-Lower-Translucent.psd | `7dce952ccf3f97faa0f3ad055211160694e10c13bce9f5ba94f5165748ff2ec7` |
| Adobe-Rasterized-Upper-Mixed.psd | `bbb9faac080e35af210d1d3baa6c591b2499ca0d49dc42b1c02c906a174e08f4` |
| Adobe-Rasterized-Upper-NoBackdrop.psd | `eefce41c9a9088b1fa74c2ba3e519cbbd97f5ec7f64adaa8316d4763c7f7cfa0` |
| Adobe-Rasterized-Upper-Translucent.psd | `b29cc7b17e79ebc14acff2c50de90ce8bfe29e3f718f2fb7a118e627ac9aea8c` |

Photoshop 27.2.0 saved a stack of three editable vector-plus-pixel masks over a grid with varying alpha and a stack of four editable masks over an opaque grid. Photoshop reopened each document and saved a separate rasterization of each editable mask, plus a rasterization of all masks in the stack.

| Reference | SHA-256 |
| --- | --- |
| Adobe-Rasterized-1-Four.psd | `10a4a405073f2e3a384f6ebaead63deb3fe626870c3fa5504dc9cd0415c705bf` |
| Adobe-Rasterized-1-Triple.psd | `b5548e9db3df494ba3c1ab5f42a996931ffefc23b3bf99865bf3fdc602eeed40` |
| Adobe-Rasterized-2-Four.psd | `add3a70ca1ed7ea9872154575fe907259e8a2bace371d8b6f55293bf92f69669` |
| Adobe-Rasterized-2-Triple.psd | `474f0ad77d35314df8434e509df8daed19f2e7e3a72ff005aaa40025d4adf013` |
| Adobe-Rasterized-3-Four.psd | `6288a45dab55b4ffa74650a9d38e80577b3a60322f16b390ae5fdc0055e7c2fd` |
| Adobe-Rasterized-3-Triple.psd | `22c553c4971d47052904745c1ee93e54e66367ae9a6e0d53438929e540ae7752` |
| Adobe-Rasterized-4-Four.psd | `0569d059bf2fbe3fee9db0bb248d7cc3ad90f80b9359161fbea8d2c7b62ecabd` |
| Adobe-Rasterized-All-Four.psd | `5797bd9b25eb6428e81f65a675afa6eca72fe91290797e45d8c0dd7f2556ebe2` |
| Adobe-Rasterized-All-Triple.psd | `6700f0718dcb742f8c78de0df7ec50a529420308143d51d9ab18e9a2917359ab` |
| Adobe-Stack-Four.psd | `4fb5c0aa191c13df76be4f39320b70d5ffe1ab21573bb5fec60834b9c5c0f993` |
| Adobe-Stack-Triple.psd | `fedb5f83fe2fc8133712c5c5b84f308734f6489ac4a1a8f2a8da5cda4b225356` |

Photoshop 27.2.0 saved RGB8 documents with one, two, or three vector-plus-pixel masks and a separate vector-only mask. The vector-only layer is below the editable target in One, between the targets in Pair, and above the targets in Triple. The references include editable saves and saves after rasterizing individual targets or all targets while leaving the vector-only neighbor unchanged.

| Reference | SHA-256 |
| --- | --- |
| Adobe-Neighbor-One.psd | `3dab290ca4dd96648f2fa7f04222756a2a3349d17be55e61a51fa08cdc8dae11` |
| Adobe-Neighbor-Pair.psd | `39f7cc39eb0aabaf2f7444214cdccd3a073c35a3f7050962c7bc3f880efaaa42` |
| Adobe-Neighbor-Rasterized-1-One.psd | `8e532194eff263fa518efb979967811c102610cbe498864f2459a5fde9e00985` |
| Adobe-Neighbor-Rasterized-1-Pair.psd | `f2e5fe94988f051468d204723a001d92ce50a3fbe40c5c894c4182ee918c7d09` |
| Adobe-Neighbor-Rasterized-1-Triple.psd | `cbb9af1cfdb2818973f90740e4375e3142ac51f9927b56460597a49f65b69bef` |
| Adobe-Neighbor-Rasterized-2-Pair.psd | `5cdc5495d2de9b73ea6a4ea3d3c0941fcf8c4779159292626cc03bd14ece270e` |
| Adobe-Neighbor-Rasterized-2-Triple.psd | `ab5f29bdd2a07fc1699e78e805de3ac91e7c12b997debcf3d4a92d802b2a511f` |
| Adobe-Neighbor-Rasterized-3-Triple.psd | `2084491711d8953e2a0e4c5ad14b805783ac416d2402859f7761bfd900cc801d` |
| Adobe-Neighbor-Rasterized-All-One.psd | `2e1328f6802dae591fe5781676f78158f2cd7a214f2d9025d5f2ddc462f43f2a` |
| Adobe-Neighbor-Rasterized-All-Pair.psd | `8b8432cb2ccb95001943ba81ea335766a3ad4f41551d64a632ede1c9f28f8094` |
| Adobe-Neighbor-Rasterized-All-Triple.psd | `500dae69620e644622b56537b8c716e236ad16c0143abf21088dc1b89bdc7ae8` |
| Adobe-Neighbor-Triple.psd | `4d03f87feb44bec7c97489750944d53029cfb5b6bab8aa6e323f1f06bd99b7df` |

Photoshop 27.2.0 saved these owned RGB8 stacks with nested Pass Through folders and three editable vector-plus-pixel masks. Translucent has a partially transparent underlay. Opaque has an opaque underlay, a visible vector-only neighbor, and a hidden isolated folder. Photoshop rasterized each target independently and then all targets. ReducedOpacity is the control with the visible outer folder set to 57% opacity.

| Reference | SHA-256 |
| --- | --- |
| Adobe-Group-Opaque.psd | `904cef048a23fddccec86a2842741464d83de6072b03eefef82d04146b0a6f0e` |
| Adobe-Group-Rasterized-1-Opaque.psd | `134bdce1651e0f803e34e4f04b319fc9418ff3f8bf68d74d2a0f78c84e245bf9` |
| Adobe-Group-Rasterized-1-Translucent.psd | `9f13d190d32e543917e63f8ef7aec123c24ab6d27502b904a3692af0ee5a400f` |
| Adobe-Group-Rasterized-2-Opaque.psd | `7f6278a1c7652aacc34df3ddc71b17ba699eb1054bafd5b9ecc6add675beb8fe` |
| Adobe-Group-Rasterized-2-Translucent.psd | `45f9784e5dcaab5faebaf40f05c691781c4296050c10c2c6a67ebd425f1c844b` |
| Adobe-Group-Rasterized-3-Opaque.psd | `58665c72be7bdc07e3bb740071f1172cfc78f3df204eb34dd63ea1212ec06c64` |
| Adobe-Group-Rasterized-3-Translucent.psd | `877fe40f520c68416dc8da91a4fd056445dbfe6cf52650fcf538b51fd07e3cef` |
| Adobe-Group-Rasterized-All-Opaque.psd | `0d3d8ba14e0f5f3201f67b296521c912305203825591f3f4d4105cb1b1b9b275` |
| Adobe-Group-Rasterized-All-Translucent.psd | `e241f3596f946cab1e5f43dfa04fe823c5bb93037c162e05ba26f376c142abce` |
| Adobe-Group-Translucent.psd | `f7d97b4ad073bab4a6bb5dfe8c61be6951220e735ec24c5af990b2cd8015e468` |
| Adobe-Group-ReducedOpacity.psd | `d4356677b7216f4b1997dad9cfa1c53777a3438eaec03cffbe014810eb2f58e1` |

Photoshop 27.2.0 saved the same owned nested RGB8 Pass Through folder over an opaque backdrop at 33%, 57%, and 80% folder opacity. These references include an editable capture and captures after rasterizing each target individually or all targets. The editable 57% input is Adobe-Group-ReducedOpacity.psd, retained in the preceding set.

| Reference | SHA-256 |
| --- | --- |
| Adobe-Group-Opacity-33Percent.psd | `4ecde69d613aeb0055585dbcacd5a1783429c62fedbe4f149824b78a47007a8e` |
| Adobe-Group-Opacity-80Percent.psd | `35f83e65633babf6797956aaae6df8a2ce0f2c07dcde6a2566e9e3d16e90ac25` |
| Adobe-Group-Opacity-Rasterized-1-33Percent.psd | `1e6f65d748d309a0b2120ebd4828be157433108c684eab8602bd8b8f7e2d653d` |
| Adobe-Group-Opacity-Rasterized-1-57Percent.psd | `6ccb050ee6e74666f8376d3c5acd87769e452f4979008bb644618ae05004dee9` |
| Adobe-Group-Opacity-Rasterized-1-80Percent.psd | `b77d5251260434f05980f999d4ff310829ca3571e9a94573287ad694b73e700c` |
| Adobe-Group-Opacity-Rasterized-2-33Percent.psd | `0877d24c01b25587b7155dc46262a67a4be1328e103a48b100ca0a9bc195a976` |
| Adobe-Group-Opacity-Rasterized-2-57Percent.psd | `79517cbfdc839894c9724cc7fb697def5226e0252642b971f8468f61e995b37c` |
| Adobe-Group-Opacity-Rasterized-2-80Percent.psd | `7ddf98fc7ba253c5689465c65f76df7230d3cf515e771f13cf635bc0f1233258` |
| Adobe-Group-Opacity-Rasterized-3-33Percent.psd | `e7b7e93a7010b60c2bce852c60161839f0f13b3508d14ccd2a131e1d23e5e2d2` |
| Adobe-Group-Opacity-Rasterized-3-57Percent.psd | `e46e0425d00a9286796bba189c71d3b1780d6e5b4e0ed1837638a1b12bda904d` |
| Adobe-Group-Opacity-Rasterized-3-80Percent.psd | `39611ad1af4cde40a8b4c186d6dfb9b0bb012b486f0916bfa13a3a9be19832b6` |
| Adobe-Group-Opacity-Rasterized-All-33Percent.psd | `385ce011854d11066edca5818150f0d3b55db0936e6e5eddf42b10f7904679be` |
| Adobe-Group-Opacity-Rasterized-All-57Percent.psd | `7500aeedbad36ed3333d5588600b687de332561cc7381d45542b30d02a3a4ce3` |
| Adobe-Group-Opacity-Rasterized-All-80Percent.psd | `22a67877c7efbb33a0f752840bf82429c2d12afcdd624c5b82289415ac01ddd2` |

Build 952 adds six owned Photoshop 27.2.0 references with a Pass Through folder at 33%, 57%, and 80%. The `Translucent` variant uses a varying-alpha root layer. The `Transparent` variant hides that root. Photoshop saved each editable source and the corresponding all-vector-masks-rasterized document with the same layer structure.

Build 953 adds six owned Photoshop 27.2.0 sources with a translated top raster above the Pass Through folder. The editable and all-mask rasterized references include a hidden root, a varying-alpha root, a second attenuated folder nested inside the first, and an attenuated folder above its sibling.

Build 955 adds six owned Photoshop 27.2.0 cases with pixel masks created from feathered selections on Pass Through folders. The saved masks contain the rasterized edge coverage. Folder opacity varies between 33%, 57%, 80%, and 100%. One case hides the root and one adds a second nested folder mask and a translated foreground raster.

Build 956 preserves two additional folder-mask settings with the same owned Photoshop 27.2.0 source. The density references use 33% and 67% with no live feather. Separate native property updates recorded 2.5 px feather at 100% and 67% density. These PSDs store the live mask settings separately from the unchanged raster coverage.

Build 957 uses the same owned layer stack to capture Photoshop 27.2.0 at 0.5, 1.25, 3, 3.5, 7, 11, 80 and 120 px of live folder-mask feather. Three cases use 67% mask density. Each file retains the original stored folder mask, density and feather parameters.

- `Adobe-Group-VectorMask-{Vector57,Vector100,Transparent57,Combined57,VectorDensityFeather57}.psd` are owned RGB8 Pass Through folder masks saved in Photoshop 27.2.0. They cover a linked cubic path over translucent or hidden backdrops, a second independent pixel mask, and vector density 67% with 2.5 px feather. The `Rasterized-All` saves rasterize the three child masks. The `Baked` saves rasterize the folder mask after the three child masks. Each fixture comes from the same owned gradients and path.

- The six `Adobe-Group-LiveCombinedMask` references are owned RGB8 Pass Through folders with separate linked vector and pixel masks in Photoshop 27.2.0. The labels identify which live mask settings differ from the defaults. The vector and pixel density settings are 67%, and each enabled feather setting is 2.5 px. Child masks are rasterized in these fixtures to isolate the folder mask operation. The corresponding `Baked` control rasterizes the folder vector mask.

- The `Adobe-RectFolder` references are owned RGB8 Pass Through folders in Photoshop 27.2.0. They contain a fractional rectangular vector path alone or paired with an independent raster mask. Two cases have live vector and raster properties. In the Both Live case, the stored combined plane ends at the raster mask rectangle while the independent vector shape extends farther. Each `Baked` file rasterizes the folder vector mask from the corresponding editable file.

- The `Adobe-DisjointFolder` fixtures use owned RGB8 Pass Through folders with paired vector and raster masks. Photoshop 27.2.0 saved the editable folder masks with child masks already rasterized. They cover fully disjoint and off-canvas masks, a zero-width generated channel at a touching boundary, a single sample column, and live vector and raster controls. The `Baked` files rasterize the folder vector mask. The real user channel is preserved even when the generated channel has no samples.

The Adobe-BooleanFolder files were saved from owned RGB8 Pass Through folder fixtures in Photoshop 27.2.0. They cover inverted rectangles, holes in a rectangle, disjoint islands, and masks that extend past the canvas. Each pair includes the editable folder and the same folder after Rasterize Vector Mask. The children were rasterized before both saves to isolate the folder operation.

The Adobe-WhiteExteriorFolder files exercise the same RGB8 Pass Through workflow with a white-exterior pixel mask made through Hide Selection or Reveal All. The vector cases include positive and inverted rectangles, a rectangular frame, edges outside the canvas, and live density and feather on either or both masks. The paths and pixels were authored for Photato and saved in Photoshop 27.2.0.

The Adobe-OverlapFolder pairs exercise intersecting rectangles and ordered Add, Subtract, Intersect and Exclude operations inside an RGB8 Pass Through folder. The fixtures include empty results, a narrow overlap, out-of-canvas bounds and effective feather on paired masks. The files use only owned inputs and were saved in Photoshop 27.2.0.

The Adobe-OrthogonalFolder pairs exercise closed L-shaped, U-shaped and stepped paths on owned RGB8 Pass Through folders. The cases include inverted paths, intersecting and subtracting paths, live density and feather, and off-canvas positions. Adobe Photoshop 27.2.0 saved the editable and rasterized versions with the child masks already rasterized.

The `Adobe-Depth` captures use Photoshop 27.2.0. The RGB16 references convert the owned coordinate-gradient folder stack to 16 bits before adding its outer vector mask. The RGB32 references create an RGB32 document with one owned colored patch inside a Pass Through folder. Both sets use the same authored fractional rectangle, inverted U contour, and L contour with 67% Density and 2.5 px Feather. The editable files distinguish generated coverage from live settings. The unfeathered rasterized files record the resulting full RGB16 canvas or cropped RGB32 mask plane. All captures contain synthetic artwork.

The `Adobe-Feather` captures use synthetic RGB16 and RGB32 documents in Photoshop 27.2.0. Each contains one owned colour patch in a Pass Through folder. The RGB16 pairs record 2.25, 2.5, and 3.5 px Feather, Density alone, and combined settings on ordinary, inverted, and one-pixel-scale contours. The RGB32 editable pairs isolate the presence of the Density and Feather fields in the stored folder record.

The `Adobe-GroupBlend` references use owned RGB16 colour stripes with varying coverage and opacity, saved by Photoshop 27.2.0. They exercise Pass Through attenuation over a transparent or translucent backdrop, nesting, inverted masks, and the full and zero opacity endpoints. The editable and rasterized pairs retain the independent merged previews. The RGB16 rasterized Orthogonal reference from the earlier `Adobe-Depth` capture also covers aligned child masks with live Density and 2.5 px Feather.

The Adobe-ShortFeather RGB32 files were authored in Photoshop 27.2.0 with 0.25, 0.5, 1, and 1.25 px Pass Through folder vector feather. The preserved sample pairs cover a single pixel, two placements of a fractional needle, an L path, a fractional rectangle, and an inverted contour.

The Adobe-AdditionalFeather RGB32 PSD pairs capture six owned outlines at 0.125, 0.375, 0.75, 1.5, 1.75, and 2 px Pass Through folder vector feather in Photoshop 27.2.0. The larger radii exercise multiple fused Float32 terms and the stored mask bounds.

The Adobe-Composition RGB32 PSD pairs use an owned Pass Through group saved in Photoshop 27.2.0 before and after Layer > Rasterize > Vector Mask. Six pairs vary vector Density. Ten combine a vector mask with a pixel mask whose exterior reveals or hides the group. The samples cover untouched settings, Density alone, vector Feather alone, and live Density and Feather on both masks. The baked references retain the pixel mask’s settings.
