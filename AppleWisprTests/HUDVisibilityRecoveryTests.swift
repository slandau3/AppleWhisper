import Testing
@testable import AppleWispr

struct HUDVisibilityRecoveryTests {
  @Test func aVisiblePanelAsksForNothingAndResetsTheLadder() {
    var recovery = HUDVisibilityRecovery()
    #expect(recovery.action(isVisible: false) == .reorder)

    #expect(recovery.action(isVisible: true) == .none)
    // The miss is forgotten: the next hidden check starts over, because each
    // mount opens a fresh episode rather than inheriting the last one's luck.
    #expect(recovery.action(isVisible: false) == .reorder)
  }

  @Test func theFirstMissAsksForAnotherOrderFront() {
    var recovery = HUDVisibilityRecovery()
    #expect(recovery.action(isVisible: false) == .reorder)
    #expect(recovery.reorderAttempts == 1)
    #expect(recovery.rebuildAttempts == 0)
  }

  @Test func laterMissesRebuildThePanel() {
    var recovery = HUDVisibilityRecovery()
    _ = recovery.action(isVisible: false)
    #expect(recovery.action(isVisible: false) == .rebuild)
    #expect(recovery.action(isVisible: false) == .rebuild)
    #expect(recovery.rebuildAttempts == 2)
  }

  @Test func theLadderGivesUpAfterTheRebuildCap() {
    var recovery = HUDVisibilityRecovery()
    _ = recovery.action(isVisible: false)
    for _ in 0..<HUDVisibilityRecovery.maxRebuildAttempts {
      #expect(recovery.action(isVisible: false) == .rebuild)
    }
    #expect(recovery.action(isVisible: false) == .giveUp)
    // Giving up is sticky until something reports visibility again.
    #expect(recovery.action(isVisible: false) == .giveUp)
  }

  @Test func recoveryRestoresTheLadderToWatchingNothing() {
    var recovery = HUDVisibilityRecovery()
    _ = recovery.action(isVisible: false)
    #expect(recovery.action(isVisible: true) == .none)
    #expect(recovery == HUDVisibilityRecovery())
  }
}
