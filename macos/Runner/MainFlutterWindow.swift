import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow, NSWindowDelegate {
  private var menuBar: MenuBarController?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    self.delegate = self

    // Set up here so the panel is listening before the Flutter side first
    // sends it anything.
    menuBar = MenuBarController(messenger: flutterViewController.engine.binaryMessenger) {
      [weak self] in
      self?.show()
    }

    super.awakeFromNib()
  }

  func show() {
    NSApp.setActivationPolicy(.regular)
    makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }

  /// Closing only hides the window, so the app and its menu bar panel keep
  /// running, and the Dock icon goes away until the window is opened again.
  func windowShouldClose(_ sender: NSWindow) -> Bool {
    orderOut(nil)
    NSApp.setActivationPolicy(.accessory)
    return false
  }
}
