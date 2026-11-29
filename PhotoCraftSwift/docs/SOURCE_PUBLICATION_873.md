# Build 873 · Spatial Camera Raw previews

Dehaze uses a sliding minimum to compute scene transmission. The Swift renderer retains the original edge clipping and the first value in a tie. Camera Raw and the Photato API share the same renderer.

The dense 4,352 × 2,496 Smart Object took 10.22 and 10.24 seconds for two Debug preview updates. The same updates on build 872 took 12.43 and 12.48 seconds. Each stored-depth comparison matched all 3,768,320 channel words. In the optimized Apple Silicon app, the same two positive Dehaze edits took 0.50 and 0.49 seconds, including debounce and display conversion.

Photoshop 27.2.0 and Camera Raw 18.1.1 produced different RGB output at all ten nonzero settings on three owned sRGB charts. The saved PNG references and native channel comparisons document the gap. Physical frame pacing remains open.

Both optimized builds passed 659 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,311,738 bytes with SHA-256 `09d63a1432edd9121934e66d6238ed374aefa27a04c5b244c940bc45cdc4c100`.

**Development progress.** 23d 19h 32m 27s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Reference measurements](CAMERA_RAW_DEHAZE_REFERENCE_873.json) · [Adobe Camera Raw Dehaze controls](https://helpx.adobe.com/ca/camera-raw/desktop/edit-and-enhance-images/tone-and-color/vignette-grain-effects-camera-raw.html).
