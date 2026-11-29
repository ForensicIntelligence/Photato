# Source checkpoint 837

Camera Raw’s Radial Gradient now follows a measured Feather profile. A soft mask can affect pixels on either side of its editable ellipse. The native overlay and Photato’s `raw.develop` command share the coverage calculation. Feather 0 uses the ellipse as a hard boundary. Invert Gradient complements the same coverage.

## Adobe reference measurement

Camera Raw 18.1.1 exported unresized 16-bit sRGB TIFFs from flat synthetic Bayer DNGs with 126,720 identical sensor samples each. Ten full-coverage exposure steps in both directions calibrated the Adobe exposure response. The resulting positive and negative estimates agreed within 0.001 RMSE for the feathered masks. The fit used 22 Feather settings. Six other references tested different settings, radii, positions and angles. The compiled Swift implementation reduced estimated coverage RMSE from 0.0571–0.1090 to 0.0015–0.0045 over 233,889 held-out pixels. [Measurements and TIFF hashes](CAMERA_RAW_RADIAL_FEATHER_837.json) · [Adobe masking documentation](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/masking.html)

The unmasked 16-bit TIFF baseline differed by 10.33 codes on average across RGB samples. The three matched masked exports differed by 191.60–335.49 codes on average. Raw development and local exposure still need exact output comparisons. The same evidence records small deviations around Adobe’s hard edge. A separate tiled Swift prototype reduced the same masked comparisons to 20.90–35.60 codes. It gives the next implementation a measured path to applying exposure in the RAW decoder. [Exposure experiment](CAMERA_RAW_EXPOSURE_REFERENCE_837.json).

## Qualification

Xcode built the native app and all 97 selected Debug tests passed. The live editor imported a rotated Adobe mask at Feather 63 and −1 EV. The overlay extended beyond the ellipse, showed the complementary coverage after inversion and gave a hard edge at Feather 0. Cancel returned to the editor. Both optimized builds passed 506 selected tests on Apple Silicon and translated Intel. The extracted Universal ZIP passed a signature check and offscreen smoke tests on both slices.

**Development progress.** 23d 5h 10m 18s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](DEVLOG.md#dev-step-837) · [Automation API](AUTOMATION_API.md)
