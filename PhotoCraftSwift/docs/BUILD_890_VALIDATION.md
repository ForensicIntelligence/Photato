# Camera Raw Bokeh Boost and HEIC decoding measurements

An owned device-depth HEIC opened directly in Adobe Camera Raw 18.1.1 through Photoshop's per-file format selector. Lens Blur reported Use Device Depth as enabled. Applying Lens Blur for the first time set Blur Amount to 50, Bokeh to Circle, Cat Eye to 0, and Bokeh Boost to 50.

Photato now defaults new depth recipes to Bokeh Boost 50 in the Camera Raw workspace and the authenticated depth command. Previously saved values stay editable. The tests initialize the new defaults through the authenticated route and reopen a zero-boost native archive.

The native Xcode Debug build passed with the existing development flags. All 15 focused core, imaging, workspace, mask synchronization and HTTP checks passed. [Build 891 qualification](SOURCE_PUBLICATION_891.md) covers the shipped change and the active optical comparison.
