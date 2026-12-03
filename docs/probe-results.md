# Probe results

## AirPods motion (2026-12-03, AirPods Pro, macOS 26.6.2): PASSED

- A locally (ad-hoc) signed app received motion after the user allowed access. Authorization was `notDetermined` (0) at launch.
- About 50 samples per second.
- The connect callback fired for already-connected AirPods (0.09 s after start).
- Putting the AirPods in the case produced disconnect, connect, disconnect within 1.5 s.
- Device frame: x right, y forward, z up. Left turn rotates about +z, looking up about +x, left tilt about -y (axis components 0.98 or more).
- Facing the screen read as about 40 degrees downward. Turning left, the user also raised their head to near level.

| Pose | x | y | z | w | yaw | pitch |
|---|---|---|---|---|---|---|
| front | -0.37184 | 0.10283 | 0.14159 | 0.91166 | 26.1 | -40.5 |
| left | -0.25517 | 0.19595 | 0.66609 | 0.67292 | 91.0 | -4.7 |
| up | 0.13792 | 0.17331 | 0.16006 | 0.96194 | 15.9 | 18.7 |
| front again | -0.36933 | 0.09422 | 0.10005 | 0.91908 | 19.7 | -41.3 |
| left tilt | -0.26999 | -0.24015 | 0.20825 | 0.90888 | 18.0 | -36.2 |

## Adjustable blur (2026-12-03, one screen): PASSED

- Both symbols present and `apply` succeeded on every call.
- Checked by the user: blur grew smoothly, nothing was readable at the end, clicks passed through.
- Maximum radius: 64. Tint at full strength: black at 0.6 opacity.
