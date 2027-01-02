import AVFoundation
import Foundation
import PhotoCraftCore
import Speech

/// On-demand macOS Voice Dictation for the AI Workflow Builder.
///
/// STRICT PRIVACY INVARIANT: Never touches `SFSpeechRecognizer`, `AVAudioEngine`, or
/// `AVCaptureDevice.requestAccess(for: .audio)` until the user explicitly clicks the
/// Microphone button (`toggleListening`).
@MainActor @Observable final class WorkflowVoiceDictator {
  private(set) var isListening = false
  private(set) var statusMessage: String?

  private var audioEngine: AVAudioEngine?
  private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
  private var recognitionTask: SFSpeechRecognitionTask?
  private var speechRecognizer: SFSpeechRecognizer?

  init() {
    // Intentionally empty: zero microphone or speech recognition calls at initialization time.
  }

  func toggleListening(
    onTranscript: @escaping @MainActor (String) -> Void,
    onCommand: @escaping @MainActor (VoiceWorkflowCommand) -> Void
  ) {
    if isListening {
      stopListening()
      return
    }
    requestPermissionsAndStart(onTranscript: onTranscript, onCommand: onCommand)
  }

  func stopListening() {
    recognitionTask?.cancel()
    recognitionTask = nil
    recognitionRequest?.endAudio()
    recognitionRequest = nil
    if let engine = audioEngine {
      if engine.isRunning {
        engine.stop()
      }
      engine.inputNode.removeTap(onBus: 0)
    }
    audioEngine = nil
    isListening = false
    statusMessage = nil
  }

  private func requestPermissionsAndStart(
    onTranscript: @escaping @MainActor (String) -> Void,
    onCommand: @escaping @MainActor (VoiceWorkflowCommand) -> Void
  ) {
    statusMessage = "Requesting Speech & Microphone permission…"
    SFSpeechRecognizer.requestAuthorization { [weak self] authStatus in
      Task { @MainActor [weak self] in
        guard let self else { return }
        guard authStatus == .authorized else {
          self.statusMessage = "Speech Recognition permission denied. Enable it in System Settings > Privacy & Security."
          self.isListening = false
          return
        }
        AVCaptureDevice.requestAccess(for: .audio) { [weak self] micGranted in
          Task { @MainActor [weak self] in
            guard let self else { return }
            guard micGranted else {
              self.statusMessage = "Microphone permission denied. Enable Photato in System Settings > Privacy & Security > Microphone."
              self.isListening = false
              return
            }
            self.beginLiveRecognition(onTranscript: onTranscript, onCommand: onCommand)
          }
        }
      }
    }
  }

  private func beginLiveRecognition(
    onTranscript: @escaping @MainActor (String) -> Void,
    onCommand: @escaping @MainActor (VoiceWorkflowCommand) -> Void
  ) {
    stopListening()
    guard let recognizer = SFSpeechRecognizer(locale: Locale.current), recognizer.isAvailable else {
      statusMessage = "On-device Speech Recognizer is currently unavailable."
      return
    }
    speechRecognizer = recognizer

    let request = SFSpeechAudioBufferRecognitionRequest()
    request.shouldReportPartialResults = true
    if recognizer.supportsOnDeviceRecognition {
      request.requiresOnDeviceRecognition = true
    }
    recognitionRequest = request

    let engine = AVAudioEngine()
    let inputNode = engine.inputNode
    let format = inputNode.outputFormat(forBus: 0)
    guard format.channelCount > 0, format.sampleRate > 0 else {
      statusMessage = "No active microphone input device detected."
      return
    }

    inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak request] buffer, _ in
      request?.append(buffer)
    }

    engine.prepare()
    do {
      try engine.start()
      audioEngine = engine
      isListening = true
      statusMessage = "Listening… speak your workflow (say \"run workflow\" to apply, \"stop listening\" to end)."
    } catch {
      statusMessage = "Audio engine failed: \(error.localizedDescription)"
      stopListening()
      return
    }

    recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
      let text = result?.bestTranscription.formattedString
      let isFinal = result?.isFinal ?? false
      let errText = error?.localizedDescription
      Task { @MainActor [weak self] in
        guard let self, self.isListening else { return }
        if let text, !text.isEmpty {
          let cmd = AIWorkflowPlanner.voiceCommand(from: text)
          let cleaned = AIWorkflowPlanner.cleanVoicePrompt(text)
          if !cleaned.isEmpty {
            onTranscript(cleaned)
          }
          if let cmd {
            if cmd == .stopListening {
              self.stopListening()
            } else {
              onCommand(cmd)
              if cmd == .runFlow || cmd == .clearFlow {
                self.stopListening()
              }
            }
          }
        }
        if isFinal || errText != nil {
          if let errText, self.isListening {
            self.statusMessage = "Voice stopped: \(errText)"
          }
          self.stopListening()
        }
      }
    }
  }
}

/// Optional Cloud LLM Workflow Refiner using Photato's configured AI Settings (`OpenRouterPreferences`).
enum WorkflowCloudAIBuilder {
  private static let systemPrompt = """
  You are Photato's Workflow Flowchart Planner. Convert the user's plain-English photo editing request into a compact JSON workflow graph.
  Allowed step kinds ONLY: duplicateLayer, gaussianBlur, brightnessContrast, hueSaturation, levels, unsharpMask, reduceNoise, invert, desaturate, removeBackground.
  Return ONLY valid JSON with schema:
  {"name":"Short title","variables":[{"name":"contrast_boost","value":42,"bindNodeIndex":1,"bindParam":"contrast"}],"steps":[{"kind":"gaussianBlur","title":"Soft Glow","params":{"radius":2.0}}]}
  """

  static func refineWithConfiguredAI(
    prompt: String,
    connection: (baseURL: URL, key: String, model: String, providerName: String)
  ) async -> AIWorkflowPlanResult? {
    let endpoint = connection.baseURL.appendingPathComponent("chat/completions")
    var req = URLRequest(url: endpoint)
    req.httpMethod = "POST"
    req.timeoutInterval = 18
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    req.setValue("Bearer \(connection.key)", forHTTPHeaderField: "Authorization")
    req.setValue("https://forensicintelligence.github.io/Photato/", forHTTPHeaderField: "HTTP-Referer")
    req.setValue("Photato Workflow Builder", forHTTPHeaderField: "X-Title")

    let body: [String: Any] = [
      "model": connection.model,
      "temperature": 0.2,
      "messages": [
        ["role": "system", "content": systemPrompt],
        ["role": "user", "content": prompt],
      ],
    ]
    guard let encoded = try? JSONSerialization.data(withJSONObject: body) else { return nil }
    req.httpBody = encoded

    do {
      let (data, resp) = try await URLSession.shared.data(for: req)
      guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let choices = root["choices"] as? [[String: Any]],
            let message = choices.first?["message"] as? [String: Any],
            let content = message["content"] as? String else {
        return nil
      }
      return AIWorkflowPlanner.parseCloudJSON(content, fallbackPrompt: prompt)
    } catch {
      return nil
    }
  }

  /// Derives compiled Axon Kernel DSL code ONCE using the app's configured AI Settings.
  /// Returns `nil` if unconfigured or unreachable so callers fall back cleanly to `AxonSynthesizer.deriveLocal`.
  static func deriveAxonWithConfiguredAI(
    request: String,
    connection: (baseURL: URL, key: String, model: String, providerName: String)
  ) async -> AxonProgram? {
    let endpoint = connection.baseURL.appendingPathComponent("chat/completions")
    var req = URLRequest(url: endpoint)
    req.httpMethod = "POST"
    req.timeoutInterval = 20
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    req.setValue("Bearer \(connection.key)", forHTTPHeaderField: "Authorization")
    req.setValue("https://forensicintelligence.github.io/Photato/", forHTTPHeaderField: "HTTP-Referer")
    req.setValue("Photato Axon Compiler", forHTTPHeaderField: "X-Title")

    let body: [String: Any] = [
      "model": connection.model,
      "temperature": 0.25,
      "messages": [
        ["role": "system", "content": AxonSynthesizer.cloudDSLSystemPrompt],
        ["role": "user", "content": request],
      ],
    ]
    guard let encoded = try? JSONSerialization.data(withJSONObject: body) else { return nil }
    req.httpBody = encoded

    do {
      let (data, resp) = try await URLSession.shared.data(for: req)
      guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let choices = root["choices"] as? [[String: Any]],
            let message = choices.first?["message"] as? [String: Any],
            let content = message["content"] as? String else {
        return nil
      }
      return AxonCompiler.compile(
        source: content,
        fallbackName: "Axon_CloudAI_Kernel",
        compiledBy: "\(connection.providerName) (\(connection.model))"
      )
    } catch {
      return nil
    }
  }
}
