import AppKit
import SwiftUI

private struct PhotatoHelpBrowser: View {
  let topics: [PhotatoHelpTopic]
  let showTour: () -> Void
  let startLesson: (String) -> Bool
  let showCommand: (String) -> Bool

  @State private var search = ""
  @State var selection: String
  @State private var previous: [String] = []
  @State private var next: [String] = []
  @State private var guidance: String?
  @FocusState private var searching: Bool

  private var selected: PhotatoHelpTopic? { topics.first { $0.id == selection } }
  private var filtered: [PhotatoHelpTopic] { topics.filter { $0.matches(search) } }
  private var sections: [String] {
    ["Getting Started", "Editing", "Color & Effects", "Working with Files", "Photato", "Menu Reference", "Tool Reference"]
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        Button { goBack() } label: { Label("Back", systemImage: "chevron.left") }
          .disabled(previous.isEmpty).keyboardShortcut("[", modifiers: .command)
        Button { goForward() } label: { Label("Forward", systemImage: "chevron.right") }
          .disabled(next.isEmpty).keyboardShortcut("]", modifiers: .command)
        HStack {
          Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
          TextField("Search Photato Help", text: $search)
            .textFieldStyle(.plain).focused($searching).accessibilityIdentifier("help.search")
            .onSubmit { if let result = filtered.first { follow(result.id) } }
          if !search.isEmpty {
            Button { search = "" } label: { Label("Clear Search", systemImage: "xmark.circle.fill") }
              .buttonStyle(.plain)
          }
        }
        .padding(6).background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
        Button("Find") { searching = true }.keyboardShortcut("f", modifiers: .command)
      }
      .padding(10)
      Divider()
      HSplitView {
        if filtered.isEmpty {
          VStack(alignment: .leading, spacing: 6) {
            Text("No topics found").font(.headline)
            Text("Try a tool name, a menu item or a task.").foregroundStyle(.secondary)
          }.padding(16).frame(minWidth: 190, idealWidth: 230, maxWidth: 310, maxHeight: .infinity, alignment: .topLeading)
        } else {
          List(selection: Binding<String?>(get: { selection }, set: { if let id = $0 { follow(id) } })) {
            ForEach(sections, id: \.self) { section in
              let matches = filtered.filter { $0.category == section }
              if !matches.isEmpty {
                Section(section) {
                  ForEach(matches) { topic in
                    Text(topic.title).tag(topic.id)
                  }
                }
              }
            }
          }
          .listStyle(.sidebar)
          .accessibilityLabel("Help topics")
          .frame(minWidth: 190, idealWidth: 230, maxWidth: 310)
        }
        if let selected {
          ScrollView {
            VStack(alignment: .leading, spacing: 16) {
              Text(selected.title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
              if let path = selected.target { Text(path.replacingOccurrences(of: " > ", with: " › ")).foregroundStyle(.secondary).textSelection(.enabled) }
              if let shortcut = selected.shortcut {
                LabeledContent("Keyboard shortcut") { Text(shortcut).font(.system(.body, design: .monospaced)).textSelection(.enabled) }
              }
              ForEach(selected.steps.indices, id: \.self) { index in
                if selected.steps.count > 1 {
                  HStack(alignment: .firstTextBaseline, spacing: 9) {
                    Text("\(index + 1).").monospacedDigit().foregroundStyle(.secondary)
                    Text(selected.steps[index]).textSelection(.enabled)
                  }
                } else {
                  Text(selected.steps[index]).textSelection(.enabled)
                }
              }
              if let lesson = selected.lesson {
                Button("Start Guided Lesson") {
                  guidance = startLesson(lesson) ? nil : "Open a document and choose a layer or selection that supports this lesson."
                }
              }
              if let path = selected.target, selected.available != false {
                Button("Show in Workspace") {
                  guidance = showCommand(path) ? nil : "Follow the menu path above in the editor."
                }
              }
              if let guidance { Text(guidance).foregroundStyle(.secondary).accessibilityIdentifier("help.guidance") }
              if !selected.related.isEmpty {
                Divider()
                Text("Related Topics").font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(selected.related, id: \.self) { id in
                  if let related = topics.first(where: { $0.id == id }) {
                    Button(related.title) { follow(id); search = "" }.buttonStyle(.link)
                  }
                }
              }
              if selected.category == "Getting Started" || selected.id == "help-reference" {
                Button("Open Welcome Tour", action: showTour).buttonStyle(.link)
              }
            }
            .padding(24)
            .frame(maxWidth: 730, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .id(selected.id)
          }
          .frame(minWidth: 345, maxWidth: .infinity)
          .accessibilityLabel("Help article")
        }
      }
    }
    .buttonStyle(.bordered)
    .frame(minWidth: 590, minHeight: 420)
    .onAppear { searching = true }
  }

  private func follow(_ id: String) {
    guard selection != id else { return }
    previous.append(selection)
    next = []
    selection = id
    guidance = nil
  }

  private func goBack() {
    guard let id = previous.popLast() else { return }
    next.append(selection)
    selection = id
    guidance = nil
  }

  private func goForward() {
    guard let id = next.popLast() else { return }
    previous.append(selection)
    selection = id
    guidance = nil
  }
}

enum PhotatoTourRoute: String, CaseIterable {
  case switching
  case beginner

  struct ShortcutTip: Hashable {
    let key: String
    let label: String
  }

  struct Page {
    let eyebrow: String
    let icon: String
    let title: String
    let instructions: [String]
    let shortcuts: [ShortcutTip]
    let topic: String
  }

  var badgeTitle: String {
    switch self {
    case .switching: "Switching from Photoshop"
    case .beginner: "Guided First Edit"
    }
  }

  var pages: [Page] {
    switch self {
    case .switching: [
      .init(
        eyebrow: "WORKSPACE & PANELS",
        icon: "rectangle.3.group",
        title: "Find the controls you know",
        instructions: [
          "Tools sit on the left rail (21 groups, 65 tools; right-click or Option-click any tool to cycle its group). Tool Options span the top bar, and Layers, Channels, Paths and Properties dock on the right.",
          "Tear off tabs to float windows, drag layers between documents with a live translucent thumbnail ghost and blue drop border, enjoy 32 MP 3-plane GPU Move previews, double-line Layers reorder, and 1-click Align To Canvas."
        ],
        shortcuts: [
          .init(key: "Tab", label: "Toggle Panels"),
          .init(key: "F", label: "Screen Mode"),
          .init(key: "⌘0", label: "Fit Canvas"),
          .init(key: "⌘1", label: "100% Pixels"),
        ],
        topic: "workspace"
      ),
      .init(
        eyebrow: "SHORTCUTS & ADOBE FEEL",
        icon: "cursorarrow.rays",
        title: "Familiar shortcuts & live modifiers",
        instructions: [
          "Use V (Move), M (Marquee), L (Lasso), W (Wand), B (Brush), G (Gradient), T (Type), and C (Crop). Every tool cursor updates immediately on hover and acts on the very first click with 60 fps marching ants and full stylus pressure, tilt, and barrel rotation.",
          "Hold Space to pan, Space+⌘ for Scrubby Zoom, Option while painting for Eyedropper, [ / ] for brush size, ⇧[ / ⇧] for hardness, ⌥Delete / ⌘Delete to fill, ⌘T for Free Transform, and ⌘Z to undo."
        ],
        shortcuts: [
          .init(key: "Space", label: "Pan"),
          .init(key: "Space+⌘", label: "Scrubby Zoom"),
          .init(key: "[ / ]", label: "Brush Size"),
          .init(key: "⌥Delete", label: "Fill FG"),
          .init(key: "⌘T", label: "Transform"),
        ],
        topic: "photoshop-feel"
      ),
      .init(
        eyebrow: "FILES, SCRIPTS, ACTIONS & DRAG-DROP",
        icon: "doc.on.doc",
        title: "Drop 50+ formats right onto the icon",
        instructions: [
          "Drag any PSD, PSB, Camera RAW, EXR, .photato, .russet, ExtendScript (.jsx/.js), Adobe Action (.atn), plugin (.8bf/.ccx), preset (.aco/.ase/.acb/.abr/.grd/.pat), 3D LUT (.cube/.3dl), or ICC profile straight onto the Photato Desktop or Dock icon, or open with ⌘O.",
          "Enjoy 7/7 live Photoshop 27.2 PSD/PSB round-trip, native AppKit ScriptUI, Rosetta 2 x86_64 .8bf plugins, and Apple Silicon Heterogeneous Metal compute running up to 8.8x faster than Photoshop at 64.01 dB PSNR."
        ],
        shortcuts: [
          .init(key: "⌘O", label: "Open Any"),
          .init(key: "⇧⌘S", label: "Save As"),
          .init(key: "⌥⇧⌘W", label: "Export As"),
          .init(key: "⌥F9", label: "Actions"),
        ],
        topic: "drag-drop-formats"
      ),
      .init(
        eyebrow: "BEYOND PHOTOSHOP · FLOWCHART BUILDER, SMART LAYERS & .PHOTATO-KIT",
        icon: "sparkles.rectangle.stack",
        title: "Visual Workflow Flowcharts, Sync & Protection",
        instructions: [
          "Open Window › Workflow Flowchart… to visually build repeatable actions out of connected nodes and live Variables, complete with toggle-able Top-3 Smart Path Suggestions when you select any Output or Input port. The first time you try it, Photato offers a quick Animated Walkthrough that builds and runs a real workflow with a live variable right on your image.",
          "Export live workflows in one click to .jsx, Python, or curl, edit Non-Destructive RAW & Local AI Smart Layers, sync workspaces and brushes with Russet via portable .photato-kit packages, and stay protected with Apple Developer ID signing, automatic What's New notes, zero-pixel Diagnostics, and Crash Recovery."
        ],
        shortcuts: [
          .init(key: "Window›Flow", label: "Flowchart"),
          .init(key: "File›Export", label: ".jsx / Py / curl"),
          .init(key: ".photato-kit", label: "Cross-App Sync"),
          .init(key: "Help", label: "What's New / Diag"),
        ],
        topic: "workflow-flowchart"
      ),
    ]
    case .beginner: [
      .init(
        eyebrow: "STEP 1 · START A CANVAS",
        icon: "photo.on.rectangle.angled",
        title: "Open your first image",
        instructions: [
          "Open the bundled practice image below or press ⌘O to open one of your own photos. The dark workspace in the center is your live canvas.",
          "Press ⌘0 anytime to fit the whole photo into view, or click document tabs above the canvas to switch between open projects."
        ],
        shortcuts: [
          .init(key: "⌘O", label: "Open"),
          .init(key: "⌘N", label: "New File"),
          .init(key: "⌘0", label: "Fit Screen"),
        ],
        topic: "start"
      ),
      .init(
        eyebrow: "STEP 2 · NON-DESTRUCTIVE LAYERS",
        icon: "square.3.layers.3d",
        title: "Work on a separate layer",
        instructions: [
          "Layers stack from bottom to top in the right dock. Click the eye icon to hide or reveal a layer, and click its name to target it.",
          "Choose Layer › New › Layer (⇧⌘N), select Brush with B, and paint a few strokes. Toggle the new layer's eye to compare against your untouched original."
        ],
        shortcuts: [
          .init(key: "⇧⌘N", label: "New Layer"),
          .init(key: "⌘J", label: "Duplicate"),
          .init(key: "B", label: "Brush"),
          .init(key: "[ / ]", label: "Brush Size"),
        ],
        topic: "layers"
      ),
      .init(
        eyebrow: "STEP 3 · CROP & SELECTIONS",
        icon: "selection.pin.in.out",
        title: "Frame the image and select an area",
        instructions: [
          "Press C for Crop and drag any edge or corner handle. Press Return to commit or Escape to cancel, and use ⌘Z whenever you want to step backward.",
          "Press M and drag a marquee to isolate part of the canvas with live marching ants. Hold Shift to add, Option to subtract, and press ⌘D to deselect."
        ],
        shortcuts: [
          .init(key: "C", label: "Crop"),
          .init(key: "M", label: "Marquee"),
          .init(key: "⌘D", label: "Deselect"),
          .init(key: "⌘Z", label: "Undo"),
        ],
        topic: "selection"
      ),
      .init(
        eyebrow: "STEP 4 · TONE & MASKS",
        icon: "slider.horizontal.3",
        title: "Adjust tone without changing pixels",
        instructions: [
          "Add a Levels or Curves adjustment layer from the Adjustments panel. Drag the sliders while watching the live canvas preview, then toggle its eye to compare.",
          "Attach a layer mask to control where the adjustment appears: paint black to hide the effect and white to reveal it."
        ],
        shortcuts: [
          .init(key: "⌘L", label: "Levels"),
          .init(key: "⌘M", label: "Curves"),
          .init(key: "X", label: "Swap B/W"),
          .init(key: "D", label: "Default B/W"),
        ],
        topic: "adjust"
      ),
      .init(
        eyebrow: "STEP 5 · SAVE & SHARE",
        icon: "square.and.arrow.up",
        title: "Save your work and share a copy",
        instructions: [
          "Choose File › Save As (⇧⌘S) to keep your full layered .photato or .psd master document so you can come back and re-edit anytime.",
          "Choose File › Export As when you are ready to share a crisp PNG, JPEG, TIFF, or OpenEXR copy."
        ],
        shortcuts: [
          .init(key: "⌘S", label: "Save"),
          .init(key: "⇧⌘S", label: "Save As"),
          .init(key: "⌥⇧⌘W", label: "Export As"),
        ],
        topic: "save"
      ),
    ]
    }
  }
}

private struct PhotatoTourTrackCard: View {
  let icon: String
  let accent: Color
  let badge: String
  let title: String
  let subtitle: String
  let action: () -> Void
  @State private var hovering = false

  var body: some View {
    Button(action: action) {
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Image(systemName: icon)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(accent)
            .frame(width: 34, height: 34)
            .background(accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
              RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(accent.opacity(0.35), lineWidth: 1)
            )
          Spacer()
          Text(badge)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(accent)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(accent.opacity(0.14), in: Capsule())
        }
        Text(title)
          .font(.system(size: 15, weight: .semibold))
          .foregroundStyle(.white)
        Text(subtitle)
          .font(.system(size: 12))
          .foregroundStyle(Color(white: 0.72))
          .lineSpacing(2)
          .fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 2)
        HStack(spacing: 5) {
          Text("Start Track")
            .font(.system(size: 12, weight: .semibold))
          Image(systemName: "arrow.right")
            .font(.system(size: 10.5, weight: .bold))
        }
        .foregroundStyle(accent)
      }
      .padding(16)
      .frame(maxWidth: .infinity, minHeight: 152, alignment: .topLeading)
      .background(
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .fill(hovering ? Color(red: 0.135, green: 0.176, blue: 0.250) : Color(red: 0.106, green: 0.137, blue: 0.196))
      )
      .overlay(
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .stroke(hovering ? accent.opacity(0.85) : Color.white.opacity(0.10), lineWidth: hovering ? 1.5 : 1)
      )
      .scaleEffect(hovering ? 1.01 : 1.0)
      .animation(.easeOut(duration: 0.14), value: hovering)
    }
    .buttonStyle(.plain)
    .onHover { hovering = $0 }
  }
}

private struct PhotatoWelcomeTour: View {
  let finish: () -> Void
  let practice: () -> Void
  let help: (String) -> Void
  @State private var route: PhotatoTourRoute?
  @State private var index = 0

  private let heroImage = PhotatoSplashAssets.loadTourArtwork()
  private let studioBg = Color(red: 0.075, green: 0.098, blue: 0.145)
  private let cardBg = Color(red: 0.108, green: 0.141, blue: 0.204)
  private let spectrumBlue = Color(red: 0.192, green: 0.659, blue: 1.0)
  private let spectrumCyan = Color(red: 0.20, green: 0.82, blue: 0.76)

  private var current: PhotatoTourRoute.Page? {
    guard let pages = route?.pages, pages.indices.contains(index) else { return nil }
    return pages[index]
  }

  private var releaseText: String {
    let info = Bundle.main.infoDictionary ?? [:]
    let short = (info["CFBundleShortVersionString"] as? String) ?? "1.0.1"
    return "v\(short)"
  }

  var body: some View {
    VStack(spacing: 0) {
      heroBanner

      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          if let route, let current {
            stepProgressBar(route: route)

            VStack(alignment: .leading, spacing: 10) {
              ForEach(Array(current.instructions.enumerated()), id: \.offset) { offset, line in
                HStack(alignment: .top, spacing: 12) {
                  Text("\(offset + 1)")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(spectrumBlue)
                    .frame(width: 22, height: 22)
                    .background(spectrumBlue.opacity(0.16), in: Circle())
                    .overlay(Circle().stroke(spectrumBlue.opacity(0.35), lineWidth: 1))
                  Text(line)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color(white: 0.88))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(cardBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                  RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
              }
            }

            if !current.shortcuts.isEmpty {
              VStack(alignment: .leading, spacing: 7) {
                Text("KEY SHORTCUTS FOR THIS STEP")
                  .font(.system(size: 10, weight: .semibold))
                  .tracking(0.8)
                  .foregroundStyle(Color(white: 0.56))
                HStack(spacing: 8) {
                  ForEach(current.shortcuts, id: \.self) { tip in
                    HStack(spacing: 6) {
                      Text(tip.key)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color(red: 0.16, green: 0.21, blue: 0.30), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .overlay(
                          RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(Color.white.opacity(0.18), lineWidth: 0.8)
                        )
                      Text(tip.label)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color(white: 0.78))
                    }
                    .padding(.trailing, 4)
                  }
                  Spacer(minLength: 0)
                }
              }
              .padding(.top, 2)
            }

            HStack(spacing: 10) {
              if route == .beginner && index == 0 {
                Button(action: practice) {
                  Label("Open Practice Image", systemImage: "photo.badge.plus")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Color(red: 0.08, green: 0.48, blue: 0.92), in: Capsule())
                }
                .buttonStyle(.plain)
              }
              Button {
                help(current.topic)
              } label: {
                Label("Read Help for This Step", systemImage: "book.closed")
                  .font(.system(size: 12, weight: .medium))
                  .foregroundStyle(spectrumBlue)
                  .padding(.horizontal, 12)
                  .padding(.vertical, 6)
                  .background(spectrumBlue.opacity(0.12), in: Capsule())
                  .overlay(Capsule().stroke(spectrumBlue.opacity(0.32), lineWidth: 1))
              }
              .buttonStyle(.plain)
            }
          } else {
            HStack(spacing: 14) {
              PhotatoTourTrackCard(
                icon: "wand.and.stars",
                accent: spectrumBlue,
                badge: "4 STEPS",
                title: "Coming from Photoshop",
                subtitle: "Jump straight to familiar tools, stylus dynamics, PSD/PSB/.atn compatibility, Live Macro export, RAW/AI Smart Layers, and .photato-kit sync."
              ) {
                route = .switching
                index = 0
              }
              PhotatoTourTrackCard(
                icon: "paintbrush.pointed",
                accent: spectrumCyan,
                badge: "5 STEPS",
                title: "Guide Me Through an Edit",
                subtitle: "Walk through a complete first project: open a practice photo, layer, mask, adjust tone, and export."
              ) {
                route = .beginner
                index = 0
              }
            }

            HStack(spacing: 10) {
              highlightPill(icon: "cpu", text: "Metal GPU + 99% PS 27.2 Parity")
              highlightPill(icon: "cursorarrow.click.2", text: "65 Tools & 60 fps Marching Ants")
              highlightPill(icon: "lock.open", text: "Free & Open Source")
            }
            .padding(.top, 2)
          }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
      }

      Rectangle()
        .fill(Color.white.opacity(0.09))
        .frame(height: 1)

      HStack(spacing: 10) {
        Button("Skip Tour", action: finish)
          .buttonStyle(.plain)
          .font(.system(size: 12.5, weight: .medium))
          .foregroundStyle(Color(white: 0.65))
          .keyboardShortcut(.cancelAction)

        if route != nil {
          Button("Choose Track") {
            route = nil
            index = 0
          }
          .buttonStyle(.plain)
          .font(.system(size: 12, weight: .medium))
          .foregroundStyle(spectrumBlue.opacity(0.9))
          .padding(.leading, 8)
        }

        Spacer()

        if let route {
          Button {
            if index == 0 { self.route = nil } else { index -= 1 }
          } label: {
            Text("Back")
              .font(.system(size: 12.5, weight: .medium))
              .foregroundStyle(.white)
              .padding(.horizontal, 14)
              .padding(.vertical, 6)
              .background(Color.white.opacity(0.10), in: Capsule())
              .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))
          }
          .buttonStyle(.plain)

          if index + 1 < route.pages.count {
            Button {
              index += 1
            } label: {
              HStack(spacing: 5) {
                Text("Next")
                Image(systemName: "arrow.right")
                  .font(.system(size: 10.5, weight: .bold))
              }
              .font(.system(size: 12.5, weight: .semibold))
              .foregroundStyle(.white)
              .padding(.horizontal, 16)
              .padding(.vertical, 6)
              .background(Color(red: 0.08, green: 0.48, blue: 0.92), in: Capsule())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
          } else {
            Button(action: finish) {
              Text("Start Editing")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .padding(.vertical, 6)
                .background(Color(red: 0.08, green: 0.48, blue: 0.92), in: Capsule())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
          }
        }
      }
      .padding(.horizontal, 22)
      .padding(.vertical, 13)
      .background(Color(red: 0.055, green: 0.072, blue: 0.110))
    }
    .background(studioBg)
    .preferredColorScheme(.dark)
    .frame(minWidth: 680, idealWidth: 720, minHeight: 540, idealHeight: 575)
  }

  private var heroBanner: some View {
    ZStack(alignment: .bottomLeading) {
      if let heroImage {
        Image(nsImage: heroImage)
          .resizable()
          .interpolation(.high)
          .aspectRatio(contentMode: .fill)
          .frame(height: 238)
          .clipped()
      } else {
        LinearGradient(
          colors: [Color(red: 0.06, green: 0.12, blue: 0.24), studioBg],
          startPoint: .topLeading,
          endPoint: .bottomTrailing
        )
        .frame(height: 238)
      }

      // Smooth bottom scrim blending artwork cleanly into studio body
      LinearGradient(
        stops: [
          .init(color: Color.black.opacity(0.22), location: 0.0),
          .init(color: Color.clear, location: 0.34),
          .init(color: studioBg.opacity(0.68), location: 0.72),
          .init(color: studioBg, location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
      )
      .frame(height: 238)

      // Top-right branded version / track pill
      VStack {
        HStack {
          Spacer()
          HStack(spacing: 6) {
            Text("Pt")
              .font(.system(size: 10.5, weight: .bold, design: .rounded))
              .foregroundStyle(spectrumBlue)
              .padding(.horizontal, 5)
              .padding(.vertical, 2)
              .background(Color(red: 0.0, green: 0.12, blue: 0.22), in: RoundedRectangle(cornerRadius: 4))
              .overlay(RoundedRectangle(cornerRadius: 4).stroke(spectrumBlue.opacity(0.6), lineWidth: 0.8))
            Text(route.map { "\($0.badgeTitle) · Step \(index + 1) of \($0.pages.count)" } ?? "Photato \(releaseText) · Welcome Tour")
              .font(.system(size: 11, weight: .semibold))
              .foregroundStyle(.white.opacity(0.92))
          }
          .padding(.horizontal, 10)
          .padding(.vertical, 5)
          .background(.ultraThinMaterial, in: Capsule())
          .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 0.8))
        }
        .padding(.top, 14)
        .padding(.trailing, 16)
        Spacer()
      }
      .frame(height: 238)

      // Bottom-left title overlay
      VStack(alignment: .leading, spacing: 4) {
        if let current {
          HStack(spacing: 6) {
            Image(systemName: current.icon)
              .font(.system(size: 11, weight: .bold))
              .foregroundStyle(spectrumBlue)
            Text(current.eyebrow)
              .font(.system(size: 10.5, weight: .bold))
              .tracking(1.1)
              .foregroundStyle(spectrumBlue)
          }
          Text(current.title)
            .font(.system(size: 24, weight: .bold))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.45), radius: 6, y: 2)
            .accessibilityAddTraits(.isHeader)
        } else {
          Text("WELCOME TO PHOTATO")
            .font(.system(size: 10.5, weight: .bold))
            .tracking(1.2)
            .foregroundStyle(spectrumBlue)
          Text("Your Native macOS Studio Awaits")
            .font(.system(size: 25, weight: .bold))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.45), radius: 6, y: 2)
            .accessibilityAddTraits(.isHeader)
          Text("Pick a quick track below: switch seamlessly from Photoshop or walk through a first edit.")
            .font(.system(size: 12.5))
            .foregroundStyle(Color(white: 0.82))
        }
      }
      .padding(.horizontal, 24)
      .padding(.bottom, 12)
    }
    .frame(height: 238)
    .clipped()
  }

  private func stepProgressBar(route: PhotatoTourRoute) -> some View {
    HStack(spacing: 6) {
      ForEach(Array(route.pages.enumerated()), id: \.offset) { stepIdx, page in
        Button {
          index = stepIdx
        } label: {
          HStack(spacing: 5) {
            Circle()
              .fill(stepIdx <= index ? spectrumBlue : Color.white.opacity(0.22))
              .frame(width: 7, height: 7)
            if stepIdx == index {
              Text("\(stepIdx + 1). \(page.title)")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
            } else {
              Text("\(stepIdx + 1)")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(stepIdx < index ? Color(white: 0.82) : Color(white: 0.50))
            }
          }
          .padding(.horizontal, stepIdx == index ? 10 : 8)
          .padding(.vertical, 4)
          .background(
            stepIdx == index ? spectrumBlue.opacity(0.22) : Color.white.opacity(0.06),
            in: Capsule()
          )
          .overlay(
            Capsule().stroke(stepIdx == index ? spectrumBlue.opacity(0.65) : Color.white.opacity(0.08), lineWidth: 1)
          )
        }
        .buttonStyle(.plain)
      }
      Spacer(minLength: 0)
    }
  }

  private func highlightPill(icon: String, text: String) -> some View {
    HStack(spacing: 6) {
      Image(systemName: icon)
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(spectrumBlue)
      Text(text)
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(Color(white: 0.78))
        .lineLimit(1)
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 6)
    .frame(maxWidth: .infinity)
    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 8, style: .continuous)
        .stroke(Color.white.opacity(0.08), lineWidth: 1)
    )
  }
}

@MainActor extension AppDelegate {
  private static var tourCompletionKey: String { "photato.welcomeTour.completed" }

  func showWelcomeTourIfNeeded() {
    guard welcomeTourDefaults?.bool(forKey: Self.tourCompletionKey) == false else { return }
    showWelcomeTour()
  }

  @objc func showWelcomeTour() {
    if welcomeTourWindow?.window?.isVisible == true {
      welcomeTourWindow?.window?.makeKeyAndOrderFront(nil)
      return
    }
    let host = NSHostingController(rootView: PhotatoWelcomeTour(
      finish: { [weak self] in
        self?.welcomeTourDefaults?.set(true, forKey: Self.tourCompletionKey)
        self?.welcomeTourWindow?.close()
      },
      practice: { [weak self] in
        guard let self, self.controller.documentWindows.canChangeDocument, NSApp.modalWindow == nil else { return }
        do { try self.controller.showDemo() } catch { NSApp.presentError(error) }
      },
      help: { [weak self] id in self?.showPhotatoHelp(topic: id) }
    ))
    let window = PhotatoWindow(contentViewController: host)
    window.title = "Welcome to Photato"
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.identifier = NSUserInterfaceItemIdentifier("photato.welcome")
    window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
    window.appearance = NSAppearance(named: .darkAqua)
    window.backgroundColor = NSColor(srgbRed: 0.075, green: 0.098, blue: 0.145, alpha: 1.0)
    window.isMovableByWindowBackground = true
    window.isReleasedWhenClosed = false
    window.setContentSize(NSSize(width: 720, height: 575))
    window.center()
    let controller = NSWindowController(window: window)
    welcomeTourWindow = controller
    controller.showWindow(nil)
    controller.window?.makeKeyAndOrderFront(nil)
  }

  @objc func help() { showPhotatoHelp() }

  @objc func showPortStatusHelp() { showPhotatoHelp(topic: "switching") }

  func showPhotatoHelp(topic: String? = nil) {
    if topic == nil, helpWindow?.window?.isVisible == true {
      helpWindow?.window?.makeKeyAndOrderFront(nil)
      return
    }
    let reference = PhotatoHelpContent.reference(in: NSApp.mainMenu)
    let view = PhotatoHelpBrowser(topics: PhotatoHelpContent.topics + reference,
      showTour: { [weak self] in self?.showWelcomeTour() },
      startLesson: { [weak self] id in self?.launchHelpLesson(id) == true },
      showCommand: { [weak self] path in self?.highlightHelpCommand(path) == true },
      selection: topic ?? "start")
    helpWindow?.close()
    let controller = makeLearningWindow(title: "Photato Help", identifier: "photato.help",
      size: NSSize(width: 860, height: 600), content: view)
    helpWindow = controller
    controller.showWindow(nil)
    controller.window?.makeKeyAndOrderFront(nil)
  }

  private func makeLearningWindow<Content: View>(title: String, identifier: String, size: NSSize,
    content: Content) -> NSWindowController
  {
    let window = NSWindow(contentViewController: NSHostingController(rootView: content))
    window.title = title
    window.identifier = NSUserInterfaceItemIdentifier(identifier)
    window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
    window.isReleasedWhenClosed = false
    window.setContentSize(size)
    if !window.setFrameUsingName(identifier) { window.center() }
    window.setFrameAutosaveName(identifier)
    return NSWindowController(window: window)
  }

  private func launchHelpLesson(_ id: String) -> Bool {
    guard let lesson = WorkflowGuideContent.lessons.first(where: { $0.id == id }),
      let store = controller.documentWindows.activeDocument?.store,
      controller.documentWindows.current?.window?.attachedSheet == nil, NSApp.modalWindow == nil,
      WorkflowGuideContent.isEligible(lesson, in: .capture(store))
    else { return false }
    controller.documentWindows.current?.window?.makeKeyAndOrderFront(nil)
    setWorkflowGuideVisible(true)
    workflowGuideWindow?.window?.orderFront(nil)
    return workflowGuideWindow?.model.start(lesson) == true
  }

  private func highlightHelpCommand(_ path: String) -> Bool {
    guard let window = controller.documentWindows.current?.window, window.attachedSheet == nil,
      NSApp.modalWindow == nil
    else { return false }
    return controller.workflowGuideHighlighter.show(.menu(path))
  }
}
