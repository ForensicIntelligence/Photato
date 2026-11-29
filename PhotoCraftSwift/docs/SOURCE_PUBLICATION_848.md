# Build 848 · Camera Raw mask synchronization

Brush over an area of interest or use Rectangle Select on one or more objects in Camera Raw. The Objects tool supports add, subtract, intersect and local adjustments. Undo revises the mask or the edit. The authenticated Photato API accepts the same normalized guides.

Adobe Camera Raw 18.1.1 opened Objects in Brush mode with Size 15. Measured Brush, partial rectangle and enclosing rectangle against a separately exported unedited control. Photato uses edge-aware brush segmentation and a union of selected Apple Vision instances for rectangles. Both use the shared RAW mask graph and preserve source bytes. The native archive stores the guide and coverage. Masking synchronization redetects coverage from each recipient’s normalized frame. Five focused Debug checks passed. The running app created and adjusted both masks, undid the exposure and dismissed an armed Brush with Escape while keeping Camera Raw open. Photato’s saved DNGs replayed the edited RGB exactly.

On an owned two-object DNG, Adobe and Photato edit footprints had intersection-over-union of 0.73133 for Brush, 0.74679 for the partial rectangle and 0.96782 for the rectangle enclosing both objects. The comparison used −1 EV edits, each app’s unedited control and a 256-code threshold on 16-bit sRGB samples. Whole-image RGB differed by 5,856.45, 5,970.77 and 5,837.38 codes on average.

Both optimized builds passed 587 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 81,952,157 bytes with SHA-256 `72f012b3b6034030e9425ff9aac0dcd5a2998d9634c664af1642179671df88d7`.

**Development progress.** 23d 10h 23m 56s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

Adobe output identity, object-guide interchange, broader selection coverage and detection on physical Intel remain open.

[Reference measurements](CAMERA_RAW_OBJECT_MASK_REFERENCE_848.json) · [Adobe Camera Raw Masking](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/masking.html).

The strict development history audit reports the same 704 unavailable historical local references as build 847. Build 848 adds none.
