# Knockout with Blend If in clipping masks

Photoshop 2026 version 27.2.0 saved these thirty-six 64 × 64 documents. The inputs use four deterministic color and alpha patterns authored for Photato. The source artwork and reference data are available under MIT OR Apache-2.0.

Each depth covers Gray, Green, and Blue split sliders, Shallow and Deep Knockout, and Knockout on either the clipping base or the clipped upper raster. The base cases use an isolated Normal group. The upper raster cases use a Pass Through group. Both ranges are active with 123/255 Fill and 181/255 layer opacity. Every document includes two more partially transparent layers below the group.

`references.json` retains the hash of the authored PSD, the Photoshop-saved layered PSD, and the independently decoded straight RGBA samples from Photoshop's Stamp Visible operation. The `.rgba` files store native sample words interleaved in row order. RGB16 and RGB32 words are little endian. The merged Photoshop composites matched exactly before and after Stamp Visible in all 36 cases. Transparent pixels outside the stamped layer have no straight RGB record, so the test compares their alpha.

Separate qualification remains for other blend modes, ungrouped clipping, layer effects, and the Intel edition of Photoshop.

Two additional Photoshop documents retain the clipping style with the upper raster hidden. They exercise the normal RGB32 group beneath the hidden layer.
