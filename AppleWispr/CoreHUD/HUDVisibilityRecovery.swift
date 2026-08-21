/// What to do about a freshly ordered-front HUD panel that is not visible.
///
/// The window server occasionally declines to composite a panel again after
/// display sleep or a shielding-level takeover, while `orderFrontRegardless`
/// reports success and nothing appears. The recovery ladder — ask once more,
/// then replace the panel — is a rule about visibility states, so it lives in
/// a value type the tests can pin without a window server.
struct HUDVisibilityRecovery: Equatable {
  enum Action: Equatable {
    /// The panel is visible; nothing to do.
    case none
    /// Ask the window server once more before escalating.
    case reorder
    /// The panel is wedged; replace it under the same content view.
    case rebuild
    /// The ladder ran out; stop watching until the next mount.
    case giveUp
  }

  /// Rebuild attempts before the ladder gives up. Each attempt costs a
  /// display cycle, so three tries span roughly half a second — long enough
  /// to ride out a slow wake, short enough to stay quiet in the log.
  static let maxRebuildAttempts = 3

  private(set) var reorderAttempts = 0
  private(set) var rebuildAttempts = 0

  /// Records one observation and answers with the next step.
  mutating func action(isVisible: Bool) -> Action {
    guard !isVisible else {
      self = HUDVisibilityRecovery()
      return .none
    }
    if reorderAttempts == 0 {
      reorderAttempts += 1
      return .reorder
    }
    guard rebuildAttempts < Self.maxRebuildAttempts else {
      return .giveUp
    }
    rebuildAttempts += 1
    return .rebuild
  }
}
