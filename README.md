<div align="center">
  <img src="Kairos/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="128" height="128" alt="Kairos App Icon" />
  <h1>Kairos（知时）</h1>
  <p><strong>A tactile A6 paper desk calendar for macOS with Metal page-turn physics, Chinese lunar &amp; 24 solar terms, live weather, and daily AI release highlights.</strong></p>

  <p>
    <a href="https://github.com/JohnVIP/Kairos/releases/latest"><img src="https://img.shields.io/github/v/release/JohnVIP/Kairos?color=4d6c57&label=Release" alt="Latest Release" /></a>
    <a href="https://github.com/JohnVIP/Kairos/blob/main/LICENSE"><img src="https://img.shields.io/badge/License-MIT-345c48.svg" alt="License: MIT" /></a>
    <img src="https://img.shields.io/badge/Platform-macOS%2014%2B-000000.svg?logo=apple&logoColor=white" alt="Platform: macOS 14+" />
    <img src="https://img.shields.io/badge/Swift-5-F05138.svg?logo=swift&logoColor=white" alt="Swift 5" />
    <img src="https://img.shields.io/badge/Renderer-Metal-2b5b84.svg" alt="Renderer: Metal" />
  </p>

  <p>
    <strong>English</strong> · <a href="README_ZH.md">简体中文</a>
  </p>
</div>

---

## Overview

**Kairos (知时)** places a quiet, physical A6 desk calendar right on your Mac desktop. When you open the app, there are no sidebars, dashboards, or clutter—just a single tactile calendar you can flip by hand.

Built entirely with native **Swift**, **AppKit**, and **Metal** (zero third-party runtime dependencies), Kairos combines realistic paper materials and gesture-driven page turns with everyday context: Gregorian and Chinese lunar dates, 24 solar terms, local weather, and one notable open-source AI release per day.

## Features

- **Physical A6 Desk Calendar**: True 105×148 mm A6 aspect ratio with offline-baked paper textures (`Ivory`, `Graphite`, and `Forest` holiday paper) and metallic twin-ring binding.
- **Metal 3D Page-Turn Physics**: Real-time 3D curled mesh rendering with backside paper, cast shadows, and damped settle motion. Automatically switches to instant transitions when macOS **Reduce Motion** is enabled.
- **Gesture-First Interaction**:
  - Trackpad two-finger swipe (gesture-phase aware; ignores inertial momentum and discrete mouse-wheel ticks).
  - Direct mouse drag on the page.
  - One gesture commits at most one day, with a responsive turn queue (up to 10 consecutive swipes).
- **Desktop & Window Modes**: Pin directly above your wallpaper and below normal windows, or switch to standard window mode at any time. Supports position locking, three scale presets (`Small` / `Medium` / `Large`), and physical millimeter display calibration.
- **Gregorian + Chinese Lunar Calendar**: Displays full Gregorian date (leap years & year rollover), Chinese lunar calendar, Heavenly Stems & Earthly Branches (干支生肖), 24 Solar Terms (二十四节气), and traditional festivals.
- **Live & Historical Local Weather**: Powered by [Open-Meteo](https://open-meteo.com/) (no API key required) with current conditions plus 31 past days and 15 forecast days, automatic city detection (CoreLocation + GeoIP fallback), manual city search, and `°C` / `°F` switching.
- **Daily To-Do + Offline Daily Note Fallback (Default)**: Jot down 1–3 lightweight daily tasks on the bottom card, toggle checkboxes directly on the paper face, or open the in-card editor (`⌥T`) to add, delete, clear completed, and carry over unfinished tasks from recent days. Dates with no tasks automatically display offline 24 Solar Term pentads, traditional festival notes, or seasonal daily reflections so every page looks calm and complete. Prefer official **PyTorch / Transformers / vLLM** release highlights? Switch the bottom card mode anytime in Preferences.
- **Privacy & Accessibility**: App Sandbox and Hardened Runtime enabled, zero tracking or analytics (`PrivacyInfo.xcprivacy`), single-instance guard, and VoiceOver custom actions.

## Controls & Gestures

| Action | Gesture / Shortcut |
| --- | --- |
| Next day | Drag up / left on the page, two-finger swipe up / left, or `→` / `↑` |
| Previous day | Drag down / right on the page, two-finger swipe down / right, or `←` / `↓` |
| Jump to a date | Click the top-left month header (or press `⌥M`) for the full-month picker, or choose 前往日期… (`⌥D`) |
| Return to today | Click 回到今天 in the top right while browsing, double-click the large date number, or press `Home` |
| Weather & lunar details | Click the lunar/weather strip on the page |
| Paper theatre | Weekly stories are on by default and respect a saved choice. Click the strip below the illustration or press ⌥R to play or stop without changing dates. Reduce Motion shows one scene per second. Switch to the large date in 玩法. |
| Letters to yourself | Write a future letter from 玩法. The menu shows 有信 when a letter arrives. Letters stay in the local app sandbox as plain text. Drafts last for the current session only. |
| Seasonal prints (岁时印谱) | Open from the almanac, the context menu or `⌥P`. Use the arrow keys to select a season, Return to stamp, and Esc to close. Each volume runs from Beginning of Spring through the following Greater Cold. Catch up on past terms and save a 3840 × 2160 PNG after six impressions. Progress stays on this Mac. |
| Manage daily to-dos | Click checkboxes directly on the paper face, or click the bottom card / press `⌥T` (switchable to AI events in Preferences) |
| Move calendar | Drag the top metal binding rings (or choose **Move Position** from menu) |
| Context / Menu Bar menu | Right-click the calendar or click **知时** in the macOS menu bar |

## Requirements

- **macOS 14.0+** (Apple silicon prioritized)
- **Xcode 15+** (macOS 26 SDK recommended for the latest MapKit reverse-geocoding API; falls back cleanly on older OS versions)
- **[XcodeGen](https://github.com/yonaskolb/XcodeGen)** (optional, only required if you edit `project.yml`)

## Download & Install

Download the prebuilt macOS installer matching your Mac's architecture (`arm64` for Apple silicon, `x86_64` for Intel) from [**GitHub Releases**](https://github.com/JohnVIP/Kairos/releases/latest):

1. Open `Kairos-<version>-macos-arm64.dmg` (Apple silicon) or `Kairos-<version>-macos-x86_64.dmg` (Intel) and drag **Kairos.app** into **Applications**.
2. Official releases (`v0.6.8` and later) are **signed with an Apple Developer ID certificate and notarized by Apple**—just double-click to open directly, with built-in Sparkle auto-updates verified by EdDSA signatures.

## Quick Start (Build from Source)

### 1. Clone the repository

```bash
git clone https://github.com/JohnVIP/Kairos.git
cd Kairos
```

### 2. Build & run from Xcode

Open `Kairos.xcodeproj` in Xcode and press `⌘R`.

### 3. Build & run from Terminal

```bash
# Optional: regenerate Kairos.xcodeproj if project.yml changed
xcodegen generate

# Build Debug
xcodebuild -scheme Kairos -configuration Debug -derivedDataPath build

# Launch app
open build/Build/Products/Debug/Kairos.app
```

### 4. Run Tests & Preflight Checks

```bash
# Run unit tests
xcodebuild -scheme Kairos -configuration Debug -derivedDataPath build test

# Run full preflight (generate, test, release build, entitlements & signature check)
./scripts/preflight.sh

# Package local Release zip (ad-hoc signed unless configured with a Developer ID)
./scripts/package.sh
```

### Signed in-app updates

For a public release, set `KAIROS_SPARKLE_TOOLS` to the Sparkle distribution’s `bin` directory and `KAIROS_RELEASE_NOTES` to the Chinese and English release notes when running `./scripts/package.sh`. The script uses the existing `com.ardenbuilder.kairos` signing key in the release Mac’s login Keychain. Upload both signed appcasts, the DMGs, the ZIPs, and `SHA256SUMS.txt` to the same latest GitHub Release. Keep the signed files unchanged after packaging.

When an update is ready, choose **Install and Restart** under **Settings → Menu Bar & Startup → Software Update**. Sparkle can also apply a prepared update when Kairos quits.

## Project Structure

```text
Kairos/
├── Kairos/                    # macOS application target
│   ├── App/                   # AppDelegate, entry point, single-instance guard
│   ├── CalendarCore/          # CivilDate, CalendarStore, LunarCalendar & 24 solar terms
│   ├── Desktop/               # Desktop/window-level management & placement
│   ├── Input/                 # Trackpad phase & drag gesture adapter
│   ├── News/                  # AI release catalog, parser, backoff & local cache
│   ├── PageTurn/              # Turn state machine, queue & motion settlement
│   ├── Renderer/              # Metal page-curl mesh & geometry
│   ├── Settings/              # Preferences window, SettingsStore, launch at login
│   ├── UI/                    # CoreGraphics paper painter, themes, metrics & detail panel
│   ├── Weather/               # CoreLocation/GeoIP resolver & Open-Meteo repository
│   ├── Assets.xcassets/       # AppIcon (10 macOS sizes)
│   └── Resources/             # Offline-baked paper & steel-ring textures
├── KairosTests/               # Unit tests (calendar, page turn, lunar/weather, feeds, settings)
├── scripts/                   # Material baker, AppIcon generator, preflight & packaging scripts
├── docs/                      # PRD, acceptance checklist, release preflight & HTML prototype
└── project.yml                # XcodeGen project specification
```

### Offline Asset Scripts

The paper textures (`ivory.png`, `graphite.png`, `forest.png`, `ring.png`) and the `AppIcon.appiconset` are generated deterministically by standalone Swift scripts:

```bash
# Regenerate paper and ring materials
swiftc -O Kairos/UI/DesignMetrics.swift scripts/RenderMaterials.swift -o /tmp/kairos-materials && /tmp/kairos-materials

# Regenerate AppIcon.appiconset
swiftc -O scripts/RenderAppIcon.swift -o /tmp/kairos-icon && /tmp/kairos-icon
```

## Data Sources & Privacy

Kairos is designed to be local-first and transparent:

- **No Tracking / No Analytics**: Declared in [`Kairos/PrivacyInfo.xcprivacy`](Kairos/PrivacyInfo.xcprivacy).
- **Minimal Entitlements**: Only App Sandbox (`app-sandbox`), outbound network (`network.client`), and optional approximate location (`personal-information.location`) for local weather.
- **Public Endpoints Used**:
  - Weather & city geocoding: `api.open-meteo.com`, `geocoding-api.open-meteo.com` (automatic coordinates rounded to two decimal places, with GeoIP fallback when CoreLocation is unavailable).
  - Daily AI Releases: `api.github.com` official releases for `pytorch/pytorch`, `huggingface/transformers`, and `vllm-project/vllm`.
- **Signing & Notarization**: Official GitHub Releases (`v0.6.8+`) are signed with an Apple Developer ID certificate, notarized by Apple, and stapled for direct macOS Gatekeeper approval. Local source builds default to ad-hoc signing (`-`) unless `KAIROS_CODE_SIGN_IDENTITY` and `KAIROS_NOTARY_PROFILE` are provided to `scripts/package.sh`. See [`docs/RELEASE_PREFLIGHT.md`](docs/RELEASE_PREFLIGHT.md) for details.

## Contributing

Contributions are welcome! Please read [`CONTRIBUTING.md`](CONTRIBUTING.md) and our [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md) before opening a pull request.

## Security

To report a security or privacy issue, please review [`SECURITY.md`](SECURITY.md).

## License

Licensed under the **MIT License**. See [`LICENSE`](LICENSE) for details.
