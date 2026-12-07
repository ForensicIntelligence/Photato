# Build 1017 development preview

December 7, 2026 · GitHub development branch · Stable release build 1015

## What changed

Eligible editable Exposure uses the same ICC-aware transfer in the accelerated preview, including its default white mask. Apple Silicon full-canvas composition at 1,200 × 1,200 measured 5.0 ms for RGB8 and 15.6 ms for RGB16. Both compiled architectures matched the sequential renderer and 18 saved Photoshop controls. [Exposure measurements](EXPOSURE_REFERENCES.json)

Clone Stamp reads and writes native linear RGB32 samples directly. A fully covered opaque stamp uses the interpolation observed in Photoshop, preserving the correct signed and HDR sample words. The optimized Apple Silicon and Rosetta comparisons matched all 100 examined Photoshop interior pixels. Source preservation was verified over all 65,536 pixels on the sampling side of the Photoshop fixture. [Clone Stamp measurements](CLONE_STAMP_REFERENCES.json)

## Qualification

The affected optimized Apple Silicon Clone Stamp, focus, and API group recorded 41 passes and two inherited encoded-Float32 prefix failures. Both new cases passed. The earlier Exposure group passed all 39 selected Apple Silicon tests. The complete 6,590-case Apple Silicon run of the Clone Stamp update is underway. The last completed full run covered the Exposure changes and recorded 6,551 passes, 21 failures and 16 skips, with no new failing test IDs.

The Universal preview targets macOS 14.0. The extracted app passed strict signature verification and offscreen launch on Apple Silicon and under Rosetta. The code and constant data sections match the compiler outputs for both slices. It uses the development preview bundle ID and ad hoc signing. The ZIP is 104,714,903 bytes, SHA-256 `090221c093a69fd7d5f06f05a46e6315ce6b67d159d370a2d4ea08709a421d7c`. The release gate remains open.

Estimated Photoshop 2026 desktop workflow parity remains 55%. Recorded development time is 28d 10h 19m 17s. [Exact test and package receipt](SOURCE_PUBLICATION_1017.json) · [Developer handoff](../../DEVELOPER_HANDOFF.md)
