# Security Policy

## Supported versions

Security fixes are provided for the latest released version of TokenGauge. Older
versions are not maintained; always test against the newest release before
reporting an issue.

| Version | Supported |
| --- | --- |
| 1.37 (latest release) | Yes |
| Earlier versions | No |

## Reporting a vulnerability

Please do not open a public issue for a security problem.

Report vulnerabilities privately, either by:

- opening a confidential security report through the repository's issue tracker
  (GitHub Security Advisory where available, or a private issue on the
  self-hosted repository), or
- contacting the maintainers through the repository and asking for a private
  channel.

Include enough detail to reproduce the issue: affected version, iOS version,
device, steps, and any relevant logs. Remove real credentials, tokens, account
names, email addresses, and device identifiers from screenshots and logs; use
placeholder values instead.

## What to expect

- We aim to acknowledge a report within 7 days.
- We will investigate, keep you informed of the status, and coordinate a fix and
  disclosure timeline with you.
- Please give us a reasonable window to ship a fix before publishing details.
- Credit is offered in the release notes unless you prefer to remain anonymous.

## Scope and data handling

TokenGauge runs entirely on the device. It has no backend, no user accounts, and
no analytics or telemetry. Requests are made directly from the device to the
selected provider's API.

- Credentials are stored only in the iOS Keychain, one item per account. The UI
  and logs do not print token contents.
- Optional iCloud sync uses iCloud Keychain (not CloudKit or iCloud Documents)
  and is limited to devices signed with the same Keychain access group.
- Widgets, Live Activities, and the Watch app read a non-secret snapshot from
  the App Group container. The snapshot contains account and provider names,
  window titles, percentages, reset times, balances, and timestamps, but never
  credentials, tokens, or request headers.

Issues that are especially relevant: credential leakage through the UI, logs,
widget snapshots, or the App Group container; authentication bypass of the
optional launch lock; unintended network requests; and credential handling in
OAuth flows or file import.
