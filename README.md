# Flipper Emu (iOS, landscape only)

Touch-driven Flipper Zero UI simulator. Orange 128x64 screen, D-pad, Back button.
Tap the screen = OK, swipe the screen = D-pad direction. All data is fake.

## Build the IPA on GitHub (works from a phone)
1. github.com -> New repository. Make it Public (GitHub's macOS build minutes are free for public repos).
2. Add file -> Upload files. Pick `project.yml` and the five `.swift` files from this folder. Commit.
3. Add file -> Create new file. Name it `.github/workflows/build.yml` (typing the slashes makes the folders).
   Paste the contents of `build-workflow.yml`. Commit.
4. Actions tab -> "Build IPA" -> wait about 5-10 minutes -> open the finished run -> Artifacts -> `FlipperEmu-ipa`.
   The download is a zip with `FlipperEmu.ipa` inside.
5. The IPA is unsigned: install it with Sideloadly, AltStore or TrollStore, which sign it for you.
If the run fails, open the red step and copy the error lines.

## Companion app: what is real
- Bluetooth (real): Hub -> Bluetooth -> Scan uses CoreBluetooth. iOS shows its own Bluetooth prompt. Tap your
  Flipper to connect and read battery, model and firmware. Turn Bluetooth on in the Flipper and make sure no
  other phone is connected to it. If iOS asks to pair, the PIN is shown on the real Flipper's screen.
- Wi-Fi (real, with limits): Hub -> Wi-Fi Devboard -> Connect pops "Allow app to access Wi-Fi networks?" on the
  emulator screen (OK = Allow). Allow triggers the real iOS location prompt, then the app shows the network the
  iPhone is on (name, BSSID, security, IP). iOS never lets apps scan other networks, and a real Wi-Fi devboard
  plugs into the Flipper, not the phone, so neither can be done from here.
- The network name needs the "Access WiFi Information" capability. The entitlement is in project.yml, but the
  unsigned CI IPA can't carry it: open the project in Xcode, pick your team (paid Apple Developer account) and run.
  Without it everything else still works and the name shows as hidden.
- The menus on the emulator screen (Sub-GHz, NFC, ...) are still a simulation.
