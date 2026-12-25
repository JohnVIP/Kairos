# Contributing to Kairos

Thank you for your interest in contributing to **Kairos (知时)**!

## Getting Started

1. Fork the repository and clone your fork:
   ```bash
   git clone https://github.com/<your-username>/Kairos.git
   cd Kairos
   ```
2. Ensure you have **macOS 14.0+**, **Xcode 15+**, and optionally **[XcodeGen](https://github.com/yonaskolb/XcodeGen)** (`brew install xcodegen`).
3. If you add, rename, or remove source files or build settings, edit `project.yml` and regenerate the Xcode project:
   ```bash
   xcodegen generate
   ```
4. Build and run the test suite:
   ```bash
   xcodebuild -scheme Kairos -configuration Debug -derivedDataPath build test
   ```

## Guidelines

- **Keep dependencies minimal**: Kairos intentionally relies only on native Apple frameworks (`AppKit`, `Metal`, `CoreGraphics`, `CoreLocation`, `MapKit`, `Foundation`). Please open an issue before introducing any external dependency.
- **Respect privacy & sandboxing**: Do not add telemetry, tracking, unnecessary entitlements, or hardcoded credentials.
- **Write tests**: Add or update unit tests under `KairosTests/` for calendar logic, page-turn state transitions, weather/news parsing, or settings persistence.
- **Visual changes**: Include before/after screenshots or screen recordings in your pull request when changing paper layout, themes, animations, or preferences UI.
- **Commit messages**: Use concise, descriptive prefixes such as `feat:`, `fix:`, `refactor:`, `docs:`, `test:`, or `chore:`.

## Pull Request Process

1. Create a feature or fix branch from `main`.
2. Ensure all tests pass (`xcodebuild -scheme Kairos -configuration Debug -derivedDataPath build test`).
3. Confirm no local artifacts, certificates, or personal data are staged (`git status`).
4. Open a pull request against `main` using the PR template.
