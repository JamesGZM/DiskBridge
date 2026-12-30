# Changelog

All notable changes to **DiskBridge (盘桥)** are documented in this file.

## [2.1.0] - 2026-12-30

### Added

- Redesign the desktop interface around native macOS / iOS inset-grouped cards, a unified titlebar, and five workflow-oriented views (**Managed Apps**, **App Catalog**, **Storage Devices**, **Space & Backups**, and **Background Tasks**) under `Sources/DiskBridge/UI/`.
- Add isolated `--preview` interactive preview mode backed by in-memory mock data (`PreviewData`) and a self-cleaning temporary directory, leaving real configuration and LaunchAgents untouched.
- Add safe-eject indicators, per-drive batch safe unmount in **Storage Devices**, menu bar **Safe Unmount All**, a unified storage breakdown bar in **Space & Backups**, and a non-intrusive docked activity bar on non-task views.
- Default new external disk images to single-file `Data.asif` sparse images when supported by macOS (falling back to 64 MB band `Data.sparsebundle` on older systems), while automatically recognizing both formats.

### Improved

- Replace `/Volumes` polling with DiskArbitration volume-reconnect event monitoring, wrap background loops in `autoreleasepool`, and explicitly close command `Pipe` handles to eliminate background memory and file-descriptor leaks.
- Eliminate hidden-window UI spin, diff-check `@Published` state updates, lazily build menu bar items on open, and reset overview `statusPending` on timeout.
- Batch mount probes across overview snapshots (`ProbeBatch`), read external app sizes directly from APFS volume metadata, stop auto-running full `du` scans from the catalog view, and yield background size scans whenever a write task is active.
- Mount read-write images with `--mountOptions noatime`, write `.metadata_never_index` in volume roots to suppress Spotlight indexing, eject via `diskutil eject`, and leave tiny candidate directories (< 1 MB) unchecked by default.

### Fixed

- Filter historical retained copies whose volume and folder have been superseded by an active, pending, or restoring migration, and verify image presence on connected drives while preserving offline drive entries.
- Reconcile already-missing non-active retained images during `deleteRetained` without touching unrelated files.

### Verification limits

- Verified with `swift Tools/PrivacyCheck.swift` (0 findings), 38 XCTests (1 optional connected-drive test skipped), 56 native regression checks, and `scripts/verify-release.sh` (ARM64 executable, identity-free ad-hoc signature, unsigned DMG, contents, and SHA-256 checksum).
- Real hardware cold-boot auto-mount timing and every macOS app/external-drive combination cannot be exhaustively verified in CI. Public DMGs remain unsigned and unnotarized; Intel Macs are not supported.

## [2.0.2] - 2026-11-02

### Added

- Add `Tools/SignLocal.swift` to sign a local `.build/local-install/盘桥.app` copy with an existing developer certificate for persistent Full Disk Access across rebuilds without modifying public artifacts or exporting keys.
- Persist catalog and initial app-list snapshots (`catalog.json`, `app-list.json`) for instant startup display with incremental background verification while keeping mount readiness live-verified.
- Add install-date sorting/display, single and batch cleanup for completed task history, and unified confirmation phrasing (`确认删除`) for backup deletion.

### Fixed

- Restrict fuzzy search to application names, initials, and Pinyin instead of matching common parent paths.
- Expand generic discovery for vendor folders, versioned data folders, and container data while explicitly excluding and refusing to migrate `Data/SystemData`.
- Keep unknown undiscovered sizes as unknown instead of zero, stop counting restored apps or idle recovery volumes against connected drives, and prevent mounted apps from reporting busy wait states when another migration holds the lock.
- Ensure accepting a pending migration no longer triggers an unrelated mount-all pass.

## [2.0.0] - 2026-11-02

### Added

- Initial open-source Apple Silicon macOS native release under the MIT License.
- Single Swift/SwiftUI/AppKit executable supporting management window, `--background` menu bar mode, and `--agent` background task service with zero third-party dependencies.
- Generic multi-directory migration with APFS sparse images, file inventory + SHA-256 verification before cutover, immutable empty mount guards, verification/acceptance workflow, restore with retained external backup, and independent original-backup cleanup.
- Automated GitHub Actions CI (`macos.yml`) and unsigned Apple Silicon DMG release workflow (`release.yml`) with `PrivacyCheck` and `verify-release.sh`.
