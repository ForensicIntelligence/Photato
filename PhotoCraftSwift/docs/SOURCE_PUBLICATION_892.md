# Camera Raw Lens Blur aperture response

Camera Raw uses a narrower aperture for new Lens Blur recipes. The effect grows more gradually near the focal range. Existing recipes keep their original appearance when the stored optical model is absent. Copying settings and synchronizing a filmstrip carry the model while retaining the recipient's depth and refinements.

The Photato API uses the same optical model. Lens Blur settings expose an optional opticalModel field. The nonlinearDefocus value is included when the depth command prepares a recipe. Clients that send a previous recipe without the field retain their original behaviour. Editable files with the field require native archive version 118.

An independent prototype was compared with the same four active Circle PNG exports from Camera Raw 18.1.1. The mean RGB16 error dropped by 58% to 89% when both engines started with the same neutral RGB16 pixels. The original HEIC comparisons are still below the 99% exact threshold. The production implementation and its compatibility checks are under qualification.

The Debug Xcode build, with the existing development flags, passed. The production Camera Raw engine reproduced every trial raster byte for byte. Ten targeted Apple Silicon core and imaging checks passed, including stable rendering after reopening earlier recipes and new model preservation in native archive version 118. Optimized Universal qualification is separate.

All five targeted desktop/workspace and authenticated Lens Blur automation tests passed. The separate native and authenticated HEIC-open test also passed, including RGB16 working content, device depth and Revert. Apple Silicon and Intel optimized passes are in progress.

The native Debug build and 16 targeted checks passed. All 689 selected optimized checks passed on each architecture, including 93 recent checks. Intel ran under Rosetta. The Universal macOS 14+ ZIP passed signature, extraction and both launch checks. SHA-256 `0e895a5352f6ae94b73972b85839c0f05d97c7645cacba12db26493ae533c7b6`.

At matched inputs the new renderer lowers mean RGB16 error across all four original active references. The whole HEIC-to-output comparisons remain below the exact threshold. On the holdout, Adobe’s active Amount 0 matches its neutral render exactly. Amount 1 matches just 5,255 of 614,400 unchanged baseline pixels. The audit now includes exact reference replays for saved selections and the Field Blur mask.

[Receipts](SOURCE_PUBLICATION_892.json).
