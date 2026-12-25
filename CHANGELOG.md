# Changelog

All notable changes to **Kairos (知时)** are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Changed
- Rebranded application, Xcode project, targets, bundle identifier (`com.ardenbuilder.kairos`), and documentation to **Kairos (知时)**.
- Generated a complete 10-size macOS `AppIcon.appiconset` via `scripts/RenderAppIcon.swift`.
- Adopted macOS 26 `MKReverseGeocodingRequest` with automatic fallback on earlier macOS versions and updated Xcode recommended project settings.
- Added standard open-source repository documentation, issue/PR templates, CI workflow, and hardened `.gitignore`.

### Fixed
- Sized and scrolled `DetailPanel` from the top on first open.
- Resolved current weather city accurately via CoreLocation with VPN-safe GeoIP fallback.

## [0.4.7] - 2026-12-25

### Added
- Metal-based 3D paper-curl renderer (`PaperFlipView`) with offline-baked paper and steel-ring textures (`scripts/RenderMaterials.swift`).
- Chinese lunar calendar, Heavenly Stems & Earthly Branches, 24 solar terms, and traditional festival rendering.
- Local weather display via Open-Meteo with city search, `°C`/`°F` unit toggle, and detail overlay.
- Daily AI release highlights from official PyTorch, Hugging Face Transformers, and vLLM GitHub Releases.
- macOS App Sandbox, Hardened Runtime, `PrivacyInfo.xcprivacy`, single-instance guard, and feed retry/exponential backoff.
- Preferences window, paper themes (Ivory / Graphite / Forest holiday paper), size presets, display mm calibration, Reduce Motion support, and VoiceOver custom actions.
