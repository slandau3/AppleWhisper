import AppKit
import SwiftUI

private final class AppleWisprSettingsWindow: NSWindow {
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { true }

  override func cancelOperation(_ sender: Any?) {
    close()
  }
}

/// Owns the Settings surface — now a standard titled window with
/// fullSizeContentView for liquid glass chrome on macOS 26.
@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
  private var hasPositionedWindow = false

  convenience init(
    settings: AppSettings,
    sounds: HUDSounds,
    runtimeState: SettingsRuntimeState,
    usageTracker: UsageTracker,
    transcriptStore: TranscriptStore,
    updater: SparkleUpdaterService
  ) {
    let window = AppleWisprSettingsWindow(
      contentRect: NSRect(origin: .zero, size: CGSize(width: 700, height: 540)),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered,
      defer: false
    )

    let hosting = NSHostingController(
      rootView: SettingsView(
        settings: settings,
        sounds: sounds,
        runtimeState: runtimeState,
        usageTracker: usageTracker,
        transcriptStore: transcriptStore,
        updater: updater,
        onClose: { [weak window] in window?.close() }
      )
    )

    window.contentViewController = hosting
    window.title = "Settings"
    window.titleVisibility = .visible
    window.titlebarAppearsTransparent = false
    window.toolbarStyle = .automatic
    window.isMovableByWindowBackground = true
    window.setFrameAutosaveName("SettingsWindow")
    window.minSize = NSSize(width: 660, height: 540)
    window.center()
    window.isReleasedWhenClosed = false

    self.init(window: window)
    window.delegate = self
  }

  func show() {
    guard let window else { return }
    if !hasPositionedWindow {
      positionOnPointerDisplay(window)
      hasPositionedWindow = true
    }
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }

  func windowWillClose(_ notification: Notification) {
    // Keep AppDelegate's reference alive; window is isReleasedWhenClosed = false
    // so re-showing is cheap. No need to nil the controller here.
  }

  private func positionOnPointerDisplay(_ window: NSWindow) {
    let pointer = NSEvent.mouseLocation
    let screen = NSScreen.screens.first { $0.frame.contains(pointer) } ?? NSScreen.main
    guard let visibleFrame = screen?.visibleFrame else {
      window.center()
      return
    }

    window.setFrameOrigin(
      NSPoint(
        x: visibleFrame.midX - window.frame.width / 2,
        y: visibleFrame.midY - window.frame.height / 2
      )
    )
  }
}
