# Source checkpoint 835

Build 835 was qualified from published build 834 at `1e424d180da48b147d0f4fe1c92bf04bfe040e17`.

## Welcome Tour and Help

The first launch asks about Photoshop experience. The switching route covers workspace, shortcut and PSD workflows in three steps. The five-step beginner route provides an editable Field Notes practice image and covers working on a separate layer, framing, selecting, adjusting tone, saving and exporting. Done and Skip Tour store a local completion flag. Help › Hands-on Tutorials can reopen the tour. Choosing a route does not persist a user profile.

Help › Photato Help provides 25 task-oriented articles, installed menu and tool reference entries, keyboard and keyword search, clickable related topics, Back and Forward, and entry to eligible Workflow Guide lessons. Help › Port Status & Shortcuts opens the migration article. The read-only `GET /v1/capabilities` response includes `help` article content.

On macOS 27.2.1, the Apple Silicon Debug build showed both paths, all eight steps, the editable practice document and saved completion. Live Help checks covered Command-F, a shortcut result, empty search, related links, returning to a previous article, and opening an eligible interactive lesson. Selecting the opacity lesson with a locked Background showed guidance in the article. Two new Help tests and nine Workflow Guide regressions passed.

## Camera Raw Radial Gradient

Use J in the Camera Raw source workspace for a new radial gradient. Move, resize or rotate the ellipse, set Feather and adjust local exposure or color. The preview releases an active numeric field at the first accepted gesture so X can invert the mask. Gradient geometry commits preserve the latest local adjustment values. Linear and radial masks can share the same ordered recipe.

Photato read and rewrote three supported version 2 Adobe CircularGradient XMP masks. Photato and Apple Image I/O reopened the fresh DNGs. Each retained 253,440 original sensor bytes. A live Photato save kept a rotated, inverted Feather 25 mask and −1 EV. Adobe Camera Raw 18.1.1 visibly rendered the result. A second Photato save committed Contrast 15 during a move and inverted with X while retaining the original sensor bytes. Adobe-side interactive re-editing remains open.

Adobe's registered 16-bit sRGB TIFF measurements showed exposure changes outside the radius where Photato's current mask approximation reaches zero. The two non-inverted exports at Feather 25 and 50 showed about 17% of their inner-region median response at the ellipse edge. The measurement includes Adobe's exposure behavior. Exact Adobe mask coverage and rendered byte parity remain unverified. [Adobe Radial Filter documentation](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/radial-filters-camera-raw.html)

The Photato API shares the gradient recipe through `raw.develop`, `raw.inspect` and `cameraRaw.settings.convert`. Compound mask editing and Adobe's full Camera Raw tool set remain open.

## Qualification

Xcode built the native app. The radial workflow passed 101 focused Debug cases and Help and Workflow Guide passed 11 more. Both optimized builds passed all 504 selected tests on Apple Silicon and translated Intel, including six new tests. The ad-hoc signed Universal ZIP was extracted and verified, and the app rendered an offscreen smoke image on both architectures.

**Development progress.** 23d 4h 16m 54s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](DEVLOG.md#dev-step-835) · [API](AUTOMATION_API.md)
