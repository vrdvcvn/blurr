<p align="center"><img src="docs/design/app-icon.png" width="128" alt="Blurr"></p>

# Blurr

Turn your head away from your Mac and the screen blurs. The further you turn, the less anyone else can read.

Blurr is a small menu bar app that uses the motion sensors in your AirPods. It is made for cafes, trains and shared desks.

![A made-up letter shown clear while facing the screen, softly blurred while turning away, and unreadable after looking away](docs/images/look-away.png)

*Illustration with a made-up letter.*

## What you need

- macOS 14 or later
- AirPods with head tracking, such as AirPods Pro. Blurr has been tested with AirPods Pro on an Apple silicon Mac. The download includes an Intel build, which has not been tested.

## Install

1. Download `Blurr-0.2.dmg` from the [latest release](https://github.com/vrdvcvn/blurr/releases/latest).
2. Open it and drag **Blurr** onto **Applications**.
3. Open Blurr. macOS will say it cannot check the app. Click **Done**.
4. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to Blurr.
5. Open Blurr again and confirm.

You only do this once. Blurr is not notarized by Apple, because that needs a paid developer account. If you would rather not trust a download, [build it yourself](#build-it-yourself).

Blurr lives in the menu bar, not the Dock.

## Use

1. Put your AirPods in.
2. Click the Blurr icon (**BBB**) and choose **Blurr** to switch it on. Allow motion access when macOS asks.
3. Look at your screen and hold still for two seconds. The target ring fills, and that is your base position.

Now turn your head. Looking back clears the screen.

| | |
|---|---|
| Switch Blurr on or off | **⌃⌥⌘O** |
| Set the base to where you are looking now | **⌃⌥⌘B** |
| Screen stuck hidden? | Shake the mouse side to side: it clears for 10 seconds |

Blurr stays on until you switch it off. It pauses when your AirPods disconnect, when the Mac sleeps or the screen locks, and finds your base again afterwards. After the Mac restarts it starts switched off.

While your head is still and the screen is clear, the base slowly follows you, so shifting in your seat does not add blur.

## Make it yours

**Style** is either **Blur** or **Darken**.

**Angles** decides how far you can turn before hiding starts, and where the screen is fully hidden, separately for left, right, up and down. The sliders move in 1° steps.

<img src="docs/images/angles-menu.png" width="440" alt="The Angles menu: presets Strict, Normal, Relaxed and Custom, a second monitor choice, and a slider for each direction">

- **Strict**, **Normal** and **Relaxed** are ready-made.
- **Custom** is yours. Change any angle and it is saved there.
- **Second monitor** gives you 20° more room on that side.
- **Set by looking**: turn to where the screen should be hidden and hold.
- **Guided setup** walks you through all four directions.

**Launch at Login** and **Shake Mouse to Unblur** are in the same menu.

## Privacy and battery

- No camera, no screen recording, no network connections. Blurr reads head angles from your AirPods and stores only your settings, on your Mac.
- Switched off, Blurr asks for no motion data. In a one-minute check on an Apple silicon Mac it used 0.01 seconds of processor time.
- Tracking used about 1.5% of one processor core with the Angles menu closed.
- How much tracking adds to AirPods battery drain has not been measured.

## Limits

- Blurr is a privacy cover, **not a lock**. Anyone at your Mac can shake the mouse or switch it off.
- Taking your AirPods out shows the screen again.
- A sharp bend on a train can read as a head turn. Press **⌃⌥⌘B** to set a new base.
- The adjustable blur relies on an undocumented macOS feature. If an update removes it, Blurr falls back to a frosted glass effect. **Darken** does not depend on it.
- All screens hide together.

## Build it yourself

You need Swift 6, from Xcode or the Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/vrdvcvn/blurr.git
cd blurr
./scripts/install.sh
```

This puts Blurr in `~/Applications`. Because it is signed only on your machine, macOS may ask for motion access again after you rebuild.

Other scripts: `./scripts/test.sh` runs the tests, and `./scripts/make-dmg.sh` makes the disk image.

The angle maths, base finding and app state live in `Sources/BlurrCore`, which is tested without any hardware. `Sources/Blurr` holds the AirPods, window and menu code. The [design notes](docs/superpowers/specs/2026-12-03-blurr-design.md) explain the choices.

## License

[MIT](LICENSE)
