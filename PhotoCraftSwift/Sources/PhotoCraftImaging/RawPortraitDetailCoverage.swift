import Foundation
import PhotoCraftCore

/// Small facial regions come from normalized Vision landmarks and the pixels inside them.
/// Every detail is clipped to the associated person's visible coverage.
enum RawPortraitDetail: String, CaseIterable, Sendable {
  case eyebrows, eyeSclera, irisAndPupil, lips, teeth

  func coverage(_ face: RawPeopleLandmarks, in image: Surface, person: SelectionMask) throws -> SelectionMask? {
    guard person.width == image.width, person.height == image.height else {
      throw CraftError.invalid("The facial features and person mask must use the same image.")
    }
    try Task.checkCancellation()
    let result: SelectionMask?
    switch self {
    case .eyebrows:
      result = try union(face.eyes.compactMap { try polygon($0.brow, in: image) })
    case .irisAndPupil, .eyeSclera:
      result = try union(face.eyes.compactMap { eye in
        guard let contour = try polygon(eye.contour, in: image),
              let iris = try irisCoverage(eye, contour: contour, in: image) else { return nil }
        return self == .irisAndPupil ? iris : try iris.combined(with: contour, mode: .subtract)
      })
    case .lips:
      guard let outer = try polygon(face.outerLips, in: image) else { return nil }
      if let inner = try polygon(face.innerLips, in: image) {
        let teeth = try teethCoverage(seed: inner, extent: outer, in: image)
        let opening = try inner.combined(with: teeth, mode: .add)
        result = try opening.combined(with: outer, mode: .subtract)
      } else { result = outer }
    case .teeth:
      guard let inner = try polygon(face.innerLips, in: image),
            let outer = try polygon(face.outerLips, in: image) else { return nil }
      result = try teethCoverage(seed: inner, extent: outer, in: image)
    }
    guard let result else { return nil }
    let clipped = try result.combined(with: person, mode: .intersect)
    return clipped.bounds == nil ? nil : clipped
  }

  private func polygon(_ points: [SelectionPoint], in image: Surface) throws -> SelectionMask? {
    guard points.count >= 3 else { return nil }
    let mapped = points.map { SelectionPoint($0.x * Double(image.width), $0.y * Double(image.height)) }
    let mask = try SelectionMask.make(.polygon(mapped), width: image.width, height: image.height)
    return mask.bounds == nil ? nil : mask
  }

  private func union(_ masks: [SelectionMask]) throws -> SelectionMask? {
    try masks.reduce(nil) { acc, mask in try mask.combined(with: acc, mode: .add) }
  }

  private func irisCoverage(_ eye: RawPeopleLandmarks.Eye, contour: SelectionMask,
    in image: Surface) throws -> SelectionMask? {
    guard let pupil = eye.pupil, let box = contour.bounds else { return nil }
    let centerX = pupil.x * Double(image.width), centerY = pupil.y * Double(image.height)
    let radius = max(0.2 * Double(box.width), 0.6 * Double(box.height))
    guard radius >= 0.7 else { return nil }
    let coverage = try SelectionMask.sampledCoverage(width: image.width, height: image.height, regions: [box]) { x, y in
      let distance = hypot(Double(x) + 0.5 - centerX, Double(y) + 0.5 - centerY)
      let sample = min(1, max(0, radius + 0.5 - distance))
      return UInt8((sample * Double(contour.coverage(x: x, y: y)) * 255).rounded())
    }
    return coverage.bounds == nil ? nil : coverage
  }

  private func teethCoverage(seed: SelectionMask, extent: SelectionMask, in image: Surface) throws -> SelectionMask? {
    guard let inner = seed.bounds, inner.width >= 3, inner.height >= 2,
          let box = extent.bounds else { return nil }
    func enamelScore(_ x: Int, _ y: Int) -> Float {
      let p = image.pixel(x: x, y: y)
      let lightness = p.r * 0.2126 + p.g * 0.7152 + p.b * 0.0722
      let chroma = max(p.r, p.g, p.b) - min(p.r, p.g, p.b)
      return min(1, max(0, lightness - 0.68 * chroma))
    }
    var scores = [Float]()
    for y in inner.y..<inner.y + inner.height {
      try Task.checkCancellation()
      for x in inner.x..<inner.x + inner.width where seed.coverage(x: x, y: y) >= 0.5 {
        scores.append(enamelScore(x, y))
      }
    }
    guard scores.count >= 6 else { return nil }
    scores.sort()
    let shadows = scores[scores.count / 5], highlights = scores[4 * scores.count / 5]
    guard highlights >= 0.30 else { return nil }
    let boundary = max(0.23, highlights - 0.32, shadows + 0.35 * (highlights - shadows) - 0.07)
    // The six-point inner contour is a seed. Follow nearby enamel so the mask can reach
    // the sides of an open smile without expanding into isolated highlights on the lips.
    var weights = [UInt8](repeating: 0, count: box.width * box.height)
    var connected = [Bool](repeating: false, count: weights.count)
    var queue = [Int]()
    for y in 0..<box.height {
      try Task.checkCancellation()
      for x in 0..<box.width {
        let px = box.x + x, py = box.y + y, index = y * box.width + x
        let weight = min(1, max(0, (enamelScore(px, py) - (boundary - 0.035)) / 0.07))
        weights[index] = UInt8((weight * extent.coverage(x: px, y: py) * 255).rounded())
        if weights[index] >= 128, seed.coverage(x: px, y: py) >= 0.5 {
          connected[index] = true
          queue.append(index)
        }
      }
    }
    var head = 0
    while head < queue.count {
      if head % 1024 == 0 { try Task.checkCancellation() }
      let index = queue[head], x = index % box.width, y = index / box.width
      head += 1
      func visit(_ candidate: Int) {
        guard weights[candidate] >= 96, !connected[candidate] else { return }
        connected[candidate] = true
        queue.append(candidate)
      }
      if x > 0 { visit(index - 1) }
      if x + 1 < box.width { visit(index + 1) }
      if y > 0 { visit(index - box.width) }
      if y + 1 < box.height { visit(index + box.width) }
    }
    let coverage = try SelectionMask.sampledCoverage(width: image.width, height: image.height, regions: [box]) { x, y in
      guard x >= box.x, x < box.x + box.width, y >= box.y, y < box.y + box.height else { return 0 }
      let index = (y - box.y) * box.width + x - box.x
      return connected[index] ? weights[index] : 0
    }
    return coverage.bounds == nil ? nil : coverage
  }
}
