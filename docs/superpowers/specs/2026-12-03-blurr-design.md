# Blurr: design

Date: 2026-12-03. Size: a project. Status: approved 2026-12-03.

Items marked **(my call)** were not discussed and are open to change.

## Intent

A Mac menu bar app that hides the screen when you turn your head away from it, using AirPods head tracking. It is for privacy in places like a cafe or a train, so other people can't read your screen while your attention is elsewhere.

## Goals

- The further your head turns from your base position, the more the screen is blurred or darkened. Past the full angle it stays fully hidden.
- Switched on and off from the menu bar.
- Drains as little Mac and AirPods battery as possible.

## Non-goals

- Detecting people behind you, or using the camera.
- Hiding only some monitors. All screens change together.
- Mac App Store distribution.
- iPhone or iPad versions, or headphones without motion sensors.

## Anti-goals

The app has failed if any of these happen:

- The screen stays hidden while you face it and there is no quick way out.
- The screen is still readable at the full angle.
- It uses motion tracking while switched off.
- The overlay blocks clicks or typing.

## Environment

- macOS 26.6.2, Apple silicon, AirPods Pro.
- Swift 6.3.3 with Command Line Tools only (no full Xcode).
- `CMHeadphoneMotionManager` is available from macOS 14, which is the minimum target **(my call)**.

## Approaches

| Blur approach | Trade-off |
|---|---|
| A. Apple's frosted glass (`NSVisualEffectView`) faded in | Public and low power, but fixed strength, so text shows faintly at in-between angles |
| B. Undocumented window blur (`CGSSetWindowBackgroundBlurRadius`) | Blur strength follows head angle. Could break in a macOS update |
| C. Screen capture with our own blur | Full control, but needs Screen Recording permission and costs the most battery |

**Chosen: B, with A as the automatic fallback.** B matches "more turn, more blur" without C's battery cost. C was dropped for that reason. Web-based app frameworks such as Electron were dropped as too heavy for a menu bar app.

**Unproven:** the function for B exists on this Mac, but its look has not been tested.

## Behaviour

### States

| State | Screen | Menu status line |
|---|---|---|
| Off | Normal | Off |
| On, no AirPods | Normal | Waiting for AirPods |
| On, finding base | Normal | Look at your screen and hold still |
| On, tracking | Follows head angle | Tracking |
| Motion access denied | Normal | Motion access needed (click opens System Settings) **(my call)** |

- On stays on until you turn it off, and off stays off. This is remembered across quitting and restarting.
- When AirPods disconnect, tracking pauses and the screen returns to normal. When they reconnect, it resumes by finding a new base.
- If no motion data arrives for 1 second (for example both AirPods taken out), treat it as a disconnect **(my call)**.
- When the Mac sleeps, the display sleeps or the screen locks, motion updates stop. On return, it finds a new base **(my call)**.

Accepted consequence: pulling the AirPods out while looking away shows the screen again.

### Base position

1. After turning on, reconnecting or waking, the base is set automatically once the head has stayed within 3° for 2 seconds **(my call on the numbers)**.
2. **Set as Base** (menu or shortcut) sets it immediately to the current head position and starts tracking, even if automatic base finding is still waiting. It does nothing while Blurr is off or no motion data is arriving **(my call)**.
3. **Drift correction:** while the screen is completely clear, the base slowly follows the head, with a time constant of about 30 seconds **(my call)**. It is frozen whenever any blur or darkening is showing. This applies to automatic and manual bases alike.

The app cannot see where the screen is. If you reconnect while looking elsewhere and hold still, that becomes the base until you press Set as Base. A sharp train bend can also exceed the clear zone, and the shortcut fixes it.

### Angles

| Direction from base | Starts | Full |
|---|---|---|
| Left | 15° | 60° |
| Right | 15° | 60° |
| Up | 15° | 60° |
| Down | 20° | 60° |

- Each value is adjustable per direction. For a monitor on one side, raise that side's start and full angles.
- For each axis, `f = clamp((angle - start) / (full - start), 0, 1)`. Take the larger of the horizontal and vertical `f`.
- Strength is `1 - (1 - f)²`, so the screen gets hard to read well before the full angle **(my call on the curve)**.
- Head tilt toward a shoulder is ignored **(my call)**.
- Left and right are measured around the vertical (gravity) axis, and up and down as change in elevation, so a base that looks 30° downward works correctly. When the head points nearly straight up or down, keep the last left/right value.
- Light smoothing removes jitter. A quick head turn should reach full strength within about 0.3 seconds **(my call)**.

### Styles

- **Blur** (default **(my call)**): blur radius grows with strength. At full strength, no text of any size should be readable, adding a dark tint if blur alone is not enough.
- **Darken:** a black layer whose opacity equals strength. Fully black at full strength.
- **Fallback:** if the function for B is missing or returns an error, Blur uses A automatically, with the frosted layer's opacity equal to strength. There is no manual setting for it (removed 2026-12-03 at the user's request).

### Overlay

- One borderless window per display, above the menu bar, Dock, full-screen apps and notifications, on all Spaces **(my call)**.
- Mouse and keyboard input pass through it.
- It follows displays being plugged in, removed or rearranged.
- If the app quits or crashes, the screen is normal.

### Menu

```
◐
┌──────────────────────────┐
│ Blurr               [ON] │
│ Tracking                 │
│──────────────────────────│
│ Set as Base       ⌃⌥⌘ B  │
│ Style                  > │  Blur / Darken
│ Adjust Angles…           │
│ Launch at Login          │
│──────────────────────────│
│ Quit                     │
└──────────────────────────┘
```

- Angles are edited in the angle window below, in 5° steps (start 0° to 60°, full 10° to 120°, full always at least 10° above start).
- Shortcuts work from any app: ⌃⌥⌘B sets the base, ⌃⌥⌘O turns Blurr on or off **(my call on the keys)**. They are the way out if the menu is hidden under the overlay.
- Launch at Login is off by default **(my call)**. Without it, an "on" setting resumes only when you open the app.

### Angle window (added 2026-12-03, approved from a mockup)

**Adjust Angles…** replaces the nested Angles menus with one small window:

- Presets, as start/full for left, right, up, down: Strict 10/40, 10/40, 10/45, 15/45. Normal 15/60, 15/60, 15/60, 20/60 (the defaults). Relaxed 25/80, 25/80, 25/70, 30/70.
- Second monitor: None, On the left, On the right. The chosen side's start and full are 20° higher.
- A bar per direction with two draggable handles (blur starts, fully hidden) and a dot showing the head's current angle.
- **Set by looking:** turn toward that direction (at least 15°) and hold for 1.5 seconds; that becomes the fully hidden angle, rounded to 5°. The screen does not hide while this is running. It gives up after 20 seconds.

The menu bar icon is a sharp B with two blurred echoes to its right, dim when off, brighter while waiting, solid while tracking. The app icon is "Blurr" on dark green, sharp at the B and blurred toward the last r.

### Revision (2026-12-03, after trying the angle window)

This replaces the separate angle window described above.

- **Adjust Angles** is now a side menu named **Angles** in the menu bar menu, holding the same controls. Nothing opens as a separate window.
- Presets are Strict, Normal, Relaxed and **one** Custom. Any hand adjustment (handle, set by looking, guided setup) makes the current angles and monitor choice Custom. Choosing a preset leaves Custom intact, and choosing Custom restores it.
- **Guided Setup** shows large prompts: face the screen, then left, right, up and down, returning to the screen between each. The result is saved as Custom. A step gives up after 20 seconds.
- While the base is being found, the menu bar icon becomes a target ring that fills, with a small bubble under it saying to look at the screen and hold still.
- **Shake Mouse to Unblur** (on by default): shaking the pointer side to side while the screen is hidden clears it and finds the base again. The mouse is watched only while the screen is hidden. Accepted consequence: anyone at the Mac can do this; Blurr is a privacy cover, not a lock.

### Revision 2 (2026-12-03, user feedback)

These replace the matching points above.

- The menu shows no status line for Off or Tracking; the tick is enough. It appears only for Waiting for AirPods and Motion access needed.
- **Guided setup** is a button inside the Angles side menu.
- Starting **Set by looking** or guided setup closes the menu. Prompts appear large at the screen edge the head is turning toward, with a short sound when an angle is saved. Afterwards the screen stays clear until the head comes back.
- A mouse shake clears the screen for 10 seconds and **keeps the base**.
- After the Mac restarts, Blurr comes up switched off, including when opened by Launch at Login. Quitting and reopening without a restart still remembers on or off.

## Battery

- Motion updates run only when Blurr is on, AirPods are connected and the Mac is awake and unlocked.
- Waiting for AirPods relies on connection notifications, with no polling.
- The overlay redraws only when strength visibly changes, and its windows are removed when strength is zero.
- No timers or animation while off.

No battery figures are promised. Measure the app's energy use in Activity Monitor while off, tracking and fully blurred, and compare AirPods drain over an hour with it on and off.

## Build

- Native Swift and AppKit menu bar app with no Dock icon, built with Swift Package Manager and a script that assembles and locally signs `Blurr.app` with the motion usage description **(my call)**.
- Global shortcuts use a method that needs no Accessibility permission.
- Keep the angle maths, base logic and state changes separate from AirPods and window code, so they can be tested without hardware.

### First step: prove the two risks

Before building the rest:

1. A locally built app receives motion data from these AirPods.
2. Approach B gives a smooth, adjustable blur on this macOS version.

If the first fails, stop and revisit the design. If the second fails, report it and continue with A.

## Done when

- Automated tests cover the angle mapping, base finding, drift correction and state changes.
- Checked by hand with AirPods: each direction at its start and full angle, a base set while looking down, both styles, disconnect and reconnect, sleep and lock, an external monitor, both shortcuts, and clicking through the overlay.
- Settings survive a restart.

## Left to the builder

Code structure, smoothing method, maximum blur radius and tint, icons, and the exact wording of the permission prompt.
