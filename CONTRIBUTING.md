# Contributing to TokenGauge

Thanks for taking the time to contribute. This document covers the workflow for issues, pull requests, local builds, tests, and code style.

## Reporting issues

- Search existing issues before opening a new one.
- Use the bug report template and include the TokenGauge version, iOS version, device or simulator, provider, and exact steps to reproduce.
- For UI problems, attach a screenshot if possible.
- **Never paste real credentials, tokens, API keys, account names, email addresses, device UDIDs, or provisioning profiles.** Replace them with obvious placeholders such as `sk-EXAMPLE` or `example@example.com`.

Feature requests are welcome. Describe the problem you are trying to solve rather than only the proposed UI.

Security vulnerabilities must not be reported in a public issue. Follow [SECURITY.md](SECURITY.md).

## Pull requests

1. Fork the repository and create a topic branch from `main`, for example `feat/live-activity-colors` or `fix/widget-refresh`.
2. Keep the change focused. Do not mix refactors, formatting changes, and feature work in one pull request.
3. Add or update tests when behavior changes.
4. Run the unit tests and, for UI changes, the relevant UI tests before pushing.
5. Open the pull request and fill in the template, including what you tested and on which simulator or device.
6. Do not bump the marketing version, build number, or release artifacts in a feature pull request; releases are prepared separately.

Pull requests should be small enough to review. If a change touches multiple providers or involves a data migration, describe the migration and rollback plan in the pull request.

Pushes to `main` and pull requests run the Build workflow, which produces an IPA artifact; releases are published by pushing a `vX.Y` tag, which triggers the Release workflow.

## Building and testing

Requirements: Xcode 27.2, iOS 27.2 SDK, and XcodeGen 2.x.

```bash
git clone https://github.com/Jenhaoo/TokenGauge.git
cd TokenGauge
xcodegen generate
open TokenGauge.xcodeproj
```

The checked-in `TokenGauge.xcodeproj` is generated from `project.yml`. Edit `project.yml` or the source folders, never the project file by hand.

Command-line build and unit tests:

```bash
xcodebuild \
  -project TokenGauge.xcodeproj \
  -scheme TokenGauge \
  -destination 'platform=iOS Simulator,name=iPhone Duo' \
  -derivedDataPath ./DerivedData \
  build

xcodebuild test \
  -project TokenGauge.xcodeproj \
  -scheme TokenGauge \
  -destination 'platform=iOS Simulator,name=iPhone Duo' \
  -derivedDataPath ./DerivedData \
  -only-testing:TokenGaugeTests
```

The UI suite uses a dedicated simulator:

```bash
./scripts/run-ui-tests.sh
```

The script creates or reuses `TokenGauge UI Duo`, tries to unfold it with `ax` and Device Hub for the two-pane screenshot tests, and shuts the simulator down afterwards. Without `ax`, the unfolded-posture tests skip instead of failing.

## Code style

- Swift 6 with strict concurrency. Keep shared state `Sendable` and isolate UI state to the main actor.
- Use current Apple APIs and avoid deprecated replacements: `@Observable`, `NavigationSplitView` / `NavigationStack`, `foregroundStyle`, `ContentUnavailableView`, `TimelineView`, `.refreshable`, and the new `onChange` signature.
- Prefer `async` / `await` and `URLSession` over completion handlers.
- Keep one type per file where practical, and put new code in the existing feature or provider directory instead of growing a shared file.
- Localize user-facing strings through the String Catalog (`Support/Localizable.xcstrings`); the source language is Simplified Chinese and English translations are provided alongside it. Format dates, currencies, and percentages with the current locale.
- Credentials must go through `KeychainStore`. Never log, persist, or place tokens in the App Group snapshot.
- Match the surrounding style. Avoid drive-by formatting changes in unrelated files.

## Commit messages

Use the [Angular commit convention](https://github.com/angular/angular/blob/main/contributing-docs/commit-message-guidelines.md):

```
<type>(<scope>): <short summary>
```

Common types: `feat`, `fix`, `docs`, `test`, `refactor`, `build`, `chore`. Examples:

```
feat(widget): add an inline lock screen family
fix(providers): keep the last snapshot on a rate-limit response
docs(readme): document the App Group signing requirement
```

Write the summary in the imperative mood. Keep the subject under about 72 characters. Add a body when the change needs context, and reference issues when applicable.

## Branching

- `main` is the integration branch and should always build.
- Create a short-lived topic branch for each change: `feat/...`, `fix/...`, `docs/...`, `chore/...`.
- Rebase on the latest `main` before opening or updating a pull request. Avoid merge commits inside a topic branch.
- Releases are tagged from `main`; do not create release branches for normal contributions.

## Adding a provider

See the "Architecture" section of the [README](README.md#architecture). In short: add a `ProviderID` case, implement `ProviderAdapter` in `Providers/<Name>/`, register it in `ProviderRegistry`, then cover the adapter with a fixture-based unit test. Do not add credentials, private endpoints, or personal account data to fixtures.
