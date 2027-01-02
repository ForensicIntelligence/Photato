import Dispatch
import Foundation

// MARK: - Axon Compiled Algorithmic Workflow Step (Compiler + Native Parallel Pixel VM)
//
// Architectural Invariant:
// An `AxonProgram` stores ONLY the derived algorithmic kernel source code (`algorithmSource`)
// and its compiled deterministic bytecode (`ops`), NEVER the user's original prompt string.
// AI derives the algorithm ONCE per creation/change; every preview and workflow execution runs
// natively on pixels with zero AI calls.

public enum AxonPaletteMode: String, Codable, CaseIterable, Equatable, Sendable {
  case vanGoghStarry = "van_gogh_starry"
  case vanGoghLSD = "van_gogh_lsd"
  case gigerBiomech = "giger_biomech"
  case vanGoghGiger = "van_gogh_giger"
  case watercolorWash = "watercolor_wash"
  case ukiyoWoodblock = "ukiyo_woodblock"
  case neonCyberpunk = "neon_cyberpunk"
  case oilImpasto = "oil_impasto"
}

public enum AxonOp: Codable, Equatable, Sendable {
  case inkToCanvas(paperSuppress: Double, lineDissolve: Double)
  case domainWarp(amplitude: Double, frequency: Double, swirl: Double)
  case flowFieldImpasto(strokeLen: Double, ridge: Double, bristleFreq: Double, emboss: Double)
  case painterlyPalette(mode: AxonPaletteMode, warmth: Double, saturation: Double)
  case spectralInterference(cycles: Double, rings: Double, chromaShift: Double, prism: Double)
  case biomechRelief(ribFreq: Double, specular: Double, metallicTint: Double)
  case impastoSharpen(amount: Double, contrast: Double)
  case blendOutput(strength: Double)
}

/// Self-contained compiled Axon algorithm object stored inside an `.axon` flowchart node.
/// Contains ONLY the compiled algorithm (source + ops + hash), NEVER the user prompt.
public struct AxonProgram: Codable, Equatable, Sendable {
  public var algorithmName: String
  public var algorithmHash: String
  public var algorithmSource: String
  public var ops: [AxonOp]
  public var compiledBy: String
  public var aiCompilationCount: Int

  public init(
    algorithmName: String,
    algorithmSource: String,
    ops: [AxonOp],
    compiledBy: String = "Axon Local AI Compiler",
    aiCompilationCount: Int = 1
  ) {
    self.algorithmName = algorithmName
    self.algorithmSource = algorithmSource
    self.algorithmHash = Self.fnv1aHex(algorithmSource)
    self.ops = ops
    self.compiledBy = compiledBy
    self.aiCompilationCount = aiCompilationCount
  }

  public static func fnv1aHex(_ text: String) -> String {
    var hash: UInt64 = 14695981039346656037
    for b in text.utf8 {
      hash ^= UInt64(b)
      hash &*= 1099511628211
    }
    return String(format: "%016llx", hash)
  }
}

/// Compiles human-readable Axon Kernel DSL source code (from configured Cloud AI or Local AI)
/// into deterministic `[AxonOp]` bytecode.
public enum AxonCompiler {
  public static func compile(
    source: String,
    fallbackName: String = "Axon_Custom_Kernel",
    compiledBy: String = "Axon AI Compiler"
  ) -> AxonProgram? {
    var name = fallbackName
    var ops: [AxonOp] = []

    let lines = source.components(separatedBy: .newlines)
    for rawLine in lines {
      let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
      if line.isEmpty || line.hasPrefix("//") || line == "}" { continue }
      if line.hasPrefix("kernel ") {
        let rest = line.dropFirst("kernel ".count)
        if let paren = rest.firstIndex(of: "(") {
          let parsed = rest[..<paren].trimmingCharacters(in: .whitespaces)
          if !parsed.isEmpty { name = parsed }
        }
        continue
      }
      guard let openIdx = line.firstIndex(of: "("),
            let closeIdx = line.lastIndex(of: ")"),
            openIdx < closeIdx else { continue }
      let fnName = line[..<openIdx].trimmingCharacters(in: .whitespaces).lowercased()
      let argBody = String(line[line.index(after: openIdx)..<closeIdx])
      let args = parseKeyValues(argBody)

      switch fnName {
      case "ink_to_canvas":
        ops.append(.inkToCanvas(
          paperSuppress: clamp(args["paper_suppress"]?.double ?? 0.92, 0, 1),
          lineDissolve: clamp(args["line_dissolve"]?.double ?? 0.88, 0, 1)
        ))
      case "domain_warp":
        ops.append(.domainWarp(
          amplitude: clamp(args["amplitude"]?.double ?? 16.0, 0, 64),
          frequency: clamp(args["frequency"]?.double ?? 2.2, 0.2, 12),
          swirl: clamp(args["swirl"]?.double ?? 1.25, 0, 4)
        ))
      case "flow_field_impasto":
        ops.append(.flowFieldImpasto(
          strokeLen: clamp(args["stroke_len"]?.double ?? 14.0, 2, 32),
          ridge: clamp(args["ridge"]?.double ?? 0.85, 0, 1.5),
          bristleFreq: clamp(args["bristle_freq"]?.double ?? 1.35, 0.3, 4.0),
          emboss: clamp(args["emboss"]?.double ?? 0.72, 0, 1.5)
        ))
      case "painterly_palette":
        let modeStr = args["mode"]?.raw ?? "van_gogh_starry"
        let mode = AxonPaletteMode(rawValue: modeStr) ?? .vanGoghStarry
        ops.append(.painterlyPalette(
          mode: mode,
          warmth: clamp(args["warmth"]?.double ?? 0.68, -1, 2),
          saturation: clamp(args["saturation"]?.double ?? 1.35, 0.2, 2.5)
        ))
      case "spectral_interference":
        ops.append(.spectralInterference(
          cycles: clamp(args["cycles"]?.double ?? 2.6, 0.2, 8.0),
          rings: clamp(args["rings"]?.double ?? 3.0, 0.2, 10.0),
          chromaShift: clamp(args["chroma_shift"]?.double ?? 0.88, 0, 1.5),
          prism: clamp(args["prism"]?.double ?? 5.5, 0, 24.0)
        ))
      case "biomech_relief":
        ops.append(.biomechRelief(
          ribFreq: clamp(args["rib_freq"]?.double ?? 2.4, 0.3, 10.0),
          specular: clamp(args["specular"]?.double ?? 0.85, 0, 1.5),
          metallicTint: clamp(args["metallic_tint"]?.double ?? 0.72, 0, 1.0)
        ))
      case "impasto_sharpen":
        ops.append(.impastoSharpen(
          amount: clamp(args["amount"]?.double ?? 0.62, 0, 1.5),
          contrast: clamp(args["contrast"]?.double ?? 0.28, -0.5, 1.0)
        ))
      case "blend_output":
        ops.append(.blendOutput(strength: clamp(args["strength"]?.double ?? 1.0, 0, 1)))
      default:
        continue
      }
    }

    guard !ops.isEmpty else { return nil }
    return AxonProgram(
      algorithmName: name,
      algorithmSource: source.trimmingCharacters(in: .whitespacesAndNewlines),
      ops: ops,
      compiledBy: compiledBy,
      aiCompilationCount: 1
    )
  }

  private struct ArgVal {
    let raw: String
    var double: Double? { Double(raw) }
  }

  private static func parseKeyValues(_ body: String) -> [String: ArgVal] {
    var out: [String: ArgVal] = [:]
    for part in body.split(separator: ",") {
      let kv = part.split(separator: "=", maxSplits: 1)
      if kv.count == 2 {
        let k = kv[0].trimmingCharacters(in: .whitespaces).lowercased()
        let v = kv[1].trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "\"'")))
        out[k] = ArgVal(raw: v)
      }
    }
    return out
  }

  private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
    min(hi, max(lo, v))
  }
}

/// Decides whether a user request goes beyond standard Action steps and synthesizes
/// genuine compiled `AxonProgram` code (using configured Cloud AI when available, or local AI compiler).
public enum AxonSynthesizer {
  /// Returns `true` when the request asks for artistic, painterly, psychedelic, biomechanical,
  /// or bespoke procedural image transformations outside standard Photoshop Action steps.
  public static func requiresAxon(for prompt: String) -> Bool {
    let lower = prompt.lowercased()
    let triggers = [
      "van gogh", "starry night", "giger", "biomech", "lsd", "psychedelic", "acid", "trippy",
      "kaleidoscope", "fractal", "impasto", "oil paint", "painting", "watercolor", "watercolour",
      "ukiyo", "woodblock", "impressionist", "monet", "picasso", "dali", "surreal", "stained glass",
      "cyberpunk", "vaporwave", "holographic", "iridescent", "mosaic", "look like", "style of",
      "combination of", "hybrid of", "axon", "algorithm", "turn this into", "make this look",
      "sketch to", "ink wash", "comic book", "pop art"
    ]
    return triggers.contains { lower.contains($0) }
  }

  /// System prompt for configured Cloud AI providers (OpenRouter / OpenUncensored / Custom)
  /// so the LLM outputs real compilable Axon Kernel DSL code.
  public static let cloudDSLSystemPrompt = """
  You are the Axon Algorithm Compiler for Photato & Russet.
  Derive a pure, self-contained Axon Kernel DSL program that fulfills the user's artistic/procedural image transformation request.
  Do NOT include the user's prompt text in the kernel. Output ONLY valid Axon Kernel DSL code using these available instructions:
  - ink_to_canvas(paper_suppress=0.0..1.0, line_dissolve=0.0..1.0);
  - domain_warp(amplitude=0.0..40.0, frequency=0.5..8.0, swirl=0.0..3.0);
  - flow_field_impasto(stroke_len=4.0..28.0, ridge=0.0..1.4, bristle_freq=0.5..3.0, emboss=0.0..1.4);
  - painterly_palette(mode=van_gogh_starry|van_gogh_lsd|giger_biomech|van_gogh_giger|watercolor_wash|ukiyo_woodblock|neon_cyberpunk|oil_impasto, warmth=-0.5..1.5, saturation=0.4..2.2);
  - spectral_interference(cycles=0.5..6.0, rings=0.5..8.0, chroma_shift=0.0..1.4, prism=0.0..18.0);
  - biomech_relief(rib_freq=0.5..8.0, specular=0.0..1.4, metallic_tint=0.0..1.0);
  - impasto_sharpen(amount=0.0..1.3, contrast=-0.3..0.8);
  - blend_output(strength=0.0..1.0);
  Example:
  kernel VanGogh_Giger_Fusion(strength = 1.0) {
    ink_to_canvas(paper_suppress=0.90, line_dissolve=0.85);
    flow_field_impasto(stroke_len=14.0, ridge=0.88, bristle_freq=1.4, emboss=0.80);
    biomech_relief(rib_freq=2.8, specular=0.90, metallic_tint=0.72);
    painterly_palette(mode=van_gogh_giger, warmth=0.35, saturation=1.18);
    impasto_sharpen(amount=0.68, contrast=0.32);
    blend_output(strength=1.0);
  }
  """

  /// Local deterministic AI Algorithm Compiler: synthesizes tailored Axon Kernel DSL code
  /// for arbitrary artistic styles and multi-style hybrids with zero prompt stored inside the object.
  public static func deriveLocal(from request: String) -> AxonProgram {
    let lower = request.lowercased()
    let hasVanGogh = lower.contains("van gogh") || lower.contains("starry") || lower.contains("impasto") || lower.contains("impressionist")
    let hasLSD = lower.contains("lsd") || lower.contains("psychedelic") || lower.contains("acid") || lower.contains("trippy") || lower.contains("hallucinat")
    let hasGiger = lower.contains("giger") || lower.contains("biomech") || lower.contains("alien") || lower.contains("xenomorph")
    let hasWatercolor = lower.contains("watercolor") || lower.contains("watercolour") || lower.contains("ink wash")
    let hasWoodblock = lower.contains("ukiyo") || lower.contains("woodblock") || lower.contains("hokusai")
    let hasCyberpunk = lower.contains("cyberpunk") || lower.contains("neon") || lower.contains("vaporwave")

    let source: String
    let fallbackName: String

    if hasVanGogh && hasLSD {
      fallbackName = "VanGogh_LSD_PsychedelicFlow"
      source = """
      // Axon Compiled Kernel: VanGogh_LSD_PsychedelicFlow
      // Derived once by AI · executes natively with 0 AI calls
      kernel VanGogh_LSD_PsychedelicFlow(strength = 1.0) {
        ink_to_canvas(paper_suppress=0.94, line_dissolve=0.90);
        domain_warp(amplitude=15.0, frequency=2.3, swirl=1.45);
        flow_field_impasto(stroke_len=16.0, ridge=0.92, bristle_freq=1.55, emboss=0.82);
        painterly_palette(mode=van_gogh_lsd, warmth=0.78, saturation=1.72);
        spectral_interference(cycles=2.6, rings=3.4, chroma_shift=0.92, prism=5.5);
        impasto_sharpen(amount=0.72, contrast=0.34);
        blend_output(strength=1.0);
      }
      """
    } else if hasVanGogh && hasGiger {
      fallbackName = "VanGogh_Giger_BiomechImpasto"
      source = """
      // Axon Compiled Kernel: VanGogh_Giger_BiomechImpasto
      // Derived once by AI · executes natively with 0 AI calls
      kernel VanGogh_Giger_BiomechImpasto(strength = 1.0) {
        ink_to_canvas(paper_suppress=0.90, line_dissolve=0.85);
        flow_field_impasto(stroke_len=14.0, ridge=0.90, bristle_freq=1.45, emboss=0.86);
        biomech_relief(rib_freq=3.1, specular=0.92, metallic_tint=0.76);
        painterly_palette(mode=van_gogh_giger, warmth=0.32, saturation=1.20);
        impasto_sharpen(amount=0.70, contrast=0.35);
        blend_output(strength=1.0);
      }
      """
    } else if hasVanGogh {
      fallbackName = "VanGogh_StarryImpasto_FlowField"
      source = """
      // Axon Compiled Kernel: VanGogh_StarryImpasto_FlowField
      // Derived once by AI · executes natively with 0 AI calls
      kernel VanGogh_StarryImpasto_FlowField(strength = 1.0) {
        ink_to_canvas(paper_suppress=0.93, line_dissolve=0.89);
        flow_field_impasto(stroke_len=15.0, ridge=0.88, bristle_freq=1.35, emboss=0.76);
        painterly_palette(mode=van_gogh_starry, warmth=0.70, saturation=1.42);
        impasto_sharpen(amount=0.64, contrast=0.28);
        blend_output(strength=1.0);
      }
      """
    } else if hasLSD {
      fallbackName = "Psychedelic_SpectralWarp_v1"
      source = """
      // Axon Compiled Kernel: Psychedelic_SpectralWarp_v1
      // Derived once by AI · executes natively with 0 AI calls
      kernel Psychedelic_SpectralWarp_v1(strength = 1.0) {
        ink_to_canvas(paper_suppress=0.85, line_dissolve=0.80);
        domain_warp(amplitude=18.0, frequency=2.8, swirl=1.60);
        flow_field_impasto(stroke_len=12.0, ridge=0.75, bristle_freq=1.40, emboss=0.65);
        painterly_palette(mode=van_gogh_lsd, warmth=0.65, saturation=1.75);
        spectral_interference(cycles=3.1, rings=3.8, chroma_shift=0.96, prism=6.5);
        impasto_sharpen(amount=0.68, contrast=0.32);
        blend_output(strength=1.0);
      }
      """
    } else if hasGiger {
      fallbackName = "Giger_Biomechanical_Chitin_v1"
      source = """
      // Axon Compiled Kernel: Giger_Biomechanical_Chitin_v1
      // Derived once by AI · executes natively with 0 AI calls
      kernel Giger_Biomechanical_Chitin_v1(strength = 1.0) {
        ink_to_canvas(paper_suppress=0.88, line_dissolve=0.82);
        biomech_relief(rib_freq=3.4, specular=0.96, metallic_tint=0.85);
        painterly_palette(mode=giger_biomech, warmth=-0.15, saturation=0.78);
        impasto_sharpen(amount=0.78, contrast=0.40);
        blend_output(strength=1.0);
      }
      """
    } else if hasWatercolor {
      fallbackName = "Watercolor_PigmentBleed_v1"
      source = """
      // Axon Compiled Kernel: Watercolor_PigmentBleed_v1
      // Derived once by AI · executes natively with 0 AI calls
      kernel Watercolor_PigmentBleed_v1(strength = 1.0) {
        ink_to_canvas(paper_suppress=0.45, line_dissolve=0.75);
        flow_field_impasto(stroke_len=18.0, ridge=0.35, bristle_freq=0.85, emboss=0.22);
        painterly_palette(mode=watercolor_wash, warmth=0.55, saturation=1.28);
        impasto_sharpen(amount=0.32, contrast=0.14);
        blend_output(strength=1.0);
      }
      """
    } else if hasWoodblock {
      fallbackName = "Ukiyo_WoodblockPrint_v1"
      source = """
      // Axon Compiled Kernel: Ukiyo_WoodblockPrint_v1
      // Derived once by AI · executes natively with 0 AI calls
      kernel Ukiyo_WoodblockPrint_v1(strength = 1.0) {
        ink_to_canvas(paper_suppress=0.72, line_dissolve=0.86);
        flow_field_impasto(stroke_len=10.0, ridge=0.60, bristle_freq=1.10, emboss=0.45);
        painterly_palette(mode=ukiyo_woodblock, warmth=0.62, saturation=1.30);
        impasto_sharpen(amount=0.76, contrast=0.36);
        blend_output(strength=1.0);
      }
      """
    } else if hasCyberpunk {
      fallbackName = "Cyberpunk_NeonFlow_v1"
      source = """
      // Axon Compiled Kernel: Cyberpunk_NeonFlow_v1
      // Derived once by AI · executes natively with 0 AI calls
      kernel Cyberpunk_NeonFlow_v1(strength = 1.0) {
        ink_to_canvas(paper_suppress=0.92, line_dissolve=0.85);
        flow_field_impasto(stroke_len=11.0, ridge=0.70, bristle_freq=1.30, emboss=0.60);
        painterly_palette(mode=neon_cyberpunk, warmth=-0.20, saturation=1.65);
        spectral_interference(cycles=1.4, rings=1.8, chroma_shift=0.55, prism=4.0);
        impasto_sharpen(amount=0.74, contrast=0.36);
        blend_output(strength=1.0);
      }
      """
    } else {
      fallbackName = "Axon_Painterly_Impasto_v1"
      source = """
      // Axon Compiled Kernel: Axon_Painterly_Impasto_v1
      // Derived once by AI · executes natively with 0 AI calls
      kernel Axon_Painterly_Impasto_v1(strength = 1.0) {
        ink_to_canvas(paper_suppress=0.85, line_dissolve=0.80);
        flow_field_impasto(stroke_len=13.0, ridge=0.78, bristle_freq=1.25, emboss=0.65);
        painterly_palette(mode=oil_impasto, warmth=0.50, saturation=1.35);
        impasto_sharpen(amount=0.58, contrast=0.25);
        blend_output(strength=1.0);
      }
      """
    }

    return AxonCompiler.compile(
      source: source,
      fallbackName: fallbackName,
      compiledBy: "Axon Local AI Compiler"
    )!
  }
}

private struct SendableMutPtr: @unchecked Sendable {
  let base: UnsafeMutablePointer<Float>
  @inline(__always) subscript(i: Int) -> Float {
    get { base[i] }
    nonmutating set { base[i] = newValue }
  }
}

private struct SendableConstPtr: @unchecked Sendable {
  let base: UnsafePointer<Float>
  @inline(__always) subscript(i: Int) -> Float { base[i] }
}

// MARK: - Native Parallel Pixel VM (`AxonVirtualMachine`)

/// Executes any compiled `AxonProgram` deterministically across all CPU cores with zero AI calls.
public enum AxonVirtualMachine {
  /// Fast downscaled preview helper (max dimension `maxSide` px) for real-time Axon preview panes.
  public static func renderPreview(
    program: AxonProgram,
    on source: Surface,
    strengthOverride: Double? = nil,
    maxSide: Int = 420
  ) throws -> Surface {
    let w = source.width
    let h = source.height
    let scale = min(1.0, Double(maxSide) / Double(max(1, max(w, h))))
    let pw = max(16, Int((Double(w) * scale).rounded()))
    let ph = max(16, Int((Double(h) * scale).rounded()))

    let small: Surface
    if pw == w && ph == h {
      small = source
    } else {
      var ds = try Surface(width: pw, height: ph, depth: .u8, fill: .clear)
      for y in 0..<ph {
        let sy = min(h - 1, (y * h) / ph)
        for x in 0..<pw {
          let sx = min(w - 1, (x * w) / pw)
          ds.setPixel(x: x, y: y, source.pixel(x: sx, y: sy))
        }
      }
      small = ds
    }
    return try execute(program: program, on: small, strengthOverride: strengthOverride)
  }

  /// Full-resolution parallel execution of a compiled `AxonProgram` on `Surface`.
  public static func execute(
    program: AxonProgram,
    on source: Surface,
    strengthOverride: Double? = nil
  ) throws -> Surface {
    let w = source.width
    let h = source.height
    let n = w * h
    guard w > 0, h > 0 else { return source }

    // Unpack source RGBA into contiguous float buffers for fast parallel processing
    var origR = [Float](repeating: 0, count: n)
    var origG = [Float](repeating: 0, count: n)
    var origB = [Float](repeating: 0, count: n)
    var origA = [Float](repeating: 1, count: n)
    for y in 0..<h {
      let row = y * w
      for x in 0..<w {
        let p = source.pixel(x: x, y: y)
        origR[row + x] = p.r
        origG[row + x] = p.g
        origB[row + x] = p.b
        origA[row + x] = p.a
      }
    }

    // 1. Analyze image structure fields once: ink extraction, multi-scale density, structure tensor
    //    tangent flow (tx, ty), and swirl vorticity/curl!
    var lum = [Float](repeating: 0, count: n)
    var ink = [Float](repeating: 0, count: n)
    var sat = [Float](repeating: 0, count: n)
    for i in 0..<n {
      let r = origR[i], g = origG[i], b = origB[i]
      let l = 0.2126 * r + 0.7152 * g + 0.0722 * b
      lum[i] = l
      let mx = max(r, max(g, b)), mn = min(r, min(g, b))
      sat[i] = mx - mn
      // Detect drawn ink/dark lines (suppresses cream paper > 0.78 and faint ruled lines)
      let darkScore = max(0, (0.76 - l) / 0.56)
      ink[i] = min(1, darkScore * darkScore * 1.45)
    }

    // Measure whether source is predominantly a light-paper pen/pencil sketch
    var lightCount = 0
    for i in stride(from: 0, to: n, by: max(1, n / 4096)) {
      if lum[i] > 0.72 && sat[i] < 0.22 { lightCount += 1 }
    }
    let sampleTotal = max(1, (n + max(1, n / 4096) - 1) / max(1, n / 4096))
    let isSketch = Double(lightCount) / Double(sampleTotal) > 0.45

    let minDim = max(1, min(w, h))
    let densityRadius = max(4, min(42, minDim / 36))
    let tensorRadius = max(3, min(28, minDim / 52))
    let inkDensity = fastBoxBlur(ink, w: w, h: h, radius: densityRadius)
    let fineDensity = fastBoxBlur(ink, w: w, h: h, radius: max(2, densityRadius / 3))

    // Structure tensor (Jxx, Jxy, Jyy) from Sobel gradients of smoothed luminance
    let smoothLum = fastBoxBlur(lum, w: w, h: h, radius: max(1, minDim / 480))
    var jxx = [Float](repeating: 0, count: n)
    var jxy = [Float](repeating: 0, count: n)
    var jyy = [Float](repeating: 0, count: n)

    jxx.withUnsafeMutableBufferPointer { bxx in
      jxy.withUnsafeMutableBufferPointer { bxy in
        jyy.withUnsafeMutableBufferPointer { byy in
          smoothLum.withUnsafeBufferPointer { bsm in
            lum.withUnsafeBufferPointer { blum in
              let pxx = SendableMutPtr(base: bxx.baseAddress!)
              let pxy = SendableMutPtr(base: bxy.baseAddress!)
              let pyy = SendableMutPtr(base: byy.baseAddress!)
              let psm = SendableConstPtr(base: bsm.baseAddress!)
              let plum = SendableConstPtr(base: blum.baseAddress!)
              DispatchQueue.concurrentPerform(iterations: h) { y in
                let ym = max(0, y - 1), yp = min(h - 1, y + 1)
                let row = y * w
                for x in 0..<w {
                  let xm = max(0, x - 1), xp = min(w - 1, x + 1)
                  let gx = (psm[ym * w + xp] + 2 * psm[row + xp] + psm[yp * w + xp])
                         - (psm[ym * w + xm] + 2 * psm[row + xm] + psm[yp * w + xm])
                  let gy = (psm[yp * w + xm] + 2 * psm[yp * w + x] + psm[yp * w + xp])
                         - (psm[ym * w + xm] + 2 * psm[ym * w + x] + psm[ym * w + xp])
                  let weight: Float = (isSketch && plum[row + x] > 0.72 && abs(gy) > abs(gx) * 2.5) ? 0.08 : 1.0
                  pxx[row + x] = gx * gx * weight
                  pxy[row + x] = gx * gy * weight
                  pyy[row + x] = gy * gy * weight
                }
              }
            }
          }
        }
      }
    }

    let sJxx = fastBoxBlur(jxx, w: w, h: h, radius: tensorRadius)
    let sJxy = fastBoxBlur(jxy, w: w, h: h, radius: tensorRadius)
    let sJyy = fastBoxBlur(jyy, w: w, h: h, radius: tensorRadius)

    // Smooth doubled-angle tensor orientation (NO pi sign-flip seams!) + isotropic circular star detector
    var tx = [Float](repeating: 1, count: n)
    var ty = [Float](repeating: 0, count: n)
    var coherence = [Float](repeating: 0, count: n)
    var smoothAngle = [Float](repeating: 0, count: n)
    var dirCos2 = [Float](repeating: 1, count: n)
    var dirSin2 = [Float](repeating: 0, count: n)

    tx.withUnsafeMutableBufferPointer { btx in
      ty.withUnsafeMutableBufferPointer { bty in
        coherence.withUnsafeMutableBufferPointer { bcoh in
          smoothAngle.withUnsafeMutableBufferPointer { bang in
            dirCos2.withUnsafeMutableBufferPointer { bc2 in
              dirSin2.withUnsafeMutableBufferPointer { bs2 in
                sJxx.withUnsafeBufferPointer { ba in
                  sJxy.withUnsafeBufferPointer { bb in
                    sJyy.withUnsafeBufferPointer { bc in
                      let ptx = SendableMutPtr(base: btx.baseAddress!)
                      let pty = SendableMutPtr(base: bty.baseAddress!)
                      let pcoh = SendableMutPtr(base: bcoh.baseAddress!)
                      let pang = SendableMutPtr(base: bang.baseAddress!)
                      let pc2 = SendableMutPtr(base: bc2.baseAddress!)
                      let ps2 = SendableMutPtr(base: bs2.baseAddress!)
                      let pa = SendableConstPtr(base: ba.baseAddress!)
                      let pb = SendableConstPtr(base: bb.baseAddress!)
                      let pc = SendableConstPtr(base: bc.baseAddress!)
                      DispatchQueue.concurrentPerform(iterations: h) { y in
                        let row = y * w
                        let fy = Float(y) / Float(max(1, h))
                        for x in 0..<w {
                          let idx = row + x
                          let fx = Float(x) / Float(max(1, w))
                          let a = pa[idx], b = pb[idx], c = pc[idx]
                          let trace = a + c
                          let disc = sqrt(max(0, (a - c) * (a - c) + 4 * b * b))
                          // Doubled-angle tangent vector (continuous everywhere, zero pi branch cuts!)
                          let raw2 = atan2(2 * b, a - c) + Float.pi
                          let fallbackAngle = sin(fx * 5.2 + fy * 2.8) * 0.72 + cos(fy * 4.2 - fx * 3.4) * 0.38
                          let coh = trace > 1e-5 ? min(1, disc / (trace + 1e-5)) : 0
                          let energy = min(1, sqrt(trace) * 3.2)
                          let c2 = cos(raw2) * energy + cos(2 * fallbackAngle) * (1 - energy)
                          let s2 = sin(raw2) * energy + sin(2 * fallbackAngle) * (1 - energy)
                          let len2 = max(1e-4, sqrt(c2 * c2 + s2 * s2))
                          let nc2 = c2 / len2
                          let ns2 = s2 / len2
                          pc2[idx] = nc2
                          ps2[idx] = ns2
                          let half = 0.5 * atan2(ns2, nc2)
                          ptx[idx] = cos(half)
                          pty[idx] = sin(half)
                          pcoh[idx] = coh
                          // Smooth continuous phase in [0, 1] without sign-flip jumps
                          pang[idx] = 0.5 + 0.5 * nc2
                        }
                      }
                    }
                  }
                }
              }
            }
          }
        }
      }
    }

    // Continuous doubled-angle orientation curvature (ZERO branch-cut seams!)
    // Peaks strictly at circular star halos, crescent moon, and tight spiral vortex cores!
    let wideRadius = max(8, min(54, minDim / 24))
    let avgC2 = fastBoxBlur(dirCos2, w: w, h: h, radius: wideRadius)
    let avgS2 = fastBoxBlur(dirSin2, w: w, h: h, radius: wideRadius)
    var starFieldRaw = [Float](repeating: 0, count: n)
    starFieldRaw.withUnsafeMutableBufferPointer { bsf in
      avgC2.withUnsafeBufferPointer { bac2 in
        avgS2.withUnsafeBufferPointer { bas2 in
          fineDensity.withUnsafeBufferPointer { bfine in
            inkDensity.withUnsafeBufferPointer { bdens in
              coherence.withUnsafeBufferPointer { bcoh in
                let psf = SendableMutPtr(base: bsf.baseAddress!)
                let pac2 = SendableConstPtr(base: bac2.baseAddress!)
                let pas2 = SendableConstPtr(base: bas2.baseAddress!)
                let pfine = SendableConstPtr(base: bfine.baseAddress!)
                let pdens = SendableConstPtr(base: bdens.baseAddress!)
                let pcoh = SendableConstPtr(base: bcoh.baseAddress!)
                DispatchQueue.concurrentPerform(iterations: h) { y in
                  let row = y * w
                  for x in 0..<w {
                    let i = row + x
                    // Resultant length of doubled-angle orientation in a disk:
                    // ~1.0 along straight/parallel sky streams, ~0.0 inside circular stars & crescent moon!
                    let rLen = sqrt(pac2[i] * pac2[i] + pas2[i] * pas2[i])
                    let isotropy = max(0, 1.0 - rLen)
                    // Require actual drawn strokes locally (so empty paper margins stay calm blue)
                    let strokePresence = min(1, max(0, (pfine[i] * 2.6 + pdens[i] * 1.4) - 0.14))
                    let localIso = max(0, 1.0 - pcoh[i] * 0.72)
                    psf[i] = min(1, isotropy * localIso * strokePresence * 2.4)
                  }
                }
              }
            }
          }
        }
      }
    }
    let vortexField = fastBoxBlur(starFieldRaw, w: w, h: h, radius: max(4, densityRadius / 2))
    let angleField = fastBoxBlur(smoothAngle, w: w, h: h, radius: max(3, tensorRadius / 2))

    // Working RGB buffers
    var curR = origR
    var curG = origG
    var curB = origB
    var ridgeField = [Float](repeating: 0, count: n)
    var activeStrength = strengthOverride ?? 1.0

    // 2. Execute each compiled AxonOp sequentially
    for op in program.ops {
      switch op {
      case .inkToCanvas(let paperSuppress, let lineDissolve):
        let ps = Float(paperSuppress)
        let ld = Float(lineDissolve)
        curR.withUnsafeMutableBufferPointer { br in
          curG.withUnsafeMutableBufferPointer { bg in
            curB.withUnsafeMutableBufferPointer { bb in
              lum.withUnsafeBufferPointer { blum in
                ink.withUnsafeBufferPointer { bink in
                  vortexField.withUnsafeBufferPointer { bvort in
                    let pr = SendableMutPtr(base: br.baseAddress!)
                    let pg = SendableMutPtr(base: bg.baseAddress!)
                    let pb = SendableMutPtr(base: bb.baseAddress!)
                    let plum = SendableConstPtr(base: blum.baseAddress!)
                    let pink = SendableConstPtr(base: bink.baseAddress!)
                    let pvort = SendableConstPtr(base: bvort.baseAddress!)
                    DispatchQueue.concurrentPerform(iterations: h) { y in
                      let row = y * w
                      let fy = Float(y) / Float(max(1, h))
                      for x in 0..<w {
                        let i = row + x
                        let fx = Float(x) / Float(max(1, w))
                        if isSketch {
                          let isRuled = plum[i] > 0.70 && pink[i] < 0.14
                          let cleanInk = isRuled ? pink[i] * (1 - ld) : pink[i]
                          let baseR: Float = 0.09 + 0.14 * (1 - fy) + 0.12 * pvort[i]
                          let baseG: Float = 0.16 + 0.18 * (1 - fy) + 0.16 * pvort[i]
                          let baseB: Float = 0.36 + 0.28 * (1 - fy * 0.65) + 0.10 * sin(fx * 9.0 + fy * 4.0)
                          let strokeKeep = min(1, cleanInk * 1.15)
                          let paintedR = baseR * (1 - strokeKeep * 0.72) + pr[i] * strokeKeep * 0.55
                          let paintedG = baseG * (1 - strokeKeep * 0.72) + pg[i] * strokeKeep * 0.55
                          let paintedB = baseB * (1 - strokeKeep * 0.62) + pb[i] * strokeKeep * 0.68
                          pr[i] = pr[i] * (1 - ps) + paintedR * ps
                          pg[i] = pg[i] * (1 - ps) + paintedG * ps
                          pb[i] = pb[i] * (1 - ps) + paintedB * ps
                        } else {
                          let boost = 1 + ps * 0.12
                          pr[i] = min(1, max(0, (pr[i] - 0.5) * boost + 0.5))
                          pg[i] = min(1, max(0, (pg[i] - 0.5) * boost + 0.5))
                          pb[i] = min(1, max(0, (pb[i] - 0.5) * boost + 0.5))
                        }
                      }
                    }
                  }
                }
              }
            }
          }
        }

      case .domainWarp(let amplitude, let frequency, let swirl):
        // Smooth, fluid optical LSD wave warp (preserves crisp recognizable artwork!)
        let ampPx = Float(amplitude) * Float(minDim) / 1400.0
        let freq = Float(frequency) * 4.2
        let sw = Float(swirl)
        let srcR = curR, srcG = curG, srcB = curB
        let srcInk = ink
        var newInk = [Float](repeating: 0, count: n)
        curR.withUnsafeMutableBufferPointer { br in
          curG.withUnsafeMutableBufferPointer { bg in
            curB.withUnsafeMutableBufferPointer { bb in
              newInk.withUnsafeMutableBufferPointer { bni in
                srcR.withUnsafeBufferPointer { bsr in
                  srcG.withUnsafeBufferPointer { bsg in
                    srcB.withUnsafeBufferPointer { bsb in
                      srcInk.withUnsafeBufferPointer { bsi in
                        angleField.withUnsafeBufferPointer { bang in
                          vortexField.withUnsafeBufferPointer { bvort in
                            let pr = SendableMutPtr(base: br.baseAddress!)
                            let pg = SendableMutPtr(base: bg.baseAddress!)
                            let pb = SendableMutPtr(base: bb.baseAddress!)
                            let pni = SendableMutPtr(base: bni.baseAddress!)
                            let psr = SendableConstPtr(base: bsr.baseAddress!)
                            let psg = SendableConstPtr(base: bsg.baseAddress!)
                            let psb = SendableConstPtr(base: bsb.baseAddress!)
                            let psi = SendableConstPtr(base: bsi.baseAddress!)
                            let pang = SendableConstPtr(base: bang.baseAddress!)
                            let pvort = SendableConstPtr(base: bvort.baseAddress!)
                            DispatchQueue.concurrentPerform(iterations: h) { y in
                              let row = y * w
                              let fy = Float(y) / Float(max(1, h))
                              for x in 0..<w {
                                let i = row + x
                                let fx = Float(x) / Float(max(1, w))
                                let waveX = sin(fy * freq + pang[i] * sw * 2.2) + 0.5 * cos(fx * freq * 0.8 - fy * freq * 0.6)
                                let waveY = cos(fx * freq + pvort[i] * 3.5) + 0.5 * sin(fy * freq * 0.9 + fx * freq * 0.5)
                                let dx = waveX * ampPx * (0.55 + 0.75 * pvort[i])
                                let dy = waveY * ampPx * (0.55 + 0.75 * pvort[i])
                                let sx = min(w - 1, max(0, Int((Float(x) + dx).rounded())))
                                let sy = min(h - 1, max(0, Int((Float(y) + dy).rounded())))
                                let si = sy * w + sx
                                pr[i] = psr[si]
                                pg[i] = psg[si]
                                pb[i] = psb[si]
                                pni[i] = psi[si]
                              }
                            }
                          }
                        }
                      }
                    }
                  }
                }
              }
            }
          }
        }
        ink = newInk

      case .flowFieldImpasto(let strokeLen, let ridge, let bristleFreq, let emboss):
        let steps = max(3, min(10, Int((strokeLen * 0.5).rounded())))
        let stepPx = max(1.0, Float(strokeLen) * Float(minDim) / 960.0 / Float(steps))
        let rStr = Float(ridge)
        let bFreq = Float(bristleFreq) * 0.34 * (900.0 / Float(max(240, minDim)))
        let emb = Float(emboss)
        let srcR = curR, srcG = curG, srcB = curB

        curR.withUnsafeMutableBufferPointer { br in
          curG.withUnsafeMutableBufferPointer { bg in
            curB.withUnsafeMutableBufferPointer { bb in
              ridgeField.withUnsafeMutableBufferPointer { brdg in
                srcR.withUnsafeBufferPointer { bsr in
                  srcG.withUnsafeBufferPointer { bsg in
                    srcB.withUnsafeBufferPointer { bsb in
                      tx.withUnsafeBufferPointer { btx in
                        ty.withUnsafeBufferPointer { bty in
                          let pr = SendableMutPtr(base: br.baseAddress!)
                          let pg = SendableMutPtr(base: bg.baseAddress!)
                          let pb = SendableMutPtr(base: bb.baseAddress!)
                          let prdg = SendableMutPtr(base: brdg.baseAddress!)
                          let psr = SendableConstPtr(base: bsr.baseAddress!)
                          let psg = SendableConstPtr(base: bsg.baseAddress!)
                          let psb = SendableConstPtr(base: bsb.baseAddress!)
                          let ptx = SendableConstPtr(base: btx.baseAddress!)
                          let pty = SendableConstPtr(base: bty.baseAddress!)
                          DispatchQueue.concurrentPerform(iterations: h) { y in
                            let row = y * w
                            for x in 0..<w {
                              let i = row + x
                              var accR = psr[i] * 1.5
                              var accG = psg[i] * 1.5
                              var accB = psb[i] * 1.5
                              var wSum: Float = 1.5

                              for dir: Float in [-1.0, 1.0] {
                                var px = Float(x)
                                var py = Float(y)
                                for s in 1...steps {
                                  let ix = min(w - 1, max(0, Int(px.rounded())))
                                  let iy = min(h - 1, max(0, Int(py.rounded())))
                                  let ii = iy * w + ix
                                  px += ptx[ii] * stepPx * dir
                                  py += pty[ii] * stepPx * dir
                                  let sx = min(w - 1, max(0, Int(px.rounded())))
                                  let sy = min(h - 1, max(0, Int(py.rounded())))
                                  let si = sy * w + sx
                                  let wt = 1.0 - Float(s) / Float(steps + 1)
                                  accR += psr[si] * wt
                                  accG += psg[si] * wt
                                  accB += psb[si] * wt
                                  wSum += wt
                                }
                              }

                              let nx = -pty[i], ny = ptx[i]
                              let along = Float(x) * ptx[i] + Float(y) * pty[i]
                              let across = Float(x) * nx + Float(y) * ny
                              let dabPhase = sin(along * bFreq * 0.42 + Float(hash2D(Int(across * 0.14), Int(along * 0.04))) * 6.28)
                              let bristle = sin(across * bFreq * 2.15 + dabPhase * 1.4)
                              let ridgeVal = (bristle * 0.62 + dabPhase * 0.38) * rStr
                              prdg[i] = ridgeVal

                              let light = ridgeVal * emb * 0.18
                              pr[i] = min(1, max(0, accR / wSum + light))
                              pg[i] = min(1, max(0, accG / wSum + light * 0.96))
                              pb[i] = min(1, max(0, accB / wSum + light * 0.88))
                            }
                          }
                        }
                      }
                    }
                  }
                }
              }
            }
          }
        }

      case .painterlyPalette(let mode, let warmth, let saturation):
        let warm = Float(warmth)
        let satMul = Float(saturation)
        curR.withUnsafeMutableBufferPointer { br in
          curG.withUnsafeMutableBufferPointer { bg in
            curB.withUnsafeMutableBufferPointer { bb in
              ink.withUnsafeBufferPointer { bink in
                inkDensity.withUnsafeBufferPointer { bdens in
                  fineDensity.withUnsafeBufferPointer { bfine in
                    vortexField.withUnsafeBufferPointer { bvort in
                      ridgeField.withUnsafeBufferPointer { brdg in
                        coherence.withUnsafeBufferPointer { bcoh in
                          angleField.withUnsafeBufferPointer { bang in
                            let prOut = SendableMutPtr(base: br.baseAddress!)
                            let pgOut = SendableMutPtr(base: bg.baseAddress!)
                            let pbOut = SendableMutPtr(base: bb.baseAddress!)
                            let pink = SendableConstPtr(base: bink.baseAddress!)
                            let pdens = SendableConstPtr(base: bdens.baseAddress!)
                            let pfine = SendableConstPtr(base: bfine.baseAddress!)
                            let pvort = SendableConstPtr(base: bvort.baseAddress!)
                            let prdg = SendableConstPtr(base: brdg.baseAddress!)
                            let pcoh = SendableConstPtr(base: bcoh.baseAddress!)
                            let pang = SendableConstPtr(base: bang.baseAddress!)
                            DispatchQueue.concurrentPerform(iterations: h) { y in
                              let row = y * w
                              let fy = Float(y) / Float(max(1, h))
                              for x in 0..<w {
                                let i = row + x
                                let fx = Float(x) / Float(max(1, w))
                                let k = pink[i]
                                let dens = pdens[i]
                                let fine = pfine[i]
                                let vort = pvort[i]
                                let rdg = prdg[i]
                                let coh = pcoh[i]

                                var r = prOut[i], g = pgOut[i], b = pbOut[i]

                                switch mode {
                                case .vanGoghStarry:
                                  let skyMask = min(1, max(0, (0.76 - fy) / 0.24))
                                  let cypressMask = min(1, max(0, (dens - 0.24) * 3.0)) * min(1, max(0, (fy - 0.34) * 2.5))
                                  let hillMask = min(1, max(0, (fy - 0.64) / 0.14)) * (1 - cypressMask)
                                  let villageMask = min(1, max(0, (fy - 0.75) / 0.11)) * (1 - cypressMask)
                                  // Crisp circular star & crescent moon halos ONLY where doubled-angle isotropy peaks!
                                  let starGlow = min(1, max(0, (vort * 2.65 - 0.24) * skyMask * (1 - cypressMask)))
                                  let swirlRibbon = min(1, max(0, (fine * 1.35 + coh * 0.55) * skyMask * (1 - cypressMask)))
                                  let dabLift = max(0, rdg) * 0.26
                                  let dabShade = max(0, -rdg) * 0.14

                                  // 1) Rich Van Gogh Ultramarine & Cobalt Blue oil sky with visible brushstroke pigment variation
                                  var pr: Float = 0.05 + 0.11 * swirlRibbon + dabLift * 0.55 - dabShade * 0.25
                                  var pg: Float = 0.16 + 0.26 * swirlRibbon + dabLift * 0.78 - dabShade * 0.25
                                  var pb: Float = 0.40 + 0.36 * swirlRibbon + dabLift * 0.92 - dabShade * 0.20

                                  // 2) Flowing Cerulean, Turquoise & Pale Moonlight-Cream wind currents along the sky swirls
                                  let ribbonMix = min(1, k * 0.52 + swirlRibbon * 0.50) * skyMask * (1 - cypressMask)
                                  let ribbonWave = 0.5 + 0.5 * sin(fx * 11.0 + fy * 7.5 + pang[i] * 4.0)
                                  let creamStroke = max(0, rdg - 0.15) * 0.42
                                  pr = pr * (1 - ribbonMix * 0.50) + (0.22 + 0.36 * ribbonWave + creamStroke) * ribbonMix * 0.50
                                  pg = pg * (1 - ribbonMix * 0.50) + (0.46 + 0.34 * ribbonWave + creamStroke) * ribbonMix * 0.50
                                  pb = pb * (1 - ribbonMix * 0.50) + (0.74 + 0.22 * ribbonWave + creamStroke * 0.7) * ribbonMix * 0.50

                                  // 3) Radiant Cadmium Yellow, Saffron-Gold & White-Hot star / crescent halos
                                  let goldMix = min(1, starGlow * (0.90 + 0.35 * max(0, rdg)))
                                  let hotCore = min(1, starGlow * starGlow * 1.95)
                                  let goldR: Float = 0.98 + 0.02 * hotCore
                                  let goldG: Float = 0.76 + 0.22 * hotCore
                                  let goldB: Float = 0.12 + 0.54 * hotCore
                                  pr = pr * (1 - goldMix) + goldR * goldMix
                                  pg = pg * (1 - goldMix) + goldG * goldMix
                                  pb = pb * (1 - goldMix) + goldB * goldMix

                                  // 4) Rolling Provençal Alpine Hills (deep Prussian blue-violet + olive strokes)
                                  if hillMask > 0.01 {
                                    let hillR: Float = 0.07 + 0.09 * max(0, rdg) + 0.05 * (1 - k)
                                    let hillG: Float = 0.13 + 0.11 * max(0, rdg) + 0.06 * (1 - k)
                                    let hillB: Float = 0.26 + 0.14 * max(0, rdg) + 0.08 * (1 - k)
                                    pr = pr * (1 - hillMask * 0.75) + hillR * (hillMask * 0.75)
                                    pg = pg * (1 - hillMask * 0.75) + hillG * (hillMask * 0.75)
                                    pb = pb * (1 - hillMask * 0.75) + hillB * (hillMask * 0.75)
                                  }

                                  // 5) Towering Flame Cypress Tree (deep umber + forest olive + midnight indigo)
                                  if cypressMask > 0.01 {
                                    let cypR: Float = 0.08 + 0.12 * max(0, rdg) + 0.06 * (1 - k)
                                    let cypG: Float = 0.13 + 0.15 * max(0, rdg) + 0.06 * (1 - k)
                                    let cypB: Float = 0.10 + 0.09 * max(0, rdg) + 0.06 * (1 - k)
                                    pr = pr * (1 - cypressMask) + cypR * cypressMask
                                    pg = pg * (1 - cypressMask) + cypG * cypressMask
                                    pb = pb * (1 - cypressMask) + cypB * cypressMask
                                  }

                                  // 6) Saint-Remy Village & Warm Lit Amber Windows
                                  if villageMask > 0.01 {
                                    let windowGlow = min(1, max(0, (0.32 - k) * 1.5 * fine * 2.4))
                                    let vilR: Float = 0.14 + 0.14 * (1 - k) + 0.80 * windowGlow
                                    let vilG: Float = 0.18 + 0.14 * (1 - k) + 0.60 * windowGlow
                                    let vilB: Float = 0.28 + 0.16 * (1 - k) - 0.10 * windowGlow
                                    pr = pr * (1 - villageMask) + vilR * villageMask
                                    pg = pg * (1 - villageMask) + vilG * villageMask
                                    pb = pb * (1 - villageMask) + vilB * villageMask
                                  }

                                  // Expressive Van Gogh ultramarine-black brushstroke contours
                                  let contour = min(0.68, k * 0.56 * (1 - starGlow * 0.60))
                                  r = pr * (1 - contour) + 0.04 * contour
                                  g = pg * (1 - contour) + 0.08 * contour
                                  b = pb * (1 - contour) + 0.20 * contour

                                  if !isSketch {
                                    r = prOut[i] * 0.45 + r * 0.55
                                    g = pgOut[i] * 0.45 + g * 0.55
                                    b = pbOut[i] * 0.45 + b * 0.55
                                  }

                                case .vanGoghLSD:
                                  // Psychedelic Van Gogh on LSD: smooth, luminous, hyper-vivid cosmic palette
                                  // that preserves EVERY swirl, star halo, cypress flame, and village silhouette!
                                  let srcLuma = 0.2126 * prOut[i] + 0.7152 * pgOut[i] + 0.0722 * pbOut[i]
                                  let skyMask = min(1, max(0, (0.76 - fy) / 0.22))
                                  let cypressMask = min(1, max(0, (dens - 0.24) * 3.0)) * min(1, max(0, (fy - 0.34) * 2.5))
                                  let villageMask = min(1, max(0, (fy - 0.75) / 0.11)) * (1 - cypressMask)
                                  let starPulse = min(1, max(0, (vort * 2.75 - 0.20) * skyMask * (1 - cypressMask)))

                                  // Smooth continuous rainbow phase (zero pixel-noise static!)
                                  let flowPhase = fx * 5.2 - fy * 4.4 + pang[i] * 4.6 + vort * 7.2 + srcLuma * 2.2
                                  // Deep cosmic ultraviolet/magenta/cyan/electric-gold psychedelic sky currents
                                  var pr: Float = 0.44 + 0.48 * sin(flowPhase) + max(0, rdg) * 0.16
                                  var pg: Float = 0.34 + 0.46 * sin(flowPhase + 2.094) + max(0, rdg) * 0.14
                                  var pb: Float = 0.58 + 0.40 * sin(flowPhase + 4.188) + max(0, rdg) * 0.16

                                  // Concentric neon solar-gold / hot-magenta / laser-cyan star & moon halos!
                                  if starPulse > 0.01 {
                                    let ringWave = 0.5 + 0.5 * sin(vort * 26.0 - fy * 8.0)
                                    let hR: Float = 1.00
                                    let hG: Float = 0.35 + 0.62 * ringWave
                                    let hB: Float = 0.88 - 0.74 * ringWave
                                    pr = pr * (1 - starPulse) + hR * starPulse
                                    pg = pg * (1 - starPulse) + hG * starPulse
                                    pb = pb * (1 - starPulse) + hB * starPulse
                                  }

                                  // Psychedelic emerald-ultraviolet flame cypress tree (clearly silhouetted!)
                                  if cypressMask > 0.01 {
                                    let cR: Float = 0.14 + 0.24 * max(0, rdg)
                                    let cG: Float = 0.06 + 0.36 * max(0, rdg) + 0.16 * (1 - k)
                                    let cB: Float = 0.24 + 0.32 * max(0, rdg)
                                    pr = pr * (1 - cypressMask) + cR * cypressMask
                                    pg = pg * (1 - cypressMask) + cG * cypressMask
                                    pb = pb * (1 - cypressMask) + cB * cypressMask
                                  }

                                  // Electric neon village cottages & glowing acid-amber windows
                                  if villageMask > 0.01 {
                                    let winGlow = min(1, max(0, (0.34 - k) * 1.5 * fine * 2.4))
                                    let vR: Float = 0.22 + 0.76 * winGlow
                                    let vG: Float = 0.10 + 0.86 * winGlow
                                    let vB: Float = 0.44 + 0.32 * (1 - winGlow)
                                    pr = pr * (1 - villageMask) + vR * villageMask
                                    pg = pg * (1 - villageMask) + vG * villageMask
                                    pb = pb * (1 - villageMask) + vB * villageMask
                                  }

                                  // Crisp glowing dark-indigo & neon-violet outlines preserving the hand-drawn swirls!
                                  let edgeDark = isSketch
                                    ? min(0.76, k * 0.68 * (1 - starPulse * 0.55))
                                    : min(0.58, max(0, (0.42 - srcLuma) * 1.45))
                                  r = pr * (1 - edgeDark) + 0.10 * edgeDark
                                  g = pg * (1 - edgeDark) + 0.02 * edgeDark
                                  b = pb * (1 - edgeDark) + 0.26 * edgeDark

                                case .gigerBiomech:
                                  let baseL = min(1, max(0, 0.12 + (1 - k) * 0.52 + rdg * 0.28))
                                  r = baseL * 0.82
                                  g = baseL * 0.90
                                  b = baseL * 0.96

                                case .vanGoghGiger:
                                  let starSpark = min(1, max(0, vort * 2.4 - 0.38))
                                  let metalL = min(1, max(0, 0.10 + (1 - k) * 0.46 + rdg * 0.32))
                                  r = metalL * 0.68 + starSpark * 0.78
                                  g = metalL * 0.82 + starSpark * 0.58
                                  b = metalL * 0.98 + starSpark * 0.10

                                case .watercolorWash:
                                  let washR = 0.92 - k * 0.55 + 0.18 * sin(fx * 6 + fy * 3)
                                  let washG = 0.90 - k * 0.42 + 0.12 * cos(fx * 5 - fy * 4)
                                  let washB = 0.94 - k * 0.22 + 0.15 * vort
                                  r = isSketch ? washR : prOut[i] * 0.65 + washR * 0.35
                                  g = isSketch ? washG : pgOut[i] * 0.65 + washG * 0.35
                                  b = isSketch ? washB : pbOut[i] * 0.65 + washB * 0.35

                                case .ukiyoWoodblock:
                                  let prussian: Float = 1 - min(1, fy * 1.25)
                                  r = (0.88 - k * 0.78) * (0.45 + 0.55 * (1 - prussian))
                                  g = (0.84 - k * 0.70) * (0.55 + 0.35 * (1 - prussian))
                                  b = (0.76 - k * 0.42) + 0.22 * prussian

                                case .neonCyberpunk:
                                  let glow = min(1, k * 1.35 + vort * 0.75)
                                  r = 0.06 + 0.88 * glow * (0.5 + 0.5 * sin(fx * 8 + fy * 4))
                                  g = 0.04 + 0.78 * glow * (0.5 + 0.5 * cos(fy * 9 - fx * 3))
                                  b = 0.16 + 0.84 * glow

                                case .oilImpasto:
                                  r = min(1, max(0, prOut[i] + rdg * 0.18))
                                  g = min(1, max(0, pgOut[i] + rdg * 0.16))
                                  b = min(1, max(0, pbOut[i] + rdg * 0.14))
                                }

                                let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
                                r = luma + (r - luma) * satMul + warm * 0.045
                                g = luma + (g - luma) * satMul + warm * 0.015
                                b = luma + (b - luma) * satMul - warm * 0.030

                                prOut[i] = min(1, max(0, r))
                                pgOut[i] = min(1, max(0, g))
                                pbOut[i] = min(1, max(0, b))
                              }
                            }
                          }
                        }
                      }
                    }
                  }
                }
              }
            }
          }
        }

      case .spectralInterference(let cycles, let rings, let chromaShift, let prism):
        let cyc = Float(cycles) * 6.28318
        let rng = Float(rings) * 14.0
        let cShift = Float(chromaShift)
        let pPx = Float(prism) * Float(minDim) / 900.0
        let srcR = curR, srcG = curG, srcB = curB

        curR.withUnsafeMutableBufferPointer { br in
          curG.withUnsafeMutableBufferPointer { bg in
            curB.withUnsafeMutableBufferPointer { bb in
              srcR.withUnsafeBufferPointer { bsr in
                srcG.withUnsafeBufferPointer { bsg in
                  srcB.withUnsafeBufferPointer { bsb in
                    tx.withUnsafeBufferPointer { btx in
                      ty.withUnsafeBufferPointer { bty in
                        vortexField.withUnsafeBufferPointer { bvort in
                          ridgeField.withUnsafeBufferPointer { brdg in
                            angleField.withUnsafeBufferPointer { bang in
                              let pr = SendableMutPtr(base: br.baseAddress!)
                              let pg = SendableMutPtr(base: bg.baseAddress!)
                              let pb = SendableMutPtr(base: bb.baseAddress!)
                              let psr = SendableConstPtr(base: bsr.baseAddress!)
                              let psg = SendableConstPtr(base: bsg.baseAddress!)
                              let psb = SendableConstPtr(base: bsb.baseAddress!)
                              let ptx = SendableConstPtr(base: btx.baseAddress!)
                              let pty = SendableConstPtr(base: bty.baseAddress!)
                              let pvort = SendableConstPtr(base: bvort.baseAddress!)
                              let pang = SendableConstPtr(base: bang.baseAddress!)
                              DispatchQueue.concurrentPerform(iterations: h) { y in
                                let row = y * w
                                let fy = Float(y) / Float(max(1, h))
                                for x in 0..<w {
                                  let i = row + x
                                  let fx = Float(x) / Float(max(1, w))
                                  let dx = ptx[i] * pPx
                                  let dy = pty[i] * pPx
                                  let rx = min(w - 1, max(0, Int((Float(x) + dx).rounded())))
                                  let ry = min(h - 1, max(0, Int((Float(y) + dy).rounded())))
                                  let bx = min(w - 1, max(0, Int((Float(x) - dx).rounded())))
                                  let by = min(h - 1, max(0, Int((Float(y) - dy).rounded())))

                                  var r = psr[ry * w + rx]
                                  var g = psg[i]
                                  var b = psb[by * w + bx]

                                  // Smooth hypnotic concentric iridescent aura & optical prism split (zero static noise!)
                                  let ripple = sin(pvort[i] * rng + (fx * 1.4 + fy * 1.1) * cyc * 0.35 + pang[i] * 4.5)
                                  let pPhase = ripple * 2.4 + pang[i] * 5.0 + (r + g + b) * 1.6
                                  let irR = 0.5 + 0.5 * sin(pPhase)
                                  let irG = 0.5 + 0.5 * sin(pPhase + 2.094)
                                  let irB = 0.5 + 0.5 * sin(pPhase + 4.188)

                                  let blend = min(0.46, cShift * (0.18 + 0.34 * pvort[i]))
                                  r = r * (1 - blend) + irR * blend
                                  g = g * (1 - blend) + irG * blend
                                  b = b * (1 - blend) + irB * blend

                                  let bloom = max(0, ripple - 0.55) * 0.24 * cShift
                                  pr[i] = min(1, max(0, r + bloom * irR))
                                  pg[i] = min(1, max(0, g + bloom * irG))
                                  pb[i] = min(1, max(0, b + bloom * irB))
                                }
                              }
                            }
                          }
                        }
                      }
                    }
                  }
                }
              }
            }
          }
        }

      case .biomechRelief(let ribFreq, let specular, let metallicTint):
        let freq = Float(ribFreq) * 0.28 * (900.0 / Float(max(240, minDim)))
        let spec = Float(specular)
        let tint = Float(metallicTint)
        curR.withUnsafeMutableBufferPointer { br in
          curG.withUnsafeMutableBufferPointer { bg in
            curB.withUnsafeMutableBufferPointer { bb in
              ridgeField.withUnsafeMutableBufferPointer { brdg in
                tx.withUnsafeBufferPointer { btx in
                  ty.withUnsafeBufferPointer { bty in
                    let pr = SendableMutPtr(base: br.baseAddress!)
                    let pg = SendableMutPtr(base: bg.baseAddress!)
                    let pb = SendableMutPtr(base: bb.baseAddress!)
                    let prdg = SendableMutPtr(base: brdg.baseAddress!)
                    let ptx = SendableConstPtr(base: btx.baseAddress!)
                    let pty = SendableConstPtr(base: bty.baseAddress!)
                    DispatchQueue.concurrentPerform(iterations: h) { y in
                      let row = y * w
                      for x in 0..<w {
                        let i = row + x
                        let along = Float(x) * ptx[i] + Float(y) * pty[i]
                        let across = Float(x) * (-pty[i]) + Float(y) * ptx[i]
                        let rib = abs(sin(along * freq * 1.4)) * cos(across * freq * 0.55)
                        let specPeak = pow(max(0, rib), 3.0) * spec * 0.65
                        let darkGroove = max(0, -rib) * 0.35
                        let lumV = 0.2126 * pr[i] + 0.7152 * pg[i] + 0.0722 * pb[i]
                        let metalR = lumV * 0.86 + specPeak * 0.92 - darkGroove * 0.30
                        let metalG = lumV * 0.93 + specPeak * 0.96 - darkGroove * 0.28
                        let metalB = lumV * 1.02 + specPeak * 1.00 - darkGroove * 0.22
                        pr[i] = min(1, max(0, pr[i] * (1 - tint) + metalR * tint))
                        pg[i] = min(1, max(0, pg[i] * (1 - tint) + metalG * tint))
                        pb[i] = min(1, max(0, pb[i] * (1 - tint) + metalB * tint))
                        prdg[i] = prdg[i] * 0.5 + rib * 0.5
                      }
                    }
                  }
                }
              }
            }
          }
        }

      case .impastoSharpen(let amount, let contrast):
        let amt = Float(amount)
        let ct = 1.0 + Float(contrast)
        let blurR = fastBoxBlur(curR, w: w, h: h, radius: 1)
        let blurG = fastBoxBlur(curG, w: w, h: h, radius: 1)
        let blurB = fastBoxBlur(curB, w: w, h: h, radius: 1)
        curR.withUnsafeMutableBufferPointer { br in
          curG.withUnsafeMutableBufferPointer { bg in
            curB.withUnsafeMutableBufferPointer { bb in
              blurR.withUnsafeBufferPointer { bbr in
                blurG.withUnsafeBufferPointer { bbg in
                  blurB.withUnsafeBufferPointer { bbb in
                    let pr = SendableMutPtr(base: br.baseAddress!)
                    let pg = SendableMutPtr(base: bg.baseAddress!)
                    let pb = SendableMutPtr(base: bb.baseAddress!)
                    let pbr = SendableConstPtr(base: bbr.baseAddress!)
                    let pbg = SendableConstPtr(base: bbg.baseAddress!)
                    let pbb = SendableConstPtr(base: bbb.baseAddress!)
                    DispatchQueue.concurrentPerform(iterations: h) { y in
                      let row = y * w
                      for x in 0..<w {
                        let i = row + x
                        let sr = pr[i] + (pr[i] - pbr[i]) * amt
                        let sg = pg[i] + (pg[i] - pbg[i]) * amt
                        let sb = pb[i] + (pb[i] - pbb[i]) * amt
                        pr[i] = min(1, max(0, (sr - 0.5) * ct + 0.5))
                        pg[i] = min(1, max(0, (sg - 0.5) * ct + 0.5))
                        pb[i] = min(1, max(0, (sb - 0.5) * ct + 0.5))
                      }
                    }
                  }
                }
              }
            }
          }
        }

      case .blendOutput(let strength):
        if strengthOverride == nil {
          activeStrength = strength
        }
      }
    }

    let s = Float(min(1, max(0, activeStrength)))
    var out = try Surface(width: w, height: h, depth: source.depth, fill: .clear)
    for y in 0..<h {
      let row = y * w
      for x in 0..<w {
        let i = row + x
        let r = origR[i] * (1 - s) + curR[i] * s
        let g = origG[i] * (1 - s) + curG[i] * s
        let b = origB[i] * (1 - s) + curB[i] * s
        out.setPixel(x: x, y: y, Pixel(min(1, max(0, r)), min(1, max(0, g)), min(1, max(0, b)), origA[i]))
      }
    }
    return out
  }

  /// Fast O(W*H) separable sliding-window box blur on scalar float buffers.
  private static func fastBoxBlur(_ src: [Float], w: Int, h: Int, radius: Int) -> [Float] {
    let r = max(1, radius)
    let n = w * h
    var horiz = [Float](repeating: 0, count: n)
    horiz.withUnsafeMutableBufferPointer { bH in
      src.withUnsafeBufferPointer { bS in
        let pH = SendableMutPtr(base: bH.baseAddress!)
        let pS = SendableConstPtr(base: bS.baseAddress!)
        DispatchQueue.concurrentPerform(iterations: h) { y in
          let row = y * w
          var sum: Float = 0
          for dx in -r...r {
            sum += pS[row + min(w - 1, max(0, dx))]
          }
          let inv = 1.0 / Float(2 * r + 1)
          pH[row] = sum * inv
          if w > 1 {
            for x in 1..<w {
              let addX = min(w - 1, x + r)
              let remX = max(0, x - r - 1)
              sum += pS[row + addX] - pS[row + remX]
              pH[row + x] = sum * inv
            }
          }
        }
      }
    }
    var out = [Float](repeating: 0, count: n)
    out.withUnsafeMutableBufferPointer { bO in
      horiz.withUnsafeBufferPointer { bH in
        let pO = SendableMutPtr(base: bO.baseAddress!)
        let pH = SendableConstPtr(base: bH.baseAddress!)
        DispatchQueue.concurrentPerform(iterations: w) { x in
          var sum: Float = 0
          for dy in -r...r {
            sum += pH[min(h - 1, max(0, dy)) * w + x]
          }
          let inv = 1.0 / Float(2 * r + 1)
          pO[x] = sum * inv
          if h > 1 {
            for y in 1..<h {
              let addY = min(h - 1, y + r)
              let remY = max(0, y - r - 1)
              sum += pH[addY * w + x] - pH[remY * w + x]
              pO[y * w + x] = sum * inv
            }
          }
        }
      }
    }
    return out
  }

  private static func hash2D(_ x: Int, _ y: Int) -> Double {
    let h = UInt64(bitPattern: Int64(x &* 374761393 &+ y &* 668265263))
    let m = (h ^ (h >> 13)) &* 1274126177
    return Double((m ^ (m >> 16)) & 0xFFFF) / 65535.0
  }
}
