# Build 842 · RAW Exposure drag feedback

Moving the Exposure slider in Camera Raw’s Light panel updates a 1,024-pixel preview while the original RAW develops. The workspace coalesces slider changes and can keep the last provisional frame on screen after a quick release. Done and Open become available again after the full-quality render. A whole drag is one Undo step. Numeric input, the Sensor Exposure control, Camera Raw Filter, saved settings and API requests continue through the full-quality pipeline.

## Checks

- Five Debug workflow tests passed on Apple Silicon. A long drag updates the display and keeps Open disabled. A short drag still displays a frame while the exact result is pending. The committed document equals an independent full-source command, and the history stores one Undo entry.
- On an owned 8,192 × 4,608 DNG, a short native drag to −1.87 EV darkened the preview before the exact render finished. Done and Open became available after the full render, and one Undo restored zero EV. Cancel preserved the DNG checksum. The unoptimized full render still took between observations at roughly 144 and 180 seconds while other builds ran. This is not representative of an optimized release or a hardware-wide timing guarantee.
- In a separate Apple Silicon test, the production preview actor generated 47 warm frames with a median of 0.93 ms and a maximum of 3.06 ms. The first frame took 31.06 ms. The test measures generation of the preview frame. End-to-end frame rate and responsiveness for other tools remain open.
- Both optimized builds passed 530 selected tests on Apple Silicon and translated Intel. The extracted Universal ZIP passed a signature check and offscreen smoke tests on both slices.

**Development progress.** 23d 7h 51m 52s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Preview and native test measurements](CAMERA_RAW_EXPOSURE_FEEDBACK_842.json)

The public diary and Universal download checks pass. The historical inventory has the same 704 paths to older local artifacts absent from the public checkout. The current checkpoint adds no missing references.
