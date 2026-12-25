# 知时（Kairos） M4 发行预检

更新日期：2026-12-25  
版本：0.4.1  
本文记录当前工程能核验的发行条件，不是法律意见，也不表示已经可以公开上架。

## 结论

公开聚合保持关闭。当前构建只做本机个人验证：读取公开题录、缓存摘要、打开原文链接。UN News 的公开再分发尚未核清，因此不能把现有来源组合当作可公开发行的新闻服务。

这台开发机没有可用的 Developer ID 证书，签名和公证未完成。

## 来源核验

| 来源 | 当前用途 | 已核对的公开条款 | 公开再分发 |
|---|---|---|---|
| USGS Significant Earthquakes Atom | 题录、摘要、原文链接 | [USGS Copyrights and Credits](https://www.usgs.gov/information-policies-and-instructions/copyrights-and-credits)：USGS 自制数据属于美国公共领域，需注明来源。不使用 USGS 标识。 | 可作为个人验证来源；公开产品仍需保留署名，且不使用商标标识 |
| NASA RSS | 题录、摘要、原文链接 | [NASA Images and Media Guidelines](https://www.nasa.gov/nasa-brand-center/images-and-media/)：NASA 内容一般可作出处注明的资讯使用，不得暗示背书。不使用 NASA 徽章、图像或第三方受版权材料。 | 资讯展示需保留出处；商业推广用途另核 |
| UN News RSS | 题录、摘要、原文链接 | [UN Terms of Use](https://www.un.org/en/about-us/terms-of-use)：仅授予个人、非商业下载与复制，不得再分发或汇编衍生作品。[UN Copyright](https://www.un.org/en/about-us/copyright) 对新闻材料另有署名和告知要求。 | 未核清。公开上线前必须取得许可，或从发行构建中移除 |

应用不抓取付费墙全文，不复用媒体图片。标题保持来源原文。

若面向中国大陆公众提供新闻信息服务，还须另行核验适用许可、合作主体及内容审核义务。本预检没有完成该项。

## 素材

0.4.4 的三种纸纹和双钢圈由 `scripts/RenderMaterials.swift` 离线生成，参数来自 `DesignMetrics.swift`。纸面纹理供正反面共用，`ring.png` 上下两层分别保存钢圈前弧和后弧。更新几何参数后，按脚本开头的命令重新生成资源。

## 沙盒与隐私

- App Sandbox 已打开
- 仅申请出站网络 `com.apple.security.network.client`
- 新闻缓存写在应用容器的 Application Support
- 不申请通讯录、日历、麦克风、摄像头、屏幕录制、辅助功能或全局输入监控
- `PrivacyInfo.xcprivacy` 声明不追踪、不收集用户数据；UserDefaults 仅用于本应用设置
- 登录启动默认关闭，只有用户勾选后才登记

启用沙盒后，设置和缓存会进入容器，旧的非沙盒偏好不会自动迁移。

## 签名、公证与分发

| 项 | 状态 |
|---|---|
| 本地 ad-hoc 签名 | 可用于本机运行 |
| Hardened Runtime | 已打开，为后续公证做准备 |
| Release `get-task-allow` | 已关闭。公证构建不能保留调试 entitlement |
| Developer ID 签名 | 未完成。当前环境 `security find-identity` 没有有效证书 |
| Apple 公证 | 未完成。没有 Developer ID，也没有公证凭据 |
| Mac App Store | 未提交 |
| 直接分发 DMG / zip | 可在有证书后补做；当前只产出本机 `.app` |

目标系统仍是 macOS 14+，Apple silicon 优先。Intel 未测，不声明兼容。

## 仍需实机完成的验收

- 真实 Mac 触控板相位、连续翻页和桌面层级
- 已校准显示器上的 105×148 mm 尺测
- 系统减少动态效果与 VoiceOver 全流程
- 沙盒构建在用户机器上的登录项、桌面模式和网络刷新

## 预检命令

```bash
./scripts/preflight.sh
```
