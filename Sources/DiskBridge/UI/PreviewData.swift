import AppKit
import Foundation

enum PreviewData {
    static func populate(_ model: BridgeModel) {
        let home = nativeFM.homeDirectoryForCurrentUser.path
        model.previewMode = true
        model.authorizationChecked = true
        model.needsAuthorization = false
        model.catalogLoaded = true
        model.preferences = [
            "login_start": true,
            "automatic": true,
            "notifications": false,
            "default_directory": "Cache"
        ]

        model.disks = [
            [
                "uuid": "PREVIEW-SSD-01",
                "name": "Samsung T7",
                "path": "/Volumes/Samsung T7",
                "filesystem": "APFS",
                "capacity": Int64(2_000_000_000_000),
                "free": Int64(1_180_000_000_000)
            ],
            [
                "uuid": "PREVIEW-SSD-02",
                "name": "Backup SSD",
                "path": "/Volumes/Backup SSD",
                "filesystem": "APFS",
                "capacity": Int64(1_000_000_000_000),
                "free": Int64(640_000_000_000)
            ]
        ]
        model.targetDisk = "PREVIEW-SSD-01"

        let now = Date().timeIntervalSince1970
        model.apps = [
            BridgeApp(value: [
                "id": "preview_wechat",
                "name": "微信",
                "file_name": "WeChat",
                "bundle_id": "com.tencent.xinWeChat",
                "app_path": "/System/Applications/Messages.app",
                "version": "4.0.3",
                "installed": true,
                "managed": true,
                "migration_state": "migrated",
                "phase": "active",
                "mounted": true,
                "availability": "ready",
                "auto_mount": true,
                "auto_open": false,
                "bytes": Int64(48_320_000_000),
                "bytes_live": true,
                "backup_bytes": Int64(46_100_000_000),
                "released_bytes": Int64(0),
                "original_retained": true,
                "can_delete_original": true,
                "installed_at": now - 86400 * 120,
                "paths": [
                    [
                        "id": "preview_wechat__1",
                        "source": home + "/Library/Containers/com.tencent.xinWeChat/Data/Documents/xwechat_files",
                        "folder": "Cache/WeChat/xwechat_files",
                        "volume_uuid": "PREVIEW-SSD-01",
                        "volume_name": "Samsung T7",
                        "bytes": Int64(48_320_000_000),
                        "mounted": true,
                        "original": home + "/Library/Containers/com.tencent.xinWeChat/Data/Documents/xwechat_files.AppDataMount-original-123456789abc",
                        "original_retained": true,
                        "phase": "active"
                    ]
                ]
            ]),
            BridgeApp(value: [
                "id": "preview_telegram",
                "name": "Telegram",
                "file_name": "Telegram",
                "bundle_id": "ru.keepcoder.Telegram",
                "app_path": "/System/Applications/Mail.app",
                "version": "11.6",
                "installed": true,
                "managed": true,
                "migration_state": "pending",
                "phase": "active_unconfirmed",
                "mounted": true,
                "availability": "ready",
                "auto_mount": false,
                "auto_open": false,
                "bytes": Int64(14_850_000_000),
                "bytes_live": true,
                "backup_bytes": Int64(14_850_000_000),
                "released_bytes": Int64(0),
                "original_retained": true,
                "can_delete_original": false,
                "installed_at": now - 86400 * 45,
                "paths": [
                    [
                        "id": "preview_telegram__1",
                        "source": home + "/Library/Group Containers/Telegram/account-1",
                        "folder": "Cache/Telegram",
                        "volume_uuid": "PREVIEW-SSD-01",
                        "volume_name": "Samsung T7",
                        "bytes": Int64(14_850_000_000),
                        "mounted": true,
                        "original": home + "/Library/Group Containers/Telegram/account-1.AppDataMount-original-abcdef123456",
                        "original_retained": true,
                        "phase": "active_unconfirmed"
                    ]
                ]
            ]),
            BridgeApp(value: [
                "id": "preview_figma",
                "name": "Figma",
                "file_name": "Figma",
                "bundle_id": "com.figma.Desktop",
                "app_path": "/System/Applications/Freeform.app",
                "version": "124.7",
                "installed": true,
                "managed": true,
                "migration_state": "migrated",
                "phase": "active",
                "mounted": false,
                "availability": "waiting",
                "availability_note": "外置硬盘未连接",
                "auto_mount": true,
                "auto_open": false,
                "bytes": Int64(6_420_000_000),
                "bytes_live": false,
                "backup_bytes": Int64(0),
                "released_bytes": Int64(6_100_000_000),
                "original_retained": false,
                "can_delete_original": false,
                "installed_at": now - 86400 * 80,
                "paths": [
                    [
                        "id": "preview_figma__1",
                        "source": home + "/Library/Application Support/Figma",
                        "folder": "Cache/Figma",
                        "volume_uuid": "PREVIEW-OFFLINE",
                        "volume_name": "Studio NVMe",
                        "bytes": Int64(6_420_000_000),
                        "mounted": false,
                        "message": "外置硬盘未连接",
                        "original_retained": false,
                        "phase": "active"
                    ]
                ]
            ]),
            BridgeApp(value: [
                "id": "preview_xcode",
                "name": "Xcode",
                "file_name": "Xcode",
                "bundle_id": "com.apple.dt.Xcode",
                "app_path": "/System/Applications/Preview.app",
                "version": "16.2",
                "installed": true,
                "managed": false,
                "migration_state": "unmigrated",
                "bytes": Int64(23_400_000_000),
                "installed_at": now - 86400 * 12
            ]),
            BridgeApp(value: [
                "id": "preview_photos",
                "name": "照片",
                "file_name": "Photos",
                "bundle_id": "com.apple.Photos",
                "app_path": "/System/Applications/Photos.app",
                "version": "10.0",
                "installed": true,
                "managed": false,
                "migration_state": "unmigrated",
                "bytes": Int64(18_900_000_000),
                "installed_at": now - 86400 * 210
            ]),
            BridgeApp(value: [
                "id": "preview_music",
                "name": "音乐",
                "file_name": "Music",
                "bundle_id": "com.apple.Music",
                "app_path": "/System/Applications/Music.app",
                "version": "1.5",
                "installed": true,
                "managed": false,
                "migration_state": "unmigrated",
                "bytes": Int64(11_200_000_000),
                "installed_at": now - 86400 * 180
            ]),
            BridgeApp(value: [
                "id": "preview_notes",
                "name": "备忘录",
                "file_name": "Notes",
                "bundle_id": "com.apple.Notes",
                "app_path": "/System/Applications/Notes.app",
                "version": "4.11",
                "installed": true,
                "managed": false,
                "migration_state": "unmigrated",
                "installed_at": now - 86400 * 150
            ]),
            BridgeApp(value: [
                "id": "preview_safari",
                "name": "Safari 浏览器",
                "file_name": "Safari",
                "bundle_id": "com.apple.Safari",
                "app_path": "/System/Applications/Safari.app",
                "version": "18.2",
                "installed": true,
                "managed": false,
                "migration_state": "unmigrated",
                "size_status": "unknown",
                "installed_at": now - 86400 * 300
            ])
        ]

        model.retained = [
            [
                "id": "preview_ret_1",
                "name": "钉钉",
                "app_path": "/System/Applications/FaceTime.app",
                "volume_uuid": "PREVIEW-SSD-01",
                "volume_name": "Samsung T7",
                "folder": "Cache/DingTalk",
                "bytes": Int64(9_240_000_000),
                "archived": false
            ]
        ]

        let doneTaskID = "preview-task-done"
        let doneRow: Object = [
            "id": doneTaskID,
            "action": "mount",
            "app_name": "微信",
            "phase": "complete",
            "label": "挂载就绪",
            "elapsed": Double(2),
            "created_ns": stamp() - 60_000_000_000,
            "updated_ns": stamp() - 60_000_000_000,
            "results": [
                "preview_wechat": ["name": "微信", "ok": true, "message": "挂载就绪"]
            ]
        ]
        model.tasks = [BridgeTask(value: doneRow)]
        model.selectedTask = doneTaskID
        model.taskDetail = doneRow
        model.managedSelection = "preview_wechat"
        model.selectPage("migrated")
    }

    static func mockCandidates(for app: BridgeApp) -> [Object] {
        let home = nativeFM.homeDirectoryForCurrentUser.path
        let folder = app.value.s("file_name", app.name)
        return [
            ["path": home + "/Library/Application Support/\(folder)/Data", "label": "应用数据", "shared": false, "tiny": false, "recommended": true],
            ["path": home + "/Library/Application Support/\(folder)/Prefs", "label": "配置目录", "shared": false, "tiny": true, "recommended": false],
            ["path": home + "/Library/Group Containers/\(app.value.s("bundle_id"))/Shared", "label": "共享容器", "shared": true, "tiny": false, "recommended": false]
        ]
    }
}
