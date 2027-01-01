import AppKit
import Darwin
import Metal
import PhotoCraftCore
import SwiftUI

/// Collects zero-pixel diagnostic metadata for fast beta bug triage (`Help > Copy Diagnostics Bundle`).
@MainActor enum PhotatoDiagnostics {
  static func currentMemoryFootprintMB() -> Double {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size) / 4
    let result = withUnsafeMutablePointer(to: &info) { ptr in
      ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
        task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
      }
    }
    guard result == KERN_SUCCESS else { return 0 }
    return Double(info.phys_footprint) / (1024.0 * 1024.0)
  }

  static func buildBundle(store: EditorStore?) -> String {
    let info = Bundle.main.infoDictionary ?? [:]
    let version = (info["CFBundleShortVersionString"] as? String) ?? "1.0.1"
    let build = (info["CFBundleVersion"] as? String) ?? "1108"
    let osVer = ProcessInfo.processInfo.operatingSystemVersionString
    let cpus = ProcessInfo.processInfo.activeProcessorCount
    let memGB = String(format: "%.1f", Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0)
    let rssMB = String(format: "%.1f", currentMemoryFootprintMB())
    let device = MTLCreateSystemDefaultDevice()
    let gpuName = device?.name ?? "None (CPU fallback)"
    let gpuMaxMB = device.map { Int($0.recommendedMaxWorkingSetSize / (1024 * 1024)) } ?? 0
    let gpuUnified = device?.hasUnifiedMemory ?? false

    var lines: [String] = [
      "=== Photato Diagnostics Bundle (Zero Pixel Data) ===",
      "App: Photato \(version) (Build \(build))",
      "OS: macOS \(osVer)",
      "CPU Cores: \(cpus) · System RAM: \(memGB) GB · App Footprint: \(rssMB) MB",
      "Metal GPU: \(gpuName) · Max Working Set: \(gpuMaxMB) MB · Unified: \(gpuUnified)",
      "Recovery Snapshots Pending: \(RecoveryIndexStore.shared.entries.count)",
    ]
    if let store {
      let doc = store.document
      lines.append(
        "Active Document: \(doc.width)x\(doc.height) px · \(doc.colorMode) · \(doc.depth) · \(doc.layers.count) layer(s) · zoom \(Int((store.effectiveZoom * 100).rounded()))%"
      )
      lines.append("Active Tool: \(store.selectedTool.id) · Status: \(store.status)")
      if let err = store.error, !err.isEmpty {
        lines.append("Last Error: \(err)")
      }
    } else {
      lines.append("Active Document: None")
    }
    return lines.joined(separator: "\n")
  }

  @discardableResult
  static func copyToClipboard(store: EditorStore?) -> String {
    let text = buildBundle(store: store)
    let pb = NSPasteboard.general
    pb.clearContents()
    pb.setString(text, forType: .string)
    store?.status = "Diagnostics bundle copied to clipboard (zero pixel data)."
    return text
  }
}

/// Non-blocking crash recovery banner shown at the top of the workspace when unsaved recovery
/// backups exist from a prior unexpected termination.
struct CrashRecoveryBannerView: View {
  let entryCount: Int
  let onRestore: () -> Void
  let onDismiss: () -> Void

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: "arrow.counterclockwise.circle.fill")
        .foregroundStyle(Color(red: 0.96, green: 0.72, blue: 0.24))
      Text(
        entryCount == 1
          ? "1 unsaved document is available from a previous session."
          : "\(entryCount) unsaved documents are available from a previous session."
      )
      .font(.system(size: 11, weight: .medium))
      .foregroundStyle(Color(white: 0.95))
      Spacer()
      Button("Restore Unsaved Documents") { onRestore() }
        .buttonStyle(.borderedProminent)
        .controlSize(.small)
      Button("Dismiss") { onDismiss() }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 6)
    .background(Color(red: 0.21, green: 0.19, blue: 0.14))
    .overlay(alignment: .bottom) {
      Rectangle().fill(Color(red: 0.85, green: 0.62, blue: 0.18).opacity(0.45)).frame(height: 1)
    }
  }
}
