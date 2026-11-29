# Photoshop 2026 output audit

The audit started with build 891. The command register tracks 656 workflows. The menu register has 732 item records and 78 submenu records. Both registers need to be checked against the installed app, including controls inside panels, tool options and dialogs. Eleven cases have current results. Five red-channel Normal Fill cases pass. The six Camera Raw cases fall below the threshold.

| Current comparison | Cases | Whole-output exact match |
| --- | ---: | ---: |
| RGB8 red-channel Normal Fill layer samples | 5 | 30,720 of 30,720 pixels |
| HEIC opened in Camera Raw with Lens Blur off | 2 | 0 of 614,400 pixels in each case |
| Circle Lens Blur on device-depth HEIC | 4 | 0 of 614,400 pixels in each case |

Both optimized architecture lanes reproduced the five Photoshop Fill references exactly, including all 30,592 affected pixels. The check covers RGB8 layer samples for the recorded Normal Fill settings. Desktop controls, other modes and depths, and PSD container bytes require separate evidence. [Fill reference provenance](COMPONENT_FILL_REFERENCES.json)

The six Camera Raw comparisons used two owned charts and matched save settings at 16-bit sRGB. The active cases covered amounts 25, 50 and 100 on the calibration chart and amount 50 on a holdout. The build receipt records each Adobe export, its settings and sample counts. [Build 891 evidence](SOURCE_PUBLICATION_891.md) · [Recorded cases](OUTPUT_PARITY_CASES.json)

## Acceptance

Each matched case must exceed 99% exact agreement for the whole output and the affected region. A pixel counts only when every channel, including alpha when present, matches exactly. The affected region includes pixels either editor changes from the controlled baseline. Import and other operations that produce the full output use the whole result. File bytes, metadata and editable structure have their own checks. Controls without raster output use a verified result such as layer order, a selection, document state, or a reproduced workflow transition.

Use the same input, app settings, bit depth, colour profile and output options. Include defaults, non-default values, limits and cases affected by document context. Reuse a reference capture if the Adobe configuration still matches. Re-run Photato for the candidate build and record the build number before using the result to support a claim. Operations whose result varies between runs need reproducible evidence and stay open until it exists. A passing unit test or native/API consistency test by itself does not establish Photoshop equivalence.

Build the full inventory from the tracked commands and menus, then reconcile it with the running apps. Add buttons, keyboard and modifier variants, sliders, pickers, masks, preferences, and the applicable API entry points. Keep disabled and missing operations open. Record the cases for each control separately so a high score elsewhere cannot hide a failing control.

Run `python3 scripts/audit-output-parity.py` from the repository root to see the current status. Add `--json` for the command and menu catalogues and case records. Use `--require-complete` to check whether the registered audit is ready for a claim. The README may advertise verified output agreement once the control inventory and matched cases have passed.
