import Foundation

/// Layer > Video Layers frame & footage operations plus Layer > Rasterize > Video (Step 1029).
public enum VideoLayerOperations {
  public enum Operation: String, Codable, CaseIterable, Sendable {
    case insertBlankFrame
    case duplicateFrame
    case deleteFrame
    case interpretFootage
    case restoreFrame
    case restoreAllFrames
    case reloadFrame
    case rasterize
  }

  /// Inserts a transparent blank frame at the active playhead index on `layerID`.
  public static func prepareInsertBlankFrame(_ document: CraftDocument, layerID: UUID) throws -> Command {
    try document.validate()
    guard var timeline = document.videoTimeline else {
      throw CraftError.invalid("Create a video Timeline first.")
    }
    guard let idx = document.layers.firstIndex(where: { $0.id == layerID }),
      var clip = document.layers[idx].video,
      !document.isLocked(layerID), !document.isImageLocked(layerID)
    else {
      throw CraftError.invalid("Select an unlocked video layer.")
    }
    let currentFrame = clip.sourceIndex(at: timeline.seconds) ?? min(clip.frames.count - 1, max(0, timeline.currentFrame))
    let sample = clip.frames[currentFrame]
    let blank = try Surface(width: sample.width, height: sample.height, depth: sample.depth, colorEncoding: sample.colorEncoding)

    if clip.frames.isSparse {
      let newCount = min(VideoFrames.maximumLogicalFrames, clip.frames.count + 1)
      var rebuilt = try VideoFrames(repeating: blank, count: newCount)
      for i in 0..<clip.frames.count {
        let existing = clip.frames[i]
        if existing != blank {
          let dst = i >= currentFrame ? i + 1 : i
          if dst < newCount { rebuilt[dst] = existing }
        }
      }
      clip.frames = rebuilt
      clip.outFrame = min(newCount, clip.outFrame + 1)
    } else {
      guard clip.frames.count < VideoClip.maximumFrames else {
        throw CraftError.invalid("Video clip reached the maximum frame limit.")
      }
      var list = Array(clip.frames)
      list.insert(blank, at: min(list.count, currentFrame))
      clip.frames = VideoFrames(list)
      clip.movie = nil
      clip.sourceIn = nil
      clip.sourceOut = nil
      clip.outFrame = min(list.count, clip.outFrame + 1)
    }

    var result = document
    result.layers[idx].video = clip
    let clipEnd = Int(ceil((clip.startTime + clip.duration) * timeline.frameRate - 1e-9))
    timeline.durationFrames = max(timeline.durationFrames, clipEnd)
    result.videoTimeline = timeline
    try result.selectVideoFrame(timeline.currentFrame)
    try result.validate()
    return .preparedAction(.init(source: document, result: result, title: "Insert Blank Frame"))
  }

  /// Duplicates the current playhead frame on `layerID`.
  public static func prepareDuplicateFrame(_ document: CraftDocument, layerID: UUID) throws -> Command {
    try document.validate()
    guard var timeline = document.videoTimeline else {
      throw CraftError.invalid("Create a video Timeline first.")
    }
    guard let idx = document.layers.firstIndex(where: { $0.id == layerID }),
      var clip = document.layers[idx].video,
      !document.isLocked(layerID), !document.isImageLocked(layerID)
    else {
      throw CraftError.invalid("Select an unlocked video layer.")
    }
    let currentFrame = clip.sourceIndex(at: timeline.seconds) ?? min(clip.frames.count - 1, max(0, timeline.currentFrame))
    let copied = clip.frames[currentFrame]
    let blank = try Surface(width: copied.width, height: copied.height, depth: copied.depth, colorEncoding: copied.colorEncoding)

    if clip.frames.isSparse {
      let newCount = min(VideoFrames.maximumLogicalFrames, clip.frames.count + 1)
      var rebuilt = try VideoFrames(repeating: blank, count: newCount)
      for i in 0..<clip.frames.count {
        let existing = clip.frames[i]
        if existing != blank {
          let dst = i > currentFrame ? i + 1 : i
          if dst < newCount { rebuilt[dst] = existing }
        }
      }
      if currentFrame + 1 < newCount { rebuilt[currentFrame + 1] = copied }
      clip.frames = rebuilt
      clip.outFrame = min(newCount, clip.outFrame + 1)
    } else {
      guard clip.frames.count < VideoClip.maximumFrames else {
        throw CraftError.invalid("Video clip reached the maximum frame limit.")
      }
      var list = Array(clip.frames)
      list.insert(copied, at: min(list.count, currentFrame + 1))
      clip.frames = VideoFrames(list)
      clip.movie = nil
      clip.sourceIn = nil
      clip.sourceOut = nil
      clip.outFrame = min(list.count, clip.outFrame + 1)
    }

    var result = document
    result.layers[idx].video = clip
    let clipEnd = Int(ceil((clip.startTime + clip.duration) * timeline.frameRate - 1e-9))
    timeline.durationFrames = max(timeline.durationFrames, clipEnd)
    result.videoTimeline = timeline
    try result.selectVideoFrame(timeline.currentFrame)
    try result.validate()
    return .preparedAction(.init(source: document, result: result, title: "Duplicate Frame"))
  }

  /// Deletes the current playhead frame on `layerID`.
  public static func prepareDeleteFrame(_ document: CraftDocument, layerID: UUID) throws -> Command {
    try document.validate()
    guard var timeline = document.videoTimeline else {
      throw CraftError.invalid("Create a video Timeline first.")
    }
    guard let idx = document.layers.firstIndex(where: { $0.id == layerID }),
      var clip = document.layers[idx].video,
      !document.isLocked(layerID), !document.isImageLocked(layerID)
    else {
      throw CraftError.invalid("Select an unlocked video layer.")
    }
    guard clip.frames.count > 1 else {
      throw CraftError.invalid("Cannot delete the only remaining frame in a video layer.")
    }
    let currentFrame = clip.sourceIndex(at: timeline.seconds) ?? min(clip.frames.count - 1, max(0, timeline.currentFrame))
    let sample = clip.frames[0]
    let blank = try Surface(width: sample.width, height: sample.height, depth: sample.depth, colorEncoding: sample.colorEncoding)

    if clip.frames.isSparse {
      let newCount = clip.frames.count - 1
      var rebuilt = try VideoFrames(repeating: blank, count: newCount)
      for i in 0..<clip.frames.count where i != currentFrame {
        let existing = clip.frames[i]
        if existing != blank {
          let dst = i > currentFrame ? i - 1 : i
          rebuilt[dst] = existing
        }
      }
      clip.frames = rebuilt
      clip.outFrame = max(clip.inFrame + 1, min(newCount, clip.outFrame - 1))
    } else {
      var list = Array(clip.frames)
      list.remove(at: min(list.count - 1, currentFrame))
      clip.frames = VideoFrames(list)
      clip.movie = nil
      clip.sourceIn = nil
      clip.sourceOut = nil
      clip.outFrame = max(clip.inFrame + 1, min(list.count, clip.outFrame - 1))
    }

    var result = document
    result.layers[idx].video = clip
    timeline.currentFrame = min(timeline.currentFrame, max(0, timeline.durationFrames - 1))
    result.videoTimeline = timeline
    try result.selectVideoFrame(timeline.currentFrame)
    try result.validate()
    return .preparedAction(.init(source: document, result: result, title: "Delete Frame"))
  }

  /// Replaces footage on an existing video layer with new frames/frameRate.
  public static func prepareReplaceFootage(
    _ document: CraftDocument, layerID: UUID, frames: [Surface], frameRate: Double
  ) throws -> Command {
    try document.validate()
    guard var timeline = document.videoTimeline else {
      throw CraftError.invalid("Create a video Timeline first.")
    }
    guard let idx = document.layers.firstIndex(where: { $0.id == layerID }),
      let oldClip = document.layers[idx].video,
      !document.isLocked(layerID), !document.isImageLocked(layerID)
    else {
      throw CraftError.invalid("Select an unlocked video layer.")
    }
    guard !frames.isEmpty else {
      throw CraftError.invalid("Replacement footage must contain at least one frame.")
    }
    var newClip = VideoClip(frames: frames, frameRate: frameRate)
    newClip.startTime = oldClip.startTime
    try newClip.validate(depth: document.depth)

    var result = document
    result.layers[idx].video = newClip
    let clipEnd = Int(ceil((newClip.startTime + newClip.duration) * timeline.frameRate - 1e-9))
    timeline.durationFrames = max(timeline.durationFrames, max(1, clipEnd))
    result.videoTimeline = timeline
    try result.selectVideoFrame(min(timeline.currentFrame, timeline.durationFrames - 1))
    try result.validate()
    return .preparedAction(.init(source: document, result: result, title: "Replace Footage"))
  }

  /// Reinterprets the video layer's frame rate (1–240 fps).
  public static func prepareInterpretFootage(
    _ document: CraftDocument, layerID: UUID, frameRate: Double
  ) throws -> Command {
    try document.validate()
    guard let idx = document.layers.firstIndex(where: { $0.id == layerID }),
      let clip = document.layers[idx].video,
      !document.isLocked(layerID), !document.isPositionLocked(layerID)
    else {
      throw CraftError.invalid("Select an unlocked video layer.")
    }
    guard frameRate.isFinite, (1...240).contains(frameRate) else {
      throw CraftError.invalid("Frame rate must be between 1 and 240 fps.")
    }
    return .video(.timing(layerID, startTime: clip.startTime, inFrame: clip.inFrame, outFrame: clip.outFrame, frameRate: frameRate))
  }

  /// Restores the current frame (or all frames) to unmodified blank/initial state.
  public static func prepareRestoreFrames(
    _ document: CraftDocument, layerID: UUID, all: Bool
  ) throws -> Command {
    try document.validate()
    guard let timeline = document.videoTimeline else {
      throw CraftError.invalid("Create a video Timeline first.")
    }
    guard let idx = document.layers.firstIndex(where: { $0.id == layerID }),
      var clip = document.layers[idx].video,
      !document.isLocked(layerID), !document.isImageLocked(layerID)
    else {
      throw CraftError.invalid("Select an unlocked video layer.")
    }
    let sample = clip.frames[0]
    let blank = try Surface(width: sample.width, height: sample.height, depth: sample.depth, colorEncoding: sample.colorEncoding)
    if all {
      if clip.frames.isSparse {
        clip.frames = try VideoFrames(repeating: blank, count: clip.frames.count)
      } else {
        for i in 0..<clip.frames.count { clip.frames[i] = blank }
      }
    } else if let frameIndex = clip.sourceIndex(at: timeline.seconds) {
      clip.frames[frameIndex] = blank
    }
    var result = document
    result.layers[idx].video = clip
    try result.selectVideoFrame(timeline.currentFrame)
    try result.validate()
    return .preparedAction(.init(source: document, result: result, title: all ? "Restore All Frames" : "Restore Frame"))
  }

  /// Reloads the active playhead frame directly from its video clip source.
  public static func prepareReloadFrame(_ document: CraftDocument, layerID: UUID) throws -> Command {
    try document.validate()
    guard let timeline = document.videoTimeline else {
      throw CraftError.invalid("Create a video Timeline first.")
    }
    guard let idx = document.layers.firstIndex(where: { $0.id == layerID }),
      let clip = document.layers[idx].video
    else {
      throw CraftError.invalid("Select a video layer.")
    }
    var result = document
    result.layers[idx].content = .raster(try clip.surface(at: timeline.seconds))
    try result.validate()
    return .preparedAction(.init(source: document, result: result, title: "Reload Frame"))
  }

  /// Rasterizes a video layer into a static pixel layer (`Layer > Video Layers > Rasterize` and `Layer > Rasterize > Video`).
  public static func prepareRasterizeVideo(_ document: CraftDocument, layerID: UUID) throws -> Command {
    try document.validate()
    guard let idx = document.layers.firstIndex(where: { $0.id == layerID }),
      let clip = document.layers[idx].video,
      !document.isLocked(layerID), !document.isImageLocked(layerID)
    else {
      throw CraftError.invalid("Select an unlocked video layer.")
    }
    let seconds = document.videoTimeline?.seconds ?? 0
    let baked = try clip.surface(at: seconds)
    var result = document
    result.layers[idx].video = nil
    result.layers[idx].content = .raster(baked)
    try result.validate()
    return .preparedAction(.init(source: document, result: result, title: "Rasterize Video Layer"))
  }
}
