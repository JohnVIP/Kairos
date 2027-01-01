# Changelog

All notable changes to **Kairos (知时)** are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## [0.6.9] - 2027-01-01

### 简体中文

- 修复天气设置为「自动定位」时，后台定时刷新、唤醒或手动刷新可能反复弹出 macOS 位置权限授权提示框的问题。
- 后台静默刷新现仅在已获授权时使用 CoreLocation 静默定位；未授权或处于未决定状态时不再弹窗，自动静默回退至国内直连 / 时区校验 GeoIP 定位；仅在用户主动切换为「自动定位」时至多提示一次。

### English

- Fixed an issue where background weather refreshes, system wake, or manual refreshes could repeatedly trigger the macOS Location Services authorization prompt when Automatic Location is enabled.
- Silent background refreshes now use CoreLocation only when already authorized; when not determined or denied, Kairos no longer prompts and silently falls back to domestic direct / timezone-validated GeoIP, requesting permission at most once only when the user explicitly switches into Automatic Location.

## [0.6.8] - 2026-12-31

### 简体中文

- 新增 9 套中国传统与法定节日翻页庆祝动画：翻页或跳转至元旦、春节、除夕、元宵、清明、端午、七夕、中秋、重阳、冬至、腊八、国庆、圣诞时，纸面内自动绽放克制优雅的专属动画；完全穿透点击与手势、静止零占用，并尊重「减少动态效果」与「节日纸面」设置。
- 新增中国法定节假日放假与调休安排（依据国务院办公厅 2025–2027 年官方通知），在纸面眉标、整月日历、黄历天气详情页及 VoiceOver 中清晰展示「休」与「班」标识。
- 正式支持 Apple Developer ID 签名与 Apple 公证（Notarization），安装包下载后即可直接打开。

### English

- Added 9 bespoke, paper-clipped Chinese festival page-turn celebrations (for New Year, Spring Festival, New Year’s Eve, Lantern Festival, Qingming, Dragon Boat, Qixi, Mid-Autumn, Double Ninth, Winter Solstice, Laba, National Day, and Christmas). Animations are 100% click-through, self-terminating with 0% idle CPU, and respect Reduce Motion and the Festival Paper setting.
- Added official China statutory holiday (`休`) and adjusted makeup-workday (`班`) schedules for 2025–2027 (based on State Council General Office notices), shown across the A6 paper face, month picker, almanac/weather detail sheet, and VoiceOver.
- Enabled Apple Developer ID code signing and Apple Notarization so downloaded packages open directly without Gatekeeper warnings.

## [0.6.7] - 2026-12-30

### 简体中文

- 修复 v0.6.6 的临时签名安装包在部分 Mac 上启动时无法加载 Sparkle 的问题。
- 打包时验证解压后应用的签名，并在构建机器支持的架构上实际运行启动检查。

### English

- Fixed a startup failure in the ad-hoc signed v0.6.6 packages that prevented Sparkle from loading on some Macs.
- Packaging now verifies the extracted app’s signature and runs a launch check on architectures supported by the build machine.

## [0.6.6] - 2026-12-30

### 简体中文

- 自动下载并验证更新后，可在「偏好设置 → 菜单栏与启动 → 软件更新」点击「安装并重启」。
- 更新包和更新源均有独立签名。安装服务验证签名后再替换应用。
- 如果邮局有未封存的草稿，退出前会提示处理。

### English

- Once an update downloads and passes verification, choose **Install and Restart** in Settings → Menu Bar & Startup → Software Update.
- Update packages and update feeds are signed. The installer verifies their signatures before replacing the app.
- If a letter draft is still open or unsent, Kairos prompts you before quitting.

## [0.6.5] - 2026-12-30

### 简体中文

- 应用启动后检查更新，运行期间每 6 小时复查。菜单栏也可手动检查。
- 默认自动下载与 Mac 芯片匹配的正式版 DMG，并核对 GitHub 提供的 SHA-256 摘要。可在偏好设置关闭自动下载。
- 下载完成后可在 Finder 中查看安装包，自行选择安装时间。

### English

- Kairos checks for updates at launch and every six hours while running. You can also check manually from the menu bar.
- Kairos automatically downloads the stable DMG for your Mac chip and verifies it against GitHub’s SHA-256 digest. You can turn off automatic downloads in Settings.
- Once the download completes, reveal the installer in Finder and install it at your convenience.

## [0.6.4] - 2026-12-30

### Fixed
- Prevent an overnight crash by handling system calendar and wake notifications on the main thread.
- Only create the post office window when it is opened.

## [0.6.3] - 2026-12-26

### Changed
- Redesigned Preferences with five sidebar sections, selectable paper previews and a live menu bar preview.
- Improved city search, display calibration feedback and keyboard navigation in small windows.

## [0.6.2] - 2026-12-26

### Added
- Customizable menu bar display styles with a dynamic calendar icon and monochrome brand icon.
- Redesigned weather and lunar calendar details with weather metrics and a five-day forecast.

## [0.6.1] - 2026-12-26

### Changed
- Redrew all twelve monthly stories with layered landscapes and animated characters. Click the caption or press ⌥R for display-synchronised playback. Saved choices are preserved.
- Added seasonal illustrations and phrase-aware line breaks to daily notes. Long AI titles can wrap onto a second line.
- Show each volume’s progress and briefly identify the newly stamped solar term in the seasonal album.
- Added a dated postmark, a labelled delivery date, an empty letter prompt and explicit feedback for letters over 500 characters.

## [0.6.0] - 2026-12-26

### Added
- Added a paper-face menu for seasonal prints, 12 monthly stories with seven-scene replay, and a local mailbox for future letters.
- Added year markings and alternating compositions to seasonal art, plus tactile stamp feedback.
- Added **岁时印谱** (⌥P) with 24 solar-term impressions, four layered landscapes, local progress and 4K PNG export.
- Replaced the default bottom card with **Daily To-Do + Offline Daily Note fallback** (`TodoStore`, `DailyNoteCatalog`, `TodoPanel`):
  - Displays up to 3 daily tasks directly on the paper face with direct paper-face checkbox toggling and progress counter; overflow days prioritize incomplete tasks.
  - Shows curated offline 24 Solar Term three-pentads (三候), traditional festival notes, and seasonal daily reflections whenever a date has no tasks—so past, today, and future pages never show empty placeholders.
  - In-card `TodoPanel` editor (`⌥T` or click bottom card) supports instant Enter-to-add, toggle, delete, clear completed, and one-click carry-over of unfinished tasks from the past 7 days.
  - Added subtle task indicator dots and VoiceOver counts in `MonthPickerPanel`, plus a `底部卡片` switcher in Preferences to optionally restore `每日 AI 事件`.

### Changed
- Removed the permanent two-week mini-calendar from the paper face for cleaner editorial whitespace and a larger hero date numeral.
- Added an in-card full-month calendar overlay (`MonthPickerPanel`) triggered by clicking the top-left month header, pressing `⌥M`, or choosing **整月日历…** from the menu, with full keyboard & VoiceOver navigation.

## [0.5.0] - 2026-12-26

### Added
- First-launch weather privacy prompt with three modes: manual city selection, automatic location, or hidden weather (`WeatherMode`).
- Full keyboard (`Tab` / `Shift-Tab`) and VoiceOver navigation across the today button, two-week date grid, lunar/weather strip, AI event card, and detail panel with focus restoration on close.
- Lightweight hover highlights, tooltips, and exact hit-area cursors (including `.openHand` on unlocked binding rings) while keeping the resting calendar paper clean.
- Adaptive `WeatherColumnLayout` preserving minimum city width, untruncated min/max ranges, clear live vs. high-temperature distinction, and compact condition/cache labels.
- Metal prewarming for page/stock textures and render targets, seamless queued flip transitions, cancel-flash prevention, and `FlipFrameMetrics` frame-time tracking.

### Changed
- Surfaced last-success time, cooldown retry time, and partial-failure retry time in detail panels and menu bar feedback; disabled refresh buttons during backoff/cooldown with automatic re-enable.
- Simplified redundant wording on the bottom daily AI event card.

## [0.4.8] - 2026-12-26

### Changed
- Added direct date selection in the two-week grid and a one-click return to today.
- Kept the position lock in effect during menu actions and surfaced manual refresh results.
- Updated open detail panels when new data arrives and improved city selection and weather freshness.
- Clarified location sharing and the keyboard controls in the app and documentation.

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
