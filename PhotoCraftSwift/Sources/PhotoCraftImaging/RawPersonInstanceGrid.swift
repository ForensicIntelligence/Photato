import Foundation
import PhotoCraftCore

/// Model-local IDs are never persisted. Display order is determined by position in the
/// oriented photo, independently of the model's query order.
package struct RawPersonInstanceGrid: Sendable {
  package struct Person: Sendable {
    package let index: Int
    package let bounds: IntRect
    fileprivate let modelID: UInt8
  }

  private let width: Int
  private let height: Int
  private let values: [UInt8]
  package let people: [Person]

  init(width: Int, height: Int, values: [UInt8]) throws {
    guard (1...640).contains(width), (1...640).contains(height), values.count == width * height else {
      throw CraftError.invalid("The People detector returned an invalid instance grid.")
    }
    self.width = width
    self.height = height
    self.values = values
    var bounds = [UInt8: IntRect]()
    for (offset, value) in values.enumerated() where value != 0 {
      let x = offset % width, y = offset / width
      if let old = bounds[value] {
        let left = min(old.x, x), top = min(old.y, y)
        bounds[value] = IntRect(x: left, y: top,
          width: max(old.x + old.width, x + 1) - left, height: max(old.y + old.height, y + 1) - top)
      } else {
        bounds[value] = IntRect(x: x, y: y, width: 1, height: 1)
      }
    }
    // Use the top portion for ordering so spread arms and legs do not move the thumbnail.
    var headX = [UInt8: (sum: Int, count: Int)]()
    for (offset, value) in values.enumerated() {
      guard let box = bounds[value], offset / width < box.y + max(1, box.height / 5) else { continue }
      headX[value, default: (0, 0)].sum += offset % width
      headX[value, default: (0, 0)].count += 1
    }
    let sorted = bounds.keys.sorted {
      let lhs = headX[$0]!, rhs = headX[$1]!
      let comparison = lhs.sum * rhs.count - rhs.sum * lhs.count
      return comparison == 0 ? $0 < $1 : comparison < 0
    }
    people = sorted.enumerated().map { index, modelID in
      Person(index: index + 1, bounds: bounds[modelID]!, modelID: modelID)
    }
  }

  func normalizedBounds(of person: Person) -> CGRect {
    let box = person.bounds
    return CGRect(x: Double(box.x) / Double(width), y: Double(box.y) / Double(height),
      width: Double(box.width) / Double(width), height: Double(box.height) / Double(height))
  }

  /// Associates facial landmarks with the dominant instance inside the face. The central
  /// portion avoids adjacent hair and clothing when people overlap in the frame.
  package func person(containingFace rect: CGRect) -> Person? {
    guard [rect.minX, rect.minY, rect.width, rect.height].allSatisfy(\.isFinite),
          rect.width > 0, rect.height > 0 else { return nil }
    let region = rect.insetBy(dx: rect.width * 0.2, dy: rect.height * 0.2)
      .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    guard !region.isNull, !region.isEmpty else { return nil }
    let left = Int((region.minX * Double(width)).rounded(.down))
    let top = Int((region.minY * Double(height)).rounded(.down))
    let right = min(width, Int((region.maxX * Double(width)).rounded(.up)))
    let bottom = min(height, Int((region.maxY * Double(height)).rounded(.up)))
    var votes = [UInt8: Int]()
    for y in top..<bottom {
      for x in left..<right {
        let id = values[y * width + x]
        if id != 0 { votes[id, default: 0] += 1 }
      }
    }
    guard let winner = people.max(by: { votes[$0.modelID, default: 0] < votes[$1.modelID, default: 0] }),
          votes[winner.modelID, default: 0] * 2 > (right - left) * (bottom - top) else { return nil }
    return winner
  }

  package func preview(indices: Set<Int>) throws -> SelectionMask {
    let selected = try modelIDs(for: indices)
    return try SelectionMask(width: width, height: height,
      bytes: values.map { selected.contains($0) ? 255 : 0 })
  }

  package func coverage(indices: Set<Int>, in image: Surface) throws -> SelectionMask {
    let selected = try modelIDs(for: indices)
    let side = max(2, width, height)
    let samples: [Float] = (0..<side * side).map { index in
      let x = min(width - 1, (2 * (index % side) + 1) * width / (2 * side))
      let y = min(height - 1, (2 * (index / side) + 1) * height / (2 * side))
      return selected.contains(values[y * width + x]) ? 1 : 0
    }
    guard let mask = try SkySelection.refineModelMask(image, side: side, probabilities: samples) else {
      throw CraftError.invalid("No matching person was found in the photo.")
    }
    return mask
  }

  private func modelIDs(for indices: Set<Int>) throws -> Set<UInt8> {
    guard !indices.isEmpty, indices.allSatisfy({ $0 > 0 && $0 <= people.count }) else {
      throw CraftError.invalid("Choose one or more people found in this photo.")
    }
    return Set(indices.map { people[$0 - 1].modelID })
  }
}
