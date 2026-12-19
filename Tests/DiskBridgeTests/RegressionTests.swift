import XCTest
import Combine
@testable import DiskBridge

private final class RoleFixtureSystem: NativeSystem {
    var listing: Object = [:]
    override func plist(_ executable: String, _ args: [String]) throws -> Object { listing }
}

private class MountedFixtureSystem: NativeSystem {
    let drive: String, source: String
    var attached = true, wrongImage = false, opens = 0
    init(drive: String, source: String) { self.drive = drive; self.source = source }
    override func volume(_ uuid: String) throws -> Object { ["uuid": uuid, "path": drive, "name": "Fixture"] }
    override func isMountPoint(_ path: String) -> Bool { attached && path == source }
    override func imageAt(_ target: String) throws -> String? { drive + (wrongImage ? "/Other" : "/Cache/Fixture/Data.sparsebundle") }
    override func diskInfo(_ path: String) throws -> Object { ["DeviceIdentifier": "fixture-device"] }
    override func openApplication(_ path: String) throws { opens += 1 }
    override func running(_ app: Object) -> Bool { false }
}

private final class MeasurementFixtureSystem: MountedFixtureSystem {
    let secondStarted = DispatchSemaphore(value: 0), releaseSecond = DispatchSemaphore(value: 0)
    var calls = 0, ranOnMain = false
    override func checkAuthorization(_ store: NativeStore) throws {}
    override func dataCandidates(_ app: Object) -> [Object] { [] }
    override func dataBytes(_ paths: [String], task: NativeTask) throws -> Int64 {
        calls += 1; ranOnMain = ranOnMain || Thread.isMainThread
        if calls == 2 { secondStarted.signal(); _ = releaseSecond.wait(timeout: .now() + 5) }
        try task.check(); return Int64(calls * 1024)
    }
}

private final class StreamingDiskSystem: NativeSystem {
    override func volumes(onVolume: ((Object) -> Void)? = nil) throws -> [Object] {
        let values: [Object] = [["uuid": "one", "name": "First"], ["uuid": "two", "name": "Second"]]
        values.forEach { onVolume?($0) }; return values
    }
}

private final class CatalogFixtureSystem: NativeSystem {
    var discoveries = 0
    override func command(_ executable: String, _ args: [String], timeout: Double = 120, task: NativeTask? = nil, stderrLine: ((String) -> Void)? = nil) throws -> CommandResult {
        if executable == "/usr/bin/mdfind" { discoveries += 1; return CommandResult(data: Data(), error: "", code: 0) }
        if executable == "/usr/sbin/sysctl" { return CommandResult(data: Data("fixture-boot".utf8), error: "", code: 0) }
        return try super.command(executable, args, timeout: timeout, task: task, stderrLine: stderrLine)
    }
}
private final class DeniedMeasurementSystem: NativeSystem {
    override func command(_ executable: String, _ args: [String], timeout: Double = 120, task: NativeTask? = nil, stderrLine: ((String) -> Void)? = nil) throws -> CommandResult {
        CommandResult(data: Data(), error: "Permission denied", code: 1)
    }
}

final class RegressionTests: XCTestCase {
    func testNativeRegressionSuite() throws { try NativeTests.run() }

    func testCatalogCacheSurvivesServiceRestartAndOnlyReparsesChangedMetadata() throws {
        let base = nativeFM.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        defer { try? nativeFM.removeItem(at: base) }
        let app = try NativeTests.makeApp(base.appendingPathComponent("Fixture.app")), runtime = base.appendingPathComponent("runtime")
        let system = CatalogFixtureSystem(), service = try NativeService(root: base, runtime: runtime, system: system)
        try service.saveCatalog([app], roots: applicationRootStamps())
        let next = try NativeService(root: base, runtime: runtime, system: system)
        XCTAssertEqual(next.cachedApplications.count, 1)
        XCTAssertEqual(try next.applicationList(NativeTask("catalog")).first?.s("version"), "1.0")
        XCTAssertEqual(system.discoveries, 0)
        let plist = base.appendingPathComponent("Fixture.app/Contents/Info.plist")
        var info = try PropertyListSerialization.propertyList(from: Data(contentsOf: plist), format: nil) as! Object
        info["CFBundleShortVersionString"] = "2.0"
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: plist, options: .atomic)
        XCTAssertEqual(try next.applicationList(NativeTask("catalog")).first?.s("version"), "2.0")
        XCTAssertEqual(system.discoveries, 0)
        XCTAssertEqual(try NativeService(root: base, runtime: runtime, system: system).cachedApplications.first?.s("version"), "2.0")
    }

    func testCatalogDiscoveryReusesUnchangedAppsAndRemovesDeletedEntries() throws {
        let base = nativeFM.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        defer { try? nativeFM.removeItem(at: base) }
        var first = try NativeTests.makeApp(base.appendingPathComponent("First.app"), bundle: "org.fixture.first")
        first["reuse_marker"] = true
        _ = try NativeTests.makeApp(base.appendingPathComponent("Second.app"), bundle: "org.fixture.second")
        let system = CatalogFixtureSystem()
        let found = try discoverApplications(system: system, task: NativeTask("catalog"), cached: [first], searchRoots: [base.path])
        XCTAssertEqual(found.count, 2); XCTAssertTrue(found.first { $0.s("bundle_id") == "org.fixture.first" }?.b("reuse_marker") == true)
        try nativeFM.removeItem(at: base.appendingPathComponent("First.app"))
        let updated = try discoverApplications(system: system, task: NativeTask("catalog"), cached: found, searchRoots: [base.path])
        XCTAssertEqual(updated.map { $0.s("bundle_id") }, ["org.fixture.second"])
    }

    func testAppSnapshotRestoresTheListImmediatelyWithoutClaimingAMountIsReady() throws {
        let base = nativeFM.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? nativeFM.removeItem(at: base) }
        let row: Object = ["id":"fixture", "name":"Fixture", "managed":true, "migration_state":"migrated", "mounted":true, "bytes":4096, "installed_at":100]
        try writeObject(["version":1, "apps":[row]], to:base.appendingPathComponent("app-list.json"))
        let model = BridgeModel(root:base,runtime:base)
        XCTAssertEqual(model.apps.count,1); XCTAssertEqual(model.apps[0].value.n("bytes"),4096)
        XCTAssertEqual(model.apps[0].value.n("installed_at"),100)
        XCTAssertFalse(model.apps[0].mounted); XCTAssertTrue(model.apps[0].value.b("status_cached"))
        XCTAssertTrue(model.callbacks.isEmpty)
        model.mergeOverviewApps([row])
        XCTAssertTrue(model.apps[0].mounted); XCTAssertFalse(model.apps[0].value.b("status_cached"))
    }

    func testGenericDiscoveryFindsVendorVersionAndContainerDataWithoutRecipes() throws {
        let base = nativeFM.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? nativeFM.removeItem(at: base) }
        let provider = base.appendingPathComponent("Library/Application Support/Vendor/Editor2026.1")
        let other = base.appendingPathComponent("Library/Application Support/Vendor/OtherProduct")
        let hidden = base.appendingPathComponent("Library/Containers/org.vendor.editor/Data/.vendor-data")
        let systemData = base.appendingPathComponent("Library/Containers/org.vendor.editor/Data/SystemData")
        try privateDirectory(provider); try privateDirectory(other); try privateDirectory(hidden); try privateDirectory(systemData)
        let app: Object = ["name":"Editor", "file_name":"Editor", "bundle_id":"org.vendor.editor", "app_path":base.appendingPathComponent("Editor.app").path]
        let candidates = candidatesFor(app, system: FixtureSystem(base.path), homeRoot: base.path).map { $0.s("path") }
        XCTAssertTrue(candidates.contains(provider.path)); XCTAssertTrue(candidates.contains(hidden.path))
        XCTAssertFalse(candidates.contains(other.path)); XCTAssertFalse(candidates.contains(provider.deletingLastPathComponent().path))
        XCTAssertFalse(candidates.contains(systemData.path))
        XCTAssertThrowsError(try sourcePath(systemData.resolvingSymlinksInPath().path))
        XCTAssertThrowsError(try sourcePath(systemData.resolvingSymlinksInPath().appendingPathComponent("Nested").path))
    }

    func testUndiscoveredDataIsUnknownRatherThanZero() throws {
        let (base, store, _, _) = try mountedFixture()
        defer { try? nativeFM.removeItem(at: base) }
        let system = MeasurementFixtureSystem(drive: base.path, source: base.path)
        let service = try NativeService(root: store.root, runtime: base.appendingPathComponent("measurements"), system: system)
        let app: Object = ["id":"missing", "name":"Missing", "migration_state":"unmigrated", "data_location":"internal"]
        let result = try service.measureApplication("missing", app: app, task: NativeTask("estimate"))
        XCTAssertEqual(result.s("status"), "not_found"); XCTAssertNil(result["bytes"]); XCTAssertEqual(system.calls, 0)
        XCTAssertNil(service.scheduleMeasurements([app]))
        try service.saveMeasurement("missing", row: ["status":"unknown", "location":"internal", "measured_ns":stamp()])
        XCTAssertNil(service.scheduleMeasurements([app]))
    }

    func testOneProtectedDirectoryDoesNotMisdiagnoseTheEntireAppAuthorization() {
        XCTAssertThrowsError(try DeniedMeasurementSystem().dataBytes(["/fixture"], task: NativeTask("estimate"))) { error in
            XCTAssertEqual((error as? DBError)?.reason, "measurement_unavailable")
            XCTAssertFalse(error.localizedDescription.contains("开启完全磁盘"))
        }
    }

    func testFuzzySearchUsesNamesInsteadOfCommonApplicationDirectory() throws {
        let app = BridgeApp(value: ["id": "fixture", "name": "DingTalk", "aliases": ["钉钉", "DingTalk"], "app_path": "/Applications/DingTalk.app", "bundle_id": "org.fixture.chat"])
        for query in [" T ", "DT", "dgtlk", "Ding Talk", "钉", "dingding", "dd", "org.fixture", "/Applications/DingTalk"] {
            XCTAssertTrue(app.matches(query), query)
        }
        XCTAssertFalse(app.matches("xyz"))
        let other = BridgeApp(value: ["id": "preview", "name": "Preview", "app_path": "/Applications/Preview.app"])
        XCTAssertFalse(other.matches("T")); XCTAssertTrue(other.matches("/Applications/Preview"))
    }

    func testNameSizeAndInstallationSortingHaveStableDefaults() throws {
        let apps = [
            BridgeApp(value: ["id": "b", "name": "App 10", "bytes": 30, "installed_at": 100]),
            BridgeApp(value: ["id": "a", "name": "App 2", "bytes": 10, "installed_at": 200]),
            BridgeApp(value: ["id": "c", "name": "Alpha", "bytes": NSNull(), "installed_at": NSNull()])
        ]
        XCTAssertEqual(apps.sorted(using: ApplicationSort("name")).map(\.id), ["c", "a", "b"])
        XCTAssertEqual(apps.sorted(using: ApplicationSort("size")).map(\.id), ["b", "a", "c"])
        XCTAssertEqual(apps.sorted(using: ApplicationSort("installed")).map(\.id), ["a", "b", "c"])
        let base = nativeFM.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? nativeFM.removeItem(at: base) }
        let metadata = try NativeTests.makeApp(base.appendingPathComponent("Fixture.app"))
        XCTAssertNotNil(metadata["installed_at"] as? NSNumber)
        let model = BridgeModel(root: base, runtime: base.appendingPathComponent("runtime"))
        XCTAssertEqual(model.sortField, "name")
        model.tableSort = [ApplicationSort("installed")]; XCTAssertEqual(model.sortField, "installed")
        XCTAssertEqual(model.tableSort.first?.order, .reverse)
    }

    func testRestoredAppsDoNotRemainAssociatedAndUnusedHistoryIsHidden() throws {
        let base = nativeFM.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let model = BridgeModel(root: base, runtime: base)
        model.diskHistory = ["old": ["uuid": "old", "name": "Recovery"], "drive": ["uuid": "drive", "name": "External"]]
        let restored = BridgeApp(value: ["id": "restored", "migration_state": "unmigrated", "phase": "rolled_back", "paths": [["volume_uuid": "drive", "phase": "rolled_back", "folder": "Cache/Fixture"]]])
        let migrated = BridgeApp(value: ["id": "active", "migration_state": "migrated", "paths": [["volume_uuid": "drive", "phase": "active", "folder": "Cache/Other"]]])
        model.apps = [restored, migrated]
        XCTAssertEqual(model.relatedApps("DRIVE").map(\.id), ["active"])
        XCTAssertEqual(model.knownDisks.map { $0.s("uuid") }, ["drive"])
        XCTAssertEqual(model.appDestination(restored), "本机")
        model.apps = [restored]; XCTAssertTrue(model.knownDisks.isEmpty)
        model.applyDisks([["uuid": "drive", "name": "External"]])
        XCTAssertEqual(model.knownDisks.count, 1); XCTAssertTrue(model.relatedApps("drive").isEmpty)
    }

    func testDiskResultsArePublishedBeforeTheWholeRequestFinishes() throws {
        let base = nativeFM.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? nativeFM.removeItem(at: base) }
        let service = try NativeService(root: base, runtime: base.appendingPathComponent("runtime"), system: StreamingDiskSystem())
        let task = NativeTask("disks", runtime: service.runtime)
        var snapshots: [[String]] = []
        task.onChange = { row in if let partial = row["result"] as? [Object] { snapshots.append(partial.map { $0.s("uuid") }) } }
        let result = try service.execute("disks", values: [:], task: task) as! [Object]
        XCTAssertEqual(snapshots, [["one"], ["one", "two"]]); XCTAssertEqual(result.count, 2)
    }

    func testRepeatedStatusUpdatesDoNotDuplicateRowsOrLoseInstallationMetadata() {
        let base = nativeFM.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let model = BridgeModel(root: base, runtime: base)
        model.apps = [BridgeApp(value: ["id": "one", "name": "One", "installed_at": 100, "managed": false])]
        for _ in 0..<3 { model.mergeOverviewApps([["id": "one", "name": "One", "managed": false]]) }
        XCTAssertEqual(model.apps.count, 1); XCTAssertEqual(model.apps[0].value.n("installed_at"), 100)
    }

    func testSizeScanRunsInBackgroundAndPublishesEachAppIndependently() throws {
        let (base, store, _, _) = try mountedFixture()
        let system = MeasurementFixtureSystem(drive: base.appendingPathComponent("drive").path, source: store.apps.o("fixture").s("mount_point"))
        let service = try NativeService(root: store.root, runtime: base.appendingPathComponent("measurements"), system: system)
        defer { system.releaseSecond.signal(); while service.stateLock.locked({ service.measurementsRunning }) { Thread.sleep(forTimeInterval: 0.02) }; try? nativeFM.removeItem(at: base) }
        var apps = store.apps, records = store.records
        var first = records.o("fixture"); first["phase"] = "rolled_back"; records["fixture"] = first
        var second = apps.o("fixture"); second["mount_point"] = base.appendingPathComponent("second").path
        apps["second"] = second; var record = first; record["source"] = second["mount_point"]; records["second"] = record
        store.apps = apps; store.records = records; try store.save()
        let before = try Data(contentsOf: store.root.appendingPathComponent("state.json"))
        let rows: [Object] = ["fixture", "second"].map { ["id": $0, "name": $0, "managed": true, "migration_state": "unmigrated", "data_location": "internal"] }
        let lock = try store.lock("recover"); defer { withExtendedLifetime(lock) {} }
        XCTAssertNotNil(service.scheduleMeasurements(rows))
        XCTAssertEqual(system.secondStarted.wait(timeout: .now() + 5), .success)
        let partial = try readObject(service.runtime.appendingPathComponent("sizes.json"))
        XCTAssertEqual(partial.o("fixture").n("bytes"), 1024)
        XCTAssertEqual(partial.o("second").s("status"), "reading"); XCTAssertNil(partial.o("second")["bytes"])
        let model = BridgeModel(root: store.root, runtime: service.runtime); model.apps = rows.map { BridgeApp(value: $0) }
        model.applyMeasurements(partial)
        XCTAssertEqual(model.apps[0].value.n("bytes"), 1024); XCTAssertNil(model.apps[1].value["bytes"])
        XCTAssertFalse(system.ranOnMain)
        system.releaseSecond.signal()
        let deadline = Date().addingTimeInterval(5)
        while service.stateLock.locked({ service.measurementsRunning }) && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        XCTAssertFalse(service.measurementsRunning)
        let completed = try readObject(service.runtime.appendingPathComponent("sizes.json"))
        model.applyMeasurements(completed); XCTAssertEqual(model.apps[1].value.n("bytes"), 2048)
        XCTAssertNil(service.scheduleMeasurements(rows))
        XCTAssertEqual(try Data(contentsOf: store.root.appendingPathComponent("state.json")), before)
    }

    private func mountedFixture() throws -> (URL, NativeStore, MountedFixtureSystem, NativeService) {
        let base = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        let source = base.appendingPathComponent("source"), drive = base.appendingPathComponent("drive")
        try privateDirectory(source); try privateDirectory(drive)
        let store = try NativeStore(base.appendingPathComponent("metadata"))
        let profile: Object = ["name": "Fixture", "bundle_id": "org.fixture.app", "app_path": "/Applications/Fixture.app", "mount_point": source.path,
                               "volume_uuid": "FIXTURE", "folder": "Cache/Fixture", "capacity_gib": 128, "enabled": true, "auto_open": false]
        store.apps = ["fixture": profile]
        store.records = ["fixture": ["id": "fixture-record", "phase": "active", "source": source.path, "user_confirmed": true]]
        try store.save(); try writeObject(["id": "fixture-record"], to: source.appendingPathComponent(volumeMarker))
        let system = MountedFixtureSystem(drive: drive.path, source: source.path)
        return (base, store, system, try NativeService(root: store.root, runtime: base.appendingPathComponent("runtime"), system: system))
    }

    func testReadyMountDoesNotWaitForAnotherMigration() throws {
        let (base, store, system, service) = try mountedFixture()
        defer { try? nativeFM.removeItem(at: base) }
        let before = try Data(contentsOf: store.root.appendingPathComponent("state.json"))
        let lock = try store.lock("recover")
        defer { withExtendedLifetime(lock) {} }
        let automatic = try service.mountApplications(task: NativeTask("automatic"), requested: "", automatic: true)
        XCTAssertTrue(automatic.o("fixture").b("ok")); XCTAssertFalse(automatic.o("fixture").b("launch_pending"))
        XCTAssertTrue(try service.mountApplications(task: NativeTask("mount"), requested: "fixture", automatic: false).o("fixture").b("ok"))
        system.wrongImage = true
        XCTAssertFalse(try service.mountApplications(task: NativeTask("automatic"), requested: "", automatic: true).o("fixture").b("ok"))
        system.wrongImage = false; system.attached = false
        let waiting = try service.mountApplications(task: NativeTask("automatic"), requested: "", automatic: true).o("fixture")
        XCTAssertFalse(waiting.b("ok")); XCTAssertEqual(waiting.s("reason"), "busy")
        XCTAssertFalse(waiting.s("message").contains("recover")); XCTAssertTrue(waiting.s("message").contains("继续任务"))
        XCTAssertEqual(try Data(contentsOf: store.root.appendingPathComponent("state.json")), before)
    }

    func testWaitingToOpenDoesNotMisreportAMountedApp() throws {
        let (base, store, system, service) = try mountedFixture()
        defer { try? nativeFM.removeItem(at: base) }
        var apps = store.apps, app = apps.o("fixture"); app["auto_open"] = true; apps["fixture"] = app; store.apps = apps; try store.save()
        do {
            let lock = try store.lock("recover")
            defer { withExtendedLifetime(lock) {} }
            let result = try service.mountApplications(task: NativeTask("automatic"), requested: "", automatic: true).o("fixture")
            XCTAssertTrue(result.b("ok")); XCTAssertTrue(result.b("launch_pending")); XCTAssertEqual(system.opens, 0)
        }
        XCTAssertTrue(try service.mountApplications(task: NativeTask("automatic"), requested: "", automatic: true).o("fixture").b("ok"))
        XCTAssertEqual(system.opens, 1)
        let lock = try store.lock("recover")
        defer { withExtendedLifetime(lock) {} }
        XCTAssertFalse(try service.mountApplications(task: NativeTask("automatic"), requested: "", automatic: true).o("fixture").b("launch_pending"))
        XCTAssertEqual(system.opens, 1)
    }

    func testAcceptanceDoesNotScheduleMountingAndPendingAppsRemainVisible() throws {
        let (base, store, _, service) = try mountedFixture()
        defer { try? nativeFM.removeItem(at: base) }
        var record = store.records.o("fixture"); record["phase"] = "active_unconfirmed"; record["user_confirmed"] = false
        try store.updateRecord("fixture", record)
        _ = try service.execute("confirm", values: ["app_id": "fixture"], task: NativeTask("confirm"))
        XCTAssertFalse(service.automaticRunning); XCTAssertTrue(service.active.isEmpty)
        XCTAssertTrue(try NativeStore(store.root).records.o("fixture").b("user_confirmed"))
        let model = BridgeModel(root: store.root, runtime: service.runtime)
        model.apps = ["pending", "migrated", "unmigrated", "incomplete"].map { BridgeApp(value: ["id": $0, "migration_state": $0]) }
        XCTAssertEqual(model.migratedApps.map(\.id), ["pending", "migrated"])
        model.filter = "migrated"; XCTAssertEqual(Set(model.visibleApps.map(\.id)), ["pending", "migrated"])
        let pending = model.migratedApps[0]; model.beginFlow(pending)
        XCTAssertEqual(model.flow?.kind, "accept"); XCTAssertFalse(pending.migrated)
        XCTAssertEqual(deletionConfirmation, "确认删除")
    }

    func testAutomaticReconnectOnlyTracksConfiguredAcceptedDrives() throws {
        let (base, store, _, service) = try mountedFixture()
        defer { try? nativeFM.removeItem(at: base) }
        let drive: Object = ["uuid": "fixture", "device": "fixture-device"], unrelated: Object = ["uuid": "other", "device": "other-device"]
        let initial = service.automaticConnectionTokens(store, volumes: [drive])
        XCTAssertEqual(initial.count, 1)
        XCTAssertEqual(initial, service.automaticConnectionTokens(store, volumes: [unrelated, drive]))
        XCTAssertTrue(service.automaticConnectionTokens(store, volumes: [unrelated]).isEmpty)
        XCTAssertNotEqual(initial, service.automaticConnectionTokens(store, volumes: [["uuid": "fixture", "device": "new-device"]]))
        store.config["automatic_mount"] = false
        XCTAssertTrue(service.automaticConnectionTokens(store, volumes: [drive]).isEmpty)
    }

    func testScopedAutomaticRequestDoesNotCheckOtherApps() throws {
        let (base, store, _, service) = try mountedFixture()
        defer { try? nativeFM.removeItem(at: base) }
        var apps = store.apps, other = apps.o("fixture"); other["mount_point"] = base.appendingPathComponent("unmounted-other").path
        apps["other"] = other; store.apps = apps
        var records = store.records, record = records.o("fixture"); record["source"] = other["mount_point"]; records["other"] = record; store.records = records; try store.save()
        service.scheduleAutomatic(appIDs: ["fixture"])
        let deadline = Date().addingTimeInterval(5)
        while service.stateLock.locked({ service.automaticRunning }) && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        XCTAssertFalse(service.automaticRunning)
        let result = try readObject(service.runtime.appendingPathComponent("automatic.json"))
        XCTAssertEqual(result.s("phase"), "complete"); XCTAssertEqual(Set(result.o("results").keys), ["fixture"])
    }

    func testTaskCleanupPreservesRunningTasksAndMigrationRecords() throws {
        let (base, store, _, service) = try mountedFixture()
        defer { try? nativeFM.removeItem(at: base) }
        let beforeConfig = try Data(contentsOf: store.root.appendingPathComponent("config.json")), beforeState = try Data(contentsOf: store.root.appendingPathComponent("state.json"))
        var ids: [String: String] = [:]
        for phase in ["complete", "failed", "stopped", "interrupted", "queued", "running", "waiting"] {
            let id = UUID().uuidString; ids[phase] = id
            let row: Object = ["id": id, "phase": phase, "action": "migrate"]
            try writeObject(row, to: service.runtime.appendingPathComponent("history/\(id).json"))
            try writeObject(row, to: service.runtime.appendingPathComponent("tasks/\(id).json"))
        }
        let lock = try store.lock("recover")
        defer { withExtendedLifetime(lock) {} }
        let excluded = ids["stopped"]!, busy = ids["interrupted"]!
        service.active[busy] = NativeTask("migrate", id: busy)
        let result = try service.execute("clear_tasks", values: ["exclude_ids": [excluded]], task: NativeTask("clear")) as! Object
        XCTAssertEqual(Set(result["removed_ids"] as! [String]), [ids["complete"]!, ids["failed"]!])
        for phase in ["queued", "running", "waiting", "stopped", "interrupted"] {
            XCTAssertTrue(exists(service.runtime.appendingPathComponent("history/\(ids[phase]!).json").path))
        }
        _ = try service.execute("clear_tasks", values: ["task_id": excluded], task: NativeTask("clear"))
        XCTAssertFalse(exists(service.runtime.appendingPathComponent("history/\(excluded).json").path))
        XCTAssertThrowsError(try service.clearTaskHistory(["task_id": "../config"]))
        XCTAssertEqual(try Data(contentsOf: store.root.appendingPathComponent("config.json")), beforeConfig)
        XCTAssertEqual(try Data(contentsOf: store.root.appendingPathComponent("state.json")), beforeState)
        XCTAssertTrue(exists(systemMarkerPath(store)))
    }

    private func systemMarkerPath(_ store: NativeStore) -> String { store.apps.o("fixture").s("mount_point") + "/" + volumeMarker }

    func testSystemAPFSVolumesAreNotMigrationDestinations() throws {
        let system = RoleFixtureSystem()
        let info: Object = ["FilesystemType": "apfs", "APFSContainerReference": "fixture-container", "VolumeUUID": "fixture-volume"]
        func listing(_ volume: Object) -> Object { ["Containers": [["Volumes": [volume]]]] }
        for role in ["Recovery", "System", "Data", "Preboot", "VM", "Backup"] {
            system.listing = listing(["APFSVolumeUUID": "fixture-volume", "Roles": [role]])
            XCTAssertThrowsError(try system.validateDestinationRole(info)) { error in
                XCTAssertEqual((error as? DBError)?.reason, "invalid_destination")
            }
        }
        system.listing = listing(["APFSVolumeUUID": "FIXTURE-VOLUME", "Roles": [String]()])
        XCTAssertNoThrow(try system.validateDestinationRole(info))
        system.listing = listing(["APFSVolumeUUID": "other", "Roles": [String]()])
        XCTAssertThrowsError(try system.validateDestinationRole(info))
        system.listing = listing(["APFSVolumeUUID": "fixture-volume"])
        XCTAssertThrowsError(try system.validateDestinationRole(info))
        XCTAssertNoThrow(try system.validateDestinationRole(["FilesystemType": "exfat"]))
    }

    func testDestinationWriteCheckCleansUpAndRejectsUnsafePaths() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try privateDirectory(root)
        defer { try? FileManager.default.removeItem(at: root) }
        let system = NativeSystem()
        try system.checkDestinationDirectory(root.path, folder: "Cache/Fixture/Data")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [])
        let cache = root.appendingPathComponent("Cache")
        try privateDirectory(cache)
        try Data("keep".utf8).write(to: cache.appendingPathComponent("existing"))
        try system.checkDestinationDirectory(root.path, folder: "Cache")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: cache.path), ["existing"])
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("link"), withDestinationURL: cache)
        XCTAssertThrowsError(try system.checkDestinationDirectory(root.path, folder: "link/Fixture"))
        XCTAssertThrowsError(try system.checkDestinationDirectory(root.path, folder: "../outside"))
        XCTAssertThrowsError(try system.checkDestinationDirectory(root.path, folder: "Cache/existing/Fixture"))
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: cache.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: cache.path) }
        XCTAssertThrowsError(try system.checkDestinationDirectory(root.path, folder: "Cache/Fixture")) { error in
            XCTAssertEqual((error as? DBError)?.reason, "destination_unwritable")
        }
    }

    func testConnectedExternalDestination() throws {
        guard let uuid = ProcessInfo.processInfo.environment["DISKBRIDGE_TEST_DESTINATION_UUID"] else {
            throw XCTSkip("Set DISKBRIDGE_TEST_DESTINATION_UUID to check a connected test drive.")
        }
        let system = NativeSystem(), disk = try system.volume(uuid)
        XCTAssertTrue(try system.volumes().contains { $0.s("uuid") == uuid })
        let folder = ".diskbridge-check-" + UUID().uuidString
        try system.checkDestinationDirectory(disk.s("path"), folder: folder + "/Data")
        XCTAssertFalse(exists(disk.s("path") + "/" + folder))
        for candidate in try system.volumes() { try system.validateDestinationRole(system.diskInfo(candidate.s("uuid"))) }
    }

    func testDataLocationIsPortableAndPreservesExistingRecords() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try privateDirectory(home)
        defer { try? FileManager.default.removeItem(at: home) }
        let runtime = home.appendingPathComponent("Library/Application Support/DiskBridge/runtime")
        let expected = home.appendingPathComponent("Library/Application Support/DiskBridge")
        XCTAssertEqual(try NativeInstaller.dataRoot(home: home, runtime: runtime).path, expected.path)
        let previous = home.appendingPathComponent("PreviousData")
        try NativeStore(previous).save()
        try writeObject(["root": previous.path], to: runtime.appendingPathComponent("settings.json"))
        XCTAssertEqual(try NativeInstaller.dataRoot(home: home, runtime: runtime).path, previous.path)
        let explicit = home.appendingPathComponent("ExplicitData")
        XCTAssertEqual(try NativeInstaller.dataRoot(home: home, runtime: runtime, explicit: explicit.path).path, explicit.path)
    }

    func testMissingRememberedRecordsDoNotSilentlyStartEmpty() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try privateDirectory(home)
        defer { try? FileManager.default.removeItem(at: home) }
        let runtime = home.appendingPathComponent("runtime")
        try writeObject(["root": home.appendingPathComponent("MissingData").path], to: runtime.appendingPathComponent("settings.json"))
        XCTAssertThrowsError(try NativeInstaller.dataRoot(home: home, runtime: runtime))
        try writeObject(["root": "/"], to: runtime.appendingPathComponent("settings.json"))
        XCTAssertThrowsError(try NativeInstaller.dataRoot(home: home, runtime: runtime))
    }

    func testCommandClosesPipeFileDescriptorsWithoutLeaking() throws {
        func openFDCount() -> Int {
            ((try? nativeFM.contentsOfDirectory(atPath: "/dev/fd")) ?? []).count
        }
        let system = NativeSystem()
        _ = try system.run("/bin/echo", ["warmup"])
        let before = openFDCount()
        for _ in 0..<80 {
            let data = try system.run("/bin/echo", ["ok"])
            XCTAssertEqual(String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines), "ok")
        }
        let after = openFDCount()
        XCTAssertLessThanOrEqual(after - before, 4, "Pipe FDs leaked across subprocess runs (before=\(before), after=\(after))")
    }

    func testOverviewBatchesMountProbesAndSkipsMutatingApps() throws {
        final class CountingProbeSystem: NativeSystem {
            let drive: String
            let mountPoints: [String: String]
            var hdiutilCalls = 0
            var diskInfoCalls = 0
            init(drive: String, mountPoints: [String: String]) { self.drive = drive; self.mountPoints = mountPoints }
            override func isMountPoint(_ path: String) -> Bool { mountPoints[path] != nil }
            override func diskInfo(_ path: String) throws -> Object {
                diskInfoCalls += 1
                if path.lowercased() == "drive-uuid" {
                    return ["VolumeUUID": "DRIVE-UUID", "MountPoint": drive, "Internal": false, "WritableVolume": true, "FilesystemType": "exfat", "DeviceIdentifier": "disk99s1"]
                }
                return ["VolumeUUID": "VOL-UUID", "DeviceIdentifier": "disk100s1"]
            }
            override func volume(_ uuid: String) throws -> Object {
                return ["uuid": uuid, "path": drive, "name": "Drive", "device": "disk99s1", "free": Int64(10_000_000_000), "capacity": Int64(20_000_000_000), "filesystem": "APFS"]
            }
            override func plist(_ executable: String, _ args: [String]) throws -> Object {
                if executable == "/usr/bin/hdiutil" && args == ["info", "-plist"] {
                    hdiutilCalls += 1
                    let images: [Object] = mountPoints.map { target, image in
                        ["image-path": image, "system-entities": [["mount-point": target]]]
                    }
                    return ["images": images]
                }
                return try super.plist(executable, args)
            }
        }
        let base = nativeFM.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        defer { try? nativeFM.removeItem(at: base) }
        let drive = base.appendingPathComponent("drive")
        try privateDirectory(drive)
        let store = try NativeStore(base.appendingPathComponent("meta"))
        var mountMap: [String: String] = [:]
        var apps: Object = [:], records: Object = [:]
        for index in 0..<4 {
            let source = base.appendingPathComponent("mnt-\(index)")
            try privateDirectory(source)
            let recordID = "rec-\(index)"
            try writeObject(["id": recordID], to: source.appendingPathComponent(volumeMarker))
            let folder = "Cache/Multi/dir-\(index)"
            let imgPath = drive.appendingPathComponent(folder + "/Data.asif").path
            try privateDirectory(URL(fileURLWithPath: imgPath).deletingLastPathComponent())
            try Data("asif".utf8).write(to: URL(fileURLWithPath: imgPath))
            mountMap[source.path] = imgPath
            let key = "multi__\(index)"
            apps[key] = ["name": "Multi", "parent_id": "multi", "bundle_id": "org.fixture.multi", "app_path": "/Applications/Multi.app",
                         "mount_point": source.path, "volume_uuid": "DRIVE-UUID", "folder": folder, "capacity_gib": 128, "enabled": true]
            records[key] = ["id": recordID, "phase": "active", "source": source.path, "image_name": "Data.asif", "user_confirmed": true]
        }
        store.apps = apps; store.records = records; try store.save()
        let system = CountingProbeSystem(drive: drive.path, mountPoints: mountMap)
        let service = try NativeService(root: store.root, runtime: base.appendingPathComponent("runtime"), system: system)
        let summary = try service.overview(NativeTask("overview"), includeCatalog: false)
        XCTAssertEqual(summary.list("apps").first?.b("mounted"), true)
        XCTAssertEqual(system.hdiutilCalls, 1, "overview must invoke hdiutil info at most once across all 4 mount points")

        system.hdiutilCalls = 0
        let busySummary = try service.withMutation(appID: "multi") {
            try service.overview(NativeTask("overview"), includeCatalog: false)
        }
        XCTAssertEqual(busySummary.list("apps").first?.s("availability"), "busy")
        XCTAssertEqual(system.hdiutilCalls, 0, "overview must not probe an app currently being mutated")
    }

    func testCatalogDoesNotAutoStartSizeScanAndExternalSizesUseVolumeMetadata() throws {
        final class VolumeBytesFixtureSystem: MountedFixtureSystem {
            var duCalls = 0
            override func mountedVolumeBytes(_ paths: [String]) -> Int64? { 123_456_789 }
            override func dataBytes(_ paths: [String], task: NativeTask) throws -> Int64 {
                duCalls += 1
                return 999
            }
        }
        let (base, store, _, _) = try mountedFixture()
        defer { try? nativeFM.removeItem(at: base) }
        let system = VolumeBytesFixtureSystem(drive: base.appendingPathComponent("drive").path, source: store.apps.o("fixture").s("mount_point"))
        let service = try NativeService(root: store.root, runtime: base.appendingPathComponent("runtime"), system: system)
        service.cachedApplications = []
        service.catalogDate = Date()
        service.catalogRoots = applicationRootStamps()
        let catalog = try service.execute("catalog", values: [:], task: NativeTask("catalog")) as? Object
        XCTAssertNotNil(catalog)
        XCTAssertFalse(service.measurementsRunning, "catalog must not automatically launch background size scans")
        let measured = try service.measureApplication("fixture", app: store.apps.o("fixture"), task: NativeTask("estimate"))
        XCTAssertEqual(measured.n("bytes"), 123_456_789)
        XCTAssertEqual(system.duCalls, 0, "external mounted volumes must read size from volume metadata without running du")
    }

    func testTinyCandidateDirectoriesAreMarkedNotRecommendedByDefault() throws {
        let base = nativeFM.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        defer { try? nativeFM.removeItem(at: base) }
        let support = base.appendingPathComponent("Library/Containers/org.fixture.chat/Data/Library/Application Support")
        let largeDir = support.appendingPathComponent("MainData")
        let tinyDir = support.appendingPathComponent("TinyConfig")
        try privateDirectory(largeDir); try privateDirectory(tinyDir)
        try Data(repeating: 1, count: 1_200_000).write(to: largeDir.appendingPathComponent("db.sqlite"))
        try Data("ok".utf8).write(to: tinyDir.appendingPathComponent("flag.txt"))
        let app: Object = ["name": "Chat", "file_name": "Chat", "bundle_id": "org.fixture.chat", "app_path": base.appendingPathComponent("Chat.app").path]
        let candidates = candidatesFor(app, system: FixtureSystem(base.path), homeRoot: base.path)
        let large = candidates.first { $0.s("path") == largeDir.path }
        let tiny = candidates.first { $0.s("path") == tinyDir.path }
        XCTAssertEqual(large?.b("recommended"), true)
        XCTAssertEqual(large?.b("tiny"), false)
        XCTAssertEqual(tiny?.b("recommended"), false)
        XCTAssertEqual(tiny?.b("tiny"), true)
    }

    func testImageResolutionSupportsASIFAndLegacySparsebundleSafely() throws {
        final class FormatFixtureSystem: NativeSystem {
            let drive: String
            var asifEnabled: Bool
            init(_ drive: String, asif: Bool) { self.drive = drive; self.asifEnabled = asif }
            override var supportsASIF: Bool { asifEnabled }
            override func volume(_ uuid: String) throws -> Object {
                guard uuid == "FIXTURE" else { throw DBError("wrong UUID", "disk_not_ready") }
                return ["uuid": uuid, "path": drive, "free": Int64(10_000_000_000_000), "name": "Fixture"]
            }
        }
        let base = nativeFM.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        defer { try? nativeFM.removeItem(at: base) }
        let drive = base.appendingPathComponent("drive"), folder = drive.appendingPathComponent("Cache/App")
        try privateDirectory(folder)
        let store = try NativeStore(base.appendingPathComponent("meta"))
        let profile: Object = ["name": "App", "app_path": "/Applications/App.app", "bundle_id": "org.fixture.app",
                               "mount_point": base.appendingPathComponent("data/app/sub/leaf").path,
                               "volume_uuid": "FIXTURE", "folder": "Cache/App", "capacity_gib": 128]
        let asifEngine = NativeEngine(store, system: FormatFixtureSystem(drive.path, asif: true))
        let legacyEngine = NativeEngine(store, system: FormatFixtureSystem(drive.path, asif: false))
        XCTAssertTrue(try asifEngine.imageFor(profile, creating: true).hasSuffix("/Data.asif"))
        XCTAssertTrue(try legacyEngine.imageFor(profile, creating: true).hasSuffix("/Data.sparsebundle"))

        let bundlePath = folder.appendingPathComponent("Data.sparsebundle").path
        try privateDirectory(URL(fileURLWithPath: bundlePath))
        XCTAssertEqual(try asifEngine.imageFor(profile), bundlePath)
        XCTAssertTrue(isDiskImagePath(bundlePath))

        let asifPath = folder.appendingPathComponent("Data.asif").path
        try Data("asif".utf8).write(to: URL(fileURLWithPath: asifPath))
        XCTAssertTrue(isDiskImagePath(asifPath))
        XCTAssertThrowsError(try asifEngine.imageFor(profile), "ambiguous dual images without recorded image_name must fail")
        XCTAssertEqual(try asifEngine.imageFor(profile, record: ["image_name": "Data.asif"]), asifPath)

        try nativeFM.removeItem(atPath: bundlePath)
        XCTAssertEqual(try asifEngine.imageFor(profile), asifPath, "CLI-converted Data.asif must be picked up automatically once old sparsebundle is moved away")
    }

    func testModelPollSkipsUnchangedPublishesAndResetsOverviewTimeout() throws {
        let base = nativeFM.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        defer { try? nativeFM.removeItem(at: base) }
        let runtime = base.appendingPathComponent("runtime")
        try privateDirectory(runtime.appendingPathComponent("history"))
        try writeObject(["phase": "complete", "finished_ns": 100], to: runtime.appendingPathComponent("automatic.json"))
        let model = BridgeModel(root: base, runtime: runtime)
        XCTAssertEqual(model.timerInterval, 5.0)
        model.poll()
        var emissions = 0
        let cancellable = model.objectWillChange.sink { _ in emissions += 1 }
        defer { cancellable.cancel() }
        for _ in 0..<5 { model.poll() }
        XCTAssertEqual(emissions, 0, "unchanged files must not trigger SwiftUI objectWillChange publishes")

        model.statusPending = true
        model.overviewTaskID = "stale-overview-id"
        model.callbacks["stale-overview-id"] = { _ in }
        model.pendingDates["stale-overview-id"] = Date().addingTimeInterval(-30)
        model.poll()
        XCTAssertFalse(model.statusPending, "timed-out overview request must clear statusPending")
        XCTAssertNil(model.overviewTaskID)
    }

    func testASIFCreateAttachNoatimeMetadataAndEject() throws {
        let system = NativeSystem()
        guard system.supportsASIF else { throw XCTSkip("ASIF requires macOS 26 or newer.") }
        let base = nativeFM.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        try privateDirectory(base)
        let mountPoint = base.appendingPathComponent("mnt").path
        try privateDirectory(URL(fileURLWithPath: mountPoint))
        defer {
            if mounted(mountPoint) { try? system.detach(mountPoint) }
            try? nativeFM.removeItem(at: base)
        }
        let imagePath = base.appendingPathComponent("Data.asif").path
        let task = NativeTask("asif-test")
        try system.createImage(imagePath, capacity: 1, label: "DiskBridgeTest", task: task)
        XCTAssertTrue(isDiskImagePath(imagePath))
        try system.attach(imagePath, mountPoint, task: task)
        XCTAssertTrue(mounted(mountPoint))
        let mountOutput = String(decoding: try system.run("/sbin/mount", []), as: UTF8.self)
        let mountLine = mountOutput.split(separator: "\n").first { $0.contains(mountPoint) }
        XCTAssertNotNil(mountLine)
        XCTAssertTrue(mountLine?.contains("noatime") == true, "mounted volume must enable noatime")
        XCTAssertTrue(mountLine?.contains("nobrowse") == true, "mounted volume must enable nobrowse")
        let fastUUID = try system.mountedVolumeUUID(mountPoint)
        let diskutilUUID = try system.diskInfo(mountPoint).s("VolumeUUID")
        XCTAssertEqual(fastUUID.lowercased(), diskutilUUID.lowercased())
        XCTAssertNotNil(system.mountedVolumeBytes([mountPoint]))
        try system.detach(mountPoint)
        XCTAssertFalse(mounted(mountPoint))
    }

    func testTinyCandidateDirectoryDoesNotMisclassifyLargePackageOrDeepEmptyTree() throws {
        let base = nativeFM.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        defer { try? nativeFM.removeItem(at: base) }
        let withPackage = base.appendingPathComponent("PackageParent")
        let pkg = withPackage.appendingPathComponent("Archive.rtfd")
        try privateDirectory(pkg)
        try Data(repeating: 7, count: 1_200_000).write(to: pkg.appendingPathComponent("payload.bin"))
        XCTAssertFalse(isTinyCandidateDirectory(withPackage.path), "directory containing a large package must not be classified as tiny")

        let deepEmpty = base.appendingPathComponent("DeepEmpty")
        try privateDirectory(deepEmpty)
        for index in 0..<220 {
            try privateDirectory(deepEmpty.appendingPathComponent("sub-\(index)"))
        }
        XCTAssertFalse(isTinyCandidateDirectory(deepEmpty.path), "directory exceeding entry threshold must terminate early and return false")
    }

    func testProbeBatchIsThreadIsolatedAndInvalidatesAcrossThreads() throws {
        final class ThreadProbeSystem: NativeSystem {
            let lock = NSLock()
            var hdiutilCalls = 0
            override func plist(_ executable: String, _ args: [String]) throws -> Object {
                if executable == "/usr/bin/hdiutil" && args == ["info", "-plist"] {
                    let count = lock.locked { () -> Int in hdiutilCalls += 1; return hdiutilCalls }
                    return ["images": [["image-path": "/tmp/img-\(count).asif", "system-entities": [["mount-point": "/tmp/mnt"]]]]]
                }
                return try super.plist(executable, args)
            }
        }
        let system = ThreadProbeSystem()
        try system.withProbeBatch {
            let first = try system.imageAt("/tmp/mnt")
            let second = try system.imageAt("/tmp/mnt")
            XCTAssertEqual(first, second)
            XCTAssertEqual(system.lock.locked { system.hdiutilCalls }, 1)

            let otherDone = expectation(description: "other thread does not inherit thread A probe cache")
            var otherImage: String?
            DispatchQueue.global().async {
                otherImage = try? system.imageAt("/tmp/mnt")
                system.invalidateProbeCache()
                otherDone.fulfill()
            }
            wait(for: [otherDone], timeout: 5)
            XCTAssertNotEqual(otherImage, first, "thread B must not reuse thread A's probe batch")

            let afterInvalidation = try system.imageAt("/tmp/mnt")
            XCTAssertNotEqual(afterInvalidation, first, "cross-thread invalidateProbeCache must invalidate thread A's batch")
            XCTAssertEqual(system.lock.locked { system.hdiutilCalls }, 3)
        }
    }

    func testRefreshStatusQueuesFollowUpAndPreservesLiveExternalBytes() throws {
        let base = nativeFM.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        defer { try? nativeFM.removeItem(at: base) }
        let runtime = base.appendingPathComponent("runtime")
        try privateDirectory(runtime.appendingPathComponent("inbox"))
        try privateDirectory(runtime.appendingPathComponent("tasks"))
        try writeObject(["pid": Int64(getpid()), "updated_ns": stamp(), "native": true], to: runtime.appendingPathComponent("service.json"))

        let model = BridgeModel(root: base, runtime: runtime)
        try writeObject(["fixture": ["version": 2, "location": "external", "bytes": 50_000, "status": "ready", "updated_ns": 100]], to: runtime.appendingPathComponent("sizes.json"))
        let liveRow: Object = ["id": "fixture", "name": "Fixture", "managed": true, "migration_state": "migrated", "data_location": "external", "mounted": true, "bytes": 900_000, "bytes_live": true]
        model.mergeOverviewApps([liveRow])
        XCTAssertEqual(model.apps.first?.value.n("bytes"), 900_000, "stale sizes.json must not overwrite live external volume bytes")

        var unchangedEmissions = 0
        let cancellable = model.objectWillChange.sink { _ in unchangedEmissions += 1 }
        model.mergeOverviewApps([liveRow])
        cancellable.cancel()
        XCTAssertEqual(unchangedEmissions, 0, "identical overview payload must not emit @Published apps updates")

        model.refreshStatus()
        XCTAssertTrue(model.statusPending)
        guard let firstID = model.overviewTaskID else { XCTFail("expected overview task id"); return }
        model.refreshStatus()
        XCTAssertTrue(model.statusRefreshQueued, "concurrent refreshStatus must queue a follow-up instead of dropping")

        try writeObject(["id": firstID, "action": "overview", "phase": "complete", "result": ["apps": []]], to: runtime.appendingPathComponent("tasks/\(firstID).json"))
        model.poll()
        XCTAssertTrue(model.statusPending, "queued follow-up overview must start immediately after first completes")
        XCTAssertFalse(model.statusRefreshQueued)
        XCTAssertNotEqual(model.overviewTaskID, firstID)
    }

    func testAgentAliveCheckDetectsExitedProcessImmediately() throws {
        let base = nativeFM.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        defer { try? nativeFM.removeItem(at: base) }
        let runtime = base.appendingPathComponent("runtime")
        try privateDirectory(runtime)
        let model = BridgeModel(root: base, runtime: runtime)
        try writeObject(["pid": Int64(getpid()), "updated_ns": stamp(), "native": true], to: runtime.appendingPathComponent("service.json"))
        XCTAssertTrue(model.agentRecentlyAlive())
        try writeObject(["pid": Int64(999_999), "updated_ns": stamp(), "native": true], to: runtime.appendingPathComponent("service.json"))
        XCTAssertFalse(model.agentRecentlyAlive(), "dead PID must trigger immediate kickstart even if service.json is fresh")
    }

    func testBatchUnmountIsolatesFailuresAndRetainedMetadataIncludesVolume() throws {
        final class SelectiveUnmountSystem: NativeSystem {
            let runningBundle: String
            var detached: [String] = []
            init(runningBundle: String) { self.runningBundle = runningBundle }
            override func running(_ app: Object) -> Bool { app.s("bundle_id") == runningBundle }
            override func isMountPoint(_ path: String) -> Bool { false }
            override func detach(_ path: String) throws { detached.append(path) }
        }
        let base = nativeFM.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        defer { try? nativeFM.removeItem(at: base) }
        let store = try NativeStore(base.appendingPathComponent("meta"))
        let engine = NativeEngine(store)
        let guardA = base.appendingPathComponent("data/a/mount").path
        let guardB = base.appendingPathComponent("data/b/mount").path
        try privateDirectory(URL(fileURLWithPath: guardA).deletingLastPathComponent())
        try privateDirectory(URL(fileURLWithPath: guardB).deletingLastPathComponent())
        let inodeA = try engine.makeGuard(guardA)
        let inodeB = try engine.makeGuard(guardB)
        defer {
            try? engine.removeGuard(guardA, inode: inodeA)
            try? engine.removeGuard(guardB, inode: inodeB)
        }
        store.apps = [
            "idle": ["name": "IdleApp", "bundle_id": "org.fixture.idle", "app_path": "/Applications/Idle.app", "mount_point": guardA, "volume_uuid": "DISK-A", "volume_name": "SSD-A", "folder": "Cache/Idle", "capacity_gib": 128, "enabled": true],
            "busy": ["name": "BusyApp", "bundle_id": "org.fixture.busy", "app_path": "/Applications/Busy.app", "mount_point": guardB, "volume_uuid": "DISK-A", "volume_name": "SSD-A", "folder": "Cache/Busy", "capacity_gib": 128, "enabled": true],
            "restored": ["name": "RestoredApp", "bundle_id": "org.fixture.restored", "app_path": "/Applications/Restored.app", "mount_point": base.appendingPathComponent("data/r/mount").path, "volume_uuid": "DISK-B", "volume_name": "SSD-B", "folder": "Cache/Restored", "capacity_gib": 128, "enabled": false]
        ]
        let backupDir = base.appendingPathComponent("archived-orig")
        try privateDirectory(backupDir)
        store.records = [
            "idle": ["id": "rec-idle", "phase": "active", "source": guardA, "guard_inode": inodeA],
            "busy": ["id": "rec-busy", "phase": "active", "source": guardB, "guard_inode": inodeB],
            "restored": ["id": "rec-restored", "phase": "rolled_back", "source": base.appendingPathComponent("data/r/mount").path, "verification": ["bytes": Int64(2048)]]
        ]
        store.state["archives"] = [
            "arch-1": [
                "app_id": "old",
                "app": ["name": "OldApp", "bundle_id": "org.fixture.old", "app_path": "/Applications/Old.app", "volume_uuid": "DISK-C", "volume_name": "SSD-C", "folder": "Cache/Old"],
                "record": ["id": "arch-1", "phase": "rolled_back", "original": backupDir.path, "verification": ["bytes": Int64(4096)]]
            ]
        ]
        try store.save()

        let system = SelectiveUnmountSystem(runningBundle: "org.fixture.busy")
        let service = try NativeService(root: store.root, runtime: base.appendingPathComponent("runtime"), system: system)
        let result = try service.execute("unmount", values: ["app_ids": ["idle", "busy"], "confirmed": true], task: NativeTask("unmount")) as? Object
        XCTAssertEqual(result?.o("idle").b("ok"), true)
        XCTAssertEqual(result?.o("busy").b("ok"), false)
        XCTAssertEqual(result?.o("busy").s("reason"), "app_running")

        let cancelledTask = NativeTask("unmount")
        cancelledTask.cancel()
        XCTAssertThrowsError(try service.execute("unmount", values: ["app_ids": ["idle"], "confirmed": true], task: cancelledTask)) { error in
            XCTAssertEqual((error as? DBError)?.reason, "stopped")
        }

        let retained = try service.retainedCopies(try NativeStore(store.root))
        let restoredCopy = retained.first { $0.s("id") == "restored" }
        XCTAssertEqual(restoredCopy?.s("volume_uuid"), "DISK-B")
        XCTAssertEqual(restoredCopy?.s("volume_name"), "SSD-B")
        XCTAssertEqual(restoredCopy?.s("app_path"), "/Applications/Restored.app")

        let archived = service.archivedBackups(try NativeStore(store.root))
        XCTAssertEqual(archived.first?.s("app_path"), "/Applications/Old.app")
        XCTAssertEqual(archived.first?.s("bundle_id"), "org.fixture.old")
    }

    func testWorkspaceModelGroupingsFormattingAndNonHijackingActions() throws {
        let base = nativeFM.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        defer { try? nativeFM.removeItem(at: base) }
        let runtime = base.appendingPathComponent("runtime")
        try privateDirectory(runtime.appendingPathComponent("inbox"))
        try writeObject(["pid": Int64(getpid()), "updated_ns": stamp(), "native": true], to: runtime.appendingPathComponent("service.json"))

        let model = BridgeModel(root: base, runtime: runtime)
        model.apps = [
            BridgeApp(value: ["id": "migrated-a", "name": "Beta", "migration_state": "migrated", "can_delete_original": true, "original_retained": true, "backup_bytes": 1000]),
            BridgeApp(value: ["id": "pending-a", "name": "Alpha", "migration_state": "pending"]),
            BridgeApp(value: ["id": "incomplete-a", "name": "Gamma", "migration_state": "incomplete"]),
            BridgeApp(value: ["id": "unmigrated-a", "name": "Delta", "migration_state": "unmigrated"])
        ]
        XCTAssertEqual(model.managedApps.map(\.id), ["incomplete-a", "pending-a", "migrated-a"])
        XCTAssertEqual(model.attentionApps.map(\.id).sorted(), ["incomplete-a", "pending-a"])
        XCTAssertEqual(model.activeOriginalBackupApps.map(\.id), ["migrated-a"])
        XCTAssertEqual(model.reclaimableItemCount, 1)

        model.filter = "attention"
        XCTAssertEqual(Set(model.visibleApps.map(\.id)), ["incomplete-a", "pending-a"])

        model.selectPage("storage")
        model.perform("mount", app: model.apps[0])
        XCTAssertEqual(model.page, "storage", "lightweight actions must not hijack navigation to tasks")

        XCTAssertEqual(formattedDuration(45), "45 秒")
        XCTAssertEqual(formattedDuration(142), "2 分 22 秒")
        XCTAssertEqual(formattedDuration(3725), "1 小时 02 分")
        let home = nativeFM.homeDirectoryForCurrentUser.path
        XCTAssertEqual(abbreviatedPath(home + "/Library/Application Support/Demo"), "~/Library/Application Support/Demo")

        let taskA: Object = ["id": "task-a", "action": "mount", "phase": "complete", "label": "挂载完成"]
        let taskB: Object = ["id": "task-b", "action": "migrate", "phase": "running", "label": "复制中"]
        model.previewMode = true
        model.tasks = [BridgeTask(value: taskA), BridgeTask(value: taskB)]
        model.selectTask("task-b")
        XCTAssertEqual(model.taskDetail.s("id"), "task-b")
        model.selectTask("task-a")
        XCTAssertEqual(model.taskDetail.s("id"), "task-a")
    }

    func testRetainedCopiesExcludesSupersededActiveFoldersAndMissingConnectedImages() throws {
        final class ConnectedDriveSystem: NativeSystem {
            let drivePath: String
            init(_ drivePath: String) { self.drivePath = drivePath }
            override func volume(_ uuid: String) throws -> Object {
                guard uuid.lowercased() == "disk-online" else { throw DBError("offline", "disk_not_ready") }
                return ["uuid": uuid, "path": drivePath, "name": "OnlineSSD", "free": Int64(10_000_000_000), "capacity": Int64(20_000_000_000), "filesystem": "APFS"]
            }
        }
        let base = nativeFM.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        defer { try? nativeFM.removeItem(at: base) }
        let drive = base.appendingPathComponent("drive")
        let activeFolder = drive.appendingPathComponent("Cache/Chat/Main")
        let realRetainedFolder = drive.appendingPathComponent("Cache/Chat/OldRound")
        try privateDirectory(activeFolder)
        try privateDirectory(realRetainedFolder)
        try Data("active-asif".utf8).write(to: activeFolder.appendingPathComponent("Data.asif"))
        try Data("retained-asif".utf8).write(to: realRetainedFolder.appendingPathComponent("Data.asif"))

        let store = try NativeStore(base.appendingPathComponent("meta"))
        store.apps = [
            "chat_active": ["name": "Chat", "bundle_id": "org.fixture.chat", "app_path": "/Applications/Chat.app",
                            "mount_point": base.appendingPathComponent("mnt/chat").path, "volume_uuid": "DISK-ONLINE",
                            "volume_name": "OnlineSSD", "folder": "Cache/Chat/Main", "capacity_gib": 128, "enabled": true]
        ]
        store.records = [
            "chat_active": ["id": "rec-active", "phase": "active", "source": base.appendingPathComponent("mnt/chat").path]
        ]
        store.state["archives"] = [
            "arch-superseded": [
                "app_id": "chat",
                "app": ["name": "Chat", "volume_uuid": "DISK-ONLINE", "volume_name": "OnlineSSD", "folder": "Cache/Chat/Main"],
                "record": ["id": "arch-superseded", "phase": "rolled_back", "verification": ["bytes": Int64(1000)]]
            ],
            "arch-missing": [
                "app_id": "chat",
                "app": ["name": "Chat Missing", "volume_uuid": "DISK-ONLINE", "volume_name": "OnlineSSD", "folder": "Cache/Chat/GoneFolder"],
                "record": ["id": "arch-missing", "phase": "rolled_back", "verification": ["bytes": Int64(500)]]
            ],
            "arch-live": [
                "app_id": "chat",
                "app": ["name": "Chat Old", "volume_uuid": "DISK-ONLINE", "volume_name": "OnlineSSD", "folder": "Cache/Chat/OldRound"],
                "record": ["id": "arch-live", "phase": "rolled_back", "verification": ["bytes": Int64(2000)]]
            ],
            "arch-offline": [
                "app_id": "chat",
                "app": ["name": "Chat Offline", "volume_uuid": "DISK-OFFLINE", "volume_name": "OfflineSSD", "folder": "Cache/Chat/OfflineRound"],
                "record": ["id": "arch-offline", "phase": "rolled_back", "verification": ["bytes": Int64(3000)]]
            ]
        ]
        try store.save()

        let service = try NativeService(root: store.root, runtime: base.appendingPathComponent("runtime"), system: ConnectedDriveSystem(drive.path))
        let copies = try service.retainedCopies(try NativeStore(store.root))
        XCTAssertEqual(Set(copies.map { $0.s("id") }), ["arch-live", "arch-offline"])

        // Superseded archive still refuses deleteRetained so active working data can never be touched.
        XCTAssertThrowsError(try service.deleteRetained(["copy_id": "arch-superseded", "archived": true, "phrase": deletionConfirmation], task: NativeTask("delete")))
        XCTAssertTrue(exists(activeFolder.appendingPathComponent("Data.asif").path))

        // Already-missing image on a connected drive reconciles cleanly without error.
        let reconciled = try service.deleteRetained(["copy_id": "arch-missing", "archived": true, "phrase": deletionConfirmation], task: NativeTask("delete"))
        XCTAssertEqual(reconciled.b("already_missing"), true)
        XCTAssertTrue(try NativeStore(store.root).state.o("archives").o("arch-missing").o("record").b("retained_image_deleted"))
    }
}
