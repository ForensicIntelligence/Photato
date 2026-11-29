import CoreImage
import Foundation
import PhotoCraftCore

/// Local exposure expressed in EV at the same pixel centers as the editable mask.
struct RawSensorExposure {
  private struct Entry {
    let ev: Double
    let coverage: RawMaskCoverage
    let requiresLuminance: Bool
    let requiresColorSamples: Bool
  }

  let size: CGSize
  private let entries: [Entry]
  private let coverageRows: ClosedRange<Double>
  private let luminance: CameraRawScalarPlane?
  private let colorPlane: RawColorSamplePlane?
  private let globalEV: Double

  init?(masks: [RawLocalMask], size: CGSize, luminance: CameraRawScalarPlane? = nil,
    colorPlane: RawColorSamplePlane? = nil, globalEV: Double = 0) throws {
    let active = masks.filter { !$0.isIdentity && $0[.exposure] != 0 }
    guard globalEV != 0 || !active.isEmpty else { return nil }
    self.size = size
    self.luminance = active.contains(where: \.requiresLuminance) ? luminance : nil
    self.colorPlane = active.contains(where: \.requiresColorSamples) ? colorPlane : nil
    self.globalEV = globalEV
    var firstRow = globalEV == 0 ? 1.0 : 0.0
    var lastRow = globalEV == 0 ? 0.0 : 1.0
    entries = try active.map { mask in
      let coverage = try RawMaskCoverage(mask: mask, size: size, includesLuminance: luminance != nil,
        colorPlane: colorPlane)
      if mask.additionalComponents?.isEmpty != false, !mask.inverted,
        let geometry = mask.radial?.geometry(full: mask.full, zero: mask.zero, in: size) {
        let centerY = geometry.center.y
        let a = geometry.point(x: geometry.outerRadius, y: 0).y - centerY
        let b = geometry.point(x: 0, y: geometry.outerRadius).y - centerY
        let reach = hypot(a, b)
        firstRow = min(firstRow, centerY - reach)
        lastRow = max(lastRow, centerY + reach)
      } else {
        firstRow = min(firstRow, 0)
        lastRow = max(lastRow, 1)
      }
      return Entry(ev: Double(mask[.exposure]) * Double(mask.amount), coverage: coverage,
        requiresLuminance: mask.requiresLuminance, requiresColorSamples: mask.requiresColorSamples)
    }
    coverageRows = firstRow...lastRow
  }

  func mayAffect(top: Int, rows: Int) -> Bool {
    coverageRows.overlaps(Double(top) / size.height...Double(top + rows) / size.height)
  }

  func ev(at point: PathPoint) -> Double {
    let brightness = luminance?.sample(at: point)
    let color = colorPlane?.sample(at: point)
    return entries.reduce(globalEV) { ev, entry in
      ev + entry.ev * Double(entry.coverage.coverage(at: point,
        luminance: entry.requiresLuminance ? brightness : nil, color: entry.requiresColorSamples ? color : nil))
    }
  }
}

/// Core Image asks for only the pixels in each output tile. No gain image is allocated.
private final class RawSensorExposureKernel: CIImageProcessorKernel {
  private struct Parameters {
    let exposure: RawSensorExposure
    let extent: CGRect
    let sensorToDisplay: Transform2D
  }

  static func image(_ source: CIImage, exposure: RawSensorExposure, orientation: RawOrientation) throws -> CIImage {
    let parameters = Parameters(exposure: exposure, extent: source.extent,
      sensorToDisplay: orientation.transform(width: 1, height: 1))
    return try apply(withExtent: source.extent, inputs: [source], arguments: ["exposure": parameters])
  }

  override class var outputFormat: CIFormat { .RGBAf }
  override class func formatForInput(at input: Int32) -> CIFormat { .RGBAf }

  override class func process(with inputs: [any CIImageProcessorInput]?, arguments: [String: Any]?,
    output: any CIImageProcessorOutput) throws {
    guard let input = inputs?.first, let parameters = arguments?["exposure"] as? Parameters else {
      throw CraftError.invalid("Camera Raw exposure tile has no source.")
    }
    let extent = parameters.extent
    let region = output.region
    let valid = region.intersection(extent).intersection(input.region)
    let width = Int(region.width)
    let rows = Int(region.height)
    let left = valid.isNull ? 0 : Int(valid.minX - region.minX)
    let right = valid.isNull ? 0 : Int(valid.maxX - region.minX)
    for row in 0..<rows {
      let destination = output.baseAddress.advanced(by: row * output.bytesPerRow).assumingMemoryBound(to: Float.self)
      let y = region.maxY - Double(row) - 0.5
      if valid.isNull || !(valid.minY..<valid.maxY).contains(y) {
        destination.update(repeating: 0, count: width * 4)
        continue
      }
      let sourceRow = Int(input.region.maxY - y)
      let source = input.baseAddress.advanced(by: sourceRow * input.bytesPerRow).assumingMemoryBound(to: Float.self)
      destination.update(repeating: 0, count: left * 4)
      let sourceStart = Int(region.minX - input.region.minX)
      let normalizedY = (extent.maxY - y) / extent.height
      for column in left..<right {
        let normalizedX = (region.minX - extent.minX + Double(column) + 0.5) / extent.width
        let p = parameters.sensorToDisplay.point(normalizedX, normalizedY)
        let ev = parameters.exposure.ev(at: PathPoint(p.x, p.y))
        let from = source.advanced(by: (sourceStart + column) * 4)
        let to = destination.advanced(by: column * 4)
        to.update(from: from, count: 4)
        if ev != 0 {
          let gain = exp2(ev)
          let limit = Double(Float.greatestFiniteMagnitude)
          for channel in 0..<3 {
            to[channel] = Float(max(-limit, min(limit, Double(from[channel]) * gain)))
          }
        }
      }
      destination.advanced(by: right * 4).update(repeating: 0, count: (width - right) * 4)
    }
  }
}

final class RawSensorExposureFilter: CIFilter {
  @objc dynamic var inputImage: CIImage?
  private let exposure: RawSensorExposure
  private let orientation: RawOrientation
  private(set) var prepared = false

  init(exposure: RawSensorExposure, orientation: RawOrientation) {
    self.exposure = exposure
    self.orientation = orientation
    super.init()
  }

  required init?(coder: NSCoder) { nil }
  override var inputKeys: [String] { [kCIInputImageKey] }

  override var outputImage: CIImage? {
    guard let inputImage, inputImage.extent.size == orientation.inverse.size(exposure.size),
      let output = try? RawSensorExposureKernel.image(inputImage, exposure: exposure, orientation: orientation) else {
      return nil
    }
    prepared = true
    return output
  }
}
