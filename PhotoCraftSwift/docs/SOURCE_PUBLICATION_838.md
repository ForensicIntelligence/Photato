# Source checkpoint 838

On original-backed RAW images, the native renderer now combines exposure from editable linear and radial masks in EV, then applies the weighted gain in the RAW decoder’s linear stage. Source samples pass through exactly where the combined exposure is zero. The decoder processes the new gain in bounded tiles, skips bands outside the masks, and keeps the unmodified sensor raster available for later edits. The native Camera Raw workspace, original-backed Smart Object development and `raw.develop` use this path. The editable XMP and DNG values travel with the original sensor data. [Apple’s linear RAW filter API](https://developer.apple.com/documentation/coreimage/cirawfilter/linearspacefilter)

## Adobe reference results

Three 16-bit sRGB TIFF comparisons measured an average absolute channel error of 20.70–35.23 codes, down from 191.60–335.49 in build 837. All 234,457 exterior pixels matched the native unmasked reference exactly. The unmasked render matched every RGB sample from the previous build. Remaining differences include Adobe’s unmasked RAW render and cases involving other camera profiles or coupled local corrections. [Adobe’s masking controls](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/masking.html) · [Exposure ramp and prototypes](CAMERA_RAW_EXPOSURE_REFERENCE_837.json)

## Qualification

Xcode built the native app. The focused checks cover native sensor gain, cancelling exposure masks, mixed adjustments, two orientation paths, retained sensor data and byte-exact untouched areas. Both optimized builds passed 509 selected tests on Apple Silicon and translated Intel. The extracted Universal ZIP passed a signature check and offscreen smoke tests on both slices.

**Development progress.** 23d 5h 45m 00s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](DEVLOG.md#dev-step-838) · [Automation API](AUTOMATION_API.md)
