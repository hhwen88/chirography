# Chirography / 墨引书法 — TestFlight 打包手册

本流程与 `PrivLogGPS` 项目保持一致：只依赖 **4 个 GitHub Secrets**，不需要 `.p12`、不需要 `match`、不需要手工描述文件。签名使用 App Store Connect API Key 云签名。

## 1. 准备 App Store Connect API Key

1. 登录 [App Store Connect](https://appstoreconnect.apple.com) → **Users and Access** → **Integrations** → **App Store Connect API**。
2. 生成 API Key，权限选择 **App Manager**（或更高），下载 `AuthKey_XXXXXXXX.p8`。
3. 记录三项信息：
   - Key ID：`XXXXXXXX`
   - Issuer ID：页面顶部 UUID
   - Team ID：Apple Developer 会员页的 Team ID
4. 打开下载的 `.p8`，复制**全文**（包含 `-----BEGIN PRIVATE KEY-----` 和 `-----END PRIVATE KEY-----` 两行）。

## 2. 配置 GitHub Secrets

仓库 → **Settings** → **Secrets and variables** → **Actions** → **New repository secret**，逐个添加：

| Name | Value |
|---|---|
| `APPLE_TEAM_ID` | 你的 Team ID，例如 `WMAN8UH4KR` |
| `ASC_API_KEY_ID` | API Key ID |
| `ASC_API_ISSUER_ID` | Issuer ID |
| `ASC_API_PRIVATE_KEY` | `.p8` 文件全文（保留换行） |

> 四个参数都必须填写；workflow 在构建前会逐项检查，缺失会立即失败，不浪费构建分钟数。

## 3. 首次在 App Store Connect 创建 App

打包前请确认 ASC 中已存在 Bundle ID 为 `app.chirography` 的 App（名称“墨引书法 / Chirography”）。若未创建，可在 workflow 第一次上传时由 API Key 自动创建，但建议提前手动创建并填写分类、隐私标签（**不收集数据**）。

## 4. 触发打包

进入仓库 **Actions** → **iOS TestFlight Build & Upload** → **Run workflow**：

| 输入 | 首次 | 后续 |
|---|---|---|
| `market_version` | `1.0.0` | 必须高于已上传/已批准版本，如 `1.0.1` |
| `build_number` | `1` | 每次上传递增，如 `2`、`3` |
| `export_method` | `app-store-connect` | 保持默认 |
| `upload_testflight` | `true` | 保持默认 |
| `use_legacy_xcode26` | `false` | 仅当 Xcode 27 编译失败时勾选 |

> **重要**：若某个 `market_version`（例如 `1.0.0`）已经被批准/关闭，后续构建不能再用同一版本号，只能提高 `market_version`。递增 build number 不能解决这个问题。

## 5. workflow 实际做了什么

1. 检出代码后**先运行 `.github/scripts/validate.sh`**，在编译前检查 `Localizable.strings` 语法（末尾分号、UTF-8、三语键一致）、LaunchScreen.storyboard（XML 合法、无字体对象、Info.plist 引用一致）、Swift 初始化自引用、Info.plist、隐私清单和禁用 API；不通过则立即失败并打印具体行号。
2. 选择最新稳定 Xcode，校验 iOS SDK；检查 4 个 Secret。
3. `brew install xcodegen` → `xcodegen generate` 生成 `Chirography.xcodeproj`。
4. `agvtool new-marketing-version` / `agvtool new-version -all` 写入版本号。
5. 将 `ASC_API_PRIVATE_KEY` 写入 `~/.appstoreconnect/private_keys/AuthKey_<KEY_ID>.p8`。
6. `xcodebuild archive`：Release 配置、ad-hoc 签名 + API Key 云签名参数。
7. `xcodebuild -exportArchive`：`method=app-store-connect`，由 API Key 自动创建/复用 Apple Distribution 证书与描述文件。
8. 校验 IPA 内 `CFBundleIdentifier == app.chirography` 且由 **Apple Distribution** 签名。
9. 上传 IPA 为 Actions artifact（保留 30 天），再用 `xcrun altool --upload-app` 上传 TestFlight，并严格检查 `UPLOAD SUCCEEDED` 标志。

失败时会上传 `build/archive.log` 作为 artifact，便于定位编译错误。

## 6. 常见失败与处理

| 现象 | 原因 | 处理 |
|---|---|---|
| `缺少 Secret XXX` | 四个 Secret 未配齐 | 回到第 2 步补齐 |
| `未检测到 Apple Distribution 签名` | 导出阶段云签名未生效 | 确认 API Key 权限为 App Manager，且 Key ID/Issuer ID 匹配 |
| `Invalid Pre-Release Train` / train version closed | `market_version` 已关闭 | 提高 `market_version`，如 `1.0.0` → `1.0.1` |
| `ITMS-90725` SDK 预警 | 使用了 iOS 26 SDK | 当前不阻断；如需提前适配，保持 `use_legacy_xcode26=false` 使用 xcode-27 runner |
| `Localizable.strings:1:1: validation failed: Couldn't parse property list` | `.strings` 条目缺少结尾分号或编码非法 | 本地执行 `bash .github/scripts/validate.sh` 会打印具体文件与行号；修复后重跑 |
| `LaunchScreen.storyboard could not be opened` / `IBUIFontDescription fontName unrecognized selector` | Xcode 27 的 ibtoold 无法解析 storyboard 中的 `<fontDescription>`（文字/字体对象） | 启动页已改为纯色背景、无任何字体对象；`validate.sh` 会检查 XML 合法性与禁止标签 |
| 编译报 Swift 错误 | 源码与 Xcode 版本不兼容 | 看 artifact 中的 `archive.log`，按 error 行修复后重跑 |
| altool 上传失败但退出码 0 | altool 偶发行为 | workflow 额外检查输出中的失败关键字与 `UPLOAD SUCCEEDED`，会正确判失败 |

## 7. 仅编译检查

不需要证书时，可触发 **iOS Build Check**：使用 `generic/platform=iOS Simulator`、`CODE_SIGNING_ALLOWED=NO`，只做语法与类型检查。

## 8. 上传后

TestFlight 处理通常需要 5–15 分钟。处理完成后在 App Store Connect 的 TestFlight 页添加测试员或测试群组即可安装测试。
