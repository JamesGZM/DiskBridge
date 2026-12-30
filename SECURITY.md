# Security & Privacy Policy · 安全与隐私策略

See also [docs/PRIVACY.md](docs/PRIVACY.md) for public source hygiene and privacy rules.

## Reporting a vulnerability

Please use GitHub's private [Report a vulnerability](https://github.com/JamesGZM/DiskBridge/security/advisories/new) form. Keep vulnerability details and proof-of-concept steps private until a disclosure plan is agreed.

Include the affected release, a minimal reproduction using synthetic paths/data, expected impact, and any proposed fix. Do not attach real user paths, disk UUIDs, personal data, or unredacted logs. Maintainers handle reports on a best-effort basis.

Ordinary bugs and mount/migration issues belong in [GitHub Issues](https://github.com/JamesGZM/DiskBridge/issues) (see [SUPPORT.md](SUPPORT.md)).

## Local data & filesystem boundaries

DiskBridge stores configuration, migration state, file manifests, and runtime status locally under:

```text
~/Library/Application Support/DiskBridge/
```

- Private directories are created with permission `0700` and state/config JSON files are written atomically (`fsync` + `rename`) with permission `0600`.
- Processes running under the same macOS user account may still read user-owned files. Never upload or share this directory.
- System tools (`diskutil`, `hdiutil`, `ditto`, `launchctl`) are invoked with explicit argument arrays rather than shell interpolation, preventing path injection.
- System container `Data/SystemData`, application bundles, broad parent directories, and DiskBridge's own runtime root are rejected as migration targets.

## Network, permissions & signing boundaries

- **Zero network & telemetry**: DiskBridge includes no analytics, no telemetry, no remote update server, and no network listeners. All discovery, hashing, and mounting happen locally on your Mac.
- **Zero third-party dependencies**: Built solely with Swift, SwiftUI, AppKit, and macOS system frameworks/tools.
- **Full Disk Access**: Granted and enforced solely by macOS TCC; DiskBridge verifies access from its native background agent (`--agent`) and never attempts to bypass system permissions.
- **Release signing**: Public GitHub Releases distribute an unsigned ARM64 DMG containing an identity-free ad-hoc signed `.app` bundle (not Apple-notarized). Always download from the [official repository releases](https://github.com/JamesGZM/DiskBridge/releases) and verify the `.sha256` checksum. Local builds may be signed with your own Keychain certificate using `swift Tools/SignLocal.swift` without modifying public outputs or exporting private keys.

## Sharing diagnostics safely

Share only the DiskBridge version, macOS version, external drive filesystem/connection type, reproduction steps, and sanitized error messages. Use `swift run DiskBridge --preview` when capturing UI screenshots for issues or pull requests.

Never post `~/Library/Application Support/DiskBridge/`, `config.json`, `state.json`, `records/`, private chat/application data, personal home paths, or real volume UUIDs in public issues or pull requests.
