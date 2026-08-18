import CoreGraphics

/// Pure geometry of one display, captured from `NSScreen` so the notch math
/// and display selection stay UI-free and testable.
struct HUDScreenSnapshot: Equatable, Sendable {
  let id: CGDirectDisplayID
  /// Global screen coordinates (bottom-left origin, y up).
  let frame: CGRect
  let safeAreaTop: CGFloat
  let auxiliaryTopLeftArea: CGRect?
  let auxiliaryTopRightArea: CGRect?
  /// The display's `visibleFrame` (excludes menu bar and Dock), captured so
  /// a non-notch fallback can sit as a bottom pill instead of hugging a
  /// non-existent housing. Defaults to `frame` when unavailable (tests, preview
  /// placeholder).
  let visibleFrame: CGRect

  init(
    id: CGDirectDisplayID,
    frame: CGRect,
    safeAreaTop: CGFloat,
    auxiliaryTopLeftArea: CGRect?,
    auxiliaryTopRightArea: CGRect?,
    visibleFrame: CGRect? = nil
  ) {
    self.id = id
    self.frame = frame
    self.safeAreaTop = safeAreaTop
    self.auxiliaryTopLeftArea = auxiliaryTopLeftArea
    self.auxiliaryTopRightArea = auxiliaryTopRightArea
    self.visibleFrame = visibleFrame ?? frame
  }
}
