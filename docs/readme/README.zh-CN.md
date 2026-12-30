<div align="center">

<img src="../images/app-icon.png" width="84" alt="盘桥图标">

# 盘桥 · DiskBridge

### 把庞大的 macOS 应用数据放到外置硬盘，应用本体仍留在 Mac。

盘桥是一款**仅面向 macOS 的原生应用**，使用 Swift、SwiftUI 与 AppKit 构建。通过外置盘上的 APFS 稀疏镜像挂载回应用原本的数据目录，为内置硬盘腾出空间，同时保持应用原生位置与使用习惯不变。

<p align="center">
  <a href="https://github.com/JamesGZM/DiskBridge/actions/workflows/macos.yml"><img src="https://img.shields.io/github/actions/workflow/status/JamesGZM/DiskBridge/macos.yml?branch=main&amp;style=flat-square&amp;label=build" height="24" alt="构建状态"></a>
  <a href="https://github.com/JamesGZM/DiskBridge/releases/latest"><img src="https://img.shields.io/github/v/release/JamesGZM/DiskBridge?style=flat-square&amp;label=release&amp;color=2E7CF6" height="24" alt="最新版本"></a>
  <a href="../../LICENSE"><img src="https://img.shields.io/github/license/JamesGZM/DiskBridge?style=flat-square&amp;color=64748B" height="24" alt="开源协议"></a>
</p>

<p align="center">
  <a href="#下载"><img src="https://img.shields.io/badge/macOS-14%2B%20%7C%20Apple%20Silicon-007AFF?style=flat-square" height="24" alt="macOS 14+ Apple Silicon"></a>
  <a href="#从源码构建"><img src="https://img.shields.io/badge/Swift-Native%20%7C%20Zero%20Dependencies-F05138?style=flat-square" height="24" alt="Swift 原生，零第三方依赖"></a>
</p>

**[下载](https://github.com/JamesGZM/DiskBridge/releases/latest)** · [开始使用](#开始使用) · [文档目录](../README.md) · [更新记录](../../CHANGELOG.md)

[English](../../README.md) · **简体中文**

</div>

<p align="center">
  <img src="../images/hero.png" width="100%" alt="盘桥桌面界面预览 — 已外置应用工作台">
</p>

<p align="center"><sub>真实原生 SwiftUI 界面搭配内置模拟预览数据（<code>--preview</code>）渲染，不包含个人路径或真实账号数据。</sub></p>

## 核心亮点

| 校验后再切换，原件先保留 | 事件驱动挂载，一键安全拔盘 | 原生轻量，零第三方依赖 |
| --- | --- | --- |
| 将数据复制到外置 APFS 稀疏镜像，逐文件校验清单与 SHA-256 通过后才切换目录；内置原件在你手动确认清理前完整保留。 | 通过 DiskArbitration 监听外置硬盘重连并自动挂载已验收应用，告别后台轮询空转；拔盘前支持按应用、按盘或从菜单栏一键安全卸载。 | 单一 Swift / SwiftUI 原生可执行文件，无 Python 后台、无第三方依赖、无网络监听、无遥测。 |

支持单文件 ASIF 稀疏镜像（macOS 26+）与 64 MB band `SPARSEBUNDLE` 兼容 · `noatime` 与 `.metadata_never_index` · `--preview` 无安装预览

## 下载

前往 [GitHub Releases](https://github.com/JamesGZM/DiskBridge/releases/latest) 下载最新的 Apple Silicon 安装镜像与校验文件。

| 平台 | 架构 | 安装包 | 校验文件 |
| --- | --- | --- | --- |
| macOS 14+ | Apple Silicon（M 系列芯片） | `DiskBridge-<版本号>-macos-arm64.dmg` | `DiskBridge-<版本号>-macos-arm64.dmg.sha256` |
| macOS | Intel（x64） | 暂不支持 | — |

更新前请先退出正在运行的盘桥，可用 `shasum -a 256 -c` 核对完整性，打开 DMG 后将 **盘桥.app** 拖入 **Applications**。

> [!WARNING]
> **未签名 DMG 与 ad-hoc 签名说明**：GitHub 公开版本使用未签名 DMG，应用仅保留 Apple Silicon 运行所需的无身份 ad-hoc 签名，不使用个人开发者证书也不做 Apple 公证。macOS 可能提示“无法验证开发者”，请先核对下载来源与 SHA-256 校验和，再按系统提示允许打开。由于 ad-hoc 签名哈希可能随版本变化，升级后系统可能需要重新授予**完全磁盘访问权限**。本机长期使用固定证书签名的方法见[本机固定签名](#本机固定签名)。

## 开始使用

1. 打开**盘桥.app**。启动时会由后台检查权限；如缺少**完全磁盘访问权限**，将弹出授权引导并定位应用。
2. 在系统设置中为**盘桥.app** 开启**完全磁盘访问权限**，按系统提示选择“退出并重新打开”。后续也可在**设置（`⌘,`）**中随时重新检查。
3. 完全退出准备迁移的应用（包括其他账号窗口），在**全部应用**中选择目标应用、数据目录、外置硬盘与目标目录（默认为 `Cache/应用名称`）。
4. 核对迁移预览后开始执行。多目录迁移会先全部完成复制与 SHA-256 校验，再统一切换到外置卷。
5. 打开已迁移应用检查历史记录、附件与搜索，确认无误后在**已外置应用**中点击**验收**，按需开启**自动挂载**。
6. 释放内置盘空间是独立操作：验收后在**已外置应用**或**空间与备份**中执行**清理内置原件备份**，输入“确认删除”后才真正删除原件。

拔出外置硬盘前，请先退出相关应用并执行**安全卸载**（可在单应用详情、**存储设备**页按盘批量卸载，或菜单栏一键安全卸载全部应用），再通过 Finder 推出硬盘。

## 桌面界面

| 已外置应用 | 存储设备 |
| --- | --- |
| ![已外置应用](../images/app-managed.png) | ![存储设备](../images/app-storage.png) |

<details>
<summary>更多截图</summary>

| 全部应用 | 空间与备份 |
| --- | --- |
| ![全部应用](../images/app-catalog.png) | ![空间与备份](../images/app-space.png) |
| **后台任务** | |
| ![后台任务](../images/app-tasks.png) | |

</details>

### 功能视图与菜单栏

| 模块 | 说明 |
| --- | --- |
| **已外置应用** | 集中管理已外置、待验收与中断待恢复应用；提供验收、挂载与安全卸载、自动挂载、挂载就绪后打开、还原及内置原件清理。 |
| **全部应用** | 支持名称片段、缩写与拼音模糊搜索，按名称、数据大小或安装时间排序；外置应用直接读取 APFS 卷元数据占用，未迁移应用按需点击“统计大小”在后台扫描（写任务期间自动让行）。 |
| **存储设备** | 异步读取外置盘容量、可用空间、连接状态与安全弹出状态，只统计当前关联应用，支持按盘一键批量安全卸载。 |
| **空间与备份** | 展示外置与备份空间分布条，集中管理内置原件备份、历史原件备份和外置保留副本；目标盘已连接时自动过滤失效或已被新迁移接管的副本，离线盘记录保持保留。 |
| **后台任务** | 异步执行、真实字节进度、速度、等待原因、安全停止、失败恢复，非任务页底部提供常驻活动条；已结束记录支持单条与批量清理。 |

菜单栏使用图标表示执行中、等待、就绪与异常，支持查看各应用状态、**挂载全部应用**与**安全卸载全部应用**。

## 数据保护与工作原理

- **先校验再切换**：通过文件清单与 SHA-256 校验外置复制结果，并在切换前再次确认原目录未发生变化。
- **严格身份核验**：按外置盘 UUID、镜像卷 UUID 与所有权标记核验目标，避免同名磁盘误挂。
- **未挂载保护目录**：卸载后原路径保留不可写的空保护目录，防止应用悄悄新建空白本地数据库。
- **安全失败边界**：挂载失败不覆盖本地数据，不使用强制卸载；还原时先将外置最新数据复制校验回内置盘，并默认保留外置副本直至你单独清理。
- **贴合外置 SSD 的默认策略**：系统支持 `ASIF` 时新建单文件 `Data.asif` 稀疏镜像，旧系统自动回退 64 MB band 的 `Data.sparsebundle`，两类已有镜像自动兼容识别；读写挂载启用 `noatime` 并写入 `.metadata_never_index` 屏蔽 Spotlight 索引，卸载统一走 `diskutil eject`；自动排除 `Data/SystemData`，小于 1 MB 且文件较少的微小目录默认不勾选。
- **读写解耦并发**：只读概览按批次复用挂载快照，与串行写任务互不阻塞；“挂载后自动打开”默认关闭，开启后每个挂载周期或开机仅触发一次。

> [!NOTE]
> 通用目录发现不等于所有 macOS 应用都完全兼容——应用沙盒策略、共享容器、辅助进程或版本升级都可能改变目录结构。首次迁移请使用可恢复的数据副本，并在应用内核验后再清理原件。

## 本地数据位置

新安装默认使用当前用户的应用支持目录：

```text
~/Library/Application Support/DiskBridge/
├── config.json       # 应用配置与偏好设置
├── state.json        # 迁移状态与挂载元信息
├── records/          # 目录清单与 SHA-256 校验记录
└── runtime/          # 任务队列、运行状态、列表缓存与本地日志
```

升级时会延续本机已记住的原数据目录，也可通过 `--root` 和 `--runtime` 参数显式指定路径。不要用空配置覆盖已有迁移记录。

## 从源码构建

需要 Apple Silicon Mac、macOS 14 或更新版本以及 Xcode Command Line Tools（Swift 5.9+）。本项目**没有任何第三方包依赖**。

```sh
swift test
./scripts/build-app.sh
```

构建产物生成于 `dist/盘桥.app`。

### 无安装交互预览

如需在不安装、不写入真实配置与登录项的前提下体验各页面与操作弹窗，可直接运行模拟预览模式：

```sh
swift run DiskBridge --preview
```

### 本机固定签名

默认构建使用无身份 ad-hoc 签名（`-`），重新构建后系统可能要求重新授权。如需在本机持续使用固定开发者身份而不污染公开产物或导出私钥，可执行：

```sh
./scripts/build-app.sh
swift Tools/SignLocal.swift
```

脚本仅签署 `.build/local-install/盘桥.app`（可传入现有 `/Applications/盘桥.app` 校验前后签名身份一致，或通过 `DISKBRIDGE_LOCAL_SIGN_IDENTITY` 指定证书指纹）。

### 打包 DMG 与自动发布

```sh
./scripts/package-dmg.sh
./scripts/verify-release.sh
```

[Apple Silicon DMG 工作流](../../.github/workflows/release.yml) 会在 GitHub 的 ARM64 macOS runner 上依次执行隐私检查、测试、无身份构建、DMG 打包与镜像核验。更新 `VERSION` 与 [docs/RELEASE_NOTES.md](../RELEASE_NOTES.md) 并推送对应的 `v<版本号>` 标签后，工作流会自动发布 GitHub Release。

## 测试

```sh
swift test
```

默认测试使用独立临时夹具，覆盖原子写入、操作锁、SHA-256 复制校验、只读保护目录、确认门槛、自动打开去重、外置副本过滤、批量探测与 ASIF / `SPARSEBUNDLE` 挂载。

如需在真实外置盘上运行可选集成测试（仅在所选盘的 `Cache/.DiskBridge-Tests-*` 下建立独立夹具，不触碰已有数据），请显式指定测试盘卷 UUID：

```sh
DISKBRIDGE_TEST_VOLUME_UUID='YOUR_TEST_VOLUME_UUID' \
  swift test --filter RegressionTests.testNativeRegressionSuite
```

若仅检查外置盘目标可写与空间校验，可设置 `DISKBRIDGE_TEST_DESTINATION_UUID` 运行 `RegressionTests.testConnectedExternalDestination`。

## 更新记录

**v2.1.0** 全面重构 macOS / iOS 原生 Inset Grouped 界面、新增 `--preview` 交互预览模式、支持单文件 ASIF 稀疏镜像与 `noatime` / `.metadata_never_index` 挂载策略、改用 DiskArbitration 事件监听、新增按盘批量安全卸载，并修复后台泄漏与失效外置副本清理问题。详见 [CHANGELOG.md](../../CHANGELOG.md) 与 [docs/RELEASE_NOTES.md](../RELEASE_NOTES.md)。

## 隐私与安全

盘桥不添加遥测、不监听网络，也不上传任何应用数据；目录扫描、哈希校验与配置记录全部仅在本机完成，通知默认关闭。反馈问题或提交诊断摘要前请先阅读 [安全说明](../../SECURITY.md) 与 [隐私说明](../PRIVACY.md)。

## 参与贡献与支持

欢迎提交问题报告、外置硬盘兼容性反馈、文档改进和代码贡献。

- 使用排障与反馈指引：[SUPPORT.md](../../SUPPORT.md)
- 贡献指南：[CONTRIBUTING.md](../../CONTRIBUTING.md)
- 架构与实现细节：[docs/ARCHITECTURE.md](../ARCHITECTURE.md)
- 文档总目录：[docs/README.md](../README.md)

## 协议

盘桥采用 [MIT License](../../LICENSE) 开源协议。
