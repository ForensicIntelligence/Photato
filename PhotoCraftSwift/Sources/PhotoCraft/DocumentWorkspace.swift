import AppKit
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// A native window owns the tab presentation; every tab retains its own NSDocument lifecycle.
@MainActor @Observable final class DocumentWorkspace {
  var documents: [CraftNSDocument] = []
  var activeDocument: CraftNSDocument?
  let floating: Bool
  var screenMode = DocumentScreenMode.standard
  var dockDropHighlighted = false
  init(floating: Bool = false) { self.floating = floating }
  var revision = 0
  @ObservationIgnored weak var owner: DocumentWindows?
  @ObservationIgnored weak var controller: DocumentWorkspaceController?

  func select(_ document: CraftNSDocument) {
    guard documents.contains(where: { $0 === document }), controller?.window?.attachedSheet == nil
    else { return }
    guard owner?.activate(document) != false else { return }
    activeDocument = document
    controller?.updateDocumentPresentation()
    if controller?.window?.isMiniaturized == true { controller?.window?.deminiaturize(nil) }
    controller?.window?.makeKeyAndOrderFront(nil)
  }

  func cycle(backwards: Bool) {
    guard documents.count > 1, let activeDocument,
      let index = documents.firstIndex(where: { $0 === activeDocument })
    else { return }
    select(documents[(index + (backwards ? documents.count - 1 : 1)) % documents.count])
  }
}

enum DocumentScreenMode: Int, CaseIterable {
  case standard, withMenuBar, canvasOnly

  func next(backwards: Bool) -> Self {
    let count = Self.allCases.count
    return Self(rawValue: (rawValue + (backwards ? count - 1 : 1)) % count)!
  }
}

@MainActor final class DocumentWorkspaceWindow: PhotatoWindow {
  override var canBecomeKey: Bool {
    super.canBecomeKey || (windowController as? DocumentWorkspaceController)
      .map { $0.workspace.screenMode != .standard } == true
  }

  override var canBecomeMain: Bool {
    if let group = windowController as? DocumentWorkspaceController,
      !group.workspace.floating,
      group.workspace.owner?.current?.workspace.floating == true { return false }
    return super.canBecomeMain || (windowController as? DocumentWorkspaceController)
      .map { $0.workspace.screenMode != .standard } == true
  }
  override func sendEvent(_ event: NSEvent) {
    let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
    if event.type == .keyDown, event.keyCode == 48,
      modifiers == [.control] || modifiers == [.control, .shift], attachedSheet == nil,
      let host = windowController as? DocumentWorkspaceController
    {
      host.workspace.owner?.cycle(backwards: modifiers.contains(.shift))
      return
    }
    if event.type == .keyDown, !event.isARepeat, attachedSheet == nil, NSApp.modalWindow == nil,
      !(firstResponder is NSTextView), !(firstResponder is NSTextField),
      let host = windowController as? DocumentWorkspaceController,
      let owner = host.workspace.owner, let presenter = owner.current, owner.canChangeDocument {
      if event.charactersIgnoringModifiers?.lowercased() == "f",
        modifiers.isEmpty || modifiers == [.shift] {
        owner.setScreenMode(presenter.workspace.screenMode.next(backwards: modifiers.contains(.shift)))
        return
      }
      if event.keyCode == 53, presenter.workspace.screenMode != .standard {
        owner.setScreenMode(.standard)
        return
      }
    }
    if event.type == .keyDown, attachedSheet == nil, NSApp.modalWindow == nil,
      firstResponder === self || firstResponder is CraftCanvas,
      let host = windowController as? DocumentWorkspaceController,
      let document = host.componentShortcutDocument,
      document.store.handleComponentShortcut(event)
    {
      return
    }
    // A click in the common panels must keep keyboard canvas actions on the active document.
    // Text fields and other native controls retain their ordinary responder-chain behavior.
    if event.type == .keyDown || event.type == .keyUp || event.type == .flagsChanged,
      let host = windowController as? DocumentWorkspaceController, !host.workspace.floating,
      firstResponder === self || firstResponder is CraftCanvas || event.type == .flagsChanged,
      let active = host.workspace.owner?.current?.window, active !== self
    {
      active.sendEvent(event)
      if event.type != .flagsChanged { return }
    }
    // Clicking ANYWHERE on a floating document window (canvas OR titlebar) immediately promotes
    // it above sibling floating child windows and makes it key so users never have to hunt for
    // the titlebar to bring a background floating image to the front.
    if (event.type == .leftMouseDown || event.type == .rightMouseDown),
      let host = windowController as? DocumentWorkspaceController,
      host.workspace.floating, host.workspace.screenMode == .standard
    {
      let contentHeight = contentView?.frame.height ?? 0
      if event.type == .leftMouseDown && event.locationInWindow.y >= contentHeight && event.locationInWindow.x >= 72 {
        parent?.removeChildWindow(self)
        host.beginTitlebarDrag()
      } else {
        if let parent = self.parent, parent.childWindows?.last !== self {
          parent.removeChildWindow(self)
          parent.addChildWindow(self, ordered: .above)
        }
        if !self.isKeyWindow {
          self.makeKeyAndOrderFront(nil)
        }
      }
    }
    super.sendEvent(event)
    if event.type == .leftMouseUp,
      let host = windowController as? DocumentWorkspaceController,
      host.workspace.floating, host.isDraggingTitlebar
    {
      host.endTitlebarDrag()
    }
    if [.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp,
        .otherMouseDown, .otherMouseUp].contains(event.type),
      let host = windowController as? DocumentWorkspaceController, !host.workspace.floating {
      host.workspace.owner?.keepFloatingDocumentAboveFrame()
      // AppKit and SwiftUI may finish window ordering after the responder returns.
      DispatchQueue.main.async { [weak host] in host?.workspace.owner?.keepFloatingDocumentAboveFrame() }
    }
  }

  override func miniaturize(_ sender: Any?) {
    if let host = windowController as? DocumentWorkspaceController, host.workspace.floating {
      parent?.removeChildWindow(self)
    }
    super.miniaturize(sender)
  }

  override func deminiaturize(_ sender: Any?) {
    super.deminiaturize(sender)
    if let host = windowController as? DocumentWorkspaceController, host.workspace.floating {
      DispatchQueue.main.async { [weak host] in
        host?.workspace.owner?.keepFloatingDocumentAboveFrame()
      }
    }
  }
}

@MainActor final class DocumentWorkspaceController: NSWindowController, NSWindowDelegate {
  let workspace: DocumentWorkspace
  private struct WindowedPresentation {
    let frame: CGRect
    let style: NSWindow.StyleMask
    let appOptions: NSApplication.PresentationOptions
    let zoom: Double
    let pan: CGSize
  }
  private var windowedPresentation: WindowedPresentation?
  private var dockMouseUpMonitor: Any?
  private var dragEndMonitor: Any?
  var isDraggingTitlebar = false
  var suppressDockUntilExit = false

  isolated deinit {
    if let monitor = dockMouseUpMonitor {
      NSEvent.removeMonitor(monitor)
    }
    if let monitor = dragEndMonitor {
      NSEvent.removeMonitor(monitor)
    }
  }

  func beginTitlebarDrag(suppressDockUntilExit: Bool = false) {
    isDraggingTitlebar = true
    self.suppressDockUntilExit = suppressDockUntilExit
    // Keep detached floating window above the workspace frame during WindowServer drag so it can never slip behind.
    if workspace.floating, let w = window {
      w.level = .floating
      w.orderFront(nil)
    }
    if dragEndMonitor == nil {
      dragEndMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseUp) { [weak self] event in
        Task { @MainActor [weak self] in
          self?.endTitlebarDrag()
        }
        return event
      }
    }
  }

  func endTitlebarDrag() {
    if let monitor = dragEndMonitor {
      NSEvent.removeMonitor(monitor)
      dragEndMonitor = nil
    }
    let wasDragging = isDraggingTitlebar
    isDraggingTitlebar = false
    suppressDockUntilExit = false
    if workspace.floating, let w = window, w.level != .normal {
      w.level = .normal
    }
    let shouldDock = workspace.owner?.applicationFrame?.workspace.dockDropHighlighted == true
    clearDockMonitor()
    if shouldDock, let doc = workspace.activeDocument {
      workspace.owner?.dock(doc)
    } else if wasDragging {
      workspace.owner?.keepFloatingDocumentAboveFrame()
    }
  }

  func clearDockMonitor() {
    if let monitor = dockMouseUpMonitor {
      NSEvent.removeMonitor(monitor)
      dockMouseUpMonitor = nil
    }
    workspace.owner?.applicationFrame?.workspace.dockDropHighlighted = false
  }

  init(workspace: DocumentWorkspace) {
    self.workspace = workspace
    let window = DocumentWorkspaceWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1380, height: 920),
      styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false
    )
    window.minSize =
      workspace.floating ? NSSize(width: 100, height: 100) : NSSize(width: 1000, height: 650)
    window.isReleasedWhenClosed = false
    // SwiftUI adds and replaces native fields after the window's initial layout.
    window.autorecalculatesKeyViewLoop = true
    window.registerForDraggedTypes([PanelDockPayload.type])
    window.tabbingMode = .disallowed
    window.titlebarAppearsTransparent = true
    window.appearance = NSAppearance(named: .darkAqua)
    window.backgroundColor = NSColor(calibratedWhite: 0.32, alpha: 1)
    super.init(window: window)
    workspace.controller = self
    window.delegate = self
    let host = NSHostingView(rootView: DocumentWorkspaceRoot(workspace: workspace))
    // Empty-to-document transitions must not replace the user's window size with intrinsic sizing.
    host.sizingOptions = []
    if let owner = workspace.owner {
      window.contentView = PanelTearOffContainer(content: host, coordinator: owner.panelDragging)
    } else {
      window.contentView = host
    }
    if !workspace.floating {
      let frameKey = "PhotatoMainWorkspaceFrame"
      let restored = window.setFrameUsingName(frameKey)
      window.setFrameAutosaveName(frameKey)
      if !restored {
        if let visible = NSScreen.main?.visibleFrame {
          window.setFrame(visible, display: false)
        } else {
          window.center()
        }
      }
      if UserDefaults.standard.bool(forKey: "Photato.MainWindowWasFullScreen") {
        DispatchQueue.main.async { [weak window] in
          guard let window, window.isVisible, !window.styleMask.contains(.fullScreen) else { return }
          window.toggleFullScreen(nil)
        }
      }
    } else {
      window.center()
    }
  }

  func windowDidEnterFullScreen(_ notification: Notification) {
    if !workspace.floating {
      UserDefaults.standard.set(true, forKey: "Photato.MainWindowWasFullScreen")
    }
  }

  func windowDidExitFullScreen(_ notification: Notification) {
    if !workspace.floating {
      UserDefaults.standard.set(false, forKey: "Photato.MainWindowWasFullScreen")
    }
  }

  required init?(coder: NSCoder) { nil }

  var componentShortcutDocument: CraftNSDocument? {
    if workspace.floating {
      guard let document = workspace.activeDocument,
        workspace.owner?.activeDocument === document else { return nil }
      return document
    }
    return workspace.owner?.activeDocument ?? workspace.activeDocument
  }

  func updateDocumentPresentation() {
    let document = workspace.activeDocument
    window?.title = document?.photatoWindowTitle ?? "Photato"
    window?.representedURL = document?.fileURL
    window?.isDocumentEdited = document?.isDocumentEdited ?? false
    workspace.revision &+= 1
  }

  func windowDidBecomeKey(_ notification: Notification) {
    if workspace.floating, let document = workspace.activeDocument {
      _ = workspace.owner?.activate(document)
    } else {
      workspace.owner?.keepFloatingDocumentAboveFrame()
    }
  }

  func setScreenMode(_ mode: DocumentScreenMode, showing store: EditorStore) {
    guard let window, mode != workspace.screenMode, !window.styleMask.contains(.fullScreen) else { return }
    if mode == .standard {
      guard let previous = windowedPresentation else { return }
      workspace.screenMode = .standard
      window.styleMask = previous.style
      window.setFrame(previous.frame, display: true)
      NSApp.presentationOptions = previous.appOptions
      store.setZoom(previous.zoom, center: true, resizeFloatingWindow: false)
      store.pan = previous.pan
      windowedPresentation = nil
    } else {
      guard let screen = window.screen ?? NSScreen.main else { return }
      if windowedPresentation == nil {
        windowedPresentation = WindowedPresentation(frame: window.frame, style: window.styleMask,
          appOptions: NSApp.presentationOptions, zoom: store.effectiveZoom, pan: store.pan)
      }
      workspace.screenMode = mode
      window.parent?.removeChildWindow(window)
      window.styleMask = [.borderless]
      let target = mode == .canvasOnly ? screen.frame : screen.visibleFrame
      NSApp.presentationOptions = mode == .canvasOnly ? [.autoHideDock, .autoHideMenuBar] : [.autoHideDock]
      window.setFrame(target, display: true)
      let viewport = CanvasViewport(documentSize: CGSize(width: store.document.width, height: store.document.height),
        size: target.size, backingScale: window.backingScaleFactor, zoom: 0, pan: .zero)
      store.setZoom(viewport.fitZoom, center: true, resizeFloatingWindow: false)
    }
    window.makeKeyAndOrderFront(nil)
  }

  func windowDidBecomeMain(_ notification: Notification) {
    workspace.owner?.keepFloatingDocumentAboveFrame()
  }

  func windowWillBeginSheet(_ notification: Notification) {
    workspace.owner?.sheetStateDidChange(in: self)
  }

  func windowDidEndSheet(_ notification: Notification) {
    workspace.owner?.sheetStateDidChange(in: self)
  }

  func windowDidMove(_ notification: Notification) {
    guard workspace.floating, workspace.screenMode == .standard,
      let owner = workspace.owner, owner.canChangeDocument,
      let frameWorkspace = owner.applicationFrame?.workspace
    else { return }
    let leftDown = (NSEvent.pressedMouseButtons & 1) != 0
    guard leftDown else {
      endTitlebarDrag()
      return
    }
    let mouse = NSEvent.mouseLocation
    let inZone = owner.masterDockZoneScreenRect()?.contains(mouse) == true
    if suppressDockUntilExit {
      if !inZone {
        suppressDockUntilExit = false
      } else {
        return
      }
    }
    if frameWorkspace.dockDropHighlighted != inZone {
      frameWorkspace.dockDropHighlighted = inZone
    }
    if inZone, dockMouseUpMonitor == nil {
      dockMouseUpMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseUp) { [weak self] event in
        guard let self else { return event }
        let shouldDock = self.workspace.owner?.applicationFrame?.workspace.dockDropHighlighted == true
        self.endTitlebarDrag()
        if shouldDock, let doc = self.workspace.activeDocument {
          self.workspace.owner?.dock(doc)
        }
        return event
      }
    }
  }

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    guard let owner = workspace.owner else { return true }
    owner.closeGroup(self)
    return false
  }
}

private struct DocumentWorkspaceRoot: View {
  @Bindable var workspace: DocumentWorkspace
  var body: some View {
    if workspace.screenMode != .standard,
      let document = workspace.activeDocument ?? workspace.owner?.activeDocument {
      WorkspaceView(store: document.store, workspace: workspace).documentPresentations(
        DocumentSurfaceView(store: document.store, compact: true, screenMode: workspace.screenMode) {
          workspace.owner?.activate(document) ?? true
        })
    } else if workspace.floating {
      if let document = workspace.activeDocument {
        WorkspaceView(store: document.store, workspace: workspace).documentPresentations(
          DocumentSurfaceView(
            store: document.store, compact: true,
            isActive: workspace.owner?.activeDocument === document
          ) {
            workspace.owner?.activate(document) ?? true
          }
        )
      } else {
        Color(white: 0.245)
      }
    } else if let document = workspace.owner?.activeDocument ?? workspace.activeDocument {
      WorkspaceView(store: document.store, workspace: workspace)
    } else {
      PhotatoHomeScreenView()
    }
  }
}

/// Photoshop 2026 Home Screen for Photato: top bar (`Ph` badge + Search), left sidebar
/// (`New file` blue pill, `Open`, `Home`), centered `Welcome to Photato`, dashed file
/// drop zone with live drag-and-drop, and Recent files strip.
private struct PhotatoHomeScreenView: View {
  @State private var isDropTargeted = false

  private var recentURLs: [URL] {
    Array(NSDocumentController.shared.recentDocumentURLs.prefix(8))
  }

  var body: some View {
    VStack(spacing: 0) {
      // Top header bar (#262626)
      HStack {
        Text("Ph")
          .font(.system(size: 13, weight: .bold))
          .foregroundStyle(Color(red: 0.192, green: 0.659, blue: 1.0))
          .frame(width: 28, height: 28)
          .background(Color(red: 0.0, green: 0.118, blue: 0.212), in: RoundedRectangle(cornerRadius: 5))
          .overlay(
            RoundedRectangle(cornerRadius: 5)
              .stroke(Color(red: 0.192, green: 0.659, blue: 1.0), lineWidth: 1.5)
          )
        Spacer()
        Button {
          NSApp.sendAction(#selector(AppDelegate.help), to: nil, from: nil)
        } label: {
          Image(systemName: "magnifyingglass")
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Color(white: 0.78))
        }
        .buttonStyle(.plain)
        .help("Search Photato Help & Commands")
      }
      .padding(.horizontal, 14)
      .frame(height: 44)
      .background(Color(white: 0.149))
      .overlay(alignment: .bottom) {
        Rectangle().fill(Color(white: 0.08)).frame(height: 1)
      }

      HStack(spacing: 0) {
        // Left Sidebar (#1C1C1C)
        VStack(alignment: .leading, spacing: 10) {
          Button {
            NSApp.sendAction(#selector(AppDelegate.newFile), to: nil, from: nil)
          } label: {
            Text("New file")
              .font(.system(size: 12.5, weight: .semibold))
              .foregroundStyle(.white)
              .padding(.horizontal, 18)
              .frame(height: 30)
              .background(Color(red: 0.078, green: 0.451, blue: 0.902), in: Capsule())
          }
          .buttonStyle(.plain)
          .padding(.top, 26)

          Button {
            NSApp.sendAction(#selector(AppDelegate.openFile), to: nil, from: nil)
          } label: {
            Text("Open")
              .font(.system(size: 12.5, weight: .semibold))
              .foregroundStyle(Color(white: 0.88))
              .padding(.horizontal, 10)
              .frame(height: 26, alignment: .leading)
          }
          .buttonStyle(.plain)

          Rectangle()
            .fill(Color(white: 0.20))
            .frame(height: 1)
            .padding(.vertical, 6)

          HStack(spacing: 8) {
            Rectangle()
              .fill(Color.white)
              .frame(width: 2.5, height: 16)
            Image(systemName: "house.fill")
              .font(.system(size: 12))
              .foregroundStyle(.white)
            Text("Home")
              .font(.system(size: 12.5, weight: .semibold))
              .foregroundStyle(.white)
          }

          Spacer()
        }
        .padding(.horizontal, 16)
        .frame(width: 176, alignment: .topLeading)
        .background(Color(white: 0.110))

        // Main Content Area (#1E1E1E)
        VStack(spacing: 22) {
          Text("Welcome to Photato")
            .font(.system(size: 22, weight: .regular))
            .foregroundStyle(Color(white: 0.90))
            .padding(.top, 42)

          // Large dashed drag-and-drop file zone
          VStack(spacing: 10) {
            Canvas { ctx, size in
              let cx = size.width * 0.5
              let cy = size.height * 0.44
              let col = isDropTargeted
                ? Color(red: 0.32, green: 0.66, blue: 1.0)
                : Color(white: 0.62)
              // Stacked top card edges
              var back = Path()
              back.move(to: CGPoint(x: cx - 22, y: cy - 22))
              back.addLine(to: CGPoint(x: cx + 22, y: cy - 22))
              back.move(to: CGPoint(x: cx - 16, y: cy - 28))
              back.addLine(to: CGPoint(x: cx + 16, y: cy - 28))
              ctx.stroke(back, with: .color(col), lineWidth: 1.5)
              // Front photo frame
              let frame = Path(
                roundedRect: CGRect(x: cx - 30, y: cy - 16, width: 60, height: 42),
                cornerRadius: 2
              )
              ctx.stroke(frame, with: .color(col), lineWidth: 1.6)
              // Sun + mountains
              let sun = Path(ellipseIn: CGRect(x: cx + 9, y: cy - 9, width: 9, height: 9))
              ctx.stroke(sun, with: .color(col), lineWidth: 1.4)
              var mtn = Path()
              mtn.move(to: CGPoint(x: cx - 29, y: cy + 18))
              mtn.addLine(to: CGPoint(x: cx - 10, y: cy + 1))
              mtn.addLine(to: CGPoint(x: cx + 2, y: cy + 14))
              mtn.addLine(to: CGPoint(x: cx + 11, y: cy + 6))
              mtn.addLine(to: CGPoint(x: cx + 29, y: cy + 20))
              ctx.stroke(mtn, with: .color(col), lineWidth: 1.4)
              // Down arrow
              var arr = Path()
              arr.move(to: CGPoint(x: cx, y: cy + 16))
              arr.addLine(to: CGPoint(x: cx, y: cy + 38))
              arr.move(to: CGPoint(x: cx - 7, y: cy + 31))
              arr.addLine(to: CGPoint(x: cx, y: cy + 38))
              arr.addLine(to: CGPoint(x: cx + 7, y: cy + 31))
              ctx.stroke(arr, with: .color(col), lineWidth: 1.7)
            }
            .frame(width: 76, height: 82)

            Text("Drag and drop a file")
              .font(.system(size: 14, weight: .bold))
              .foregroundStyle(Color(white: 0.95))

            HStack(spacing: 0) {
              Text("Or ")
                .foregroundStyle(Color(white: 0.74))
              Text("select one")
                .foregroundStyle(Color(red: 0.22, green: 0.56, blue: 0.98))
                .fontWeight(.medium)
              Text(" from your computer to get started.")
                .foregroundStyle(Color(white: 0.74))
            }
            .font(.system(size: 11.5))
          }
          .frame(maxWidth: 1020, minHeight: 264, maxHeight: 264)
          .frame(maxWidth: .infinity)
          .background(
            isDropTargeted
              ? Color(red: 0.11, green: 0.17, blue: 0.25)
              : Color(white: 0.141),
            in: RoundedRectangle(cornerRadius: 4)
          )
          .overlay(
            RoundedRectangle(cornerRadius: 4)
              .strokeBorder(
                isDropTargeted ? Color(red: 0.149, green: 0.502, blue: 0.922) : Color(white: 0.45),
                style: StrokeStyle(lineWidth: isDropTargeted ? 1.8 : 1.1, dash: [4, 3])
              )
          )
          .contentShape(Rectangle())
          .onTapGesture {
            NSApp.sendAction(#selector(AppDelegate.openFile), to: nil, from: nil)
          }
          .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            var handled = false
            for provider in providers {
              if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                handled = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                  let url: URL? = if let data = item as? Data {
                    URL(dataRepresentation: data, relativeTo: nil)
                  } else {
                    item as? URL
                  }
                  guard let url else { return }
                  Task { @MainActor in
                    NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { _, _, _ in }
                  }
                }
              }
            }
            return handled
          }
          .padding(.horizontal, 52)

          if !recentURLs.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
              Text("RECENT")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Color(white: 0.62))
              LazyVGrid(columns: [GridItem(.adaptive(minimum: 170, maximum: 220), spacing: 12)], spacing: 10) {
                ForEach(recentURLs, id: \.self) { url in
                  Button {
                    NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { _, _, _ in }
                  } label: {
                    VStack(alignment: .leading, spacing: 3) {
                      Text(url.lastPathComponent)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                      Text(url.deletingLastPathComponent().lastPathComponent)
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color(white: 0.60))
                        .lineLimit(1)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(white: 0.16), in: RoundedRectangle(cornerRadius: 5))
                    .overlay(
                      RoundedRectangle(cornerRadius: 5)
                        .stroke(Color(white: 0.25), lineWidth: 1)
                    )
                  }
                  .buttonStyle(.plain)
                }
              }
            }
            .frame(maxWidth: 1020, alignment: .leading)
            .padding(.horizontal, 52)
          }

          Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(white: 0.118))
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

@MainActor @Observable final class DocumentWindows {
  var groups: [DocumentWorkspaceController] = []
  var activeDocument: CraftNSDocument?
  private var sheetStateRevision = 0
  @ObservationIgnored weak var lastActive: DocumentWorkspaceController?
  @ObservationIgnored lazy var floatingPanels = FloatingPanelWindows(owner: self)
  @ObservationIgnored lazy var panelDragging = PanelTearOffCoordinator(owner: self)

  var applicationFrame: DocumentWorkspaceController? { groups.first { !$0.workspace.floating } }
  var current: DocumentWorkspaceController? {
    activeDocument.flatMap { group(for: $0) } ?? applicationFrame ?? lastActive
  }

  private var nextFloatingTopLeft: NSPoint?
  private var deferredPresentations: [CraftNSDocument] = []
  @ObservationIgnored private var presentationDefaults: UserDefaults?
  private static let openAsTabsKey = "Photato.OpenDocumentsAsTabs"
  var dimensionUnit: DimensionUnit = .pixels {
    didSet { presentationDefaults?.set(dimensionUnit.rawValue, forKey: "Photato.DimensionUnit") }
  }
  var opensAsTabs = true {
    didSet { presentationDefaults?.set(opensAsTabs, forKey: Self.openAsTabsKey) }
  }

  func usePresentationDefaults(_ defaults: UserDefaults) {
    presentationDefaults = defaults
    opensAsTabs = (defaults.object(forKey: Self.openAsTabsKey) as? Bool) ?? true
    dimensionUnit = defaults.string(forKey: "Photato.DimensionUnit")
      .flatMap(DimensionUnit.init(rawValue:)).flatMap { $0 == .percent ? nil : $0 } ?? .pixels
  }

  /// The frame hosts the editing controls even when its canvas is floating.
  /// Attach floating document windows as child windows of the application frame so
  /// clicking right-side panels or tools can never bury an image behind the workspace.
  func keepFloatingDocumentAboveFrame() {
    guard let frame = applicationFrame?.window, frame.attachedSheet == nil,
      frame.isVisible, !frame.isMiniaturized
    else { return }
    for group in groups where group.workspace.floating && group.workspace.screenMode == .standard {
      guard !group.isDraggingTitlebar,
        let floating = group.window, floating.isVisible, !floating.isMiniaturized
      else {
        continue
      }
      if floating.parent !== frame {
        frame.addChildWindow(floating, ordered: .above)
      }
    }
    guard let current, current.workspace.floating, current.workspace.screenMode == .standard,
      !current.isDraggingTitlebar,
      let activeFloat = current.window, activeFloat.isVisible, !activeFloat.isMiniaturized
    else { return }
    // Order the active floating window to the very front of sibling child windows.
    if activeFloat.parent === frame && frame.childWindows?.last !== activeFloat {
      frame.removeChildWindow(activeFloat)
      frame.addChildWindow(activeFloat, ordered: .above)
    }
    if !activeFloat.isKeyWindow {
      activeFloat.orderFront(nil)
    }
  }

  func setScreenMode(_ mode: DocumentScreenMode) {
    guard canChangeDocument, let activeDocument, let current else { return }
    current.setScreenMode(mode, showing: activeDocument.store)
  }

  func resizeFloatingWindow(for store: EditorStore) {
    guard let group = groups.first(where: { $0.workspace.activeDocument?.store === store }),
      group.workspace.floating, group.workspace.screenMode == .standard,
      let window = group.window, window.isVisible, !window.inLiveResize,
      !window.styleMask.contains(.fullScreen), let screen = window.screen else { return }
    let visible = screen.visibleFrame
    let original = window.frame
    let scale = store.effectiveZoom / window.backingScaleFactor
    let dimensions = CGSize(width: Double(store.document.width) * scale,
      height: Double(store.document.height) * scale)
    let content = CGSize(width: max(100, dimensions.width + 40 + 14),
      height: max(78, dimensions.height + 40 + 14))
    var frame = window.frameRect(forContentRect: CGRect(origin: .zero, size: content))
    frame.size.width = min(frame.width, visible.width)
    frame.size.height = min(frame.height, visible.height)
    frame.origin.x = min(max(original.midX - frame.width / 2, visible.minX), visible.maxX - frame.width)
    frame.origin.y = min(max(original.maxY - frame.height, visible.minY), visible.maxY - frame.height)
    if frame != original { window.setFrame(frame, display: true) }
    let viewport = window.contentRect(forFrameRect: frame).size
    if dimensions.width + 14 <= viewport.width { store.pan.width = 0 }
    if dimensions.height + 14 <= viewport.height { store.pan.height = 0 }
  }

  var canChangeDocument: Bool { canChangePresentation(allowTypeEditing: false) }
  var canUseTypographyPanels: Bool { canChangePresentation(allowTypeEditing: true) }

  private func canChangePresentation(allowTypeEditing: Bool) -> Bool {
    // AppKit's attachedSheet is not observable. In particular, SwiftUI can clear a draft
    // before its native sheet detaches; panel/menu/drag validation must refresh afterward.
    _ = sheetStateRevision
    guard groups.allSatisfy({ $0.window?.attachedSheet == nil }) else { return false }
    guard let store = activeDocument?.store else { return true }
    return !(allowTypeEditing ? store.hasToneDraftExceptTypeEditing : store.hasToneDraft) && store.transformDraft == nil && !store.geometryBusy
      && store.geometrySheet == nil && !store.showAI && !store.showGaps
      && !store.showFeatherSelection && store.gradientNameDraft == nil
      && store.patternNameDraft == nil && store.error == nil
  }

  func sheetStateDidChange(in controller: DocumentWorkspaceController) {
    guard groups.contains(where: { $0 === controller }) else { return }
    sheetStateRevision &+= 1
    guard canChangeDocument else { return }
    let pending = deferredPresentations
    deferredPresentations.removeAll()
    for document in pending where group(for: document) != nil { present(document) }
  }

  @discardableResult func activate(_ document: CraftNSDocument) -> Bool {
    guard let group = group(for: document) else { return false }
    if activeDocument === document { return true }
    guard canChangeDocument else { return false }
    if let activeDocument, let current, current.workspace.screenMode != .standard {
      current.setScreenMode(.standard, showing: activeDocument.store)
    }
    panelDragging.finish()
    if let previous = activeDocument, previous !== document {
      previous.store.finishNumericField()
      previous.store.finishLayerName()
      // A pending field can report a validation error during its commit.
      // Keep its document active so that error remains visible and actionable.
      guard canChangeDocument else { return false }
      transferWorkspace(from: previous, to: document)
    }
    activeDocument = document
    lastActive = group
    floatingPanels.synchronize()
    return true
  }

  private func transferWorkspace(from previous: CraftNSDocument, to document: CraftNSDocument) {
    previous.store.cancelClone()
    previous.store.cancelGradientGesture()
    previous.store.resetPathGesture()
    document.store.tool = previous.store.tool
    document.store.unavailableToolID = previous.store.unavailableToolID
    document.store.rememberedTools = previous.store.rememberedTools
    document.store.adjustmentBrushKind = previous.store.adjustmentBrushKind
    document.store.adjustmentBrushSubtract = previous.store.adjustmentBrushSubtract
    document.store.adjustmentBrushObject = previous.store.adjustmentBrushObject
    document.store.adjustmentBrushOverlay = previous.store.adjustmentBrushOverlay
    document.store.paintToolOptions = previous.store.paintToolOptions
    document.store.mixerPaint = previous.store.mixerPaint
    document.store.patternStampOrigin = previous.store.patternStampOrigin
    document.store.patternStampID = previous.store.patternStampID
    document.store.selectedBrushID = previous.store.selectedBrushID
    document.store.inheritBrushSettings(from: previous.store)
    document.store.backgroundColor = previous.store.backgroundColor
    document.store.autoSelect = previous.store.autoSelect
    document.store.showLayerBounds = previous.store.showLayerBounds
    document.store.selectionMode = previous.store.selectionMode
    document.store.selectionFeather = previous.store.selectionFeather
    document.store.selectionPaintMode=previous.store.selectionPaintMode
    document.store.objectSelectionMode=previous.store.objectSelectionMode
    document.store.selectionSampleAllLayers=previous.store.selectionSampleAllLayers
    document.store.selectionEnhanceEdge=previous.store.selectionEnhanceEdge
    document.store.selectionOverlayColor=previous.store.selectionOverlayColor
    document.store.selectionAntiAlias = previous.store.selectionAntiAlias
    document.store.showTransformReferencePoint = previous.store.showTransformReferencePoint
    document.store.wandOptions = previous.store.wandOptions
    document.store.wandSampleAllLayers = previous.store.wandSampleAllLayers
    document.store.bucketOptions = previous.store.bucketOptions
    document.store.bucketUsesPattern = previous.store.bucketUsesPattern
    document.store.bucketPatternPlacement = previous.store.bucketPatternPlacement
    document.store.gradientOptions = previous.store.gradientOptions
    document.store.fontName = previous.store.fontName
    document.store.fontSize = previous.store.fontSize
    document.store.pathOperation = previous.store.pathOperation
  }

  func cycle(backwards: Bool) {
    let documents = groups.flatMap { $0.workspace.documents }
    guard documents.count > 1, let activeDocument,
      let index = documents.firstIndex(where: { $0 === activeDocument })
    else { return }
    let next = documents[(index + (backwards ? documents.count - 1 : 1)) % documents.count]
    group(for: next)?.workspace.select(next)
  }

  func group(for document: CraftNSDocument) -> DocumentWorkspaceController? {
    groups.first { $0.workspace.documents.contains { $0 === document } }
  }

  /// Newly created copies may finish before SwiftUI detaches their source sheet.
  func presentAfterCurrentSheet(_ document: CraftNSDocument) {
    present(document)
    if activeDocument !== document, groups.contains(where: { $0.window?.attachedSheet != nil }),
      !deferredPresentations.contains(where: { $0 === document }) {
      deferredPresentations.append(document)
    }
  }

  func present(_ document: CraftNSDocument) {
    if let group = group(for: document) {
      group.workspace.select(document)
      return
    }
    let frame = applicationFrame ?? makeGroup()
    let group: DocumentWorkspaceController
    if opensAsTabs {
      group = frame
    } else {
      if frame.window?.isVisible != true { frame.window?.orderFront(nil) }
      group = makeFloatingGroup(for: document, near: frame)
    }
    group.workspace.documents.append(document)
    group.workspace.select(document)
    if activeDocument !== document {
      deferredPresentations.append(document)
    }
  }

  @discardableResult private func makeGroup(floating: Bool = false) -> DocumentWorkspaceController {
    let workspace = DocumentWorkspace(floating: floating)
    workspace.owner = self
    let group = DocumentWorkspaceController(workspace: workspace)
    groups.append(group)
    return group
  }

  func remove(_ document: CraftNSDocument) {
    deferredPresentations.removeAll { $0 === document }
    guard let group = group(for: document),
      let index = group.workspace.documents.firstIndex(where: { $0 === document })
    else { return }
    if group.workspace.screenMode != .standard {
      group.setScreenMode(.standard, showing: document.store)
    }
    group.workspace.documents.remove(at: index)
    if group.workspace.activeDocument === document {
      group.workspace.activeDocument =
        group.workspace.documents.isEmpty
        ? nil
        : group.workspace.documents[min(index, group.workspace.documents.count - 1)]
    }
    if activeDocument === document {
      panelDragging.finish()
      activeDocument = nil
      if let next = group.workspace.activeDocument
        ?? groups.flatMap({ $0.workspace.documents }).first
      {
        // Closing changes the target even if the document being closed had transient UI state.
        transferWorkspace(from: document, to: next)
        _ = activate(next)
      }
    }
    if group.workspace.documents.isEmpty && group.workspace.floating {
      dismiss(group)
    } else {
      group.updateDocumentPresentation()
    }
    floatingPanels.synchronize()
    if activeDocument == nil { showEmptyFrame() }
  }

  private func dismiss(_ group: DocumentWorkspaceController) {
    group.clearDockMonitor()
    groups.removeAll { $0 === group }
    if lastActive === group { lastActive = groups.last }
    if !groups.contains(where: { $0.workspace.floating }) { nextFloatingTopLeft = nil }
    if let w = group.window {
      w.parent?.removeChildWindow(w)
      w.delegate = nil
    }
    group.close()
    group.workspace.activeDocument = nil
  }

  func requestClose(_ document: CraftNSDocument, completion: @escaping (Bool) -> Void = { _ in }) {
    guard let controller = document.ownerController, group(for: document) != nil, canChangeDocument else {
      completion(false)
      return
    }
    controller.requestDocumentClose([document], scope: .document) {
      completion($0?.phase == .completed)
    }
  }

  func closeGroup(_ group: DocumentWorkspaceController) {
    let targets = group.workspace.floating ? group.workspace.documents : groups.flatMap { $0.workspace.documents }
    if targets.isEmpty {
      dismiss(group)
    } else {
      targets.first?.ownerController?.requestDocumentClose(targets, scope: .window)
    }
  }

  func showEmptyFrame() {
    let group = applicationFrame ?? makeGroup()
    group.updateDocumentPresentation()
    group.window?.makeKeyAndOrderFront(nil)
  }

  /// Screen-space drop zone across the top tab strip of the master application frame
  /// for redocking dragged floating document windows (matching Photoshop's blue dock bar).
  func masterDockZoneScreenRect() -> NSRect? {
    guard let frameWin = applicationFrame?.window, frameWin.isVisible, !frameWin.isMiniaturized else {
      return nil
    }
    let content = frameWin.contentRect(forFrameRect: frameWin.frame)
    // Tightly match the top tab strip only (no oversized downward overhang into the canvas).
    let zoneHeight: CGFloat = 32
    let topY = content.maxY - 26
    return NSRect(
      x: content.minX + 44,
      y: topY - zoneHeight,
      width: max(160, content.width - 320),
      height: zoneHeight + 8
    )
  }

  @discardableResult
  func float(
    _ document: CraftNSDocument,
    atScreenPoint screenPoint: NSPoint? = nil,
    beginContinuousDrag: Bool = false
  ) -> NSWindow? {
    guard let source = group(for: document), !source.workspace.floating, canChangeDocument
    else { return nil }
    if source.workspace.screenMode != .standard { source.setScreenMode(.standard, showing: document.store) }
    // Keep the frame and its controls alive even when the last docked tab is detached.
    source.workspace.documents.removeAll { $0 === document }
    if source.workspace.activeDocument === document {
      source.workspace.activeDocument = source.workspace.documents.last
    }
    source.updateDocumentPresentation()
    let destination = makeFloatingGroup(for: document, near: source, atScreenPoint: screenPoint)
    if beginContinuousDrag {
      destination.beginTitlebarDrag(suppressDockUntilExit: true)
    }
    destination.workspace.documents = [document]
    destination.workspace.select(document)
    if !beginContinuousDrag {
      keepFloatingDocumentAboveFrame()
    }
    return destination.window
  }

  /// Redocks a single floating document back into the master application frame as an active tab.
  func dock(_ document: CraftNSDocument) {
    guard let source = group(for: document), source.workspace.floating,
      let destination = applicationFrame, canChangeDocument
    else { return }
    if source.workspace.screenMode != .standard {
      source.setScreenMode(.standard, showing: document.store)
    }
    source.workspace.documents.removeAll { $0 === document }
    if source.workspace.documents.isEmpty {
      dismiss(source)
    } else {
      source.workspace.activeDocument = source.workspace.documents.last
      source.updateDocumentPresentation()
    }
    destination.workspace.dockDropHighlighted = false
    if !destination.workspace.documents.contains(where: { $0 === document }) {
      destination.workspace.documents.append(document)
    }
    destination.workspace.select(document)
    destination.updateDocumentPresentation()
  }

  private func makeFloatingGroup(for document: CraftNSDocument,
    near frame: DocumentWorkspaceController,
    atScreenPoint screenPoint: NSPoint? = nil) -> DocumentWorkspaceController
  {
    let destination = makeGroup(floating: true)
    let scale = document.store.viewport.scale
    let visible = frame.window?.screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    destination.window?.setContentSize(
      NSSize(
        width: min(
          max(260, CGFloat(document.store.document.width) * scale + 70), visible.width * 0.8),
        height: min(
          max(180, CGFloat(document.store.document.height) * scale + 70), visible.height * 0.8)))
    if let window = destination.window {
      if let pt = screenPoint {
        var f = window.frame
        f.origin.x = min(max(pt.x - f.width * 0.5, visible.minX), visible.maxX - f.width)
        f.origin.y = min(max(pt.y - f.height + 14, visible.minY), visible.maxY - f.height)
        window.setFrameOrigin(f.origin)
      } else {
        window.center()
        let topLeft = nextFloatingTopLeft ?? NSPoint(x: window.frame.minX, y: window.frame.maxY)
        nextFloatingTopLeft = window.cascadeTopLeft(from: topLeft)
      }
    }
    return destination
  }

  func floatAll() {
    guard canChangeDocument, let frame = applicationFrame else { return }
    let selected = activeDocument
    for document in frame.workspace.documents { float(document) }
    if let selected { group(for: selected)?.workspace.select(selected) }
  }

  func consolidate() {
    guard let destination = applicationFrame, canChangeDocument else { return }
    let selected = activeDocument
    if let selected, let current, current.workspace.screenMode != .standard {
      current.setScreenMode(.standard, showing: selected.store)
    }
    let documents = groups.flatMap { $0.workspace.documents }
    for group in groups where group !== destination {
      group.workspace.documents = []
      dismiss(group)
    }
    destination.workspace.documents = documents
    if let selected { destination.workspace.select(selected) }
  }

  func canMoveTab(_ id: String, to target: CraftNSDocument) -> Bool {
    guard
      let document = groups.flatMap({ $0.workspace.documents }).first(where: {
        $0.store.identity.uuidString == id
      }), document !== target, let source = group(for: document),
      let destination = group(for: target)
    else { return false }
    return canChangeDocument && source.window?.attachedSheet == nil
      && destination.window?.attachedSheet == nil
  }

  @discardableResult func moveTab(_ id: String, before target: CraftNSDocument) -> Bool {
    moveTab(id, relativeTo: target, after: false)
  }

  @discardableResult func moveTab(_ id: String, relativeTo target: CraftNSDocument, after: Bool)
    -> Bool
  {
    guard canMoveTab(id, to: target),
      let document = groups.flatMap({ $0.workspace.documents }).first(where: {
        $0.store.identity.uuidString == id
      }), let source = group(for: document), let destination = group(for: target)
    else { return false }
    if source === destination {
      source.workspace.documents.removeAll { $0 === document }
    } else {
      remove(document)
    }
    guard let index = destination.workspace.documents.firstIndex(where: { $0 === target }) else {
      return false
    }
    destination.workspace.documents.insert(document, at: index + (after ? 1 : 0))
    destination.workspace.select(document)
    return true
  }
}
