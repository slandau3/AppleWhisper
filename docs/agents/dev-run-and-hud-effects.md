# macOS dev learnings: running the app, permissions, and the HUD effects

Lessons paid for on 2026‑08‑21. These prevent concrete regressions that
already happened once. Read before launching the app or touching
`CoreHUD`/`Dictation/HUD`.

## Running the app during development

- **Never launch from DerivedData.** Its container names are content-hashed;
  they change, multiple containers accumulate, and stale-vs-fresh confusion
  shipped an August binary while tests passed against today's source.
  Verify what you launch with `lsof -p <pid> -d txt`, never by PID or intent.
- **The only launch location is `~/Applications/AppleWispr.app`.** Copy the
  fresh Debug build over it (`cp -R`, then `codesign --verify`) and launch
  that copy. Rebuilds replace the bundle at the same path with the same
  signing identity, so TCC grants survive every rebuild.
- Permissions key on the **designated requirement** (bundle id +
  certificate leaf hash of `AppleWispr Development`), not the display name.
  Two builds named "AppleWispr" can be strangers to each other.
- Restarting an app is not deploying a build. Deploy = copy to the dev
  install + relaunch + verify the running executable path and mtime.

## Debugging claims of "it works"

- Green tests prove the *source* compiles and behaves. They say nothing
  about which binary the user is running. When a user reports "no
  difference," check the running process first, argue later.
- After finishing a task, re-read the original request as a checklist and
  loop until every item has evidence. Tests cannot prove the right things
  were changed.

## SwiftUI animation pitfalls

- **Zero-duration keyframes are degenerate.** A `LinearKeyframe(_, duration: 0)`
  track is never scheduled; the animator's value stays at its initial value
  forever, silently disabling everything downstream. "Instant" must be a
  small nonzero duration (50ms ≈ 2–3 frames).
- Semantic `.primary` text is black in light mode by design. That is native
  behavior, not a hardcoded-color bug; audit before "fixing" it.

## Metal-in-SwiftUI overlay rules (HUDParticleCloudView / ParticleRenderer)

The particle/glow architecture after the 2026‑08‑21 rework:

1. **SwiftUI pushes discrete state only** (listening, mic-alive, palette,
   session epoch). All clocks live in the renderer: the sweep origin and the
   session ramp (entry 50ms / drain 180ms) are computed inside `draw()`.
   Never route per-frame values through `updateNSView` or keyframe chains —
   the pause→unpause→animate chain was the original "particles lag behind
   the black panel" bug.
2. **Build your own `MTLRenderPassDescriptor`** with explicit load-action
   clear. `view.currentRenderPassDescriptor` can block on the window server
   while SwiftUI holds the main thread in layout — documented stutter source,
   and we measured it.
3. **No full-screen compute clears.** Clearing every drawable pixel before
   drawing 32 particles wastes a texture-sized pass per frame; use a render
   pass clear (GPU tile path) instead.
4. **Pause only when fully drained**, decided in `draw()` after presenting a
   final cleared frame; unpause synchronously in `push(to:coordinator:)`.
   Idle must mean zero background GPU work, and resume must never wait on
   SwiftUI.
5. **Pipeline warm-up happens at launch** (`HUDShaderWarmUp.start()` →
   `ParticleRenderer.warmUp()`); kernel compilation must never land on a
   session's first frame. The device and pipeline are process-shared.
6. `Particle`/`CloudInfo` structs mirror the Metal buffers member-for-member;
   `HUDParticleLayoutTests` pins offsets. Reordering either side breaks the
   buffer silently.

References used: Apple Metal Best Practices (Drawables, Frame Rate),
MTKView `isPaused`/`enableSetNeedsDisplay` docs.
