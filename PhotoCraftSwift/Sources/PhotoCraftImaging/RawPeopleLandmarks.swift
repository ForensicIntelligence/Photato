import Foundation
import PhotoCraftCore
import Vision

/// The points are normalized in the same top-left coordinate space as the RAW preview.
struct RawPeopleLandmarks: Sendable {
  struct Eye: Sendable {
    let contour: [SelectionPoint]
    let pupil: SelectionPoint?
    let brow: [SelectionPoint]
  }

  let personIndex: Int
  let bounds: CGRect
  let eyes: [Eye]
  let outerLips: [SelectionPoint]
  let innerLips: [SelectionPoint]

  private final class Request: @unchecked Sendable {
    let value = VNDetectFaceLandmarksRequest()
  }

  static func detect(in image: Surface, people: RawPersonInstanceGrid) async throws -> [Self] {
    guard !people.people.isEmpty else { return [] }
    let request = Request()
    let worker = Task.detached(priority: .userInitiated) {
      try Task.checkCancellation()
      let handler = VNImageRequestHandler(cgImage: try RasterIO.displayImage(image), options: [:])
      do { try handler.perform([request.value]) }
      catch {
        try Task.checkCancellation()
        throw CraftError.unavailable("Apple Vision could not locate the facial features: \(error.localizedDescription)")
      }
      try Task.checkCancellation()
      let observations = (request.value.results ?? []).sorted {
        $0.boundingBox.width * $0.boundingBox.height > $1.boundingBox.width * $1.boundingBox.height
      }
      var seen = Set<Int>()
      var matches = [Self]()
      for observation in observations {
        try Task.checkCancellation()
        let box = observation.boundingBox
        let bounds = CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
        guard let landmarks = observation.landmarks, let person = people.person(containingFace: bounds),
              seen.insert(person.index).inserted else { continue }
        func points(_ region: VNFaceLandmarkRegion2D?) -> [SelectionPoint] {
          (region?.normalizedPoints ?? []).map { point in
            SelectionPoint(bounds.minX + point.x * bounds.width, bounds.maxY - point.y * bounds.height)
          }
        }
        let eyes = [Eye(contour: points(landmarks.leftEye), pupil: points(landmarks.leftPupil).first,
                        brow: points(landmarks.leftEyebrow)),
                    Eye(contour: points(landmarks.rightEye), pupil: points(landmarks.rightPupil).first,
                        brow: points(landmarks.rightEyebrow))]
        matches.append(Self(personIndex: person.index, bounds: bounds, eyes: eyes,
          outerLips: points(landmarks.outerLips), innerLips: points(landmarks.innerLips)))
      }
      return matches.sorted { $0.personIndex < $1.personIndex }
    }
    return try await withTaskCancellationHandler { try await worker.value } onCancel: {
      request.value.cancel()
      worker.cancel()
    }
  }
}
