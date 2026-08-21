import os

/// The one place HUD-layer telemetry goes.
///
/// The HUD fails silently by construction: a claim that mounts nothing, a
/// panel the window server never composites, a guard that skips the reveal.
/// None of these leave a screenshot to look at afterwards, so they leave a
/// log line instead. When the band stops appearing, capture it with:
///
///     log stream --predicate 'subsystem == "com.slandau.AppleWispr"' --info
enum HUDLog {
  private static let logger = Logger(
    subsystem: "com.slandau.AppleWispr",
    category: "hud"
  )

  static func visibility(_ message: String) {
    logger.notice("visibility: \(message, privacy: .public)")
  }

  static func fault(_ message: String) {
    logger.fault("visibility: \(message, privacy: .public)")
  }
}
