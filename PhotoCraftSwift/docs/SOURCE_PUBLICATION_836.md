# Source checkpoint 836

The workspace toolbar has a lightbulb immediately to the left of Export As. Its tooltip and accessible name are “Workflow Guide.” It uses the same panel and visibility setting as Window › Workflow Guide. Photato Help and the read-only capability catalogue list the new entry.

The guide keeps its current width and fits its height to the current suggestions or lesson. If there is enough screen space, the top edge stays in place. The body can scroll when the guide reaches the available screen height. Back, Show Me, Next and End Guide stay visible in a separate footer. If a resize would cover an active highlight, the guide moves clear when there is room on screen.

## Verification

The native Xcode Debug app opened the guide from the lightbulb. At the observed width of 280 pixels, the guide was 245 pixels tall for Background layer suggestions, 265 for the first Paint on a separate layer step and 249 for the next step. Back returned it to 265. The footer remained visible during the walkthrough. Closing the panel cleared the toolbar’s selected state.

All ten Workflow Guide and two Help tests passed in Debug. The added test exercises growth, shrinkage and screen bounds on a secondary display with negative coordinates. Existing modal highlight tests passed. The live lesson used text and symbols. The body measurement includes space occupied by images, and full-size lesson illustrations were outside the tested fixture.

The optimized test receipt script initially expected the previous build’s total. It was corrected to include the sizing regression and rechecked the complete logs against the same binaries.

Both optimized builds passed 505 selected tests on Apple Silicon and translated Intel. The Universal ZIP was extracted, its signature was verified, and the app rendered an offscreen smoke image on both architectures.

**Development progress.** 23d 4h 32m 44s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](DEVLOG.md#dev-step-836) · [Automation API](AUTOMATION_API.md)
