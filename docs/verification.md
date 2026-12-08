# Verification, 2026-12-03

Version 0.1 (0.2 changes are small: see CHANGELOG), macOS 26.6.2, Apple silicon, AirPods Pro.

## Automated

`./scripts/test.sh`: 63 tests of angle mapping, base finding, drift, app state, settings, setup and shake detection. The menu, window and AirPods code has no automated tests.

## By hand, with AirPods

Confirmed working by the user during development: blur strength following head turns, click-through, setting the base, the Angles menu, set by looking, guided setup, mouse shake and the base ring.

## Disk image

Checked: contains both arm64 and x86_64, passes `codesign --verify --strict`, ad-hoc signed.

## Processor use

- Off: processor time went from 0.17 s to 0.18 s over 60 seconds. Resident memory about 44 MB.
- Tracking: about 1.5% of one core with the Angles menu closed, measured on an earlier build.

## Not yet verified

- Installing from the disk image on a Mac that has never run Blurr.
- Running on an Intel Mac, and on macOS 14 or 15.
- The final build with AirPods in: motion permission prompt, guided setup cancel, first-launch hint.
- Sleep and lock, and Launch at Login across a real restart.
- AirPods battery drain with Blurr tracking compared with off.
