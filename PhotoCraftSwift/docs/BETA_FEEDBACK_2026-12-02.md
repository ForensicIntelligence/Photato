# December 2, 2026 beta feedback

## Documents and editing

- Startup's AppKit untitled event and the post-recovery fallback now reveal the empty frame. A new blank document requires the explicit New Document action. Opening from the empty frame attaches the system file picker there. The first native attempt used a standalone picker whose focus was obscured. The second attempt showed the attached picker and opened the owned layered PSD.
- New documents use separate window presentation by default. **Photato > Settings > General > Open Documents as Tabs** retains the preference. Changing it applies to subsequent documents. Window > Arrange still moves existing documents between the two presentations. The application frame reorders the active floating document immediately above itself when the frame gains focus or handles mouse-down. This covers the layer and alignment controls on the frame without changing the key window.
- The Move tool's transform preview could discard every completed image when pointer events arrived faster than the render worker. It can now show completed movement previews in sequence while rendering the newest request. The renderer publishes only to the current viewport while the move is active. The final move goes through the existing edit and Undo transaction.
- Layer Style and filter previews use movable native panels attached to the actual document window. Closing a panel cancels its draft. Applied effects appear as editable items under their layer, and reopening an item identifies its index, including repeated Drop Shadows.
- Canvas pan uses the delta direction AppKit supplies after applying the system preference. The same correction applies in Sky Replacement, Liquify, Select and Mask, Content-Aware Fill, and the Shape Blur preview. Modifier-wheel zoom retains its previous behavior. [AppKit scroll direction](https://developer.apple.com/documentation/appkit/nsevent/isdirectioninvertedfromdevice)

## Local models and memory

Photato's local Background Generation accepts its compiled Core ML Stable Diffusion inpainting package. The loader checks tokenizer metadata and compiled model components. It cannot consume a DiffusionBee Extended FLUX.2 Klein installation. OpenRouter offers Klein 4B through its cloud catalog for Generate Image and Prompt to Edit. [OpenRouter model details](https://openrouter.ai/black-forest-labs/flux.2-klein-4b) A shared local FLUX.2 runtime would need a loader for the weights and components used by each app. [Black Forest Labs model notes](https://bfl.ai/blog/flux2-klein-towards-interactive-visual-intelligence)

The existing 16 GiB policy unloads model stages and starts with one variation. The worker now also serializes local inference sessions on smaller Macs so two open documents cannot load separate model pipelines simultaneously. It scopes autoreleased objects to individual requests and Core ML noise predictions. Background Generation shares this worker with other local generation commands. The project still needs a physical peak-memory measurement on the tester's M2 Mac mini.

## Verification

An isolated Apple Silicon QA app launched to an empty workspace. The attached Open dialog opened an owned PSD in a separate document window. Layer Style presented an independent movable panel with the canvas visible. Applying Drop Shadow added a per-layer effect row that reopened the same effect. Undo removed the test effect. Reduce Noise opened in its own panel. No changes were written to the test PSD.

The final Apple Silicon Debug sources passed 52 focused tests across the beta regressions, document opening and closing, window presentation, menu bindings, and OpenRouter. An AppKit scroll event checks canvas direction. Direct hardware mouse or trackpad testing and a sustained frame-rate measurement of imported-layer drags remain open. The optional model weights were unavailable in the qualification assets.

The follow-up added an AppKit wheel event to check horizontal and vertical delta signs. It also exercised closing both preview panels and preserving the order of a floating window when returning to the frame to align two layers.

The wider checks reproduced three existing failures against the architecture-verified build 1014 test executable. One test omits the existing **Show All Menu Items** rows in the Align and Distribute submenus. A Background Generation API assertion expects a 309-command catalog and sees 310. An editable variation test still finds different PSD round-trip samples. The candidate keeps these failures visible and remains a local test preview. The two optional model-backed tests were skipped because they require the downloaded inpainting model.

## Universal beta preview

The local beta archive is 107,074,026 bytes, with SHA-256 `ebf66566c0a752a7b323b012c5b8358fcaea74aa82733865247bf5a1664b3f4d`. The Release app contains arm64 and x86_64 slices with a macOS 14.0 deployment target. The extracted app passed strict signature verification and offscreen launches on native Apple Silicon and Intel under Rosetta. The preview uses its own bundle identifier and leaves document associations to the installed app.
