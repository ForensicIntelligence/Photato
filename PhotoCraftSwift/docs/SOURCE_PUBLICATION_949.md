# Build Photato inside the Xcode script sandbox

Xcode now generates the app icon and compiles optional Core ML assets in its writable temporary directory. The maintained project and XcodeGen spec declare the wrapper inputs and preserve macOS 14 support. Universal Debug built with script sandboxing enabled. Model output matched all 147,456 Sky and 5,146,800 Landscape CPU samples. The build also verified adding and removing the optional People Parts and Local Upscale assets.

[Universal Debug receipt](SOURCE_PUBLICATION_949.json)
