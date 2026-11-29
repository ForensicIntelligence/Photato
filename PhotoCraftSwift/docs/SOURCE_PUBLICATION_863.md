# Build 863 · Adobe XMP detector import and preset mask behavior

Camera Raw Filter loads supported Adobe detector masks from XMP and recalculates them on an RGB layer. It merges by default, keeps current masks when the file disables merging, and honors explicit clear presets. Reloading a matching mask updates it in place.

Verified the preset cases in the installed Adobe Camera Raw Filter with an existing gradient and a changed Architecture Exposure adjustment. The native workspace and authenticated API now share the same policy. The API also accepts an explicit Merge or Replace override for incoming groups. One Undo restores the prior edit.

Supported detector recipes cover Subject, Sky, Background, seven Landscape categories and rectangular Objects. People and brush Objects recipes, Adobe detector export and pixel fidelity remain open.

Both optimized builds passed 639 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive was extracted and rendered offscreen on both slices. The archive contains 104,197,931 bytes with SHA-256 `6ce91d182d2d230450184a30316805506d895bd9fbf3e97976058dc6cfffb38e`.

**Development progress.** 23d 17h 19m 39s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Reference measurements](CAMERA_RAW_RENDERED_MASK_FLAGS_REFERENCE_863.json) · [Adobe Camera Raw settings](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/camera-raw-settings.html).

The history inventory was refreshed. Its strict check reports the same 704 missing older references as build 861. No new references are missing.
