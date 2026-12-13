<div align="center">
  <img src="docs/images/app-icon.png" width="128" alt="TokenGauge app icon">
  <h1>TokenGauge</h1>
  <p><strong>A local-first quota dashboard for your AI coding plans.</strong></p>
  <p>
    <strong>English</strong> |
    <a href="README.zh-CN.md">简体中文</a>
  </p>
  <p>
    <img src="https://img.shields.io/badge/iOS-27.2%2B-blue" alt="iOS 27.2+">
    <img src="https://img.shields.io/badge/Swift-6.0-orange" alt="Swift 6.0">
    <img src="https://img.shields.io/badge/License-MIT-green" alt="MIT License">
    <img src="https://img.shields.io/badge/release-1.41-blueviolet" alt="Release 1.41">
    <a href="https://github.com/Jenhaoo/TokenGauge/actions/workflows/build.yml"><img src="https://github.com/Jenhaoo/TokenGauge/actions/workflows/build.yml/badge.svg" alt="Build"></a>
  </p>
</div>

TokenGauge puts the quota windows of Claude, Codex, Gemini, DeepSeek, DeepInfra, OpenRouter, Kimi, Z.ai / GLM, Alibaba Bailian, OpenCode Go, self-hosted New API gateways, and custom sites into one dashboard. It supports multiple accounts per provider and adapts to the folded and unfolded postures of iPhone Duo.

Everything runs on the device. TokenGauge talks to provider APIs directly, stores credentials in the Keychain, and has no backend, account system, or analytics.

## Screenshots

| Dashboard (folded) | Dual-pane (unfolded) |
| --- | --- |
| ![Dashboard](docs/images/dashboard.png) | ![Dual-pane dashboard](docs/images/dashboard-open.png) |
| **Account detail** | **Settings** |
| ![Account detail](docs/images/account-detail.png) | ![Settings](docs/images/settings.png) |

## Features

### Dashboard

- Every provider and account in one list, with each account's quota windows (5-hour, weekly, monthly, and provider-specific variants) shown together.
- Per-row progress bars, used percentage, and reset countdowns; pull to refresh and a last-refreshed timestamp.
- Failed refreshes keep the last successful numbers and mark the row as expired credentials, network error, or rate limited.
- Custom ordering for both the dashboard and the model catalog, saved locally.
- On iPhone Duo, the unfolded inner screen uses a two-column layout (list + detail); closing the device collapses it to a single column without losing state.

### Providers and accounts

- Multiple accounts per provider, each with its own credentials, refresh state, and grouping.
- Balance-style providers (DeepSeek, DeepInfra, OpenRouter, New API) show available balance, top-ups, and usage.
- Claude browser login and Codex device-code login reuse the existing Claude Code / Codex CLI authorization; tokens are written only to the Keychain. Pasting JSON and importing files remain available.
- Import credentials from the Files app or "Open with": TokenGauge recognizes `auth.json`, `.credentials.json`, and `oauth_creds.json` and pre-fills the form.
- Optional Base URL overrides for DeepSeek, DeepInfra, OpenRouter, Z.ai, and Alibaba Bailian, so accounts can point at a self-hosted mirror or proxy. New API always requires a Base URL.
- First launch shows an empty state that guides you to add your first account.

### Widgets and system integration

- Home screen widgets (small and medium) and lock screen widgets (circular and inline). The small size shows the most urgent window of the most urgent account; the medium size lists the three most urgent accounts.
- Live Activity and Dynamic Island for the most urgent account's quota progress.
- Quota alerts at 70%, 80%, 90%, and 95%, each independently configurable and stored on device.
- App Intents, Shortcuts, and a Control Center "Refresh" control for querying quotas or refreshing without opening the app.
- Apple Watch companion app with a watch-face complication fed by the iPhone snapshot.

### Privacy and customization

- Optional launch lock using Face ID / Touch ID / Optic ID, falling back to the device passcode.
- Optional iCloud Keychain sync for account metadata and credentials, off by default and limited to devices signed with the same identity.
- Bilingual UI (Simplified Chinese and English) driven by a String Catalog; dates, amounts, and percentages follow the current locale.
- Used vs. remaining display mode, dark app icon, and a configurable background refresh interval (30 / 60 / 120 / 240 minutes).
- Usage history: 30 days of samples with per-window trend charts and an exhaustion estimate.

## Supported providers

All providers support multiple accounts, and credentials are stored only in the Keychain.

| Provider | Category | Quota display | Notes |
| --- | --- | --- | --- |
| Anthropic Claude | Subscription | Window quota | Browser login or paste OAuth JSON |
| OpenAI Codex | Subscription | Window quota | Device-code login or paste OAuth JSON |
| Google Gemini | Subscription | Window quota | Paste Gemini CLI OAuth JSON |
| OpenCode Go | Subscription | Window quota | API key |
| DeepSeek | API key | Balance | Optional Base URL |
| DeepInfra | API key | Balance | Optional Base URL; OpenAI-compatible model catalog |
| Kimi (Moonshot) | API key | Usage | — |
| Z.ai / GLM | API key | Usage | Optional Base URL |
| Alibaba Bailian | API key | Usage | Optional Base URL |
| OpenRouter | Gateway | Balance | Optional Base URL |
| New API | Gateway | Balance | Base URL required (self-hosted) |
| Custom sites | Gateway | — | OpenAI-compatible endpoint; no quota API (shows a neutral state) |

## Requirements

| Requirement | Version |
| --- | --- |
| Xcode | 27.2 |
| iOS | 27.2 or later |
| watchOS (companion app) | 10.0 or later |
| Swift | 6.0 (strict concurrency) |
| XcodeGen | 2.x (tested with 2.49.0) |
| Device | iPhone; the layout adapts to iPhone Duo |

## Installation

### Prebuilt build

Prebuilt builds are attached to [GitHub Releases](https://github.com/Jenhaoo/TokenGauge/releases).

### Build from source

```bash
git clone https://github.com/Jenhaoo/TokenGauge.git
cd TokenGauge
xcodegen generate
open TokenGauge.xcodeproj
```

Select the `TokenGauge` scheme and run on an iOS 27.2 simulator or device. To run on a device, choose your own signing team in Xcode. The checked-in `TokenGauge.xcodeproj` is generated from `project.yml` by XcodeGen; edit `project.yml` rather than the project file.

## Building

The project file is generated, not hand-maintained:

```bash
xcodegen generate
xcodebuild \
  -project TokenGauge.xcodeproj \
  -scheme TokenGauge \
  -destination 'platform=iOS Simulator,name=iPhone Duo' \
  -derivedDataPath ./DerivedData \
  build
```

Unit tests:

```bash
xcodebuild test \
  -project TokenGauge.xcodeproj \
  -scheme TokenGauge \
  -destination 'platform=iOS Simulator,name=iPhone Duo' \
  -derivedDataPath ./DerivedData \
  -only-testing:TokenGaugeTests
```

UI tests use a dedicated simulator named `TokenGauge UI Duo`. The helper script creates or reuses it, optionally unfolds the device through `ax` and Device Hub, runs the UI suite, and shuts the simulator down:

```bash
./scripts/run-ui-tests.sh
```

`ax` and Device Hub are only needed for the unfolded-posture screenshot tests; without them those tests skip instead of failing. `scripts/generate-app-icon.swift` regenerates the light and dark app icons with CoreGraphics and can be run from any macOS + Xcode installation.

## Architecture

```
App/           App entry point, root view, launch-lock switching
Core/          Shared models and services
  Models/        Accounts, providers, quota windows, models, snapshots, credentials
  Persistence/   Account metadata and local ordering
  Security/      Keychain, iCloud sync, launch lock, credential copy
  Refresh/       UsageStore, refresh engine, background refresh, widget snapshots
  UI/            Countdowns, quota bars, provider badges
  CredentialImport/  Credential file detection and parsing
  History/       Usage samples and exhaustion prediction
Features/      One directory per feature
  AccountDetail/ AddAccount/ AppIntents/ Dashboard/ History/ LiveQuota/
  Models/ OAuthLogin/ QuotaAlerts/ QuotaDisplay/ Settings/
Providers/     One directory per provider (adapter, model listing, base URL),
               plus the registry
Support/       HTTP, OAuth refresh, formatting, theme, localization, assets
Widget/        WidgetKit extension, Control Center controls, Live Activity views,
               and the snapshot models shared with the app
WatchApp/      watchOS companion app
WatchShared/   Snapshot storage and theme shared by the Watch app and complications
WatchWidget/   Watch-face complications
Config/        Entitlements for the app and its extensions
Tests/         Unit tests
UITests/       Interaction and screenshot tests
scripts/       Repeatable asset generation and UI test helpers
project.yml    XcodeGen source of truth for the Xcode project
```

Data flow:

1. `UsageStore` loads accounts and cached snapshots. Account metadata is mirrored to JSON in Application Support and, when iCloud sync is on, to the `accounts-index` Keychain item.
2. A refresh resolves the provider's `ProviderAdapter`, reads the credential from the Keychain, and calls the official endpoint.
3. Adapters return a uniform `ProviderUsage` (windows, balance, plan, notes).
4. `UsageStore` updates snapshots atomically; failures attach a `UsageIssue` without clearing the previous data.
5. Views observe `UsageStore` through `@Observable`.
6. `WidgetSnapshotWriter` writes a non-secret snapshot to the App Group after each persist. Widgets and the Watch app read only that snapshot.

To add a provider:

1. Add a `ProviderID` case, display name, icon, and credential kind in `Core/Models/Provider.swift`.
2. Create an adapter in `Providers/<Name>/` implementing `ProviderAdapter.fetchUsage(account:credential:)`.
3. Register it in `Providers/ProviderRegistry.swift`.
4. Extend `Support/OAuthRefresher.swift` if the credential needs refreshing, and add any options in `Features/AddAccount/`.
5. Run the unit tests, UI tests, and a simulator build.

## Privacy and security

- **No server, no tracking.** TokenGauge has no backend, no user accounts, and no analytics or telemetry. Requests go directly from the device to the selected provider.
- **Credentials live in the Keychain.** Each account has one Keychain item, written via `SecItem*`; the UI and logs never print token contents. The default accessibility is `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` with `kSecAttrSynchronizable = false`.
- **iCloud sync is opt-in.** When enabled, credentials use `kSecAttrAccessibleAfterFirstUnlock` and `kSecAttrSynchronizable = true`. Sync relies on iCloud Keychain, not CloudKit or iCloud Documents, and works only between devices signed with the same Keychain access group. No iCloud entitlement or provisioning profile is required.
- **Widget data is non-secret.** The shared App Group container holds account names, provider names, window titles, percentages, reset times, balances, and timestamps. It never contains credentials, tokens, or request headers.
- **Lock-screen privacy.** The optional launch lock uses LocalAuthentication. While the device is locked, Live Activity content hides account names and values.

## Widgets, Live Activities, and Apple Watch

The `TokenGaugeWidgets` extension supports small, medium, lock-screen circular, and lock-screen inline families. Widgets never perform network requests or read the Keychain; they render the snapshot in the App Group `group.com.aiciz.tokengauge`. A snapshot older than two hours shows "Open TokenGauge to refresh" instead of a misleading 0%. The timeline reloads at the next reset time or within 30 minutes, and a manual refresh calls `WidgetCenter.shared.reloadAllTimelines()`. Tapping a widget opens `tokengauge://account/<uuid>`.

Live Activities and the Dynamic Island use the same snapshot for the most urgent account. The Apple Watch companion app receives its snapshot from the iPhone and provides a watch-face complication.

## Contributing

Bug reports, feature requests, and pull requests are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a PR, and follow the [Code of Conduct](CODE_OF_CONDUCT.md). For vulnerabilities, use the process in [SECURITY.md](SECURITY.md) instead of a public issue.

## Sponsorship

Finding this project useful? Buy me a coffee to support my open-source work ☕️

| Alipay | WeChat |
| --- | --- |
| ![Alipay reward code](docs/images/sponsor-alipay.png) | ![WeChat reward code](docs/images/sponsor-wechat.png) |

## License

TokenGauge is released under the [MIT License](LICENSE).

## Acknowledgements

- The Xcode project is generated by [XcodeGen](https://github.com/yonaskolb/XcodeGen).
- Built with SwiftUI, WidgetKit, ActivityKit, App Intents, LocalAuthentication, and WatchConnectivity.
- The Code of Conduct is based on the [Contributor Covenant](https://www.contributor-covenant.org/), version 2.1.
- TokenGauge is an independent project and is not affiliated with Anthropic, OpenAI, Google, DeepSeek, DeepInfra, OpenRouter, Moonshot, Z.ai, Alibaba, OpenCode, or New API. Provider names and trademarks belong to their respective owners.
