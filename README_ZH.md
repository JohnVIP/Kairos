<div align="center">
  <img src="Kairos/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="128" height="128" alt="Kairos 图标" />
  <h1>知时（Kairos）</h1>
  <p><strong>macOS 仿真 A6 纸质桌面台历：Metal 物理翻页、农历与二十四节气、当地实时天气，以及每日 AI 开源发行亮点。</strong></p>

  <p>
    <a href="https://github.com/JohnVIP/Kairos/releases/latest"><img src="https://img.shields.io/github/v/release/JohnVIP/Kairos?color=4d6c57&label=Release" alt="Latest Release" /></a>
    <a href="https://github.com/JohnVIP/Kairos/blob/main/LICENSE"><img src="https://img.shields.io/badge/License-MIT-345c48.svg" alt="License: MIT" /></a>
    <img src="https://img.shields.io/badge/Platform-macOS%2014%2B-000000.svg?logo=apple&logoColor=white" alt="Platform: macOS 14+" />
    <img src="https://img.shields.io/badge/Swift-5-F05138.svg?logo=swift&logoColor=white" alt="Swift 5" />
    <img src="https://img.shields.io/badge/Renderer-Metal-2b5b84.svg" alt="Renderer: Metal" />
  </p>

  <p>
    <a href="README.md">English</a> · <strong>简体中文</strong>
  </p>
</div>

---

## 简介

**知时（Kairos）** 把一本可以亲手翻动的仿真 A6 台历放到你的 Mac 桌面上。打开应用后没有多余首页、侧边栏或复杂弹窗，只安静地呈现一本实体比例的台历。

项目完全基于原生 **Swift + AppKit + Metal** 开发（零第三方运行时依赖），将细腻的纸张质感、跟手翻页物理动效与每日信息融为一体：阳历与农历干支、二十四节气、当地天气以及每日精选 AI 开源项目正式发布动态。

## 核心特性

- **真实 A6 台历比例与烘焙材质**：严格遵循 105×148 mm 竖版 A6 比例，内置离线烘焙的三种纸面纹理（暖白纸、石墨纸、节日墨绿纸）与顶部双钢圈装订细节。
- **Metal 3D 翻页渲染**：实时纸张弯曲网格、纸背渲染、动态投影与自然阻尼归位；当系统开启「减少动态效果」时自动切换为即时翻页。
- **跟手交互与防误触设计**：
  - 触控板双指滑动（基于手势相位判断，自动过滤惯性滚动与普通滚轮刻度）及鼠标直接拖页。
  - 单次有效手势最多提交一天，支持最多 10 次连续独立滑动排队。
- **桌面层级与窗口模式**：默认固定在壁纸之上、普通窗口之下；也可随时切换为普通窗口模式，支持锁定位置、小/中/大三种尺寸及物理毫米级屏幕校准。
- **阳历 + 阴历完整历法**：支持闰年与跨年自动校准，纸面展示干支生肖、二十四节气、传统与现代节日，以及低调节日主题纸面。
- **当地实时与历史天气**：接入免 Key 的 [Open-Meteo](https://open-meteo.com/)，支持当日实况与前 31 天至后 15 天的天气；通过 CoreLocation + GeoIP 自动定位城市，支持偏好设置中手动搜索城市与 `°C` / `°F` 切换。
- **每日待办 + 离线日签兜底（默认）**：底部卡片支持记录当天 1～3 项轻量待办，可直接在纸面点击复选框打勾，或点击卡片 / 按 `⌥T` 呼出卡内编辑面板增删、清理已完成及一键顺延近期未完成事项；当某天没有待办时，自动切换为离线内置的二十四节气三候、岁时节日或四季日签，确保过去与未来每一页都自然饱满。如需追踪 **PyTorch / Transformers / vLLM** 官方 GitHub Releases，也可在偏好设置中切换回「每日 AI 事件」。
- **隐私与无障碍**：开启 App Sandbox 与 Hardened Runtime，零追踪零统计（[`PrivacyInfo.xcprivacy`](Kairos/PrivacyInfo.xcprivacy)），支持单实例保护与 VoiceOver 自定义操作。

## 交互与快捷键

| 操作 | 手势 / 快捷键 |
| --- | --- |
| 下一天 | 在纸页向上/向左拖动、双指向上/向左滑动，或按 `→` / `↑` |
| 上一天 | 在纸页向下/向右拖动、双指向下/向右滑动，或按 `←` / `↓` |
| 跳转日期 | 单击左上角月份（或按 `⌥M`）展开整月日历选日，或从菜单选择「前往日期…」（`⌥D`） |
| 回到今天 | 浏览其他日期时点右上角「回到今天」，双击大号日期数字，或按 `Home` 键 |
| 查看农历与天气详情 | 点击纸面农历/天气信息区 |
| 翻页小剧场 | 默认开启，保留已有选择。每周七幕，按周首日确定故事。点画下的播放条或按 `⌥R` 原地回放，再按一次或按 `Esc` 停止。开启系统「减少动态效果」时每秒换一幕。点顶部「玩法」可切回大字日历。 |
| 知时邮局 | 从「玩法」写一封最多 500 字的信给未来的自己，收信日到达后入口显示「有信」。封存后可改期或删除。信件以明文保存在本机应用沙盒内，不同步。草稿仅在本次运行期间保留。 |
| 岁时印谱 | 在农历详情、右键菜单或用 `⌥P` 打开。左右键选季，回车逐层盖印，`Esc` 返回。每卷从立春至次年大寒，已过节气可补印，进度保存在本机。每季集齐六印后可导出 3840 × 2160 PNG 壁纸。 |
| 管理每日待办 | 直接点击纸面待办复选框勾选，或点击底部卡片 / 按 `⌥T` 打开待办浮层（偏好设置可切换为 AI 事件） |
| 移动台历位置 | 拖动顶部金属线圈（或从菜单选择「移动位置」） |
| 打开功能菜单 | 右键点击台历，或点击系统菜单栏「知时」 |

## 环境要求

- **macOS 14.0+**（优先适配 Apple silicon）
- **Xcode 15+**
- **[XcodeGen](https://github.com/yonaskolb/XcodeGen)**（仅在修改 `project.yml` 后重新生成工程时需要）

## 下载与安装

前往 [**GitHub Releases**](https://github.com/JohnVIP/Kairos/releases/latest) 按你的 Mac 芯片架构下载对应安装包（Apple Silicon 选 `arm64`，Intel 选 `x86_64`，均提供 `.dmg` 与 `.zip`）：

1. 打开 `Kairos-<version>-macos-arm64.dmg`（Apple Silicon）或 `Kairos-<version>-macos-x86_64.dmg`（Intel），将 **Kairos.app** 拖入 **Applications（应用程序）** 文件夹。
2. 正式发行版（`v0.6.8` 及以上）已完成 **Apple Developer ID 签名与 Apple 官方公证（Notarization）**，下载后可直接双击打开，无需绕过安全提示；后续更新支持应用内 Sparkle 自动检测与签名校验升级。

## 快速开始（从源码构建）

### 1. 克隆仓库

```bash
git clone https://github.com/JohnVIP/Kairos.git
cd Kairos
```

### 2. 使用 Xcode 运行

直接打开 `Kairos.xcodeproj`，按 `⌘R` 编译运行。

### 3. 命令行编译与运行

```bash
# 如修改了 project.yml，先重新生成工程
xcodegen generate

# 编译 Debug 版本
xcodebuild -scheme Kairos -configuration Debug -derivedDataPath build

# 启动应用
open build/Build/Products/Debug/Kairos.app
```

### 4. 运行测试与本地打包

```bash
# 运行全部单元测试
xcodebuild -scheme Kairos -configuration Debug -derivedDataPath build test

# 运行发行预检（重新生成工程、测试、Release 构建、签名与沙盒权限核查）
./scripts/preflight.sh

# 本地 Release 打包（输出到 build/Kairos-<version>.zip）
./scripts/package.sh
```

### 应用内安装更新

公开发行时，运行 `./scripts/package.sh` 前将 `KAIROS_SPARKLE_TOOLS` 指向 Sparkle 发行包的 `bin` 目录，将 `KAIROS_RELEASE_NOTES` 指向中英文更新说明文件。脚本使用发行 Mac 登录钥匙串中已有的 `com.ardenbuilder.kairos` 更新签名密钥。将两份已签名的 appcast、DMG、ZIP 和 `SHA256SUMS.txt` 上传到同一个 GitHub 最新正式版。打包后请保留签名文件的原始内容。

新版就绪后，可在「偏好设置 → 菜单栏与启动 → 软件更新」点击「安装并重启」。退出知时时，Sparkle 也可以安装已经准备好的更新。

## 目录结构

```text
Kairos/
├── Kairos/                    # macOS 主应用源码
│   ├── App/                   # AppDelegate、启动入口、单实例保护
│   ├── CalendarCore/          # 日期内核、CalendarStore、农历与二十四节气
│   ├── Desktop/               # 桌面/窗口层级管理与位置保存
│   ├── Input/                 # 触控板手势相位与拖拽适配
│   ├── News/                  # AI 发行源目录、解析、退避与本地缓存
│   ├── PageTurn/              # 翻页状态机、队列与物理归位
│   ├── Renderer/              # Metal 翻页网格渲染与几何计算
│   ├── Settings/              # 偏好设置窗口、SettingsStore、登录启动
│   ├── UI/                    # CoreGraphics 纸面绘制、主题配色、尺寸规范与详情面板
│   ├── Weather/               # CoreLocation/GeoIP 城市解析与 Open-Meteo 仓库
│   ├── Assets.xcassets/       # AppIcon（全套 10 种 macOS 尺寸）
│   └── Resources/             # 离线烘焙纸纹与双钢圈素材
├── KairosTests/               # 单元测试（日期、翻页、农历天气、事件源、设置与加固）
├── scripts/                   # 材质烘焙、图标生成、发行预检与打包脚本
├── docs/                      # 产品规格、验收记录、发行预检与网页原型
└── project.yml                # XcodeGen 工程配置
```

### 离线素材生成脚本

纸面纹理（`ivory.png`、`graphite.png`、`forest.png`、`ring.png`）与应用图标均由独立 Swift 脚本离线烘焙生成：

```bash
# 重新生成纸面与双钢圈素材
swiftc -O Kairos/UI/DesignMetrics.swift scripts/RenderMaterials.swift -o /tmp/kairos-materials && /tmp/kairos-materials

# 重新生成 AppIcon.appiconset
swiftc -O scripts/RenderAppIcon.swift -o /tmp/kairos-icon && /tmp/kairos-icon
```

## 数据来源与隐私说明

- **零追踪、零数据收集**：已在 [`Kairos/PrivacyInfo.xcprivacy`](Kairos/PrivacyInfo.xcprivacy) 明确声明。
- **最小沙盒权限**：仅申请 App Sandbox、出站网络访问（`network.client`）以及可选的大致位置权限（用于向 Open-Meteo 查询天气）。
- **公开接口**：
  - 天气与地理编码：`api.open-meteo.com`、`geocoding-api.open-meteo.com`（自动定位时将坐标保留到小数点后两位再发送，未授权时尝试通过 GeoIP 估算城市）。
  - 每日 AI 事件：`api.github.com` 上的 `pytorch/pytorch`、`huggingface/transformers`、`vllm-project/vllm` 官方 Releases。
- **签名与公证**：GitHub Releases 正式发行包（`v0.6.8+`）已完成 Apple Developer ID 签名、Apple 官方公证与票据装订（Staple），可直接通过 macOS Gatekeeper 验证。本地源码编译默认使用 ad-hoc 签名（`-`），也可在 `scripts/package.sh` 中传入 `KAIROS_CODE_SIGN_IDENTITY` 与 `KAIROS_NOTARY_PROFILE` 进行签名公证，详见 [`docs/RELEASE_PREFLIGHT.md`](docs/RELEASE_PREFLIGHT.md)。

## 参与贡献

欢迎提交 Issue 和 Pull Request！提交前请先阅读 [`CONTRIBUTING.md`](CONTRIBUTING.md) 与 [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md)。

## 安全反馈

如发现安全或隐私问题，请查看 [`SECURITY.md`](SECURITY.md)。

## 开源协议

本项目基于 **MIT License** 协议开源，详见 [`LICENSE`](LICENSE)。
