# Build 1003 · Grouped RGB32 PSDs through desktop and both APIs

December 1, 2026

Build 1001 recognized the rounding used in four owned Photoshop 27.2.0 grouped documents. Its upload test exposed a stack overflow in the PSD reader. Build 1002 moved grouped preview comparison beyond container parsing. That upload reached the action job, which exposed a separate stack overflow while exporting the grouped PSD. LLDB reproduced the export fault on build 1000, before the new grouped-file inference.

In build 1003, PSD and PSB write the metadata and editable layers before rendering and writing the merged image. The phases share the same atomic output and preserve existing compatibility, auxiliary-channel and compression choices. The saved-preview inference still uses the bounded reader views and records only a uniquely verified arithmetic. The current probe supports eligible Normal pixel layers with stored masks in grouped or clipped RGB32 documents with a real alpha-bearing preview, up to 64 layers and 16 million layer-pixels of verification work.

The signed Apple Silicon Debug build passed authenticated upload, both requested native archive versions, the Photato action-job route and Adobe-compatible Execute Actions for the owned Normal group at 63% opacity. The grouped PSD obtained from each job rendered identically to desktop Open. Earlier fault reports stay in their own run folders.


Both signed Debug architectures passed the grouped PSD regression and the authenticated desktop/API comparison. In four Photoshop references, all 140,400 complete pixels matched on Open. Raw readings of eight PSD and PSB exports confirmed all 280,800 output pixels per architecture. The tests also reopened both formats and rejected a stale preview while keeping all layers editable. The wider PSD mask suite and the 1,011-check optimized qualification are running.
