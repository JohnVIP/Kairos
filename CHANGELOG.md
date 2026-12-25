# Changelog

All notable changes to **Kairos (知时)** are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## [0.4.7] - 2026-12-26

### Added
- Initial public open-source release of **Kairos (知时)** under the MIT License (`com.ardenbuilder.kairos`).
- Metal-based 3D paper-curl renderer (`PaperFlipView`) with offline-baked paper and steel-ring textures (`scripts/RenderMaterials.swift`).
- Programmatically generated 10-size macOS `AppIcon.appiconset` (`scripts/RenderAppIcon.swift`).
- Chinese lunar calendar, Heavenly Stems & Earthly Branches (干支生肖), 24 solar terms (二十四节气), and traditional festival rendering.
- Local weather display via Open-Meteo with CoreLocation + GeoIP auto-detection, manual city search, `°C`/`°F` unit toggle, and detail overlay.
- Daily AI release highlights from official PyTorch, Hugging Face Transformers, and vLLM GitHub Releases.
- macOS App Sandbox, Hardened Runtime, `PrivacyInfo.xcprivacy`, single-instance guard, and feed retry/exponential backoff.
- Preferences window, paper themes (Ivory / Graphite / Forest holiday paper), size presets, physical display mm calibration, Reduce Motion support, and VoiceOver custom actions.
- Separate macOS `arm64` (Apple silicon) and `x86_64` (Intel) `.dmg` and `.zip` packaging with `SHA256SUMS.txt` (`scripts/package.sh`).

### Fixed
- Sized and scrolled `DetailPanel` from the top on first open.
- Resolved current weather city accurately via CoreLocation with VPN-safe GeoIP fallback.
- Adopted macOS 26 `MKReverseGeocodingRequest` with automatic fallback on earlier macOS versions.
