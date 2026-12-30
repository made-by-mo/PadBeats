# PadBeats — Progressive-Disclosure Rhythm Game Specification

**PadBeats** is a native macOS Force Touch trackpad Piano Tiles rhythm game built around a **calm, low-color, progressive-disclosure User Journey** (designed in Stitch, `PadBeats Calm Obsidian` `DESIGN.md`), powered by `MultitouchSupport`, `MTActuator` haptics, the hardware `LidAngleSensor` (`IOKit.hid`), pure-pointer `CGEventTap` Trackpad Lock, and a low-latency `AVAudioUnitSampler` piano + backing drum engine.

---

## Color System (`PadBeats Calm Obsidian`)
- **Base Neutrals:** Deep Obsidian `#07080B`, Elevated Charcoal `#111319`, Elevated Selection `#181B24`, Pure White `#F5F7FA`, Cool Silver `#8B92A3`.
- **Single Signature Accent:** Electric Ice Cyan `#22E6FF`.
- **Strict Semantic Accents Only:** Warm Gold `#FFD60A` (`Rank S`, `NEW BEST`, Force Touch `2×` tiles), Soft Crimson `#FF3B5C` (`Hearts`, `Sudden Death`, `MISS`), Emerald `#00E58A` (`PERFECT`, Green Tilt Lock, Granted).
- *(Trackpad Glow active `.playing` stays 100% pure `#000000` with Left Blue `#0088FF` / Right Purple `#D400FF` → White `#FFFFFF` → Green `#00FF55` strictly for frosted-glass legibility.)*

---

## User Journey
1. **Title / Home (`TitleHomeView`)** — Atmospheric concentric pulse stage, stylized MacBook trackpad silhouette, bold **`PLAY [SPACE]`** CTA, and quiet bottom navigation for **`Scoreboard`**, **`Settings`**, and live `Lid °` status.
2. **Song Select (`SongSelectView`)** — Clean 5-track list with procedural monochrome + Ice Cyan artwork (`TrackArtworkView`), instant **1-bar piano preview** on track change, compact Mode pill (`Direct Screen | Trackpad Glow`), `?` How-to-Hit popover, Settings gear, Difficulty pills (`Easy / Medium / Hard / Insane`), and single **`PLAY`** CTA.
3. **Scoreboard (`ScoreboardView`)** — Personal bests filtered by Difficulty & Lane Layout (`1×4` / `1×2`), 4-stat summary (`Cleared`, `S Ranks`, `Best Score`, `Max Combo`), and quick `Play` button per track.
4. **Preferences & How to Play (`SettingsView`)** — Play Mode switch paired with live animated `ModeHowToPlayPreview`, Lane Layout, Rule segmented control (`Standard · Zen (No Fail) · Sudden Death`), Audio & Haptics toggles, live Lid Angle & Accessibility status, Diagnostics HUD toggle, and `Reset Tilt Tour`.
5. **Gameplay, Pause & Results (`DirectScreenStageView` / `TrackpadGlowStageView` / `ResultOverlayView`)** — Restrained Ice Cyan + Gold ⚡ highway (lid open) or pure `#000000` dual-panel Glow reflection (lid tilted `50°–70°`), with live lid-angle auto-orientation flipping Pause & Results upright (`>= 80°`) and revealing clickable actions.

---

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
| `Z` / `S` | Song Select / Settings | Toggle Zen (No Fail) / Sudden Death (`1-Life`) |
| `B` | Anywhere | Toggle Backing Drum Groove |
| `1`–`4` | Playing | Direct lane tap fallback |
| `R` | Paused | Restart Track |
| `T` | Paused / Results (Trackpad Glow) | Re-run Guided Tilt Tour |
| `Esc` | Any Sub-Screen / Gameplay | Back / Pause / Exit Fullscreen |
| `Cmd+F` / `Cmd+Q` / `Cmd+W` | Anywhere | Toggle Fullscreen / Quit / Close |
| `D` | Non-playing | Toggle Diagnostics HUD |
