# Copy mapped viewport crops by tile rows

Large crops from mapped documents now copy stored tile rows into the output. The crop skips output tiles that match the implicit pixel and owns its samples after the source mapping is released.

For 768 × 512 mapped crops on Apple Silicon, the median Debug benchmark dropped from 233.19 to 53.83 ms when aligned to the tile grid, and from 232.49 to 55.59 ms when unaligned. The before and after Float32 hashes match.

Both architectures passed 855 selected tests. The output audit recorded 100 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 92c23145e76294d4074795545a12fe97b6211eafdedce32b1b6ae4ba39929212.

**Development progress.** 24d 18h 7m 4s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

The Swift pager still writes ordered tile rows and produces independent output storage. The Debug tests exercise the maximum canvas dimensions, partially filled tile rows and exact extended-range and signed-zero samples. The existing five Photoshop desktop scale cases reproduced all 27,385 editable raster pixels on both optimized architectures.

These timings cover a Debug crop benchmark. Sustained frame pacing, broader transform preview coverage and additional Photoshop comparisons remain open.

[Qualification receipts](SOURCE_PUBLICATION_913.json)
