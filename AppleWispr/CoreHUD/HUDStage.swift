import AppKit
import SwiftUI

/// The one shape, and who is holding it.
///
/// AppleWispr has a single HUD: one panel, one hosting view, one place on screen.
/// Two features want it — Direct Dictation and Drop Transcription — and they
/// must never both have it. This owns the window, the display choice, the
/// mounting, and the arbitration; the feature controllers own what their
/// surface says. Neither of them touches `NSPanel`.
///
/// It also owns the status message band, because "the HUD is the only surface
/// for status and error messages" (CONTEXT.md) is a property of the HUD, not of
/// either feature: a file that cannot be read says so in the same place a
/// secure field does.
@MainActor
final class HUDStage {
  /// How long the retract animation needs before the panel can order out.
  /// A perceptual duration rather than the spring's settling time, per
  /// WWDC23 "Animate with springs": don't wait for settling.
  private static let dismissDuration = Duration.milliseconds(350)
  private static let messageDuration = Duration.seconds(2)

  /// Who holds the shape. `message` is its own occupant rather than a mode of
  /// dictation: a message can interrupt either feature and outranks both.
  enum Occupant: Equatable {
    case none
    case dictation
    case message
    case drop
  }

  private(set) var occupant = Occupant.none

  let dictationContent = DictationHUDContent()
  let dropContent = DropHUDContent()
  let sounds = HUDSounds()

  /// Forwarded to the drop surface, which is the only part of the HUD that
  /// takes input.
  var onDropReceived: ((Int) -> Void)?
  var onCardEvent: ((HUDCardEvent) -> Void)?

  private let settings: AppSettings
  private var panel: HUDPanel
  private let hostingView: NSHostingView<HUDRootView>
  private var renderedSettings: DictationSessionSettings
  private var orderOutTask: Task<Void, Never>?
  private var messageDismissTask: Task<Void, Never>?
  /// How long a mount waits before checking that the window server actually
  /// shows the panel. Long enough for an order-front to settle, short enough
  /// that a wedged panel is noticed within the session's first breaths.
  private static let visibilityCheckDelay = Duration.milliseconds(100)
  private var visibilityRecovery = HUDVisibilityRecovery()
  private var visibilityCheckTask: Task<Void, Never>?
  /// The screen the shape last mounted on, so a wake remount can restore the
  /// same placement without re-asking where the pointer is.
  private var lastMountedScreen: HUDScreenSnapshot?
  /// Registered once and never removed: the stage is owned by the app
  /// delegate for the process's whole life, so the observations are
  /// app-lifetime too, and tearing them down from a nonisolated `deinit`
  /// would race the main actor they were made on.
  private var wakeObservers: [any NSObjectProtocol] = []
  /// True while the host panel is on screen. The particle render loop keys
  /// off this instead of pausing per session: a loop that is already running
  /// when the reveal starts cannot freeze at the reveal's first frame.
  var onPanelVisibilityChange: ((Bool) -> Void)?

  init(settings: AppSettings) {
    self.settings = settings
    renderedSettings = settings.sessionSettings
    let placeholder = HUDScreenSnapshot(
      id: 0,
      frame: .zero,
      safeAreaTop: 0,
      auxiliaryTopLeftArea: nil,
      auxiliaryTopRightArea: nil
    )
    hostingView = NSHostingView(
      rootView: HUDRootView(
        screen: placeholder,
        settings: renderedSettings,
        content: dictationContent,
        drop: dropContent
      )
    )
    // The window size is this stage's decision, not the content's; without
    // this the hosting view imposes the shell's intrinsic size on the window
    // and collapses the fixed frame.
    hostingView.sizingOptions = []
    panel = HUDPanel(
      contentRect: CGRect(origin: .zero, size: CGSize(width: 1, height: 1)),
      contentView: hostingView
    )
    observeSystemWake()
  }

  /// After sleep the window server sometimes stops compositing a panel that
  /// sits at the shielding level, and `orderFrontRegardless` cannot tell.
  /// A wake is the one moment a silent remount is free, so the shape heals
  /// there instead of waiting for the user to notice it never came back.
  private func observeSystemWake() {
    let center = NSWorkspace.shared.notificationCenter
    for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
      let observer = center.addObserver(
        forName: name,
        object: nil,
        queue: .main
      ) { [weak self] _ in
        Task { @MainActor in
          self?.remountAfterSystemWake()
        }
      }
      wakeObservers.append(observer)
    }
  }

  private func remountAfterSystemWake() {
    guard occupant != .none, let screen = lastMountedScreen else { return }
    HUDLog.visibility("system wake with the shape held; remounting")
    mount(on: screen)
  }

  /// Whether the shape currently takes the mouse. Only a drop surface does.
  var acceptsMouse: Bool {
    get { panel.acceptsMouse }
    set { panel.acceptsMouse = newValue }
  }

  /// The live sound preferences. A Drop Transcription has no session snapshot
  /// to capture — its moments are minutes apart — so it reads the current pick
  /// each time, where dictation uses the one it started with.
  var dropSoundSettings: DictationSoundSettings {
    settings.sessionSettings.sounds
  }

  /// The display this surface should open on: the one holding the focused
  /// input where that is known, else the pointer's, else the main one.
  func screen(preferring displayID: CGDirectDisplayID? = nil) -> HUDScreenSnapshot? {
    let screens = NSScreen.screens.compactMap { screen -> HUDScreenSnapshot? in
      guard let id = screen.cgDirectDisplayID else { return nil }
      return HUDScreenSnapshot(
        id: id,
        frame: screen.frame,
        safeAreaTop: screen.safeAreaInsets.top,
        auxiliaryTopLeftArea: screen.auxiliaryTopLeftArea,
        auxiliaryTopRightArea: screen.auxiliaryTopRightArea,
        visibleFrame: screen.visibleFrame
      )
    }
    let selected = HUDPlacement.selectDisplay(
      from: screens,
      targetDisplayID: displayID,
      pointerLocation: NSEvent.mouseLocation
    )
    if selected == nil {
      HUDLog.visibility("no display available; a claim will be skipped")
    }
    return selected
  }

  /// Hands the shape to `occupant` and puts it on `screen`.
  ///
  /// Taking it for dictation or a message evicts any drop surface: the file
  /// job keeps running with the status item carrying it, but the user is
  /// speaking now and that outranks a card (CONTEXT.md).
  func claim(
    _ occupant: Occupant,
    on screen: HUDScreenSnapshot,
    rendering settings: DictationSessionSettings? = nil
  ) {
    orderOutTask?.cancel()
    if occupant != .message { cancelMessageDismiss() }
    if occupant != .drop { evictDrop() }
    self.occupant = occupant
    renderedSettings = settings ?? self.settings.sessionSettings
    mount(on: screen)
  }

  /// Gives the shape up. The panel stays front while the retract plays, then
  /// orders out and the drop surface clears itself down.
  func retract() {
    guard occupant != .none else { return }
    acceptsMouse = false
    occupant = .none
    dictationContent.isRevealed = false
    dropContent.isRevealed = false

    orderOutTask?.cancel()
    orderOutTask = Task { [weak self] in
      try? await Task.sleep(for: Self.dismissDuration)
      guard !Task.isCancelled, let self, occupant == .none else { return }
      panel.orderOut(nil)
      onPanelVisibilityChange?(false)
      // Only once it is off screen: clearing any of these earlier would show
      // through the retract.
      dictationContent.isDismissing = false
      dictationContent.text = ""
      dropContent.mode = .none
      dropContent.heldIcon = nil
      dropContent.transcript = nil
    }
  }

  /// Runs `work` after `delay` unless the shape has changed hands, for the
  /// self-dismissing states: a message, a notice, a card's deadline.
  func schedule(after delay: Duration, while occupant: Occupant, _ work: @escaping () -> Void) {
    orderOutTask?.cancel()
    orderOutTask = Task { [weak self] in
      try? await Task.sleep(for: delay)
      guard !Task.isCancelled, let self, self.occupant == occupant else { return }
      work()
    }
  }

  /// A status or error line, in the one place AppleWispr says anything.
  func showMessage(_ text: String, on displayID: CGDirectDisplayID? = nil) {
    guard let screen = screen(preferring: displayID) else { return }
    claim(.message, on: screen)
    dictationContent.showsVoiceVisual = false
    dictationContent.text = text
    revealDictation()

    messageDismissTask?.cancel()
    messageDismissTask = Task { [weak self] in
      try? await Task.sleep(for: Self.messageDuration)
      guard !Task.isCancelled, let self, occupant == .message else { return }
      retract()
    }
  }

  func cancelMessageDismiss() {
    messageDismissTask?.cancel()
    messageDismissTask = nil
  }

  /// Reveals the dictation surface. It is always mounted — the root shows it
  /// whenever no drop state is up — so its reveal animates against a frame
  /// that already exists.
  func revealDictation() {
    guard !dictationContent.isRevealed else { return }
    commitParkedFrame()
    Task { @MainActor [dictationContent] in
      dictationContent.isRevealed = true
    }
  }

  /// Reveals a drop surface once its parked state has actually been drawn.
  ///
  /// The drop shape is inserted into the view tree at the same moment it is
  /// asked to open, and a view that has never rendered has no parked frame to
  /// spring from — both states collapse into one render and it appears already
  /// open. Forcing layout is not enough and there is no callback for "SwiftUI
  /// has drawn", so the flip waits one display cycle.
  func revealDrop() {
    guard !dropContent.isRevealed else { return }
    commitParkedFrame()
    Task { @MainActor [dropContent] in
      try? await Task.sleep(for: .milliseconds(20))
      dropContent.isRevealed = true
    }
  }

  /// Commits one frame in the parked state, so the reveal has something to
  /// animate from rather than drawing itself already open.
  private func commitParkedFrame() {
    hostingView.layoutSubtreeIfNeeded()
    panel.displayIfNeeded()
  }

  /// Rebuilds the root for this display and brings the window forward. The
  /// window's frame comes from the screen, never from the content.
  private func mount(on screen: HUDScreenSnapshot) {
    hostingView.rootView = HUDRootView(
      screen: screen,
      settings: renderedSettings,
      content: dictationContent,
      drop: dropContent,
      onDrop: { [weak self] index in
        self?.onDropReceived?(index)
      },
      onCardEvent: { [weak self] event in
        self?.onCardEvent?(event)
      }
    )
    lastMountedScreen = screen
    presentPanel(on: screen)
    onPanelVisibilityChange?(true)
    beginVisibilityWatch(of: screen)
  }

  /// Level, frame, and front. The level decision lives here because it is the
  /// screen's property, not the mount's; the rebuild path re-presents through
  /// the same seam so a rebuilt panel lands exactly where the old one stood.
  private func presentPanel(on screen: HUDScreenSnapshot) {
    // Non-notch fallback: float as a bottom pill at `visibleFrame`, not as a
    // top-hugging notch shape. Shielding level (above menu bar/full-screen)
    // is only correct where a housing exists to sit behind hardware.
    if HUDNotchGeometry.hasMeasuredNotch(for: screen) {
      panel.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
    } else {
      panel.level = .floating
    }
    panel.setFrame(HUDNotchGeometry.windowFrame(for: screen), display: true)
    panel.orderFrontRegardless()
  }

  /// Starts a fresh recovery episode and checks, one hop after mounting, that
  /// the window server actually shows the panel.
  private func beginVisibilityWatch(of screen: HUDScreenSnapshot) {
    visibilityRecovery = HUDVisibilityRecovery()
    watchVisibility(of: screen)
  }

  private func watchVisibility(of screen: HUDScreenSnapshot) {
    visibilityCheckTask?.cancel()
    visibilityCheckTask = Task { [weak self] in
      try? await Task.sleep(for: Self.visibilityCheckDelay)
      guard !Task.isCancelled, let self, occupant != .none else { return }
      recoverVisibility(of: screen)
    }
  }

  /// One step of the ladder. A retracted shape must never "recover": its
  /// panel is ordered out on purpose, which is why the check bails on
  /// `occupant == .none` before asking the policy anything.
  private func recoverVisibility(of screen: HUDScreenSnapshot) {
    switch visibilityRecovery.action(isVisible: panel.isVisible) {
    case .none:
      break
    case .reorder:
      HUDLog.visibility("panel not visible after mount; ordering front again")
      panel.orderFrontRegardless()
      watchVisibility(of: screen)
    case .rebuild:
      HUDLog.fault(
        "panel still not visible; rebuilding it " +
        "(attempt \(visibilityRecovery.rebuildAttempts) of \(HUDVisibilityRecovery.maxRebuildAttempts))"
      )
      rebuildPanel()
      presentPanel(on: screen)
      watchVisibility(of: screen)
    case .giveUp:
      HUDLog.fault("panel still not visible after the recovery ladder; giving up until the next mount")
    }
  }

  /// Replaces the panel under the same hosting view. The content models are
  /// held here, so a fresh window starts the window-server relationship over
  /// without disturbing what any surface is drawing.
  private func rebuildPanel() {
    let acceptsMouse = panel.acceptsMouse
    panel.orderOut(nil)
    panel = HUDPanel(
      contentRect: CGRect(origin: .zero, size: CGSize(width: 1, height: 1)),
      contentView: hostingView
    )
    panel.acceptsMouse = acceptsMouse
  }

  private func evictDrop() {
    acceptsMouse = false
    dropContent.mode = .none
  }
}
