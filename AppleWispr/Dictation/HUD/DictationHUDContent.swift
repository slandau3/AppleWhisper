import Foundation
import Observation

/// What the HUD currently says — the one mutable model shared between the
/// AppKit controller (which writes it) and the SwiftUI shell and visuals
/// (which observe it).
@MainActor
@Observable
final class DictationHUDContent {
  var text = ""
  /// Drives the reveal/dismiss animation.
  var isRevealed = false
  /// True only while listening — the visuals react to the microphone, so
  /// they leave when it stops.
  var showsVoiceVisual = false
  /// Smoothed microphone level, 0–1.
  var audioLevel: Double = 0
  /// Raw recent levels, newest last, one per waveform bar.
  var levelHistory = [Float](repeating: 0, count: HUDWaveformView.barCount)
  /// False once levels stop arriving while listening: a dead microphone
  /// must look different from silence (CONTEXT.md).
  var isAudioAlive = true
  /// The session's language as a short tag ("DE"), or nil when only one
  /// language is set up. Recognition in the wrong language returns confident
  /// nonsense rather than an error, so a two-key setup says which is live.
  var languageTag: String?
  /// True from the moment the HUD starts retracting until it is off screen.
  /// The layout is pinned to whatever it was showing: the voice visual stops
  /// reacting so a glow can drain, but the bands must not resize underneath a
  /// shape that is already sliding away.
  var isDismissing = false
  /// Bumped once per session start; one-shot effects (the ripple) trigger
  /// on the change rather than on the listening state, so they never
  /// re-fire mid-session.
  var sessionEpoch = 0
  /// Set when recognition finished and the transcript is in post-processing
  /// (replacements, optional rewrite). The particle cloud switches to its
  /// marching animation so the wait reads as work being done.
  var isPostProcessing = false
  /// Set by the controller in the same runloop turn it starts the voice
  /// visual. Effects compute their entry ramps from this timestamp per frame
  /// instead of waiting for an animation primitive to schedule — the delay
  /// between "session started" and "animation scheduled" was the visible lag.
  var sessionStartedAt: Date?
  /// Set when listening stops, for the drain ramp. Nil while listening.
  var sessionEndedAt: Date?
}
