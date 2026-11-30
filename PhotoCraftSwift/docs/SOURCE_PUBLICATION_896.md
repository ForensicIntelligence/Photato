# Keyboard Shortcuts

Open Edit › Keyboard Shortcuts to change shortcuts for available application menu commands and tools. Search for a command, record its shortcut, and choose whether to reassign a conflict. Save named sets, restore factory shortcuts, or export an HTML reference.

The native editor and permissioned Photato API share the same shortcut settings and conflict checks. The live keyboard test opened the editor with ⌥⇧⌘K and confirmed that a new Zoom In shortcut changed canvas zoom from 76.83% to 100%. Panel menus, taskspaces and the separate menu visibility editor remain open.

The editor opens from **Edit › Keyboard Shortcuts…** or **Window › Workspace › Keyboard Shortcuts & Menus…**. On first launch it uses the factory set. Set changes appear in the menu bar and on tool labels after clicking OK. Cancel discards the draft. Reassignment clears conflicting editable bindings in one change. Clipboard menu actions retain first-responder routing.

The tests cover named set persistence across the normal startup factory, isolated startup, conflict rejection and reassignment, restoration of hidden factory aliases, tool groups and Shift cycling, Quick Mask, colour swatches, and authenticated preference updates. Preference changes leave the current document and its undo history intact. The API exposes an optimistic revision so another client cannot overwrite a saved set using stale data.

The Photoshop 2026 reference dialog includes scopes beyond the two implemented here. Panel Menus, Taskspaces, shortcut import and export, workspace-bound sets, menu visibility and legacy controls still need implementation. The HTML summary exports a readable reference.

The 38 raster comparisons were rerun. Twenty-seven pass the exact-sample threshold. Oblique rotation and HEIC Camera Raw Lens Blur account for the eleven below it.

The Xcode Debug build and four focused tests passed. All 705 selected optimized tests passed on each architecture, including 109 recent tests. The signed Universal macOS 14+ ZIP passed extraction and both launch checks. SHA-256 `e369e32bcb359a05d57b1802a2d4c6672d3392a5e90d6721b757567abcf07106`.

- [Qualification receipts](SOURCE_PUBLICATION_896.json)
- [Photato API](AUTOMATION_API.md#keyboard-shortcut-sets)
- [Output audit](OUTPUT_PARITY_AUDIT.md)
