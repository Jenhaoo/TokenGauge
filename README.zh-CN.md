<div align="center">
  <img src="docs/images/app-icon.png" width="128" alt="TokenGauge 应用图标">
  <h1>TokenGauge</h1>
  <p><strong>只在本机运行的 AI 编程套餐额度仪表盘。</strong></p>
  <p>
    <a href="README.md">English</a> |
    <strong>简体中文</strong>
  </p>
  <p>
    <img src="https://img.shields.io/badge/iOS-27.2%2B-blue" alt="iOS 27.2+">
    <img src="https://img.shields.io/badge/Swift-6.0-orange" alt="Swift 6.0">
    <img src="https://img.shields.io/badge/License-MIT-green" alt="MIT License">
    <img src="https://img.shields.io/badge/release-1.41-blueviolet" alt="Release 1.41">
    <a href="https://github.com/Jenhaoo/TokenGauge/actions/workflows/build.yml"><img src="https://github.com/Jenhaoo/TokenGauge/actions/workflows/build.yml/badge.svg" alt="Build"></a>
  </p>
</div>

TokenGauge 把 Claude、Codex、Gemini、DeepSeek、DeepInfra、OpenRouter、Kimi、Z.ai / GLM、阿里百炼、OpenCode Go、自建 New API 网关以及自定义站点的额度窗口集中到一个仪表盘里，支持同一供应商添加多个账号，并针对 iPhone Duo 的折叠形态做了双栏适配。

所有数据都留在本机。TokenGauge 直接调用各供应商接口，凭证只写入钥匙串；没有后端、账号体系或统计分析。

## 截图

| 仪表盘（闭合） | 双栏（展开） |
| --- | --- |
| ![仪表盘](docs/images/dashboard.png) | ![展开双栏](docs/images/dashboard-open.png) |
| **账号详情** | **设置** |
| ![账号详情](docs/images/account-detail.png) | ![设置](docs/images/settings.png) |

## 功能

### 仪表盘

- 所有供应商与账号集中在一个列表，每个账号同时展示全部主要窗口：5 小时、每周、每月，以及各供应商特有的窗口。
- 每行都有独立的细进度条、已用百分比和重置倒计时；支持下拉刷新，并显示最近刷新时间。
- 刷新失败时保留上一次成功数据，并标明凭证失效、网络错误、请求受限等状态。
- 仪表盘与模型页共享同一份供应商、账号顺序，可在「排序」中拖动调整，顺序只保存在本机。
- iPhone Duo 展开时用内屏显示「供应商/账号列表 + 详情」双栏，闭合时自动收起为单栏，折叠过程中状态保留。

### 供应商与账号

- 支持多账号：同一供应商的账号独立配置、独立刷新、分组显示。
- 余额型供应商（DeepSeek、DeepInfra、OpenRouter、New API）展示可用余额、充值/赠送或累计使用。
- Claude 浏览器登录与 Codex 设备码登录复用 Claude Code / Codex CLI 的授权，token 只写入钥匙串；仍保留粘贴 JSON 与文件导入。
- 从「文件」导入凭据：自动识别 `auth.json`、`.credentials.json` 与 `oauth_creds.json` 并预填，也支持「打开方式」导入。
- DeepSeek、DeepInfra、OpenRouter、Z.ai 与阿里百炼支持可选的 Base URL 覆盖，可指向自建镜像或代理；New API 的 Base URL 始终必填。
- 首次启动显示空状态，引导添加第一个账号；无需示例数据即可直接进入添加流程。

### 小组件与系统集成

- 主屏小组件（小、中）与锁屏小组件（圆形、单行）：小尺寸显示最紧迫账号的最紧迫窗口，中尺寸列出紧迫度最高的三个账号。
- 灵动岛与锁屏实时活动：显示最紧迫账号的额度进度。
- 额度预警通知：70 / 80 / 90 / 95 四档阈值可分别开关，设置只保存在本机。
- App Intents、快捷指令与控制中心「刷新」控件：不打开 App 也能查询额度或触发刷新。
- Apple Watch 伴生 App 与表盘复杂功能，数据来自 iPhone 写入的快照。

### 隐私与个性化

- 可选启动锁：使用面容 ID / 触控 ID / 光学 ID，回退设备密码。
- 可选 iCloud 钥匙串同步：账号元数据与凭证在多台设备间同步，默认关闭；只在相同签名身份（同一钥匙串访问组）的设备间可见。
- 中英双语界面：文案集中在 String Catalog，跟随系统语言切换；日期、金额与百分比按当前区域格式化。
- 已用/剩余显示口径切换、夜间图标，以及可自定义的后台刷新间隔（30 / 60 / 120 / 240 分钟）。
- 使用历史：保留最近 30 天采样，按窗口展示走势，并给出耗尽时间预估。

## 支持的供应商与站点

所有供应商都支持多账号，凭证只存钥匙串。

| 供应商 | 分类 | 额度展示 | 说明 |
| --- | --- | --- | --- |
| Anthropic Claude | 订阅 | 窗口配额 | 浏览器登录或粘贴 OAuth JSON |
| OpenAI Codex | 订阅 | 窗口配额 | 设备码登录或粘贴 OAuth JSON |
| Google Gemini | 订阅 | 窗口配额 | 粘贴 Gemini CLI OAuth JSON |
| OpenCode Go | 订阅 | 窗口配额 | API key |
| DeepSeek | API Key | 余额 | 可选 Base URL |
| DeepInfra | API Key | 余额 | 可选 Base URL；OpenAI 兼容模型目录 |
| Kimi (Moonshot) | API Key | 用量 | — |
| Z.ai / GLM | API Key | 用量 | 可选 Base URL |
| 阿里百炼 | API Key | 用量 | 可选 Base URL |
| OpenRouter | 聚合网关 | 余额 | 可选 Base URL |
| New API | 聚合网关 | 余额 | Base URL 必填（自建） |
| 自定义站点 | 聚合网关 | — | OpenAI 兼容端点；无额度接口（显示中性状态） |

## 环境要求

| 项目 | 版本 |
| --- | --- |
| Xcode | 27.2 |
| iOS | 27.2 或更高 |
| watchOS（伴生 App） | 10.0 或更高 |
| Swift | 6.0（严格并发检查） |
| XcodeGen | 2.x（已在 2.49.0 验证） |
| 设备 | iPhone；布局适配 iPhone Duo |

## 安装

### 预编译版本

预编译版本附在 [GitHub Releases](https://github.com/Jenhaoo/TokenGauge/releases) 上。

### 从源码构建

```bash
git clone https://github.com/Jenhaoo/TokenGauge.git
cd TokenGauge
xcodegen generate
open TokenGauge.xcodeproj
```

选择 `TokenGauge` scheme，在 iOS 27.2 模拟器或真机上运行。真机运行前请在 Xcode 中选择自己的签名团队。仓库中的 `TokenGauge.xcodeproj` 由 XcodeGen 根据 `project.yml` 生成，请修改 `project.yml`，不要手工维护工程文件。

## 构建

工程文件由 `project.yml` 生成，不手工维护：

```bash
xcodegen generate
xcodebuild \
  -project TokenGauge.xcodeproj \
  -scheme TokenGauge \
  -destination 'platform=iOS Simulator,name=iPhone Duo' \
  -derivedDataPath ./DerivedData \
  build
```

单元测试：

```bash
xcodebuild test \
  -project TokenGauge.xcodeproj \
  -scheme TokenGauge \
  -destination 'platform=iOS Simulator,name=iPhone Duo' \
  -derivedDataPath ./DerivedData \
  -only-testing:TokenGaugeTests
```

UI 测试使用专属模拟器 `TokenGauge UI Duo`。脚本会创建或复用该模拟器，按需通过 `ax` 与 Device Hub 展开设备，跑完 UI 全量后关闭模拟器：

```bash
./scripts/run-ui-tests.sh
```

`ax` 与 Device Hub 只用于展开姿态的截图用例；缺少它们时相关用例会跳过，而不是报失败。`scripts/generate-app-icon.swift` 使用 CoreGraphics 重新生成浅色与深色图标，可在任何装有 Xcode 的 macOS 上运行。

## 架构

```
App/           应用入口、根视图、启动锁切换
Core/          共享模型与服务
  Models/        账号、供应商、额度窗口、模型、快照、凭证记录
  Persistence/   账号元数据与本地排序
  Security/      钥匙串、iCloud 同步、启动锁、凭证复制
  Refresh/       UsageStore、刷新引擎、后台刷新、小组件快照
  UI/            倒计时、额度条、供应商徽标等共享视图
  CredentialImport/  凭证文件识别与解析
  History/       使用历史采样、耗尽预测
Features/      一功能一目录
  AccountDetail/ AddAccount/ AppIntents/ Dashboard/ History/ LiveQuota/
  Models/ OAuthLogin/ QuotaAlerts/ QuotaDisplay/ Settings/
Providers/     每家供应商一个目录（适配器、模型列表、接入地址），另有注册表
Support/       HTTP、OAuth 刷新、格式化、主题、本地化与资源
Widget/        WidgetKit 扩展、控制中心控件、实时活动视图，以及与 App 共享的快照模型
WatchApp/      watchOS 伴生 App
WatchShared/   Watch App 与表盘复杂功能共享的快照存储和主题
WatchWidget/   表盘复杂功能
Config/        App 与各扩展的 entitlement
Tests/         单元测试
UITests/       交互与截图验证
scripts/       可重复运行的资源生成与 UI 测试辅助脚本
project.yml    XcodeGen 的工程配置源
```

数据流：

1. `UsageStore` 读取账号和本地快照；账号元数据写入 Application Support 的 JSON 作为本地镜像。开启 iCloud 同步时，同一份元数据还会写进钥匙串的 `accounts-index` 条目。
2. 刷新时按供应商取 `ProviderAdapter`，从钥匙串读取凭证，调用官方接口。
3. 适配器统一返回 `ProviderUsage`（窗口数组、余额、套餐、附加信息）。
4. `UsageStore` 原子更新快照；失败只附加 `UsageIssue`，不清空旧数据。
5. 视图通过 `@Observable` 观察 `UsageStore` 并更新。
6. 每次持久化后，`WidgetSnapshotWriter` 把非机密快照写入 App Group；小组件与 Watch App 只读这份快照。

添加一家供应商：

1. 在 `Core/Models/Provider.swift` 增加 `ProviderID` 分支、显示名、图标、凭证类型。
2. 在 `Providers/<Name>/` 新建适配器，实现 `ProviderAdapter.fetchUsage(account:credential:)`。
3. 在 `Providers/ProviderRegistry.swift` 注册适配器。
4. 如需要，在 `Support/OAuthRefresher.swift` 增加凭证解析；在 `Features/AddAccount/` 增加区域/平台选项。
5. 运行单元测试、UI 测试和模拟器构建。

## 隐私与安全

- **无服务器、无跟踪。** TokenGauge 没有后端、用户账号、统计分析或遥测；请求从设备直接发往所选供应商。
- **凭证只存放在钥匙串。** 每个账号对应一条钥匙串条目，通过 `SecItem*` 写入；界面与日志都不会输出 token 内容。默认使用 `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`，`kSecAttrSynchronizable = false`。
- **iCloud 同步默认关闭。** 开启后改用 `kSecAttrAccessibleAfterFirstUnlock` 与 `kSecAttrSynchronizable = true`。同步依赖 iCloud 钥匙串，不使用 CloudKit 或 iCloud Documents，只在相同钥匙串访问组的签名设备之间可见，不需要 iCloud 权限或描述文件。
- **小组件数据不含机密。** App Group 共享容器只包含账号名称、供应商、窗口标题、百分比、重置时间、余额和时间戳，不包含凭证、令牌或请求头。
- **锁屏隐私。** 可选启动锁使用 LocalAuthentication；设备锁定时，实时活动会隐藏账号名称与数值。

## 小组件、实时活动与 Apple Watch

`TokenGaugeWidgets` 扩展支持小、中、锁屏圆形与锁屏单行四种尺寸。小组件不发起网络请求，也不访问钥匙串，只渲染 App Group `group.com.aiciz.tokengauge` 中的快照。快照缺失或超过 2 小时未更新时显示「打开 TokenGauge 刷新数据」，而不是误导性的 0%。时间线在下一个重置时间或 30 分钟内重载；手动刷新会调用 `WidgetCenter.shared.reloadAllTimelines()`。点击小组件通过 `tokengauge://account/<uuid>` 打开对应账号详情。

实时活动与灵动岛使用同一份快照展示最紧迫账号。Apple Watch 伴生 App 从 iPhone 接收快照，并提供表盘复杂功能。

## 参与贡献

欢迎提交 issue、功能建议和 pull request。提 PR 前请阅读 [CONTRIBUTING.md](CONTRIBUTING.md)，并遵守 [行为准则](CODE_OF_CONDUCT.md)。安全问题请按 [SECURITY.md](SECURITY.md) 的方式私下报告，不要开公开 issue。

## 赞赏

觉得这个项目好用？欢迎扫码请我喝杯咖啡，支持我继续维护开源项目 ☕️

| 支付宝 | 微信 |
| --- | --- |
| ![支付宝赞赏码](docs/images/sponsor-alipay.png) | ![微信赞赏码](docs/images/sponsor-wechat.png) |

## 许可证

TokenGauge 以 [MIT License](LICENSE) 发布。

## 致谢

- Xcode 工程由 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 生成。
- 使用 SwiftUI、WidgetKit、ActivityKit、App Intents、LocalAuthentication 与 WatchConnectivity 构建。
- 行为准则基于 [Contributor Covenant](https://www.contributor-covenant.org/) 2.1。
- TokenGauge 是独立项目，与 Anthropic、OpenAI、Google、DeepSeek、DeepInfra、OpenRouter、Moonshot、Z.ai、阿里巴巴、OpenCode、New API 均无隶属关系。供应商名称与商标归各自所有者所有。
