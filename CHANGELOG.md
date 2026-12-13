# Changelog

All notable changes to TokenGauge are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## Unreleased

## 1.41 - 2026-12-13

### Fixed

- The English UI now re-localizes persisted quota window titles, Additional Info labels and values, and error messages when the app language changes. Standard window labels, the DeepSeek billing note, and the DeepInfra usage note no longer remain in Chinese.
- Filled in the remaining English catalog entries so every localization key has a non-Chinese English value.

## 1.40 - 2026-12-13

### Fixed

- DeepInfra available balance now subtracts unbilled usage (`recent`) from the prepaid funds, matching the DeepInfra dashboard. When `scoped_credits` are present, their unexpired `remaining_cents` are used instead, without deducting `recent` a second time.

## 1.39 - 2026-12-13

### Added

- DeepInfra provider for API-key accounts: shows the prepaid USD balance from `GET /v1/me?checklist=true`, reports the current billing-period usage and unexpired scoped credits, and lists models from the OpenAI-compatible `/v1/openai/models` endpoint. Optional Base URL overrides are supported.

## 1.38 - 2026-12-10

### Removed

- Removed the built-in sample accounts and the demo experience: offline sample data, the demo section in Settings, the sample-data source in the add-account form, and the demo-only launch arguments. First launch now shows a normal empty state that guides you to add an account.

## 1.37 - 2026-12-10

### Changed

- Settings now reads the app version and provider count from the running build instead of hard-coded values.

## 1.36 - 2026-12-10

### Security

- The Live Activity hides account names and quota values while the device is locked.

## 1.35 - 2026-12-10

### Fixed

- Fixed an occasional failure where tapping an account in the folded single-column layout only moved the highlight instead of opening its detail. Compact navigation now uses a `NavigationLink`, with the destination registered on the stable sidebar container.

## 1.34 - 2026-12-10

### Changed

- Removed duplicated explanatory copy from the credential form: browser sign-in notes, credential hints, and the JSON editor placeholder now state only the essential instructions.

## 1.33 - 2026-12-10

### Changed

- The compact Live Activity text now falls back from the full "remaining x%" label to a bare percentage and then the provider icon when the container is too narrow, such as the Duo cover-screen capsule.

## 1.32 - 2026-12-10

### Changed

- The JSON credential editor now shows placeholder guidance instead of an empty field, and Claude and Codex also mention that browser sign-in can be used instead.

## 1.31 - 2026-12-10

### Added

- watchOS companion app that receives the quota snapshot from the iPhone.
- Watch-face complications for the most urgent quota window.
- Clear empty and expired placeholders for complications without data.

## 1.30 - 2026-12-10

### Added

- Simplified Chinese and English UI backed by a String Catalog, following the system language.

### Fixed

- Corrected English formatting for dates, amounts, and percentages.

## 1.28 - 2026-12-09

### Added

- Codex device-code login that reuses the Codex CLI authorization and writes tokens only to the Keychain.

## 1.27 - 2026-12-09

### Added

- Claude browser login that reuses the Claude Code authorization, with pasted JSON and file import still available.

## 1.26 - 2026-12-09

### Added

- Generic custom-site provider for OpenAI-compatible endpoints.

## 1.25 - 2026-12-09

### Changed

- Consolidated infrequently used actions into the sidebar toolbar in the unfolded layout.

## 1.24 - 2026-12-09

### Fixed

- Repeatedly tapping an account in the folded layout now always opens the detail view.

## 1.23 - 2026-12-09

### Added

- Base URL overrides for DeepSeek, OpenRouter, Z.ai, and Alibaba Bailian to support mirrors and proxies.

### Documentation

- Synced the README with the 1.10–1.23 features and directory structure.

## 1.22 - 2026-12-09

### Added

- Configurable background refresh interval: 30, 60, 120, or 240 minutes.

### Fixed

- Tightened spacing between provider groups in the add-account screen.

## 1.21 - 2026-12-09

### Added

- Providers are grouped by subscription, API key, and aggregation gateway.

## 1.20 - 2026-12-09

### Changed

- Cleaned up existing UI test failures.

## 1.19 - 2026-12-09

### Fixed

- Refreshes triggered by App Intents now write usage history samples.

## 1.18 - 2026-12-09

### Added

- Usage history with 30 days of samples and per-window trend charts.

## 1.17 - 2026-12-09

### Added

- Credential import from the Files app and "Open with", with automatic detection of `auth.json`, `.credentials.json`, and `oauth_creds.json`.

## 1.16 - 2026-12-09

### Added

- Live Activity and Dynamic Island for the most urgent account.
- Control Center refresh control executed in the app process.

## 1.15 - 2026-12-09

### Added

- Siri, Shortcuts, and Control Center integration through App Intents.

## 1.14 - 2026-12-09

### Changed

- Reorganized the source tree into feature-oriented directories.

## 1.13 - 2026-12-08

### Added

- Used-versus-remaining display mode.

## 1.12 - 2026-12-08

### Added

- Dark app icon.

## 1.11 - 2026-12-08

### Changed

- Replaced the model-page sorting text button with a toolbar icon.

### Fixed

- Fixed the expand/collapse animation of secondary model menus.

## 1.10 - 2026-12-08

### Added

- Quota alert notifications at 70%, 80%, 90%, and 95%, each independently configurable.

## 1.9 - 2026-12-08

### Added

- Custom display order for the dashboard and model catalog.

## 1.8 - 2026-12-08

### Added

- Home screen and lock screen quota widgets.

### Fixed

- Made the icon background and white arc concentric.

## 1.7 - 2026-12-08

### Added

- Optional iCloud Keychain sync for account metadata and credentials.

## 1.6 - 2026-12-08

### Fixed

- Removed the duplicated refresh button from the detail header.

## 1.5 - 2026-12-08

### Added

- Collapsible model groups.

### Changed

- Moved account actions into the detail toolbar.

## 1.4 - 2026-12-08

### Added

- Copy an account's key after authentication.

## 1.3 - 2026-12-08

### Added

- Richer OpenCode Go model metadata.

## 1.2 - 2026-12-08

### Added

- New API self-hosted gateway support, including balance and usage windows.

### Fixed

- Show only the cumulative usage when a New API range is ignored.

## 1.1 - 2026-12-08

### Added

- Initial release: dashboard and detail views, quota refresh with error retention, Keychain-backed credentials with biometric protection, model catalog, and nine provider integrations.
- iPhone Duo two-pane layout, demo accounts, and the first UI test suite.
