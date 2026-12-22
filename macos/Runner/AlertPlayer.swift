import AVFoundation
import Cocoa

/// What an alert sounds like, as named in `lib/data/alert_settings.dart`.
enum AlertSound: String {
  case chimeAndVoice, chime, voice, none

  private static let key = "alertSound"

  static var saved: AlertSound {
    get {
      UserDefaults.standard.string(forKey: key).flatMap(AlertSound.init) ?? .chimeAndVoice
    }
    set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
  }

  var hasChime: Bool { self == .chimeAndVoice || self == .chime }
  var hasVoice: Bool { self == .chimeAndVoice || self == .voice }
}

/// Plays the chime, then reads out what's about to expire.
final class AlertPlayer: NSObject, NSSoundDelegate, AVSpeechSynthesizerDelegate {
  private let chime = Bundle.main.url(forResource: "chime", withExtension: "wav")
    .flatMap { NSSound(contentsOf: $0, byReference: true) }
  // Only used on the main thread. NSObject subclasses count as Sendable, and
  // the synthesizer isn't, which the compiler warns about.
  nonisolated(unsafe) private let speech = AVSpeechSynthesizer()
  /// Waiting for the chime to finish.
  private var messages: [String] = []
  private var activity: NSObjectProtocol?

  override init() {
    super.init()
    chime?.delegate = self
    speech.delegate = self
  }

  /// For a task, `name` is its project's.
  static func message(name: String, isTask: Bool = false) -> String {
    isTask
      ? "Your task in \(name) is about to expire."
      : "Your timer, \(name), is about to expire."
  }

  func play(messages: [String]) {
    stop()
    let sound = AlertSound.saved
    guard sound != .none else { return }
    // Stops macOS from slowing the app down between the chime and the voice.
    activity = ProcessInfo.processInfo.beginActivity(
      options: .userInitiatedAllowingIdleSystemSleep, reason: "Timer alert")
    self.messages = sound.hasVoice ? messages : []
    if sound.hasChime, let chime = chime, chime.play() { return }
    speakMessages()
  }

  func stop() {
    messages = []
    chime?.stop()
    speech.stopSpeaking(at: .immediate)
    endActivity()
  }

  private func speakMessages() {
    guard !messages.isEmpty else {
      endActivity()
      return
    }
    // The message is in English, whatever the Mac's language.
    let current = AVSpeechSynthesisVoice.currentLanguageCode()
    let voice = AVSpeechSynthesisVoice(language: current.hasPrefix("en") ? current : "en-US")
    for message in messages {
      let utterance = AVSpeechUtterance(string: message)
      utterance.voice = voice
      speech.speak(utterance)
    }
    messages = []
  }

  private func endActivity() {
    if let activity = activity { ProcessInfo.processInfo.endActivity(activity) }
    activity = nil
  }

  func sound(_ sound: NSSound, didFinishPlaying finished: Bool) {
    // Not finished means it was stopped, perhaps to start again.
    if finished { speakMessages() }
  }

  func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance
  ) {
    DispatchQueue.main.async { [weak self] in
      guard let self = self, !self.speech.isSpeaking, self.chime?.isPlaying != true else { return }
      self.endActivity()
    }
  }
}
