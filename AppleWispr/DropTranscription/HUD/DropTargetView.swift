import SwiftUI
import UniformTypeIdentifiers

/// The shape while a media file is being dragged at it: a hint at distance,
/// a receptive well once the pointer is close enough to drop.
struct DropTargetView: View {
  let style: DropHUDStyle
  let fileName: String
  /// Present only when a second dictation language is configured, in which
  /// case the target splits and the drop chooses the language.
  let languageTags: [String]
  var acceptsDrops = true
  var onDrop: (Int) -> Void = { _ in }

  /// Which wells currently have a dragged file over them. The well answers
  /// the pointer while it hovers — brightening and glowing — because that is
  /// the moment the user is deciding whether to let go.
  @State private var targetedWells: Set<Int> = []

  var body: some View {
    Group {
      if languageTags.count > 1 {
        splitTarget
      } else {
        singleTarget
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .padding(.horizontal, 18 * style.scale)
    .padding(.bottom, 14 * style.scale)
  }

  private var singleTarget: some View {
    HStack(spacing: 12 * style.scale) {
      DropMediaGlyph(style: style)
      VStack(alignment: .leading, spacing: 2 * style.scale) {
        Text("Drop to transcribe")
          .font(.system(size: 13 * style.scale, weight: .semibold))
          .foregroundStyle(.white)
        Text(fileName)
          .font(.system(size: 11 * style.scale))
          .foregroundStyle(.white.opacity(0.55))
          .lineLimit(1)
          .truncationMode(.middle)
      }
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 14 * style.scale)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(receptiveWell(targeted: targetedWells.contains(0)))
    .modifier(DropAccepting(isEnabled: acceptsDrops, isTargeted: wellTargeting(0)) { onDrop(0) })
  }

  /// With two languages configured the drop itself picks one, so the choice
  /// costs no decision before the gesture. AppleWispr never guesses a spoken
  /// language, and on a long file a wrong guess wastes minutes.
  private var splitTarget: some View {
    HStack(spacing: 10 * style.scale) {
      ForEach(Array(languageTags.enumerated()), id: \.offset) { index, tag in
        VStack(spacing: 4 * style.scale) {
          Text(tag)
            .font(.system(size: 15 * style.scale, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
          Text("Drop here")
            .font(.system(size: 10 * style.scale))
            .foregroundStyle(.white.opacity(0.5))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(receptiveWell(targeted: targetedWells.contains(index)))
        .modifier(DropAccepting(isEnabled: acceptsDrops, isTargeted: wellTargeting(index)) { onDrop(index) })
      }
    }
  }

  private func wellTargeting(_ index: Int) -> Binding<Bool> {
    Binding(
      get: { targetedWells.contains(index) },
      set: {
        if $0 {
          targetedWells.insert(index)
        } else {
          targetedWells.remove(index)
        }
      }
    )
  }

  /// The receptive edge: an accent-rimmed well that brightens and glows while
  /// a file hangs over it. The rim stays solid so it reads as glass; the old
  /// dashed stroke read as debug scaffolding. The accent keeps its meaning
  /// ("release here") — it just stops shouting about it.
  private func receptiveWell(targeted: Bool) -> some View {
    RoundedRectangle(cornerRadius: style.innerRadius, style: .continuous)
      .fill(.white.opacity(targeted ? 0.1 : 0.05))
      .overlay {
        RoundedRectangle(cornerRadius: style.innerRadius, style: .continuous)
          .strokeBorder(
            style.accent.opacity(targeted ? 1 : 0.65),
            lineWidth: 1.2 * style.scale
          )
      }
      .shadow(
        color: style.accent.opacity(targeted ? 0.45 : 0.15),
        radius: (targeted ? 10 : 5) * style.scale
      )
      .animation(.easeOut(duration: 0.15), value: targeted)
  }
}

/// The hint at distance. No file name and no instruction: at this range the
/// shape is saying "I am here", and anything more is unreadable in passing.
struct DropPeekView: View {
  let style: DropHUDStyle

  var body: some View {
    Capsule(style: .continuous)
      .fill(style.accent.opacity(0.9))
      .frame(width: 34 * style.scale, height: 3 * style.scale)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

struct DropMediaGlyph: View {
  let style: DropHUDStyle

  var body: some View {
    Image(systemName: "waveform")
      .font(.system(size: 20 * style.scale, weight: .medium))
      .foregroundStyle(style.accent)
      .frame(width: 30 * style.scale)
  }
}

/// Accepting a dropped file. Split out so the surface can be rendered without
/// it: `ImageRenderer` draws an interactive drop destination as a placeholder
/// rather than as the view underneath.
///
/// The handler does nothing and says yes. That is the whole design: the system
/// keeps the dragged item on the pointer until the destination answers, so
/// every instruction executed before returning is time the item spends stuck
/// to the cursor. It does not read the item, it does not touch the file, and
/// it does not start the job — AppleWispr already knows what is being dragged,
/// because `DragWatcher` read the drag pasteboard when it opened this target.
/// Everything real happens on the next turn of the run loop, by which point
/// the item has left the pointer.
private struct DropAccepting: ViewModifier {
  let isEnabled: Bool
  @Binding var isTargeted: Bool
  let onDrop: () -> Void

  func body(content: Content) -> some View {
    if isEnabled {
      // `[.data]` rather than `[.fileURL]`, after NotchDrop. SwiftUI only
      // offers the drop to a destination whose declared types the providers
      // conform to, and a destination that is not offered the drop refuses it
      // — which macOS answers by flying the item back. `public.data` is the
      // broadest thing a file drag can be, so the offer always arrives; what
      // was actually dragged was decided long before this, on the way in.
      content.onDrop(of: [.data], isTargeted: $isTargeted) { _ in
        Task { @MainActor in onDrop() }
        return true
      }
    } else {
      content
    }
  }
}
