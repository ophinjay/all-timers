import SwiftUI

/// One timer as sent from the Flutter side.
struct MenuBarTimer: Identifiable, Equatable {
  let id: String
  let name: String
  let colorHex: String
  let meta: String
  /// When it ends or expired, if it has an end time.
  let endLabel: String?
  let expired: Bool
  let loggedMs: Double
  let startedAtMs: Double?
  let busy: Bool

  var isRunning: Bool { startedAtMs != nil }

  init?(_ value: [String: Any]) {
    guard let id = value["id"] as? String,
      let name = value["name"] as? String,
      let colorHex = value["colorHex"] as? String
    else { return nil }
    self.id = id
    self.name = name
    self.colorHex = colorHex
    self.meta = value["meta"] as? String ?? ""
    self.endLabel = value["endLabel"] as? String
    self.expired = value["expired"] as? Bool ?? false
    self.loggedMs = (value["loggedMs"] as? NSNumber)?.doubleValue ?? 0
    self.startedAtMs = (value["startedAtMs"] as? NSNumber)?.doubleValue
    self.busy = value["busy"] as? Bool ?? false
  }

  /// `01:02:03`, worked out from the start time so that it ticks by itself.
  func clock(at date: Date) -> String {
    let running = startedAtMs.map { max(0, date.timeIntervalSince1970 * 1000 - $0) } ?? 0
    let seconds = Int((loggedMs + running) / 1000)
    return String(format: "%02d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
  }
}

/// What the panel shows. Everything here comes from the Flutter side.
final class MenuBarModel: ObservableObject {
  @Published var isReady = false
  @Published var signedIn = false
  @Published var loading = false
  @Published var summary = ""
  @Published var error: String?
  @Published var timers: [MenuBarTimer] = []

  func apply(_ state: [String: Any]) {
    isReady = true
    signedIn = state["signedIn"] as? Bool ?? false
    loading = state["loading"] as? Bool ?? false
    summary = state["summary"] as? String ?? ""
    error = state["error"] as? String
    timers = (state["timers"] as? [[String: Any]] ?? []).compactMap(MenuBarTimer.init)
  }

  var runningCount: Int { timers.filter(\.isRunning).count }
}

struct MenuBarActions {
  var toggle: (MenuBarTimer) -> Void = { _ in }
  var openTimer: (MenuBarTimer) -> Void = { _ in }
  var openApp: () -> Void = {}
  var quit: () -> Void = {}
}

private let ink = Color(red: 0x15 / 255, green: 0x14 / 255, blue: 0x0F / 255)
private let panelWidth: CGFloat = 320

extension Color {
  fileprivate init(hex: String) {
    let digits = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
    let value = Int(digits, radix: 16) ?? 0xFF8A66
    self.init(
      red: Double((value >> 16) & 0xFF) / 255,
      green: Double((value >> 8) & 0xFF) / 255,
      blue: Double(value & 0xFF) / 255)
  }
}

struct MenuBarView: View {
  @ObservedObject var model: MenuBarModel
  let actions: MenuBarActions

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if model.signedIn {
        signedIn
      } else {
        signedOut
      }
      Divider()
      footer
    }
    .frame(width: panelWidth)
  }

  private var signedIn: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 10) {
        LogoMark(sweep: .primary).frame(width: 26, height: 26)
        VStack(alignment: .leading, spacing: 1) {
          Text("Work Timer").font(.system(size: 15, weight: .bold, design: .rounded))
          Text(model.summary).font(.system(size: 12)).foregroundColor(.secondary)
        }
      }
      if let error = model.error {
        Text(error)
          .font(.system(size: 12, weight: .medium))
          .foregroundColor(ink)
          .padding(.horizontal, 10)
          .padding(.vertical, 8)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(Color(hex: "#FFE3D9"))
          .cornerRadius(10)
          .fixedSize(horizontal: false, vertical: true)
      }
      if model.timers.isEmpty {
        Text(model.loading ? "Loading your timers…" : "No timers yet. Open Work Timer to add one.")
          .font(.system(size: 13))
          .foregroundColor(.secondary)
          .padding(.vertical, 8)
      } else {
        ScrollView {
          VStack(spacing: 8) {
            ForEach(model.timers) { timer in
              TimerRow(timer: timer, actions: actions)
            }
          }
        }
        .frame(height: min(listHeight, 430))
      }
    }
    .padding(14)
  }

  /// The rows and the gaps between them. An end time adds a line to its row.
  private var listHeight: CGFloat {
    model.timers.reduce(-8) { $0 + ($1.endLabel == nil ? 82 : 97) }
  }

  private var signedOut: some View {
    VStack(spacing: 12) {
      LogoMark(sweep: .primary).frame(width: 48, height: 48)
      Text(model.isReady ? "Sign in to see your timers" : "Starting…")
        .font(.system(size: 14, weight: .semibold, design: .rounded))
      if model.isReady {
        Button(action: actions.openApp) {
          Text("Sign in")
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 22)
            .padding(.vertical, 8)
            .background(ink)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
      }
    }
    .frame(maxWidth: .infinity)
    .padding(20)
  }

  private var footer: some View {
    HStack {
      Button("Open Work Timer", action: actions.openApp)
      Spacer()
      Button("Quit", action: actions.quit)
    }
    .buttonStyle(.plain)
    .font(.system(size: 13, weight: .medium))
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
  }
}

private struct TimerRow: View {
  let timer: MenuBarTimer
  let actions: MenuBarActions

  var body: some View {
    HStack(spacing: 8) {
      Button(action: { actions.openTimer(timer) }) {
        VStack(alignment: .leading, spacing: 1) {
          HStack(spacing: 6) {
            Text(timer.name)
              .font(.system(size: 13, weight: .bold, design: .rounded))
              .lineLimit(1)
            if timer.expired { ExpiredBadge() }
          }
          clock
          Text(timer.meta)
            .font(.system(size: 11))
            .lineLimit(1)
            .truncationMode(.tail)
          if let endLabel = timer.endLabel {
            Text(endLabel)
              .font(.system(size: 11))
              .lineLimit(1)
              .truncationMode(.tail)
          }
        }
        .foregroundColor(ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .help("Open \(timer.name)")

      Button(action: { actions.toggle(timer) }) {
        ZStack {
          Circle().fill(ink)
          if timer.busy {
            ProgressView().controlSize(.small).colorInvert()
          } else {
            Image(systemName: timer.isRunning ? "pause.fill" : "play.fill")
              .font(.system(size: 15))
              .foregroundColor(.white)
          }
        }
        .frame(width: 40, height: 40)
        .contentShape(Circle())
      }
      .buttonStyle(.plain)
      .disabled(timer.busy)
      .accessibilityLabel("\(timer.isRunning ? "Pause" : "Start") \(timer.name)")
      .help("\(timer.isRunning ? "Pause" : "Start") \(timer.name)")
    }
    .padding(.leading, 12)
    .padding(.trailing, 10)
    .padding(.vertical, 8)
    .background(Color(hex: timer.colorHex))
    .cornerRadius(16)
  }

  @ViewBuilder private var clock: some View {
    if timer.isRunning {
      TimelineView(.periodic(from: .now, by: 1)) { context in
        clockText(timer.clock(at: context.date))
      }
    } else {
      clockText(timer.clock(at: Date()))
    }
  }

  private func clockText(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 22, weight: .heavy, design: .rounded).monospacedDigit())
  }
}

/// Marks a timer whose end time has passed.
private struct ExpiredBadge: View {
  var body: some View {
    Text("Expired")
      .font(.system(size: 9, weight: .bold))
      .foregroundColor(.white)
      .padding(.horizontal, 6)
      .padding(.vertical, 2)
      .background(ink)
      .clipShape(Capsule())
      .fixedSize()
  }
}

/// The Work Timer mark: four blocks, with a clock sweep at the top right.
struct LogoMark: View {
  var sweep: Color

  var body: some View {
    GeometryReader { proxy in
      let unit = proxy.size.width / 64
      let block = 30 * unit
      let radius = 9 * unit
      let far = 34 * unit
      ZStack(alignment: .topLeading) {
        RoundedRectangle(cornerRadius: radius).fill(Color(hex: "#FF8A66"))
          .frame(width: block, height: block)
        Path { path in
          path.move(to: CGPoint(x: far, y: block))
          path.addLine(to: CGPoint(x: far, y: 0))
          path.addArc(
            center: CGPoint(x: far, y: block), radius: block,
            startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
          path.closeSubpath()
        }
        .fill(sweep)
        RoundedRectangle(cornerRadius: radius).fill(Color(hex: "#7FE0AE"))
          .frame(width: block, height: block)
          .offset(y: far)
        RoundedRectangle(cornerRadius: radius).fill(Color(hex: "#FFD84D"))
          .frame(width: block, height: block)
          .offset(x: far, y: far)
      }
    }
    .accessibilityHidden(true)
  }
}
