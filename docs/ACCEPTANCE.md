# 知时（Kairos）验收记录

更新日期：2026-12-25  
版本：0.4.1  
环境：macOS 开发机，Apple silicon，Xcode 27.2。未连接用户的真实 Mac 触控板。  
结论：**等待实机验证**。下列未跑项不能记为通过。

## 已在本机核对

| 项 | 结果 | 证据 |
|---|---|---|
| 原生 App 启动，只显示一本台历 | PASS | 窗口模式启动截图 |
| A6 比例、线圈、无翻页按钮 | PASS | 静态画面对照 |
| 日期内核：闰日、跨年、周一/周日起始、Follow/Browse | PASS | `CalendarCoreTests` |
| 一笔手势最多提交一天、队列上限 10 | PASS | `PageTurnEngineTests` |
| 官方来源解析、失败不覆盖缓存、未来日不编造 | PASS | `NewsFeedTests` |
| 偏好、纸色、节日纸、尺寸校准、减少动态效果代码路径 | PASS | 本机界面回归与 `SettingsTests` |
| 沙盒、出站网络、隐私清单、公开聚合关闭 | PASS | `./scripts/preflight.sh` |
| 单实例、Retry-After、指数退避 | PASS | `HardeningTests` 与再次启动检查 |

## 未跑或未通过

| 项 | 结果 | 原因 |
|---|---|---|
| 真实触控板 30 次完整手势、惯性不计数 | NOT RUN | 当前环境没有用户 Mac 内置触控板验收 |
| 连续 10 次独立滑动与帧时分布 | NOT RUN | 需要实机录像和帧时日志 |
| 桌面层级、Spaces、全屏、Stage Manager | NOT RUN | 需要用户桌面组合实测 |
| 已校准显示器 105×148 mm 尺测 | NOT RUN | 需要真实尺子 |
| VoiceOver 全流程、系统减少动态效果开关 | NOT RUN | 本机只核对了代码路径和菜单文案 |
| Developer ID 签名与公证 | NOT RUN | 当前环境没有 Developer ID |
| UN News 公开再分发许可 | FAIL | 公开条款未授予再分发；公开聚合保持关闭 |
| 中国大陆新闻信息服务许可 | NOT RUN | 未做该项合规核验 |
| Intel 兼容 | NOT RUN | 未测，不声明兼容 |

## 剩余问题

- 公开上架前必须取得 UN News 许可，或从发行构建中移除该来源。
- 沙盒启用后，旧的非沙盒设置不会自动迁移。
- 本机中号尺寸会被屏幕高度限制到约 75%，不能当作厘米尺寸验收。
