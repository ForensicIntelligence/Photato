import Foundation
import PhotoCraftCore

/// Object analysis uses the user’s guide in the same oriented proxy as the model.
package enum RawObjectMaskSelection {
  package static func coverage(_ guide: RawObjectMaskGuide, in image: Surface,
    detector: any RegionObjectsDetecting) async throws -> SelectionMask {
    guard let mask = try await coverage(guide, in: image, detector: detector, allowingEmpty: false) else {
      throw CraftError.invalid("No object overlaps the selection guide.")
    }
    return mask
  }

  static func coverage(_ guide: RawObjectMaskGuide, in image: Surface,
    detector: any RegionObjectsDetecting, allowingEmpty: Bool) async throws -> SelectionMask? {
    let points = guide.points.map { SelectionPoint($0.x * Double(image.width), $0.y * Double(image.height)) }
    let size = CGSize(width: image.width, height: image.height)
    switch guide.kind {
    case .brush:
      guard let radius = guide.radius, points.contains(where: {
        $0.x >= 0 && $0.y >= 0 && $0.x < size.width && $0.y < size.height
      }) else { throw CraftError.invalid("Brush over the object inside the photo.") }
      let width = min(5000, max(1, 2 * radius * size.width))
      let worker = Task.detached(priority: .userInitiated) {
        try SelectionSegmentation.quick(image, points: points, size: width)
      }
      return try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
    case .rectangle:
      let region = try SelectionMask.make(.polygon(points), width: image.width, height: image.height, antiAlias: false)
      guard region.bounds != nil else { throw CraftError.invalid("Draw the object rectangle inside the photo.") }
      if allowingEmpty, let detector = detector as? any OptionalRegionObjectsDetecting {
        return try await detector.maskIfPresent(for: image, guidedBy: region)
      }
      return try await detector.mask(for: image, guidedBy: region)
    }
  }
}
