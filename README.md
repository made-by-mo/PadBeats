<p align="center">
  <img src="Assets/Rendered/HeroFrames/hero_0001.png" alt="PadBeats 3D Force Touch Trackpad Hero" width="460" />
</p>

<h1 align="center">PadBeats</h1>

<p align="center">
  A native macOS Force Touch trackpad Piano Tiles rhythm game with sub-10 ms pressure sensing, Taptic Engine feedback, live lid-angle detection, and Blender 3D studio artwork.
</p>

<p align="center">
  Built in pure Swift for <strong>macOS 15.0+</strong> (Apple Silicon MacBook Pro with Force Touch trackpad).
</p>

---

## Features

- **Hybrid Dual Play Modes**:
  - **Direct Screen (`1×4` / `1×2`)** — Play with the lid open normally on an upright 120 Hz Piano Tiles highway rendered in deep obsidian, crisp white, Electric Ice Cyan (`#22E6FF`), and Gold (`#FFD60A`) Force Touch power tiles.
  - **Trackpad Glow (`1×2`)** — Tilt the lid forward (`50°–70°`) to play directly by screen reflection off the frosted trackpad glass. Active gameplay stays **100% pure `#000000` black** with only two wide upper-screen strobe panels (Left Blue / Right Purple → blinding White = Tap! → Neon Green / Deep Red feedback) to eliminate frosted-glass washout.
- **Calm Obsidian Progressive-Disclosure UI**:
  - **Title / Home** — Seamless 36-frame Blender 3D animated floating trackpad hero, single **`PLAY`** CTA, quiet **`Scoreboard`** and **`Settings`** navigation, and live lid-angle status.
  - **Song Select** — 5 built-in tracks (*Deck the Halls*, *Für Elise*, *Ode to Joy*, *Canon in D*, and endless *Neon Finger Sprint*) with bespoke 3D sculpted cover art, instant **1-bar piano preview** when browsing, difficulty tiers (`Easy` / `Medium` / `Hard` / `Insane`), and a compact mode switcher.
  - **Scoreboard** — Personal bests filtered by difficulty and lane layout (`1×4` / `1×2`) with summary stats (`Cleared`, `S Ranks`, `Best Score`, `Max Combo`) and quick-play buttons.
  - **Preferences & How to Play** — Live animated **How to Hit** preview, rule selector (`Standard` · `Zen (No Game Over)` · `Sudden Death`), audio/haptics toggles, hardware diagnostics, and Tour reset.
- **Expressive Force Touch Gameplay**:
  - Reads raw `MultitouchSupport` contacts dynamically (`dlopen`) for strict physical-contact onset detection (`6 ms` onset window, `75 ms` debounce, hover suppression, single-tap-per-press reliability) and calibrated `forceGrams` pressure.
  - Press firmly (`>= 100g`) on **Gold ⚡ `2×`** tiles for double points and boosted `MTActuator` Taptic clicks.
  - Synthesized `48 kHz` chromatic `AVAudioUnitSampler` piano (`~1 ms` live output latency) paired with synced backing drums and subtle quarter-beat haptic pulses in Glow Mode.
- **Live Hardware Lid Angle Sensor (`IOKit.hid`)**:
  - Built-in hinge angle readout powers the guided Orange → Green tilt tour (`50°–70°` sweet spot with `47°–73°` hysteresis) in Glow Mode.
  - Automatically flips Pause, Results, and Tour overlays **upright and centered** whenever you open the lid (`>= 80°`, with `74°` hysteresis) and reveals clickable buttons.
- **Escapable Native Fullscreen & 4-Path Trackpad Lock Safety**:
  - Pure-pointer `CGEventTap` requires **only one permission** (*Privacy & Security → Accessibility*) — never Input Monitoring.
  - Launches in a standard escapable window with a real macOS `NSMenu` (`Cmd+Q`, `Cmd+F`, `Cmd+W`), instant **`Esc`** unlock, `willResignActive`/`willTerminate` teardown, watchdog fallback, and C `atexit`/signal emergency restoration hooks.

## Privacy

PadBeats runs **100% locally** on your Mac. It makes zero network requests, collects no telemetry, and stores high scores and viewer preferences solely in local `UserDefaults`.

## Installation (GitHub Releases)

Download the latest `PadBeats-<version>-arm64.dmg` from [GitHub Releases](https://github.com/made-by-mo/PadBeats/releases/latest), open it, and drag **PadBeats.app** to **Applications**.

### First-Launch Gatekeeper Note (Ad-Hoc Signed Build)

Because this open-source build is ad-hoc signed rather than notarized with a paid Apple Developer ID, macOS Gatekeeper will prompt the first time you open it. After moving **PadBeats.app** to `/Applications`, either:

- Run once in Terminal:
  ```bash
  xattr -dr com.apple.quarantine /Applications/PadBeats.app
  ```
- **Or** open *System Settings → Privacy & Security*, scroll to the PadBeats notice, and click **Open Anyway**.

### Optional Accessibility Permission

To freeze the cursor and prevent accidental desktop clicks while tapping the trackpad during songs:
1. Open *System Settings → Privacy & Security → Accessibility*.
2. Toggle **PadBeats** **ON** (the app can open this screen directly via *Settings → Open Accessibility Settings*).

## Build from Source

Requires Xcode / Swift 6.0+ on macOS 15+:

```bash
git clone https://github.com/made-by-mo/PadBeats.git
cd PadBeats
swift test
chmod +x scripts/build-app.sh
./scripts/build-app.sh
open build/PadBeats.app
```

Running `./scripts/build-app.sh` produces both `build/PadBeats.app` (with all bundled Blender 3D assets and `AppIcon.icns`) and the drag-to-install `build/PadBeats.dmg` + `build/SHA256SUMS.txt`.

## Keyboard Controls

| Key | Context | Action |
| :--- | :--- | :--- |
| `Space` / `Enter` | Home / Song Select / Tour / Paused / Results | Enter Song Select / Play / Advance / Resume / Retry |
| `L` | Home / Song Select | Open Scoreboard |
| `,` | Home / Song Select / Scoreboard | Open Preferences |
| `↑` / `↓` | Song Select / Results | Select Track (triggers 1-bar preview on Song Select) |
| `←` / `→` | Song Select | Cycle Difficulty (`Easy` / `Medium` / `Hard` / `Insane`) |
| `M` | Song Select / Settings | Switch Play Mode (`Direct Screen` ↔ `Trackpad Glow`) |
| `G` | Song Select / Settings / Paused | Toggle Grid (`1×4` ↔ `1×2`, Direct Screen) |
| `Z` / `S` | Song Select / Settings | Toggle **Zen Mode** (No Fail) / **Sudden Death** (`1-Life`) |
| `B` | Anywhere | Toggle Backing Drum Groove |
| `1`–`4` | Playing | Direct lane tap fallback |
| `R` | Paused | Restart Track |
| `T` | Paused / Results (Trackpad Glow) | Re-run Guided Tilt Tour |
| `Esc` | Any Sub-Screen / Gameplay | Back / Pause / Exit Fullscreen |
| `Cmd+F` / `Cmd+Q` / `Cmd+W` | Anywhere | Toggle Fullscreen / Quit / Close |
| `D` | Non-playing | Toggle Diagnostics HUD |

## Hardware Diagnostics CLI

Run the headless smoke test to verify built-in display geometry, lid-angle sensor, `MultitouchSupport`, Force Touch actuator, Accessibility trust, and audio output latency:

```bash
build/PadBeats.app/Contents/MacOS/PadBeats --smoke-test
```

## Troubleshooting

- **Cursor moves or clicks desktop during play**: Enable **PadBeats** under *System Settings → Privacy & Security → Accessibility*.
- **Trackpad Glow reflection looks faint**: Increase MacBook display brightness and lower room lighting; make sure the lid is tilted between `50°` and `70°` during Step 1 of the Glow Tour.
- **No game over / practice mode**: Toggle **Zen Mode** in *Preferences* or press **`Z`** on Song Select so misses never end a song.
- **Older Macs / Intel**: PadBeats targets Apple Silicon MacBook Pros with macOS 15+ and Force Touch trackpads (some hardware-specific `MultitouchSupport` offsets and lid-sensor usage IDs are verified on MacBook Pro 16").

## License

MIT
