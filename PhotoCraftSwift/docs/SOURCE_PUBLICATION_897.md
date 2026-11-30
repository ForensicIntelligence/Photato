# Taskspace shortcuts

Photoshop 2026 lists separate shortcut scopes for Select and Mask, Content-Aware Fill and Neural Filters. The Photoshop dialog was observed and cancelled without saving a shortcut change. Adobe Help documents the first two workspaces in the Taskspaces shortcut category.

Photato’s shortcut sets now include implemented commands in both editing canvases. Scope and group constrain conflicts, so a letter or chord can be reused in another taskspace or in the main editor. Shortcuts use the current preference revision and take effect on the focused canvas. Text fields retain standard editing shortcuts. Existing buttons, cursor policy, modifier gestures and image history remain in use. The Show Original binding restores the previous preview on release or loss of focus. Tooltips and the Select and Mask brush-size hint reflect the active set.

The preference update uses the existing authenticated Photato shortcut route and reports the scope and workspace groups. This is desktop preference state. Adobe's published Photoshop Services v2 GA documentation does not describe a desktop shortcut preferences route. The API reference page loaded, while its linked specification path returned HTTP 404 during this check.

The live test assigned K to Refine Edge Brush and Content-Aware Fill Lasso. The old letters R and L left the current tool in place. K changed the Select and Mask tool from Brush to Refine Edge, and changed the Content-Aware Fill tool from Sampling Brush to Selection with Lasso shape. Both sheets were cancelled and the owned temporary document was discarded.

The first Debug run found that “sampling brush” also matches Switch Sampling Brush Mode. The corrected test asserts both search results. Debug run 03 passed all nine focused tests, including the three taskspace tests. The tests check all 16 combinations of Control, Command, Option and Shift, preference permissions and stale revisions, keyboard focus, local Undo, and restoration of the preview when a binding changes while held.

The existing supported actions share the same rendering and document transactions. Panel Menus, Neural Filters, menu visibility, and the missing native tools in the two taskspaces remain open.

The Xcode Debug build and nine focused tests passed. All 708 selected optimized tests passed on each architecture, including 112 recent tests. The signed Universal macOS 14+ ZIP passed extraction and both launch checks. SHA-256 `14b199fa21b2a7d4e1b6bd26c6ba2ccdd680e7347fb074a5076ff9c421156dea`.

The retained raster comparisons ran again. Eight new signed rotation captures expand the audit to 46 cases. Twenty-seven exceeded the exact-sample threshold and nineteen remain below it. [Rotation comparison](ROTATION_REFERENCE_METHODS_897.md).

- [Qualification receipts](SOURCE_PUBLICATION_897.json)
- [Photato API](AUTOMATION_API.md#keyboard-shortcut-sets)
- [Output audit](OUTPUT_PARITY_AUDIT.md)
- [Adobe shortcut customization](https://helpx.adobe.com/photoshop/using/customizing-keyboard-shortcuts.html)
- [Adobe Photoshop Services v2 GA](https://developer.adobe.com/firefly-services/docs/photoshop/getting-started/v2-ga/)
