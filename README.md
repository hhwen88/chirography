# 墨引书法 / Chirography

一款 **完全离线** 的 iOS / iPadOS 书写练习与书法创作工具。Bundle ID：`app.chirography`。

- 中国线：硬笔/毛笔字帖生成、常用 3500 字笔顺查询、屏幕毛笔创作、落款/印章/装裱、作品集。
- 欧美线：Italic / Copperplate 引导线纸生成、屏幕平尖/点尖书写、简洁装裱与社交尺寸导出。
- 无任何网络请求、无第三方 SDK、无账号、无云同步；作品和配置仅保存在 App 沙盒。

## 技术栈

| 层 | 实现 |
|---|---|
| UI | SwiftUI（iOS 16+，iPhone / iPad） |
| 矢量渲染 | Core Graphics + Core Text，A4 / Letter PDF |
| 打印 | `UIPrintInteractionController`（AirPrint） |
| 笔触 | 自定义 `UITouch` 采集 + 可变宽度路径；Apple Pencil 压感/倾斜 |
| 笔顺数据 | 内置 3500 字中线 JSON（hanzi-writer-data / Arphic Public License） |
| 持久化 | 文件系统（作品 PNG）+ `UserDefaults`（设置） |
| 工程生成 | XcodeGen（`project.yml`） |
| CI | GitHub Actions：xcodegen → xcodebuild archive → exportArchive → altool → TestFlight |

## 目录结构

```
Chirography/
  App/                 语言、设置、产品线状态、主题
  Models/              枚举与笔迹模型
  Services/            字帖/引导线渲染、笔迹渲染、导出、打印、作品集、笔顺数据
  Views/Chinese/       字帖生成、笔顺查询、毛笔创作
  Views/Western/       引导线纸、蘸水笔创作
  Views/Common/        画布、分享面板
  Resources/           图标、LaunchScreen、三语本地化、笔顺数据与许可证
.github/workflows/     iOS 编译检查与 TestFlight 打包上传
.github/scripts/       离线合规静态校验
Scripts/              笔顺数据生成脚本（仅用于更新数据）
```

## 本地开发

```bash
brew install xcodegen
xcodegen generate
open Chirography.xcodeproj
```

在 Xcode 中选择 `Chirography` scheme，目标设备选 iPhone 或 iPad 模拟器即可运行。
仓库不提交 `Chirography.xcodeproj`，由 `project.yml` 现场生成，避免工程文件冲突。

## GitHub 打包到 TestFlight

在仓库 **Settings → Secrets and variables → Actions** 中配置 4 个 Secret：

| Secret | 说明 |
|---|---|
| `APPLE_TEAM_ID` | Apple Developer Team ID |
| `ASC_API_KEY_ID` | App Store Connect API Key ID |
| `ASC_API_ISSUER_ID` | Issuer ID |
| `ASC_API_PRIVATE_KEY` | `AuthKey_XXXX.p8` 私钥全文（含 BEGIN/END 行） |

然后手动触发 **iOS TestFlight Build & Upload** workflow，填写 `market_version` 与 `build_number`（每次上传都必须递增）。

详细步骤见 [`TESTFLIGHT_SETUP.md`](TESTFLIGHT_SETUP.md)。

仅做编译检查可触发 **iOS Build Check**（使用模拟器目标、禁用签名）。

## 合规校验

```bash
bash .github/scripts/validate.sh
```

校验 Bundle ID、禁用网络/追踪/后台 API、Info.plist 敏感权限、隐私清单、笔顺数据与三语本地化键一致性。

## 实现范围说明

- **P0 功能已实现**：字帖生成（田字格/米字格/空白格、行列自定义、矢量 PDF、AirPrint）、3500 字笔顺查询与分步演示、毛笔/平尖/点尖三种笔触、落款印章装裱、作品集、引导线纸参数化生成与 PDF、三语界面与设置。
- **P1 未实现**（说明书中列为 v1.1 考虑）：行书字体、Spencerian、中国线横排切换、自定义印章上传、作品集标题标注。
- 字体使用 iOS 系统楷体（`Kaiti SC` / `STKaiti`）与系统拉丁字形（`Snell Roundhand` / `Georgia Italic`），不随包分发第三方字体，符合“无网络、版权清晰”的约束。
- 作品集默认只保存最终合成 PNG（不保存可继续编辑的笔迹工程文件），符合说明书中“仅保存最终合成图 + 可选工程文件”的降级选择。
- 中国线创作优先保证可交付与低延迟：笔触为自定义可变宽度路径 + 轻压力飞白近似，不等同于真实毛笔物理仿真；说明书中的 v1.1 调优方向仍适用。

## 许可证

笔顺数据来自 [hanzi-writer-data](https://github.com/chanind/hanzi-writer-data)（Make Me A Hanzi / Arphic Technology），按 **Arphic Public License** 分发，全文见 `Chirography/Resources/StrokeData/ARPHICPL.TXT`，App 内“关于”页亦展示。应用代码不使用第三方 SDK。
