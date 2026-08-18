# Talkify macOS design direction

This document is the implementation-facing visual brief for the AppleWhisper
clone of Talkify. Read it together with CLAUDE.md, CONTEXT.md, and the detailed
documents under docs/design/.

The goal is not to make Talkify look like a generic “vibe-coded” dashboard.
The goal is a small, confident macOS utility with one memorable signature
surface: the black, notch-shaped dictation HUD. Everything around that surface
should feel native, calm, precise, and familiar on macOS.

## Evidence reviewed

Reference application:

- /Applications/Talkify.app
- Bundle: com.tgomareli.Talkify
- Version observed: 0.5.0 (146)
- The live reference surface is a menu-bar-only app whose primary visible
  experience is a black HUD descending from the top of the display, with a
  reactive voice visual inside it.

Clone:

- /Users/slandau/Desktop/Projects/AppleWhisper
- Bundle: com.slandau.AppleWhisper
- Version observed: 0.5.0 (146)
- Current branch observed: casual-rewrite
- The clone already has a substantial design vocabulary in docs/design/,
  including the HUD geometry, voice visuals, motion, Settings shell, and
  accessibility behavior.
- There was an uncommitted change in
  Talkify/Settings/Sections/AppearanceSettingsView.swift when this document
  was written. Preserve that work unless the user explicitly asks to replace
  it.

The clone's existing Settings references show a centered dark surface with a
left navigation rail, a live HUD preview, grouped rows, and an Insights chart.
That is a good foundation. The main opportunity is to make the shell and
interaction model more recognizably macOS-native while keeping Talkify's
distinctive black-and-blue personality.

## Design principles

### 1. Native first, custom where it earns its place

Use Apple's controls, layout conventions, SF Symbols, system typography,
system colors, accessibility APIs, and window behavior wherever they already
solve the problem well.

Custom rendering is reserved for the product's identity:

- the notch HUD surface
- the voice-reactive visuals
- the live HUD preview
- the small ghost mark and menu-bar state

Do not custom-draw ordinary settings controls merely to make them look
different.

### 2. The HUD is the product signature

Keep the HUD's current conceptual model:

- pure black shape connected to the top edge of the display
- no content in the physical housing/notch band
- voice visual reacts to microphone level
- draft text appears only in the states that intentionally support it
- silence settles quietly; a dead microphone is visibly distinct and amber
- the HUD remains click-through except for Drop Transcription states
- Reduce Motion and Increase Contrast remain system-driven

Do not turn the HUD into a floating bottom notification, a normal window, or a
generic translucent pill. Its strength is that it feels like a temporary
extension of the Mac itself.

The existing source of truth for these rules is:

- docs/design/hud-anatomy.md
- docs/design/voice-visuals.md
- docs/design/motion.md
- Talkify/CoreHUD/
- Talkify/Dictation/HUD/

### 3. Settings should feel like a real Mac settings window

The current custom dark modal is visually strong, but it should behave more
like a macOS Settings window:

- Settings must be available from the App menu and Command–Comma.
- Use a stable, noncustomizable toolbar or titlebar that remains visible.
- The active pane must be obvious and its title must reflect the visible pane.
- Restore the most recently viewed pane.
- Use a real sidebar/navigation model with keyboard navigation and clear
  selection.
- Let the content pane scroll naturally; do not trap important controls inside
  a fixed, unresizable “poster.”
- Use standard window controls and standard close behavior unless a
  nonstandard surface is essential to the HUD experience.
- Keep the live preview prominent, but do not make every setting a floating
  card.

The target is “an unusually polished macOS settings window,” not “a web app
inside a black rounded rectangle.”

Apple references:

- https://developer.apple.com/design/human-interface-guidelines
- https://developer.apple.com/design/human-interface-guidelines/designing-for-macos/
- https://developer.apple.com/design/human-interface-guidelines/settings
- https://developer.apple.com/design/human-interface-guidelines/sidebars
- https://developer.apple.com/design/human-interface-guidelines/menus

### 4. Calm hierarchy beats decoration

Use space, alignment, typography, and grouping to create hierarchy. Avoid
adding gradients, decorative illustrations, oversized headlines, excessive
corner radii, or unrelated accent colors just to make a screen feel “designed.”

The visual language should be:

- San Francisco system typography
- mostly black, near-black, white, and white at meaningful opacity levels
- one fixed blue accent for selection and interactive emphasis
- palette colors reserved for the voice visual, not Settings chrome
- continuous corner geometry, used sparingly
- subtle borders and separators instead of stacked floating cards
- motion that is quick, quiet, and removed or simplified under Reduce Motion

## Surface-by-surface comparison

| Surface | Reference / current behavior | Clone direction |
| --- | --- | --- |
| Dictation HUD | Black notch-connected surface with reactive visuals | Preserve the concept and geometry. Polish timing, contrast, and state clarity without making it more decorative. |
| Menu-bar item | Ghost mark communicates availability and active dictation | Keep it minimal, monochrome at rest, and accent-tinted only while meaningful activity is in progress. |
| Settings shell | Reference identity is a focused utility, not a document editor | Keep the left navigation and live preview, but use standard macOS window/titlebar/toolbar semantics. |
| Settings navigation | Clone uses grouped sidebar rows with a custom accent treatment | Keep the grouping, improve keyboard/focus behavior, and make selection read as native rather than a web sidebar. |
| Settings content | Clone uses large rounded cards and a custom dark palette | Retain cards for preview, charts, and genuinely grouped controls; use native grouped settings rows elsewhere. |
| Appearance preview | Clone already has a live HUD preview | Make it the source of truth for the real HUD, including visual, motion, size, reduced-motion, and microphone-state cases. |
| Insights | Clone uses metric cards and a chart | Keep the useful metrics, but prefer native Chart styling, accessible labels, system-aware colors, and a clear empty state. |
| App icon | Ghost mark is distinctive but currently feels more like an illustration than a system icon | Preserve the ghost identity, but verify macOS icon scaling, contrast, and small-size legibility before polishing the surrounding UI. |

## Recommended Settings structure

Only show sections whose behavior is implemented. Do not show placeholders.

### Appearance

Purpose: control the live Direct Dictation HUD.

- Live preview at the top, using the same rendering path and preferences as a
  real session.
- Voice visual.
- Conditional waveform or glow options.
- Reveal style.
- Long-draft behavior.
- HUD size.
- A short explanation of what changes apply immediately and what is captured
  at the start of a session.

### Sounds

- Sound set.
- Preview action.
- Volume only if Talkify owns a meaningful volume setting.

### Language

- Primary dictation language.
- Optional second language.
- The Dictation Trigger associated with each language.
- Clear explanation that Talkify does not guess the language mid-session.

### Shortcuts

- Dictation Trigger.
- Read Aloud shortcut.
- Key recorder with an explicit focus state and keyboard-accessible labels.

### Drop Transcription

- Destination behavior.
- Folder chooser when a custom destination is selected.
- Clear copy/drag/expiry behavior for the finished transcript card.

### Read Aloud

- Voice selection.
- Preview action.
- Any behavior that affects the selected text only.

### Insights

- Words dictated.
- Average pace.
- Voice time.
- Words per day.
- Empty and privacy explanations.
- Accessible chart summaries in addition to visual chart marks.

### Updates

- Current version.
- Check-for-updates action.
- Automatic update preference only if it is genuinely user-controlled.

## Layout and component guidance

Use a standard macOS window with a flexible content area. The exact size can
start near the existing 860 × 600 reference, but it must remain usable when
the content pane is narrower or taller.

Prefer these building blocks:

- NavigationSplitView or an equivalent native split/sidebar structure.
- Toolbar/titlebar for the active pane and standard commands.
- Form, LabeledContent, Picker, Toggle, Slider, Button, Menu, and native
  ScrollView behavior.
- SettingsCard only for visually important grouped content such as the live
  preview and Insights chart.
- SettingsRow for consistent labels, descriptions, and trailing controls.
- SF Symbols with semantic names and tooltips where an icon is not obvious.
- System colors and materials that adapt to light/dark appearance and
  Increase Contrast.

Avoid:

- Web-style dashboard tiles for every row.
- A custom close button replacing standard window controls without a strong
  reason.
- Using rounded rectangles as the only way to communicate grouping.
- Text embedded in images or decorative UI that VoiceOver cannot reach.
- Hard-coded colors that fail in light mode, Increase Contrast, or reduced
  transparency.
- A second settings model that can drift from AppSettings.

## Accessibility and platform behavior

This is part of the design, not a final QA pass.

- Support light and dark appearance unless a documented product decision
  explicitly keeps the surface dark-only.
- Respect Reduce Motion, Increase Contrast, and Reduce Transparency where
  those settings affect the chosen materials or animations.
- Every control needs a meaningful VoiceOver label and value.
- Every navigation item must be reachable by keyboard.
- Do not rely on color alone for selected, active, error, or dead-microphone
  states.
- Keep live numerical values monospaced where they change over time.
- Ensure the window works at smaller widths and with larger text.
- Preserve click-through and nonactivating behavior for the HUD.
- Make timed actions pause when the user is interacting with them.

## Implementation order

1. Treat this document and the existing docs/design/ files as the visual
   contract. Do not redesign the dictation state machine or HUD geometry while
   polishing Settings.
2. Establish the standard Settings window/titlebar/toolbar and Command–Comma
   behavior.
3. Keep the existing sidebar but make it a native navigation surface with
   keyboard focus, pane restoration, and a visible active pane title.
4. Refine Appearance first because it is the product's visual center of
   gravity. Keep the live preview and real HUD on the same preference path.
5. Refine each settings pane one at a time, preserving AppSettings as the
   source of truth.
6. Add light/dark, accessibility, empty, loading, error, and reduced-motion
   states before adding visual decoration.
7. Capture screenshots at a normal window size, a narrow window size, light
   appearance, dark appearance, Increase Contrast, and Reduce Motion.
8. Review each screenshot against this document before changing unrelated code.

## Spark / Muse implementation prompt

Use this as the first prompt when asking an agent to work on the clone:

~~~text
Read DESIGN.md, CLAUDE.md, CONTEXT.md, and the existing docs/design/ files
before editing anything.

We are polishing a native macOS SwiftUI/AppKit utility. Use Apple platform
conventions as the default. Preserve the Talkify notch HUD and its tested
behavior; do not redesign the dictation state machine or change unrelated
features.

First, inspect the current Settings shell and produce:
1. a short list of visual and platform mismatches,
2. the smallest implementation plan,
3. the screenshots/states needed to verify the change.

Do not start by inventing new colors, gradients, cards, or web-style layouts.
Use native macOS window, toolbar, sidebar, Form, LabeledContent, Picker,
Toggle, Slider, Button, Menu, SF Symbols, system colors, and accessibility
behavior where they fit.

Work on one pane at a time. Keep AppSettings as the single source of truth.
After each pane, run the app, capture a screenshot, and compare it against
DESIGN.md. Fix the highest-impact visible mismatch first and avoid unrelated
refactors.
~~~

## Definition of done

The design work is complete when:

- Talkify still feels immediately recognizable from its black notch HUD.
- Settings opens and behaves like a native macOS settings window.
- The active pane, title, toolbar, and keyboard behavior are obvious.
- The interface remains coherent in light/dark appearance and accessibility
  modes.
- The live preview accurately predicts the next Direct Dictation session.
- No pane is a placeholder or a dead-end.
- Screenshots show hierarchy, restraint, and consistent spacing without
  resembling a generic web dashboard.
- The clone's existing uncommitted work has either been preserved or changed
  deliberately with a documented reason.
