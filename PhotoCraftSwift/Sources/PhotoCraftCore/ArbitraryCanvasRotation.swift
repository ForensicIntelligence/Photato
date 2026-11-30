import Foundation

/// A signed angle in image coordinates. Positive values turn clockwise.
public struct ArbitraryCanvasRotation: Codable, Equatable, Sendable {
  public let degrees: Double
  public let background: Pixel

  public init(degrees: Double, background: Pixel = .white) {
    self.degrees = degrees
    self.background = background
  }

  public func plan(width: Int, height: Int) throws -> (width: Int, height: Int, transform: Transform2D) {
    guard degrees.isFinite, (-359.99...359.99).contains(degrees), background.isFinite,
      (1...Surface.maxDimension).contains(width), (1...Surface.maxDimension).contains(height),
      width <= Surface.maxPixels / height else {
      throw CraftError.invalid("Enter a canvas rotation angle between −359.99 and 359.99 degrees.")
    }
    let rotation = Transform2D.rotation(degrees)
    let projectedWidth = abs(rotation.a) * Double(width) + abs(rotation.c) * Double(height)
    let projectedHeight = abs(rotation.b) * Double(width) + abs(rotation.d) * Double(height)
    let resultWidth = Int(ceil(projectedWidth))
    let resultHeight = Int(ceil(projectedHeight))
    guard resultWidth <= Surface.maxDimension, resultHeight <= Surface.maxDimension,
      resultWidth <= Surface.maxPixels / resultHeight else {
      throw CraftError.invalid("The rotated canvas exceeds the supported document dimensions.")
    }
    let transform = Transform2D.translation(Double(resultWidth) / 2, Double(resultHeight) / 2)
      * rotation * .translation(-Double(width) / 2, -Double(height) / 2)
    return (resultWidth, resultHeight, transform)
  }

  func applied(to original: CraftDocument) throws -> CraftDocument {
    let frame = try plan(width: original.width, height: original.height)
    if frame.transform == .identity { return original }
    let grid = degrees.truncatingRemainder(dividingBy: 90) == 0
    let method: Resampling = grid || original.restrictedMode != nil ? .nearest : .bicubic
    var result = original
    try result.mapGuides(frame.transform)
    if original.restrictedMode != nil {
      result = try RestrictedModeGeometry.document(original, by: frame.transform, width: frame.width,
        height: frame.height, method: method, clearSelection: !grid)
    } else if let ink = original.inkMode {
      let fill: Pixel?
      switch ink {
      case .duotone: fill = Pixel(background.r, background.g, background.b, 1)
      case .multichannel: fill = nil
      }
      result = try InkModeGeometry.document(original, by: frame.transform, width: frame.width,
        height: frame.height, method: method, fill: fill, clearSelection: !grid)
    } else {
      for i in result.layers.indices {
        try Task.checkCancellation()
        result.layers[i] = try DocumentGeometry.transformLayer(original.layers[i], by: frame.transform,
          in: original, method: method, includingUnlinkedMasks: true, clampRasterEdges: grid)
      }
      result.width = frame.width
      result.height = frame.height
      result.transformSavedPaths(by: frame.transform)
      try result.transformChannels(from: original, by: frame.transform, method: method)
      if grid { try result.mapSelection(from: original, by: frame.transform) }
      try result.reframeBackground(over: Pixel(background.r, background.g, background.b, 1))
    }
    if !grid, let coverage = try original.coverageSelection() {
      result.setCoverageSelection(try coverage.transformed(by: frame.transform, width: frame.width, height: frame.height))
    }
    return result
  }
}
