# Build 1013

December 1, 2026 · America/Vancouver

## OpenRouter

Open **Photato > Settings > OpenRouter**. Paste your API key, select **Save Key**, then choose an image model from the catalog. Models marked **can edit** accept a reference image. The AI Workspace’s OpenRouter tab lets you run either action. Select **Use OpenRouter for Generate Image and Prompt to Edit** to route those two Edit menu commands to the selected model.

A Generate Image request sends the prompt. Prompt to Edit also sends the visible composite as an sRGB PNG at up to 1,536 pixels per side. It supports visible canvases up to 16 megapixels. Both commands place the result as a separate editable layer. Photato keeps the model identifier on the layer and uses one Undo step for the operation. Model charges go through the user’s OpenRouter account.

## Implementation

- `OpenRouterClient` uses the documented Images API, discovers text-to-image and image-input capabilities, and expects inline raster responses. The connection uses HTTPS and rejects redirects. Provider error text is kept out of application error messages.
- `OpenRouterPreferences` stores the key as a generic password in macOS Keychain. Only model ID, model capabilities and preferences are saved in UserDefaults.
- `OpenRouterImageEditing` submits a captured document snapshot, validates returned image dimensions, converts to the working profile and adds the output through the existing prepared transaction. Cancelling or changing the source or settings prevents the result from being committed.
- `AutomationOpenRouter` uses that same path for `openRouter.image`. Users explicitly enable API access to the configured cloud account. The state and schemas describe availability and parameters without exposing the API key.
- Apple Intelligence and local diffusion retain their separate workflows. Neither canvas selections nor masks are submitted by the OpenRouter integration. The edit action uses the visible composite.

[OpenRouter image API](https://openrouter.ai/docs/guides/overview/multimodal/image-generation)

## Verification

The public catalog returned 66 entries at the time of development. Mock transport covers model filtering, authorisation headers, reference encoding, sanitized API errors, pixel-layer insertion and Undo. A first compile rejected stored untyped schema data under Swift concurrency checks, resolved with per-request schema values. A first command test exposed a missing registration in the general typed command catalog, so the action and its parameter schema were added there.

The native QA window showed a secure API key field, populated the public model list, marked editing-capable entries and retained a selected model. The first menu run exposed the app-specific settings row missing from the expected additions. The test now recognizes the row and checks its native action while retaining the full independently captured menu sequence and shortcuts.

No paid generation was requested during qualification.

## Universal preview

Twenty Debug tests passed on Apple Silicon and translated Intel, including all five OpenRouter tests, six feedback regressions, and nine menu tests. The optimized production package passed signature validation, macOS 14.0 deployment checks and an offscreen launch for both architectures.

The packaging step losslessly recompressed the PNG data inside the app icon to fit the repository download limit. Every filtered PNG sample and the other bundled resources were preserved. The ZIP is 104,576,129 bytes, with SHA‑256 `6d34bb7d051c1b89ef43cd86ec2e78dae0d384dfcaab670435954596f3307ff5`. [Qualification record](SOURCE_PUBLICATION_1013.json)
