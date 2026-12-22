import Cocoa
import FlutterMacOS
import SwiftUI

/// The menu bar icon and its popover. Timer data and actions go through the
/// Flutter side (`lib/desktop/menu_bar_bridge.dart`).
/// A panel that can take keyboard focus without making the app active, so
/// opening it never switches Spaces or pulls the app's window forward.
private final class MenuBarPanel: NSPanel {
  var onEscape: (() -> Void)?

  override var canBecomeKey: Bool { true }

  override func cancelOperation(_ sender: Any?) {
    onEscape?()
  }
}

final class MenuBarController: NSObject, NSWindowDelegate {
  private let channel: FlutterMethodChannel
  private let model = MenuBarModel()
  private let alertPlayer = AlertPlayer()
  private lazy var pings = EndingPings(player: alertPlayer)
  private let showWindow: () -> Void
  private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private let panel = MenuBarPanel(
    contentRect: .zero,
    styleMask: [.borderless, .nonactivatingPanel],
    backing: .buffered,
    defer: true)
  private var closedAt = Date.distantPast
  private var hosting: NSHostingController<MenuBarView>!
  private var outsideClickMonitor: Any?

  init(messenger: FlutterBinaryMessenger, showWindow: @escaping () -> Void) {
    self.channel = FlutterMethodChannel(name: "work_timer/menu_bar", binaryMessenger: messenger)
    self.showWindow = showWindow
    super.init()

    var actions = MenuBarActions()
    actions.toggle = { [weak self] timer in
      self?.channel.invokeMethod("toggle", arguments: timer.id)
    }
    actions.openTimer = { [weak self] timer in
      self?.closePopover()
      self?.showWindow()
      self?.channel.invokeMethod("openTimer", arguments: timer.id)
    }
    actions.openApp = { [weak self] in
      self?.closePopover()
      self?.showWindow()
    }
    actions.quit = { NSApp.terminate(nil) }

    hosting = NSHostingController(rootView: MenuBarView(model: model, actions: actions))
    configurePanel()

    if let button = statusItem.button {
      button.image = MenuBarController.templateIcon()
      button.imagePosition = .imageLeading
      button.setAccessibilityLabel("Work Timer")
      button.target = self
      button.action = #selector(togglePopover)
    }
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "update":
        if let state = call.arguments as? [String: Any] { self?.apply(state) }
        result(nil)
      case "getAlertSound":
        result(AlertSound.saved.rawValue)
      case "setAlertSound":
        if let sound = (call.arguments as? String).flatMap(AlertSound.init) {
          AlertSound.saved = sound
        }
        result(nil)
      case "testAlert":
        self?.alertPlayer.play(messages: [
          AlertPlayer.message(name: call.arguments as? String ?? "")
        ])
        result("ok")
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func apply(_ state: [String: Any]) {
    model.apply(state)
    if !model.signedIn {
      pings.stop()
    } else if let alerts = state["alerts"] as? [[String: Any]] {
      pings.sync(alerts)
    }
    let running = model.runningCount
    statusItem.button?.title = running > 0 ? " \(running)" : ""
    statusItem.button?.setAccessibilityValue(running > 0 ? "\(running) running" : "")
    resizePopover()
  }

  /// The panel is positioned by hand rather than as a popover, because a
  /// popover is tied to the one menu bar button, which can sit on another
  /// display, and it makes the app active, which switches Spaces.
  private func configurePanel() {
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = true
    panel.level = .popUpMenu
    panel.isReleasedWhenClosed = false
    // Shows over full-screen apps and on whichever Space or display it's
    // opened from.
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    panel.delegate = self
    panel.onEscape = { [weak self] in self?.closePopover() }

    let background = NSVisualEffectView()
    background.material = .popover
    background.blendingMode = .behindWindow
    background.state = .active
    background.wantsLayer = true
    background.layer?.cornerRadius = 12
    background.layer?.masksToBounds = true
    hosting.view.translatesAutoresizingMaskIntoConstraints = false
    background.addSubview(hosting.view)
    NSLayoutConstraint.activate([
      hosting.view.leadingAnchor.constraint(equalTo: background.leadingAnchor),
      hosting.view.trailingAnchor.constraint(equalTo: background.trailingAnchor),
      hosting.view.topAnchor.constraint(equalTo: background.topAnchor),
      hosting.view.bottomAnchor.constraint(equalTo: background.bottomAnchor),
    ])
    panel.contentView = background
  }

  /// The display the user clicked on, which has its own menu bar.
  private func clickedScreen() -> NSScreen? {
    let mouse = NSEvent.mouseLocation
    return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
      ?? statusItem.button?.window?.screen ?? NSScreen.main
  }

  /// Just under the menu bar of [screen], centred on the menu bar button when
  /// that's on this display, or else on the click.
  private func panelFrame(size: NSSize, on screen: NSScreen, centerX: CGFloat? = nil) -> NSRect {
    let visible = screen.visibleFrame
    // In a full-screen Space the menu bar slides over the screen instead.
    let top =
      visible.maxY < screen.frame.maxY
      ? visible.maxY : screen.frame.maxY - NSStatusBar.system.thickness
    let buttonFrame = statusItem.button?.window?.frame
    let anchor =
      centerX
      ?? (buttonFrame.flatMap { NSMouseInRect(NSPoint(x: $0.midX, y: $0.midY), screen.frame, false) ? $0.midX : nil })
      ?? NSEvent.mouseLocation.x
    let x = min(max(anchor - size.width / 2, visible.minX + 8), visible.maxX - size.width - 8)
    return NSRect(x: x, y: top - size.height - 4, width: size.width, height: size.height)
  }

  private func resizePopover() {
    hosting.view.layoutSubtreeIfNeeded()
    guard panel.isVisible else { return }
    // Grows and shrinks downwards, staying where it opened.
    let size = hosting.view.fittingSize
    var frame = panel.frame
    frame.origin.y = frame.maxY - size.height
    frame.size = size
    panel.setFrame(frame, display: true)
  }

  @objc private func togglePopover() {
    if panel.isVisible {
      closePopover()
      return
    }
    // The click that closed it also arrives here.
    guard Date().timeIntervalSince(closedAt) > 0.25 else { return }
    guard let screen = clickedScreen() else { return }
    // Catch up on anything that changed while the app was in the background.
    channel.invokeMethod("refresh", arguments: nil)
    hosting.view.layoutSubtreeIfNeeded()
    let size = hosting.view.fittingSize
    panel.setFrame(panelFrame(size: size, on: screen), display: true)
    panel.orderFrontRegardless()
    panel.makeKey()
    outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
      matching: [.leftMouseDown, .rightMouseDown]
    ) { [weak self] _ in
      guard let self else { return }
      // A click on the menu bar button is handled by the button itself.
      if let frame = self.statusItem.button?.window?.frame,
        frame.contains(NSEvent.mouseLocation)
      {
        return
      }
      self.closePopover()
    }
  }

  private func closePopover() {
    guard panel.isVisible else { return }
    panel.orderOut(nil)
    closedAt = Date()
    if let monitor = outsideClickMonitor {
      NSEvent.removeMonitor(monitor)
      outsideClickMonitor = nil
    }
  }

  /// Switching to another window or Space leaves the panel behind otherwise.
  func windowDidResignKey(_ notification: Notification) {
    closePopover()
  }

  /// A one-colour logo that macOS tints to suit the menu bar.
  private static func templateIcon() -> NSImage {
    let size: CGFloat = 18
    let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { _ in
      let transform = NSAffineTransform()
      transform.scale(by: size / 64)
      transform.concat()
      NSColor.black.setFill()
      for (x, y) in [(CGFloat(0), CGFloat(0)), (0, 34), (34, 34)] {
        NSBezierPath(
          roundedRect: NSRect(x: x, y: y, width: 30, height: 30), xRadius: 9, yRadius: 9
        ).fill()
      }
      let sweep = NSBezierPath()
      sweep.move(to: NSPoint(x: 34, y: 30))
      sweep.line(to: NSPoint(x: 34, y: 0))
      sweep.appendArc(
        withCenter: NSPoint(x: 34, y: 30), radius: 30, startAngle: 270, endAngle: 360,
        clockwise: false)
      sweep.close()
      sweep.fill()
      return true
    }
    image.isTemplate = true
    return image
  }
}
