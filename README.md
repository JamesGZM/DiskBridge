<div align="center">

<img src="docs/images/app-icon.png" width="84" alt="DiskBridge icon">

# DiskBridge · 盘桥

### Offload bulky macOS app data to external storage, without moving your apps.

DiskBridge is a **macOS-native app** built with Swift, SwiftUI, and AppKit. It mounts APFS sparse disk images from your external drive back into each app's original data directory, reclaiming internal SSD space while applications stay right where they belong.

<p align="center">
  <a href="https://github.com/JamesGZM/DiskBridge/actions/workflows/macos.yml"><img src="https://img.shields.io/github/actions/workflow/status/JamesGZM/DiskBridge/macos.yml?branch=main&amp;style=flat-square&amp;label=build" height="24" alt="Build status"></a>
  <a href="https://github.com/JamesGZM/DiskBridge/releases/latest"><img src="https://img.shields.io/github/v/release/JamesGZM/DiskBridge?style=flat-square&amp;label=release&amp;color=2E7CF6" height="24" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/JamesGZM/DiskBridge?style=flat-square&amp;color=64748B" height="24" alt="License"></a>
</p>

<p align="center">
  <a href="#download"><img src="https://img.shields.io/badge/macOS-14%2B%20%7C%20Apple%20Silicon-007AFF?style=flat-square" height="24" alt="macOS 14+ Apple Silicon"></a>
  <a href="#build-from-source"><img src="https://img.shields.io/badge/Swift-Native%20%7C%20Zero%20Dependencies-F05138?style=flat-square" height="24" alt="Swift native, zero third-party dependencies"></a>
</p>

**[Download](https://github.com/JamesGZM/DiskBridge/releases/latest)** · [Getting started](#getting-started) · [Documentation](docs/README.md) · [Changelog](CHANGELOG.md)

**English** · [简体中文](docs/readme/README.zh-CN.md)

</div>

<p align="center">
  <img src="docs/images/hero.png" width="100%" alt="DiskBridge desktop preview — Managed Apps workbench">
</p>

<p align="center"><sub>Real native SwiftUI interface rendered with built-in illustrative preview data (<code>--preview</code>). App UI is currently localized in Simplified Chinese.</sub></p>

## At a glance

| Verified migration | Event-driven mounting | Native & lightweight |
| --- | --- | --- |
| Copies data into APFS sparse images and verifies file inventories with SHA-256 before switching paths. Originals stay intact until you confirm cleanup. | Listens to DiskArbitration drive reconnects to auto-mount accepted apps—no polling loops, no background spin, and one-click safe unmount before ejecting. | Single Swift/SwiftUI binary with zero third-party dependencies, no Python runtime, no network listeners, and no telemetry. |

ASIF single-file sparse images (macOS 26+) with 64 MB band `SPARSEBUNDLE` fallback · `noatime` & `.metadata_never_index` · Interactive `--preview` mode

## Download

Download the latest Apple Silicon installer and checksum from [GitHub Releases](https://github.com/JamesGZM/DiskBridge/releases/latest).

| Platform | Architecture | Installer | Checksum |
| --- | --- | --- | --- |
| macOS 14+ | Apple Silicon (ARM64) | `DiskBridge-<version>-macos-arm64.dmg` | `DiskBridge-<version>-macos-arm64.dmg.sha256` |
| macOS | Intel (x64) | Not supported | — |

Quit any running copy of DiskBridge before updating, verify integrity with `shasum -a 256 -c`, open the DMG, and drag **盘桥.app** into **Applications**.

> [!WARNING]
> **Unsigned DMG & ad-hoc signing**: Public GitHub Releases use an unsigned DMG and identity-free ad-hoc code signing required for Apple Silicon execution—no developer certificate or Apple notarization is attached. macOS Gatekeeper may warn that the developer cannot be verified; confirm the download source and SHA-256 checksum first, then follow macOS prompts to open it. Because ad-hoc signatures can change across releases, macOS may ask you to re-grant **Full Disk Access** after upgrading. For persistent permissions on your own machine, see [Local stable signing](#local-stable-signing).

## Getting started

1. Launch **盘桥.app**. On startup, the background agent verifies permissions and displays guided instructions if **Full Disk Access** is missing.
2. Enable **Full Disk Access** for **盘桥.app** in System Settings and choose **Quit & Reopen** when macOS prompts. You can also re-check status anytime in **Settings (`⌘,`)**.
3. Completely quit the target app (including any secondary account windows), open **All Apps**, and choose the data directories, external drive, and target folder (defaults to `Cache/<AppName>`).
4. Review the migration preview and start. Multi-directory migrations copy and SHA-256 verify every selected folder before switching paths.
5. Open the migrated app to verify history, attachments, and search. Once verified, mark it **Accepted** in **Managed Apps** and enable **Auto-Mount**.
6. Reclaiming internal SSD space is a separate, explicit step: run **Clean Original Backup** in **Managed Apps** or **Space & Backups** and type the confirmation phrase.

Before unplugging an external drive, quit affected apps, run **Safe Unmount** (per app, per drive in **Storage Devices**, or **Unmount All** from the menu bar), and then eject the drive in Finder.

## The desktop app

| Managed apps | External storage |
| --- | --- |
| ![Managed apps](docs/images/app-managed.png) | ![External storage](docs/images/app-storage.png) |

<details>
<summary>More screenshots</summary>

| App catalog | Space & backups |
| --- | --- |
| ![App catalog](docs/images/app-catalog.png) | ![Space & backups](docs/images/app-space.png) |
| **Background tasks** | |
| ![Background tasks](docs/images/app-tasks.png) | |

</details>

### Views & menu bar

| View | Purpose |
| --- | --- |
| **Managed Apps** (`已外置应用`) | Day-to-day workbench for active, pending-acceptance, and interrupted apps: accept, mount/unmount, toggle auto-mount or auto-open, restore back to internal storage, or clean original backups. |
| **App Catalog** (`全部应用`) | Fuzzy search by name, initials, or Pinyin; sort by name, data size, or install date; trigger on-demand background size scans for unmigrated apps while external sizes read directly from APFS volume metadata. |
| **Storage Devices** (`存储设备`) | Live capacity, free space, connection state, safe-eject indicator, associated apps, and per-drive batch safe unmount. |
| **Space & Backups** (`空间与备份`) | Unified breakdown of offloaded data, reclaimable internal originals, and retained external copies after restores (automatically filtering superseded or missing copies when a drive is connected). |
| **Background Tasks** (`后台任务`) | Real byte-level progress, throughput, wait reasons, safe checkpoint cancellation, failure recovery, history cleanup, and a docked activity bar when browsing other views. |

The menu bar icon reflects idle, busy, waiting, ready, and attention states, and provides one-click **Mount All** and **Safe Unmount All** actions.

## How it protects your data

- **Verified cutover**: Copies into an external APFS sparse image, builds a file inventory, verifies SHA-256 checksums, confirms originals did not change during copy, and only then swaps paths.
- **Strict drive & image identity**: Verifies external volume UUID, image volume UUID, and ownership markers so a same-named drive can never be substituted.
- **Read-only mount guard**: When an external volume is unmounted, the original path holds an immutable empty guard directory to prevent apps from silently initializing an empty local database.
- **Safe failure boundaries**: Never force-unmounts or overwrites unrelated local data; restoring copies the latest external data back first and retains the external copy as a backup until you explicitly remove it.
- **Storage-friendly defaults**: Uses single-file `Data.asif` sparse images where supported (64 MB band `Data.sparsebundle` on older macOS), mounts read-write volumes with `noatime`, writes `.metadata_never_index` to suppress Spotlight indexing, unmounts via `diskutil eject`, excludes `Data/SystemData`, and leaves tiny directories (< 1 MB) unchecked by default.
- **Non-blocking concurrency**: Read queries batch mount probes and run separately from serialized write mutations; on-demand size scans automatically yield whenever a migration or restore is active.

> [!NOTE]
> Generic directory discovery does not guarantee compatibility with every macOS app—sandbox rules, shared containers, helper daemons, or app upgrades can change data layouts. Always test first with recoverable data and inspect your app before removing original backups.

## Local data layout

Fresh installations store state under the current user's Application Support directory:

```text
~/Library/Application Support/DiskBridge/
├── config.json       # App configuration and preferences
├── state.json        # Migration records and mount metadata
├── records/          # File inventories and SHA-256 manifests
└── runtime/          # Task queues, live status, caches, and local logs
```

Existing installations continue reading their remembered data root across updates. You can also pass `--root` and `--runtime` explicitly when launching the binary.

## Build from source

Requires macOS 14+ on Apple Silicon and Xcode Command Line Tools (Swift 5.9+). The project has **zero third-party package dependencies**.

```sh
swift test
./scripts/build-app.sh
```

The built bundle is written to `dist/盘桥.app`.

### Zero-install interactive preview

Explore every screen and sheet using in-memory mock data without touching real configuration, LaunchAgents, or a running DiskBridge instance:

```sh
swift run DiskBridge --preview
```

### Local stable signing

Default builds use ad-hoc signing (`-`), which changes code identity between builds. To keep **Full Disk Access** persistent across local rebuilds without modifying public release artifacts or exporting keys, sign a local copy using an existing certificate from your Keychain:

```sh
./scripts/build-app.sh
swift Tools/SignLocal.swift
```

This signs only `.build/local-install/盘桥.app` (pass an existing `/Applications/盘桥.app` path to verify signing-identity continuity, or set `DISKBRIDGE_LOCAL_SIGN_IDENTITY`).

### Packaging & automated releases

```sh
./scripts/package-dmg.sh
./scripts/verify-release.sh
```

The [Apple Silicon DMG workflow](.github/workflows/release.yml) runs `PrivacyCheck`, `swift test`, identity-free ARM64 build, DMG packaging, and `verify-release.sh` on GitHub's ARM64 macOS runner. Pushing a `v<version>` tag matching `VERSION` publishes the DMG and `.sha256` checksum automatically using [docs/RELEASE_NOTES.md](docs/RELEASE_NOTES.md).

## Testing

```sh
swift test
```

The default suite uses isolated temporary fixtures and covers atomic JSON writes, locks, SHA-256 copy verification, immutable mount guards, confirmation gates, auto-open deduplication, retained-copy filtering, probe batching, and ASIF/`SPARSEBUNDLE` handling.

Optional real external-drive integration tests require explicitly specifying a writable test volume UUID (creating isolated fixtures under `Cache/.DiskBridge-Tests-*` without touching existing data):

```sh
DISKBRIDGE_TEST_VOLUME_UUID='YOUR_TEST_VOLUME_UUID' \
  swift test --filter RegressionTests.testNativeRegressionSuite
```

To run only the destination writability and space check on a connected drive, set `DISKBRIDGE_TEST_DESTINATION_UUID` and filter `RegressionTests.testConnectedExternalDestination`.

## Release notes

**v2.1.0** delivers the native macOS/iOS inset-grouped UI redesign across five workflow views, isolated `--preview` mode, single-file ASIF sparse images with `noatime` and `.metadata_never_index`, DiskArbitration event-driven mounting, batch safe unmount, background memory/FD leak fixes, and connected-drive retained copy reconciliation. See [CHANGELOG.md](CHANGELOG.md) and [docs/RELEASE_NOTES.md](docs/RELEASE_NOTES.md).

## Privacy & security

DiskBridge has no analytics, no telemetry, and no network listeners. All scanning, hashing, mounting, and metadata storage happen strictly on your Mac. Notifications are off by default. See [SECURITY.md](SECURITY.md) and [docs/PRIVACY.md](docs/PRIVACY.md) before sharing diagnostics or reporting issues.

## Contributing & support

Bug reports, documentation improvements, real-world drive compatibility notes, and code contributions are welcome.

- Usage questions & troubleshooting: [SUPPORT.md](SUPPORT.md)
- Contributing guidelines: [CONTRIBUTING.md](CONTRIBUTING.md)
- Architecture & internals: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- Full documentation index: [docs/README.md](docs/README.md)

## License

DiskBridge is licensed under the [MIT License](LICENSE).
