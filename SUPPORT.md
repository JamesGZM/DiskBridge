# Support · 使用支持与排障

Start with the [Getting started guide](README.md#getting-started) ([简体中文](docs/readme/README.zh-CN.md#开始使用)), [latest release notes](docs/RELEASE_NOTES.md), and [Architecture overview](docs/ARCHITECTURE.md). Usage questions and reproducible bug reports can be opened in [GitHub Issues](https://github.com/JamesGZM/DiskBridge/issues).

## Installation & Gatekeeper

- DiskBridge supports **macOS 14+ on Apple Silicon (M-series)**. Intel Macs are not supported.
- Download `DiskBridge-<version>-macos-arm64.dmg` and its `.sha256` file from [GitHub Releases](https://github.com/JamesGZM/DiskBridge/releases/latest), verify the checksum with `shasum -a 256 -c`, quit any running copy of DiskBridge, and drag **盘桥.app** into **Applications**.
- Public releases use an unsigned DMG and identity-free ad-hoc code signing. If macOS warns that the developer cannot be verified, confirm the download source and checksum before following macOS prompts to open the app.

## Full Disk Access (完全磁盘访问权限)

- DiskBridge checks Full Disk Access from its native background agent (`--agent`), not from a terminal session.
- If permission is missing, open **System Settings → Privacy & Security → Full Disk Access**, add `/Applications/盘桥.app`, toggle it on, and choose **Quit & Reopen** when macOS prompts.
- After upgrading between public ad-hoc releases, macOS may require re-granting Full Disk Access. You can restart the agent and re-verify permission anytime via **Settings (`⌘,`) → 重新检查**.
- For local builds from source that preserve permissions across updates, sign a local copy with `swift Tools/SignLocal.swift` (see [Local stable signing](README.md#local-stable-signing)).

## Mounting, unmounting & safe eject

- **App stays in "Waiting to mount"**: Verify the external drive is connected, readable/writable, and still has its original volume UUID (renaming another drive to the same name will be rejected intentionally).
- **Safe eject**: Quit all apps whose data lives on the drive, then click **Safe Unmount** on the app, **Unmount All** on the drive card in **Storage Devices**, or **Safe Unmount All** from the menu bar before ejecting in Finder. DiskBridge never force-unmounts in-use volumes.
- **After a restore**: Restoring copies the latest data back to internal storage and keeps the external image as a retained backup. If you later migrate the same app again to the same folder, old superseded entries are filtered automatically; unconnected drives keep their records until reconnected.

## Reporting a problem

Include:

- DiskBridge version (from **盘桥 → 关于盘桥** or `VERSION`) and whether you used the GitHub DMG or a local build.
- macOS version and Apple Silicon Mac model.
- External drive filesystem (e.g., APFS) and connection type (USB / Thunderbolt).
- Clear steps to reproduce, expected behavior, and actual behavior.
- Sanitized error text or screenshots (you can reproduce UI issues with `swift run DiskBridge --preview`).

**Never attach** `~/Library/Application Support/DiskBridge/`, `config.json`, `state.json`, file inventories (`records/`), raw app/chat data, or unredacted personal paths and device UUIDs. See [SECURITY.md](SECURITY.md) and [docs/PRIVACY.md](docs/PRIVACY.md).

Community support is provided on a best-effort basis; compatibility with every macOS app or external enclosure is not guaranteed.
