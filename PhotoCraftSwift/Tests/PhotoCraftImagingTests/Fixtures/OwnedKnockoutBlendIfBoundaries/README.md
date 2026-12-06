# Knockout and Blend If at group and Background boundaries

Photoshop 2026 version 27.2.0 saved the 48 reference documents. The 36 primary cases use three depths, the clipping base and clipped upper layer, and both Knockout modes. Each changes the group between Normal and Pass Through, adds a true opaque Background, or makes both changes. Twelve held-out RGB32 files vary Gray, Green and Blue ranges and use two additional Fill and Opacity pairs.

The PSDs start from the project’s deterministic owned clipping-mask inputs. The manifest records the input, layered PSD and independently decoded straight RGBA SHA-256 hashes. The reference words come from Photoshop's Stamp Visible layer. For the opaque Background controls, the original layered merged RGB planes match the stamp layer exactly. The re-saved stamp document can differ from its own editable stamp layer in RGB32, so that extra merged image is recorded as a separate check. Alpha-zero color is unobservable in the transparent controls.

The original work and generated fixtures are distributed under MIT OR Apache-2.0. The capture scripts and unmodified decoder are recorded in the development evidence.
