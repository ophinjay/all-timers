import Cocoa
import FlutterMacOS
import SwiftUI

/// The menu bar icon and its popover. Timer data and actions go through the
/// Flutter side (`lib/desktop/menu_bar_bridge.dart`).
final class MenuBarController: NSObject, NSPopoverDelegate {
  private let channel: FlutterMethodChannel
  private let model = MenuBarModel()
  private let alertPlayer = AlertPlayer()
  private lazy var pings = EndingPings(player: alertPlayer)
  private let showWindow: () -> Void
  private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private let popover = NSPopover()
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
    popover.contentViewController = hosting
    popover.behavior = .transient
    popover.animates = false
    popover.delegate = self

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

  private func resizePopover() {
    hosting.view.layoutSubtreeIfNeeded()
    popover.contentSize = hosting.view.fittingSize
  }

  @objc private func togglePopover() {
    if popover.isShown {
      closePopover()
      return
    }
    guard let button = statusItem.button else { return }
    // Catch up on anything that changed while the app was in the background.
    channel.invokeMethod("refresh", arguments: nil)
    NSApp.activate(ignoringOtherApps: true)
    resizePopover()
    popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    popover.contentViewController?.view.window?.makeKey()
    outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
      matching: [.leftMouseDown, .rightMouseDown]
    ) { [weak self] _ in
      self?.closePopover()
    }
  }

  private func closePopover() {
    popover.performClose(nil)
  }

  func popoverDidClose(_ notification: Notification) {
    if let monitor = outsideClickMonitor {
      NSEvent.removeMonitor(monitor)
      outsideClickMonitor = nil
    }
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
