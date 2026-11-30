# Speed up close Free Transform previews

Close Free Transform previews now sample the visible source region and copy stored viewport rows in spans. Aligned crops can share whole resident tiles. A crop from mapped storage owns its samples so the original mapping can be released.

For a 768 × 512 viewport with a cutout outside the visible region, the optimized headless render went from 63.23 to 26.72 ms on Apple Silicon and from 84.62 to 44.15 ms under Rosetta. Display bytes were identical. The separate Debug crop benchmark went from 155.68 to 5.54 ms for an unaligned resident crop and preserved every stored Float32 bit.

Both architectures passed 853 selected tests. The output audit recorded 100 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 e34c7dedbe9399a31a6203f62d631af06ead586048ee9509d264f3021f5e13f7.

**Development progress.** 24d 17h 47m 23s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

Step 911 limited cubic sampling to the source taps required for a close viewport. The sampler preserves hidden RGB where the eligible source contains transparency. Step 912 replaced per-pixel resident crops and expansions with tile-row copies. The comparisons reproduced the exact stored samples and all four display hashes. Five previously qualified desktop Photoshop transforms reproduced all 27,385 editable raster pixels on both release architectures.

Mapped crops did not see the same improvement in this build. The timings measure the sampler or crop independently. Interactive frame pacing, regional previews for deformed Warp and layer effects, and Photoshop comparisons for linked feathered scaling remain open.

[Qualification receipts](SOURCE_PUBLICATION_912.json)
