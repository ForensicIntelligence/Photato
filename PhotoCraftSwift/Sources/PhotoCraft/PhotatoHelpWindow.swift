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

  struct Page {
    let title: String
    let instructions: [String]
    let topic: String
  }

  var pages: [Page] {
    switch self {
    case .switching: [
      .init(title: "Find the controls you know", instructions: [
        "Tools are on the left. The options above the canvas follow the tool you select. Layers, Channels, Paths and Properties dock on the right.",
        "Use Window to open a panel or switch workspaces, and right-click a tool to see its group."
      ], topic: "workspace"),
      .init(title: "Try familiar shortcuts & Adobe modifiers", instructions: [
        "Use V for Move, M for Marquee, B for Brush, G for Gradient, T for Type, and C for Crop. Every tool cursor updates immediately on hover and fires on the first click.",
        "Hold Space to pan, Space+⌘ to Scrubby Zoom, Option while brushing for Eyedropper, [ / ] for brush size, ⇧[ / ⇧] for hardness, ⌥Delete / ⌘Delete to fill, ⌘T for Free Transform, ⌘0 to fit, and ⌘Z to undo."
      ], topic: "photoshop-feel"),
      .init(title: "Bring over PSDs, PSBs & Adobe .atn Actions", instructions: [
        "Open a copy of a PSD, PSB, or Camera RAW file with ⌘O, or run Photoshop .atn actions directly from Window › Actions › Play .atn….",
        "Save a .photato copy for native editing across both Photato (macOS) and Russet (macOS, Windows & Linux), or export PSD/PNG/TIFF/EXR."
      ], topic: "adobe-atn"),
    ]
    case .beginner: [
      .init(title: "Open your first image", instructions: [
        "Open the practice image below or press ⌘O to choose one of your own. The large area in the center is the canvas.",
        "Press ⌘0 to fit the image. Use the document tab above the canvas to return to it."
      ], topic: "start"),
      .init(title: "Work on a separate layer", instructions: [
        "Layers stack from bottom to top. Click the eye to hide a layer and click its name to select it.",
        "Choose Layer › New › Layer, select Brush with B, and make a few strokes. Turn off the new layer to see the original image again."
      ], topic: "layers"),
      .init(title: "Frame the image and select an area", instructions: [
        "Press C for Crop and drag an edge. Press Return to apply or Escape to cancel. Use ⌘Z to undo an edit.",
        "Press M and drag a rectangle. Edits that support selections now affect the chosen area. Press ⌘D to deselect."
      ], topic: "selection"),
      .init(title: "Change tone without painting over pixels", instructions: [
        "Use a Levels adjustment from Adjustments. Drag a control until you see the tonal change, then switch the adjustment’s eye off and on to compare.",
        "Use a layer mask to limit where an effect appears. Black hides the effect and white reveals it."
      ], topic: "adjust"),
      .init(title: "Save your work and share a copy", instructions: [
        "Use File › Save As to keep your editable .photato document. Give the practice project a new name.",
        "Use File › Export to create a PNG or JPEG copy. Keep your editable file for later changes."
      ], topic: "save"),
    ]
    }
  }
}

private struct PhotatoWelcomeTour: View {
  let finish: () -> Void
  let practice: () -> Void
  let help: (String) -> Void
  @State private var route: PhotatoTourRoute?
  @State private var index = 0

  private var current: PhotatoTourRoute.Page? {
    guard let pages = route?.pages, pages.indices.contains(index) else { return nil }
    return pages[index]
  }

  var body: some View {
    VStack(spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: 18) {
          if let route, let current {
            Text("Step \(index + 1) of \(route.pages.count)").foregroundStyle(.secondary)
            Text(current.title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            ForEach(current.instructions, id: \.self) { Text($0) }
            if route == .beginner && index == 0 { Button("Open Practice Image", action: practice) }
            Button("Read Help for This Step") { help(current.topic) }.buttonStyle(.link)
          } else {
            Image(nsImage: NSApp.applicationIconImage)
              .resizable().interpolation(.high).frame(width: 64, height: 64).accessibilityHidden(true)
            Text("Welcome to Photato").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            Text("Are you coming from Photoshop?")
            VStack(alignment: .leading, spacing: 12) {
              Button("Yes, I use Photoshop") { route = .switching; index = 0 }
                .help("See where familiar tools, shortcuts and file workflows are.")
              Button("No, guide me through an edit") { route = .beginner; index = 0 }
                .help("Work through a first editing project, from opening an image to saving a copy.")
            }
          }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      Divider()
      HStack {
        Button("Skip Tour", action: finish)
        Spacer()
        if let route {
          Button("Back") {
            if index == 0 { self.route = nil } else { index -= 1 }
          }
          if index + 1 < route.pages.count {
            Button("Next") { index += 1 }.keyboardShortcut(.defaultAction)
          } else {
            Button("Done", action: finish).keyboardShortcut(.defaultAction)
          }
        }
      }.padding(14)
    }.frame(minWidth: 480, minHeight: 345)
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
    let controller = makeLearningWindow(title: "Welcome to Photato", identifier: "photato.welcome",
      size: NSSize(width: 535, height: 420), content: PhotatoWelcomeTour(
        finish: { [weak self] in
          self?.welcomeTourDefaults?.set(true, forKey: Self.tourCompletionKey)
          self?.welcomeTourWindow?.close()
        },
        practice: { [weak self] in
          guard let self, self.controller.documentWindows.canChangeDocument, NSApp.modalWindow == nil else { return }
          do { try self.controller.showDemo() } catch { NSApp.presentError(error) }
        }, help: { [weak self] id in self?.showPhotatoHelp(topic: id) }))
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
