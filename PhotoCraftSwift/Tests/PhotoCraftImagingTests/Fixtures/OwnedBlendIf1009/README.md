# Photoshop Blend If fixtures

The test documents were generated from project-authored 64 × 64 raster layers and saved in Photoshop 27.2.0. The paired RGBA files preserve the interleaved merged samples measured in the corresponding Photoshop saves. Samples are bytes for RGB8 and big-endian unsigned words for RGB16. Transparent pixels use Photoshop’s saved white matte.

| Case | Editable PSD SHA-256 | Merged RGBA SHA-256 |
| --- | --- | --- |
| 16-GrayAndRed-Color-opaque-255 | `b620a91441d89d1fc81a12c52e3cd145c9a6abf0737601b36ac88cde1e03b120` | `e8c6264d3c2d5b9d70099dea9ebb385dfe81e4fd15a817da9ac4737b1e6541c3` |
| 16-SourceSplit-Gray-partial-181 | `ee6660947e07052dd3b9fcc21984527dcca137509b8a26fb6bac5e9fffbd0d6e` | `1a13c0bfc17e501d7c0327d63419498f8577e99d310e8973d82787939158caa4` |
| 8-BackdropSplit-Gray-partial-181 | `5c6983c2086ea5c3e5275eebd47dd308f64569a32a55ae06926f9b7f591f0ce9` | `dcb837d07face9d032715cf5209eef7f1faad39abf73ffc44479990db191a71f` |
| 8-BothSplit-Gray-opaque-255 | `3a39438b2df595aeda337ab93d6701abbcbf06152db250e09ff73b7df42961d8` | `a6449a6848502fd7a0fd240beb3d99e207524befe6dbbd4b3f64426b47a89845` |
| 8-Red-Color-opaque-255 | `896b30f4c015bd7f9b03ac1f552f4d93e84afb75d914b2635db3611ae36d0d4e` | `76ae0b20ce406eb0d3407a68fbefce9b271b350522f2788a4705b9645cbfb755` |

## Posterize adjustment files

These 64 × 64 RGB8 samples use a project-authored Posterize adjustment with four output levels at layer opacity 181/255. Photoshop 27.2.0 saved both the editable documents and the merged samples used by the test.

| Posterize case | Editable PSD SHA-256 | Merged RGBA SHA-256 |
| --- | --- | --- |
| Unrestricted-opaque | `8f0ac887b197aea4d7800c7b68b9e628f5b6a2a27923692e89e34a90e6fe6a30` | `1d23186a3b28b58e2d5446086a1dee07a8488d6de53f74ba56a13bb79e39dd22` |
| Unrestricted-partial | `19b64156a3a425c907a8616eed6929b2278bbba917bb4dd4239cb4ff1214d872` | `82ce2103478418d865e04e980e6b72d5e459e564540f19f8b5269c3cfa85e738` |
| ThisRange-opaque | `236c93a4416de582f59cc751d67689bfb889b3fd381f689ce36fd860917c85da` | `e5f0b0d928d9f95927bc6defb067b98a4c489905f94a1ed7c2eb842757d9b33e` |
| ThisRange-partial | `f88726f521fd3f1028ece1f208f1ade764424f64bdb25d18d1b77c9ad6bc8ae3` | `cc19000d1a7842afb5e67b911d920cf128a2a0fdefe6d89f30c424d7a08bdfb0` |
| UnderlyingRange-opaque | `10d16bda075398589b90571b91c489bb14748ecba0eb7b620e464cdd5e6d19a5` | `a14b005490d5af085aded3a36bbf5c9dd951355df745c655484f60f1555c7b27` |
| UnderlyingRange-partial | `8146e51ae3922fcd86774a46e927fcb8624433e63a30d8335fd6bbcc315bdf00` | `022d83aa3077ae78728d6a62ad648f4df56d1900650b712dc4cdc94f0c1e52e0` |
| BothRanges-opaque | `5bc28b3f29d3cdd9e8006838e7591b736bb0e2c579f77589e381f19969d92098` | `6312c1a3ef07b8934dca6e2752c33c0b43d694f0087355c0ece6fec60f3f58b6` |
| BothRanges-partial | `9b345351cce4f3f63dbe3a3175e76d2790ec3334f25581a7a102f2c791ba43b6` | `6dba81363c8d8a3dad9a8be6bb8685161b318cd0f16d0544d4457eb5b273a595` |

## RGB32 coverage files

Photoshop 27.2.0 saved the independently generated 64 × 64 RGB32 documents. The expected files hold big-endian Float32 alpha extracted from separate Stamp Visible layers, with zero outside their bounds. The pixel values span gray and individual-channel controls, a wider color ramp, and samples just beyond split endpoints.

| RGB32 case | Editable PSD SHA-256 | Stamp alpha SHA-256 |
| --- | --- | --- |
| 32-ColourGray | `df8326331676e38052948c6894de5d1f61f6bf6547d3201b8f383fcba1858c7a` | `2061c9d416010434a64541afc2bba153636f60238f60ebfbdcb9ee00f018850c` |
| 32-EdgesGray | `9d48a4bd13d5c6277c7e6324cf5eb4a9ff711d7fb29a438d8d77ba2abbdeac02` | `6519e9d4ec9eee06bb5b4c89aa6da1f3c0c8317dcf83033e7fe3387cc988cd51` |
| 32-EdgesRed | `76521d3d36d4c42819bebfe87397484c6c494cbdaaf7576825b1a3d106e3873b` | `ae45da07dcecbea87edbf706ef90de9d938bd68fce43f06bbc2de453672028d4` |
| 32-WideColour | `b468c047cb4b10ae81f26d348dce28ce5a5fb8210edaa61769075c2bf412af0a` | `0f795e389b300cff6203458f0629133b7e388b9e0773ef6117d0db9bcf71475a` |

## RGB16 Posterize bin edges

The four project-authored 64 × 64 documents pin samples on both sides of Posterize boundaries for 4, 5, 7, and 13 levels. Photoshop 27.2.0 saved these edits without Blend If. Each RGB reference uses big-endian 16-bit words in pixel order.

| Levels | Editable PSD SHA-256 | Merged RGB SHA-256 |
| --- | --- | --- |
| 4 | `804a9f3a91ac383db2b9ede97cd1d9c06952dda72e35ce73d59262fde81814a9` | `40025a461fae6cc23e7557f5ff20578a1b33191f4949271c1ed2f5e6ae7b489c` |
| 5 | `68ee06a22c72c0a99659ea7cdde56f11b894c1c2ae3220d54f85dc9e347add21` | `d4d4cf553092ef9466d4cf1d5ed1a4df0808fb0cc377de08fa94f432dfa63c19` |
| 7 | `82853d16f1193647244c16c3dd7b0d5c65d26460d2a774634c9d567b90113476` | `8d98a2a9f650962b7ac73233f1dfb99f603ca03ae714f32aef4ddc42357452ec` |
| 13 | `a2e2044b54c299407e519e2987e793250c604531a6e167a718e32cd177a382bc` | `758539ae6f8a6856b89810f97d76a8d1fee418e90b9a6441f3f632ce5b382647` |

## Translucent raster layers with both tone ranges

Twelve project-authored files exercise independent target and underlying color ramps in RGB8 and RGB16. The foreground varies by opacity and stored alpha. Photoshop 27.2.0 saved the editable documents and merged RGB/alpha samples. A zero Photoshop alpha is represented by the saved white matte in the reference bytes.

| Raster case | Editable PSD SHA-256 | Merged RGBA SHA-256 |
| --- | --- | --- |
| 8-Green-Full-255 | `9c48237890f54d23853a48bb397f8b1b106b704924c7a48076a40c5155f8f936` | `1182fffeaa0cefc4214e42fccf40aff762374868ec0944447566afc0f339b71c` |
| 8-Gray-Partial-255 | `36c451f58762a37ca990cd49d47cb8029d53255120442931c44ebaeecf142cfe` | `d4bea931b95194e75e141bb2369b0cec95f97593b2976423ca0c465efd54f76f` |
| 8-Red-Full-137 | `531aad78184aa6b68b9644e573d6bfd314391c958e8642eedd0fe47547dea89e` | `e81eeb2de0ecde042010a2d155e18c83b6b9f9399a3a8202185ba2eec66bae1a` |
| 8-Green-Partial-137 | `8e64e4cbb2114028a5e660462ecfc7cc5e1749f24051a04e7a53840d0ddff381` | `04079f8af6d9cedaea0aaaa638a8ac74811d723099f4de08677d5dfec6b54740` |
| 8-GrayRed-Full-255 | `b16e35ff8ad1766cbe34bf982c270aec85704cdf27673b862d547a9156d2576c` | `2a5daa9a490336f76f454813884c2149c0375318cfafb3ddb6719e85ef709f11` |
| 8-Red-Full-181 | `38c0be831f35f6d610339cafc5c5deefc78a666d7e2193fb7ac5468d0d35a14f` | `e4286195da832d295abd6ba86397a2cd2103b2a2b38aa506a32cfefc2bfff625` |
| 16-Green-Full-255 | `06081e9fafca57f025e1f3746325925d8b6b5178cc6f603450c18c063f83592a` | `08d270fa203c303946260f881e20ae0005a6abaffccdd05b3875d24508273508` |
| 16-Gray-Partial-255 | `c11ab52ff014d4f408ca8d58dc0e54c6b11ecb7e976f0ee93de3731827387791` | `3b774f9bd2752afc722d195f3b7602b114038f003c38fb76911ac5c696e7fca9` |
| 16-Red-Full-137 | `06ba1e9f3d94200bae145216056b9f772c25639802684ffce0cb7e87f93b4548` | `da77625d68b92564d83d1921201a5d22e14b84d88efc6fe17b01aad291cfef5d` |
| 16-Green-Partial-137 | `2a9c9cd11d5664a2337c2f687e55a90ac5a3b0cc1d84c4daa6ca9ca8b5dea378` | `e0eb3081c425b67dfd86ca6c8c197f2b5da912af825e0a2f82d545f193dcbf74` |
| 16-GrayRed-Full-255 | `967552cb3424cd396af6e80b06908e5929a0ffff0ec591e771591468b810ccdc` | `7c4fab50dc38a009f4c476bcb346cb94130817522f47752c00e5f144fe9a3296` |
| 16-Red-Full-181 | `59588266b6d0b4c6c7b4a8f6342998da5345b36b90a616084153a41350bd8352` | `83b7dc4ba1c10da213e87d8123efa0a14f997df5f0b202d524a219fd6680e162` |
