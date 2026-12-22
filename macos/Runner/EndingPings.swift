import Cocoa

/// Alerts the user when a timer, or a project's task, is ending soon. The times come from the Flutter side
/// (`lib/data/ending_soon.dart`), and the waiting happens here because macOS can
/// hold back a hidden app's ordinary timers.
final class EndingPings {
  private struct Alert {
    let key: String
    let message: String
    let at: Date
    let endsAt: Date

    init?(_ value: [String: Any]) {
      guard let id = value["id"] as? String,
        let atMs = (value["atMs"] as? NSNumber)?.doubleValue,
        let endsAtMs = (value["endsAtMs"] as? NSNumber)?.doubleValue
      else { return nil }
      message = AlertPlayer.message(
        name: value["name"] as? String ?? "", isTask: value["kind"] as? String == "task")
      key = "\(id)@\(Int(atMs))"
      at = Date(timeIntervalSince1970: atMs / 1000)
      endsAt = Date(timeIntervalSince1970: endsAtMs / 1000)
    }
  }

  /// Saved, so that opening the app again doesn't repeat a ping.
  private static let pingedKey = "endingSoonPinged"
  private var pinged: Set<String> {
    get { Set(UserDefaults.standard.stringArray(forKey: Self.pingedKey) ?? []) }
    set { UserDefaults.standard.set(Array(newValue), forKey: Self.pingedKey) }
  }

  private let player: AlertPlayer
  private var alerts: [Alert] = []
  private var timer: DispatchSourceTimer?

  init(player: AlertPlayer) {
    self.player = player
  }

  /// Replaces every alert with these.
  func sync(_ values: [[String: Any]]) {
    alerts = values.compactMap(Alert.init)
    let remaining = pinged.intersection(alerts.map(\.key))
    if remaining != pinged { pinged = remaining }
    update()
  }

  /// Signed out, so nothing should be heard.
  func stop() {
    alerts = []
    player.stop()
    update()
  }

  /// Plays any alert that's due, then waits for the next one.
  private func update() {
    timer?.cancel()
    timer = nil
    let now = Date()
    let due = alerts.filter { $0.at <= now && $0.endsAt > now && !pinged.contains($0.key) }
    if !due.isEmpty {
      pinged.formUnion(due.map(\.key))
      player.play(messages: due.map(\.message))
    }
    guard let next = alerts.map(\.at).filter({ $0 > now }).min() else { return }
    // Strict, so that it's on time even while the app is hidden. Wall time keeps
    // counting while the Mac is asleep.
    let timer = DispatchSource.makeTimerSource(flags: .strict, queue: .main)
    timer.schedule(
      wallDeadline: .now() + next.timeIntervalSince(now), leeway: .milliseconds(200))
    timer.setEventHandler { [weak self] in self?.update() }
    timer.resume()
    self.timer = timer
  }
}
