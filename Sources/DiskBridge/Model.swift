import AppKit
import SwiftUI
import UserNotifications

func formattedBytes(_ value: Any?) -> String {
    guard let value = value as? NSNumber else { return "—" }
    if value.int64Value == 0 { return "0 KB" }
    return ByteCountFormatter.string(fromByteCount: value.int64Value, countStyle: .file)
}
func formattedBytes(_ value: Int64) -> String {
    formattedBytes(NSNumber(value: value))
}
func formattedDuration(_ seconds: Double) -> String {
    let total = max(0, Int(seconds.rounded()))
    if total < 60 { return "\(total) 秒" }
    let hours = total / 3600
    let minutes = (total % 3600) / 60
    let secs = total % 60
    if hours > 0 { return String(format: "%d 小时 %02d 分", hours, minutes) }
    return String(format: "%d 分 %02d 秒", minutes, secs)
}
func abbreviatedPath(_ path: String) -> String {
    guard !path.isEmpty else { return "" }
    let home = nativeFM.homeDirectoryForCurrentUser.path
    if path == home { return "~" }
    if path.hasPrefix(home + "/") { return "~" + path.dropFirst(home.count) }
    return path
}
let actionNames: [String: String] = ["migrate": "迁移应用", "rollback": "还原到内置硬盘", "recover": "继续任务", "mount": "挂载应用", "automatic": "自动挂载",
    "confirm": "应用验收", "delete_original": "清理原件备份", "delete_archived_original": "清理旧原件备份", "delete_retained": "清理外置副本", "unmount": "安全卸载", "plan": "统计迁移范围", "rollback_plan": "还原预览", "estimate": "统计数据大小", "scan_sizes": "读取应用数据大小", "prepare_launch": "挂载就绪后打开"]
struct BridgeApp: Identifiable {
    let value: Object
    let searchTerms: [String]
    let sortName: String
    init(value: Object) {
        self.value = value
        let pathName = value.s("app_path").isEmpty ? "" : URL(fileURLWithPath: value.s("app_path")).deletingPathExtension().lastPathComponent
        let names = (value["aliases"] as? [String] ?? []) + [value.s("name"), value.s("bundle_name"), value.s("file_name"), value.s("executable_name"), pathName]
        searchTerms = value["search_terms"] as? [String] ?? Array(Set(names.filter { !$0.isEmpty }.flatMap { applicationSearchTerms($0) }))
        sortName = value["sort_name"] as? String ?? applicationSearchText(value.s("name").applyingTransform(.toLatin, reverse: false) ?? value.s("name"))
    }
    private init(value: Object, terms: [String], sortName: String) { self.value = value; self.searchTerms = terms; self.sortName = sortName }
    func updating(_ value: Object) -> BridgeApp { BridgeApp(value: value, terms: searchTerms, sortName: sortName) }
    var id: String { value.s("id") }
    var name: String { value.s("name") }
    var paths: [Object] { value.list("paths") }
    var migrated: Bool { value.s("migration_state") == "migrated" }
    var pending: Bool { value.s("migration_state") == "pending" }
    var relocated: Bool { migrated || pending }
    var incomplete: Bool { value.s("migration_state") == "incomplete" }
    var stateName: String { migrated ? "已迁移" : pending ? "待验收" : incomplete ? "待恢复" : "未迁移" }
    var mounted: Bool { value.b("mounted") }
    var busy: Bool { value.s("availability") == "busy" }
    var statusCached: Bool { value.b("status_cached") }
    var originalRetained: Bool { value.b("original_retained") }
    var canDeleteOriginal: Bool { value.b("can_delete_original") }
    var bytesValue: Int64? { (value["bytes"] as? NSNumber)?.int64Value }
    var backupBytes: Int64 { value.n("backup_bytes") }
    var isManagedWorkspaceApp: Bool { incomplete || pending || migrated }
    var activePaths: [Object] { (relocated || incomplete) ? paths.filter { $0.s("phase") != "rolled_back" } : [] }
    var installedDate: Date? { (value["installed_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) } }
    func matches(_ query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty { return true }
        if query.contains("/") { return value.s("app_path").localizedCaseInsensitiveContains(query) }
        let needle = applicationSearchText(query)
        guard !needle.isEmpty else { return false }
        return searchTerms.contains { term in
            if term.contains(needle) { return true }
            var next = needle.startIndex
            for letter in term where next < needle.endIndex { if letter == needle[next] { next = needle.index(after: next) } }
            return next == needle.endIndex
        } || (query.contains(".") && value.s("bundle_id").localizedCaseInsensitiveContains(query))
    }
}
func applicationSearchText(_ text: String) -> String {
    text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX")).unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(String.init).joined()
}
func applicationSearchTerms(_ text: String) -> [String] {
    let words = text.replacingOccurrences(of: "([a-z0-9])([A-Z])", with: "$1 $2", options: .regularExpression)
    let latin = words.applyingTransform(.toLatin, reverse: false) ?? words
    let initials = latin.components(separatedBy: CharacterSet.alphanumerics.inverted).compactMap(\.first).map(String.init).joined()
    return [applicationSearchText(text), applicationSearchText(latin), applicationSearchText(initials)].filter { !$0.isEmpty }
}
struct ApplicationSort: SortComparator {
    var field: String
    var order: SortOrder
    init(_ field: String) { self.field = field; order = field == "name" ? .forward : .reverse }
    func compare(_ lhs: BridgeApp, _ rhs: BridgeApp) -> ComparisonResult {
        if field == "size" || field == "installed" {
            let key = field == "size" ? "bytes" : "installed_at", a = lhs.value[key] as? NSNumber, b = rhs.value[key] as? NSNumber
            if (a == nil) != (b == nil) { return a == nil ? .orderedDescending : .orderedAscending }
            if let a, let b, a != b {
                let less = a.doubleValue < b.doubleValue
                return (order == .forward ? less : !less) ? .orderedAscending : .orderedDescending
            }
        }
        let names = lhs.sortName.localizedStandardCompare(rhs.sortName)
        if names != .orderedSame { return names }
        return lhs.id.compare(rhs.id)
    }
}
struct BridgeTask: Identifiable {
    let value: Object
    var id: String { value.s("id") }
    var phase: String { value.s("phase") }
    var active: Bool { ["queued", "running", "waiting"].contains(phase) }
    var attention: Bool { ["failed", "stopped", "interrupted"].contains(phase) }
    var title: String { actionNames[value.s("action")] ?? "后台任务" }
    var stateName: String { ["queued": "排队中", "running": "进行中", "waiting": "等待处理", "complete": "已完成", "failed": "失败", "stopped": "已停止", "interrupted": "可继续" ][phase] ?? phase }
}
struct BridgeFlow: Identifiable {
    let app: BridgeApp
    let kind: String
    var id: String { app.id + ":" + kind }
}

final class BridgeModel: ObservableObject {
    let root: URL, runtime: URL
    @Published var page = "applications"
    @Published var apps: [BridgeApp] = []
    @Published var tasks: [BridgeTask] = []
    @Published var disks: [Object] = []
    @Published var retained: [Object] = []
    @Published var archivedBackups: [BridgeApp] = []
    @Published var preferences: Object = [:]
    @Published var automatic: Object = [:]
    @Published var selection: String?
    @Published var managedSelection: String?
    @Published var selectedTask: String?
    @Published var search = ""
    @Published var filter = "all"
    @Published var taskFilter = "all"
    @Published var sortField = "name"
    @Published var loading = false
    @Published var error = ""
    @Published var needsAuthorization = false
    @Published var authorizationChecked = false
    @Published var diskHistory: Object = [:]
    @Published var flow: BridgeFlow?
    @Published var plan: Object?
    @Published var planBusy = false
    @Published var candidates: [Object] = []
    @Published var candidatesLoading = false
    @Published var chosenSources = Set<String>()
    @Published var targetDisk = ""
    @Published var targetFolder = ""
    @Published var sharedConfirmed = false
    @Published var taskDetail: Object = [:]
    @Published var clearingTasks = false
    @Published var disksLoading = false
    @Published var pendingAppIDs = Set<String>()
    @Published var pendingCopyIDs = Set<String>()
    private var pendingAppCounts: [String: Int] = [:]
    private var previewPlans: [String: Object] = [:]
    var userSelectedPage = false
    var hasRoutedInitialPage = false
    var previewMode = false
    var measurementVersion: Int64 = 0
    var callbacks: [String: (Object) -> Void] = [:], pendingDates: [String: Date] = [:]
    var timer: Timer?, timerInterval: TimeInterval = 0, lastHistory = Date.distantPast, lastStatus = Date.distantPast
    var automaticVersion: Int64 = 0
    var statusPending = false
    var statusRefreshQueued = false
    var overviewTaskID: String?
    var windowVisible = false
    var catalogLoaded = false
    var cachedAgentPID: Int32 = 0
    var cachedServiceStamp: String?
    var automaticStamp: String?, historyStamp: String?, sizesStamp: String?, taskDetailStamp: String?, lastSelectedTask: String?
    var authorizationPrompted = false
    let snapshotQueue = DispatchQueue(label: "DiskBridge.AppListCache", qos: .utility)
    var snapshotWork: DispatchWorkItem?
    var openSettings: () -> Void = {}, openAuthorization: () -> Void = {}, refreshRegistration: () -> Void = {}, recheckAuthorization: () -> Void = {}, onAuthorizationRequired: () -> Void = {}, onStatusChanged: () -> Void = {}

    init(root: URL, runtime: URL) {
        self.root = root; self.runtime = runtime
        diskHistory = (try? readObject(runtime.appendingPathComponent("disks.json"), fallback: [:])) ?? [:]
        if let saved = try? readObject(runtime.appendingPathComponent("app-list.json")), saved.n("version") == 1 {
            apps = saved.list("apps").map { row in
                var value = row
                if value.b("managed") {
                    value["mounted"] = false; value["status_cached"] = true
                    value["availability_note"] = "正在后台核对缓存中的迁移状态。"
                }
                return BridgeApp(value: value)
            }
        }
        configureTimer()
    }
    deinit { timer?.invalidate(); snapshotWork?.cancel() }
    var needsFastPoll: Bool {
        windowVisible || !callbacks.isEmpty || tasks.contains(where: \.active) || ["running", "waiting"].contains(automatic.s("phase"))
    }
    func configureTimer() {
        let desired: TimeInterval = needsFastPoll ? 0.5 : 5.0
        guard timer == nil || timerInterval != desired else { return }
        timer?.invalidate()
        timerInterval = desired
        let scheduled = Timer(timeInterval: desired, repeats: true) { [weak self] _ in self?.poll() }
        scheduled.tolerance = desired >= 5 ? 1.0 : 0.1
        RunLoop.main.add(scheduled, forMode: .common)
        timer = scheduled
    }
    func setWindowVisible(_ visible: Bool) {
        guard windowVisible != visible else { return }
        windowVisible = visible
        configureTimer()
        if visible {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.windowVisible else { return }
                self.routeInitialPageIfNeeded()
                self.poll()
                if !self.catalogLoaded || self.apps.isEmpty {
                    self.refresh(forceCatalog: false)
                } else {
                    self.refreshStatus()
                    self.refreshDisks()
                }
            }
        }
    }
    func selectPage(_ target: String) {
        userSelectedPage = true
        hasRoutedInitialPage = true
        if page != target { page = target }
    }
    func routeInitialPageIfNeeded() {
        guard !userSelectedPage, !hasRoutedInitialPage, !apps.isEmpty else { return }
        hasRoutedInitialPage = true
        if !managedApps.isEmpty {
            page = "migrated"
            if managedSelection == nil { managedSelection = managedApps.first?.id }
        }
    }
    func openManagedApp(_ app: BridgeApp) {
        managedSelection = app.id
        selectPage("migrated")
    }
    func openTask(_ taskID: String) {
        selectTask(taskID)
        selectPage("tasks")
    }
    func selectTask(_ taskID: String?) {
        selectedTask = taskID
        guard let taskID else {
            lastSelectedTask = nil; taskDetailStamp = nil; taskDetail = [:]
            return
        }
        if previewMode {
            taskDetail = tasks.first { $0.id == taskID }?.value ?? [:]
            return
        }
        let detailURL = runtime.appendingPathComponent("tasks/\(taskID).json")
        lastSelectedTask = taskID
        taskDetailStamp = fileModificationStamp(detailURL.path)
        if let row = try? readObject(detailURL) {
            taskDetail = row
        } else if let brief = tasks.first(where: { $0.id == taskID })?.value {
            taskDetail = brief
        } else {
            taskDetail = [:]
        }
    }
    private func retainPendingApp(_ id: String) {
        pendingAppCounts[id, default: 0] += 1
        pendingAppIDs.insert(id)
    }
    private func releasePendingApp(_ id: String) {
        let remaining = (pendingAppCounts[id] ?? 1) - 1
        if remaining <= 0 {
            pendingAppCounts.removeValue(forKey: id)
            pendingAppIDs.remove(id)
        } else {
            pendingAppCounts[id] = remaining
        }
    }
    var activeCount: Int { tasks.filter(\.active).count }
    func saveAppSnapshot() {
        if previewMode { return }
        let rows = apps.map(\.value), url = runtime.appendingPathComponent("app-list.json")
        snapshotWork?.cancel()
        let work = DispatchWorkItem { try? writeObject(["version": 1, "apps": rows, "saved_ns": stamp()], to: url) }
        snapshotWork = work; snapshotQueue.asyncAfter(deadline: .now() + 0.2, execute: work)
    }
    var measuringSizes: Bool { tasks.contains { $0.active && $0.value.s("action") == "scan_sizes" } }
    func applyMeasurements(_ sizes: Object, forceSave: Bool = false) {
        var changed = false
        let updated = apps.map { app -> BridgeApp in
            if app.value.b("bytes_live") { return app }
            let row = sizes.o(app.id)
            guard row.n("version") == 2, row.s("location") == app.value.s("data_location", "internal"), row.n("updated_ns") != app.value.n("measurement_ns") else { return app }
            var value = app.value
            if let bytes = row["bytes"] as? NSNumber { value["bytes"] = bytes }
            else if row.s("status") == "not_found" { value["bytes"] = NSNull() }
            value["size_status"] = row.s("status"); value["size_note"] = row.s("note")
            value["measurement_ns"] = row.n("updated_ns")
            changed = true
            return app.updating(value)
        }
        if changed { apps = updated }
        if changed || forceSave { saveAppSnapshot() }
    }
    func applyDisks(_ result: [Object]) {
        disks = result
        for disk in result { diskHistory[disk.s("uuid")] = disk }
        if targetDisk.isEmpty || !result.contains(where: { $0.s("uuid") == targetDisk }) {
            targetDisk = result.first?.s("uuid") ?? ""
        }
    }
    func mergeOverviewApps(_ rows: [Object]) {
        var previous: [String: BridgeApp] = [:], merged: [String: BridgeApp] = [:]
        for app in apps { previous[app.id] = app; if !app.value.b("managed") { merged[app.id] = app } }
        var changed = false
        for row in rows {
            let id = row.s("id")
            var value = previous[id]?.value ?? [:]
            value.merge(row) { _, current in current }; value.removeValue(forKey: "measurement_ns")
            value.removeValue(forKey: "status_cached")
            if let prior = previous[id]?.value {
                if !NSDictionary(dictionary: prior).isEqual(to: value) { changed = true }
            } else {
                changed = true
            }
            merged[id] = BridgeApp(value: value)
        }
        if merged.count != apps.count { changed = true }
        if changed { apps = Array(merged.values) }
        if let sizes = try? readObject(runtime.appendingPathComponent("sizes.json")) { applyMeasurements(sizes, forceSave: changed) }
        else if changed { saveAppSnapshot() }
    }
    var visibleApps: [BridgeApp] {
        let values = apps.filter { app in
            guard app.matches(search) else { return false }
            switch filter {
            case "migrated": return app.relocated
            case "unmigrated": return app.value.s("migration_state") == "unmigrated"
            case "attention": return app.incomplete || app.pending
            default: return true
            }
        }
        return values.sorted(using: ApplicationSort(sortField))
    }
    var tableSort: [ApplicationSort] {
        get { [ApplicationSort(sortField)] }
        set { if let field = newValue.first?.field { sortField = field } }
    }
    var migratedApps: [BridgeApp] { apps.filter(\.relocated) }
    var managedApps: [BridgeApp] {
        apps.filter(\.isManagedWorkspaceApp).sorted { lhs, rhs in
            let lp = lhs.incomplete ? 0 : lhs.pending ? 1 : 2
            let rp = rhs.incomplete ? 0 : rhs.pending ? 1 : 2
            if lp != rp { return lp < rp }
            let names = lhs.sortName.localizedStandardCompare(rhs.sortName)
            if names != .orderedSame { return names == .orderedAscending }
            return lhs.id < rhs.id
        }
    }
    var attentionApps: [BridgeApp] { apps.filter { $0.incomplete || $0.pending } }
    var activeOriginalBackupApps: [BridgeApp] { apps.filter { $0.migrated && $0.canDeleteOriginal } }
    var historicalOriginalBackupApps: [BridgeApp] {
        archivedBackups + apps.filter { $0.value.s("phase") == "rolled_back" && $0.canDeleteOriginal }
    }
    var totalExternalBytes: Int64 { migratedApps.reduce(Int64(0)) { $0 + $1.value.n("bytes") } }
    var reclaimableOriginalBackupBytes: Int64 {
        activeOriginalBackupApps.reduce(Int64(0)) { $0 + $1.backupBytes }
            + historicalOriginalBackupApps.reduce(Int64(0)) { $0 + $1.backupBytes }
    }
    var pendingOriginalBackupBytes: Int64 {
        apps.filter { $0.pending && $0.originalRetained }.reduce(Int64(0)) { $0 + $1.backupBytes }
    }
    var totalRetainedBytes: Int64 { retained.reduce(Int64(0)) { $0 + $1.n("bytes") } }
    var totalConfirmedReleasedBytes: Int64 { apps.reduce(Int64(0)) { $0 + $1.value.n("released_bytes") } }
    var reclaimableItemCount: Int {
        activeOriginalBackupApps.count + historicalOriginalBackupApps.count + retained.count
    }
    var primaryActiveTask: BridgeTask? {
        let running = tasks.filter(\.active)
        return running.first { $0.value.s("action") != "automatic" } ?? running.first
    }
    var sizeScanTask: BridgeTask? {
        tasks.first { $0.active && $0.value.s("action") == "scan_sizes" }
    }
    var attentionTaskCount: Int { tasks.filter(\.attention).count }
    func retainedCopies(onDisk uuid: String) -> [Object] {
        let key = uuid.lowercased()
        return retained.filter { $0.s("volume_uuid").lowercased() == key }
    }
    func diskMigratedBytes(_ uuid: String) -> Int64 {
        let key = uuid.lowercased()
        return relatedApps(uuid).reduce(Int64(0)) { total, app in
            let pathBytes = app.activePaths.filter { $0.s("volume_uuid").lowercased() == key }.reduce(Int64(0)) { $0 + $1.n("bytes") }
            return total + (pathBytes > 0 ? pathBytes : app.value.n("bytes"))
        }
    }
    func isAppRunning(_ app: BridgeApp) -> Bool {
        if previewMode { return false }
        let bundleID = app.value.s("bundle_id")
        if !bundleID.isEmpty, NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == bundleID }) {
            return true
        }
        let appPath = app.value.s("app_path")
        if !appPath.isEmpty {
            let target = URL(fileURLWithPath: appPath).standardizedFileURL
            if NSWorkspace.shared.runningApplications.contains(where: { $0.bundleURL?.standardizedFileURL == target }) {
                return true
            }
        }
        return false
    }
    @discardableResult func requestQuitApp(_ app: BridgeApp) -> Bool {
        if previewMode { return false }
        let bundleID = app.value.s("bundle_id")
        let appPath = app.value.s("app_path")
        let target = appPath.isEmpty ? nil : URL(fileURLWithPath: appPath).standardizedFileURL
        let matches = NSWorkspace.shared.runningApplications.filter { running in
            (!bundleID.isEmpty && running.bundleIdentifier == bundleID) || (target != nil && running.bundleURL?.standardizedFileURL == target)
        }
        guard !matches.isEmpty else { return false }
        var requested = false
        for running in matches { requested = running.terminate() || requested }
        return requested
    }
    func clearTasks(_ id: String? = nil) {
        clearingTasks = true
        var values: Object = ["exclude_ids": Array(callbacks.keys)]
        if let id { values["task_id"] = id }
        let taskID = send("clear_tasks", values) { response in
            self.clearingTasks = false
            let removed = Set(response.o("result")["removed_ids"] as? [String] ?? [])
            self.tasks.removeAll { removed.contains($0.id) }
            if let selected = self.selectedTask, removed.contains(selected) { self.selectTask(nil) }
            self.lastHistory = .distantPast
        }
        if taskID == nil { clearingTasks = false }
    }
    var knownDisks: [Object] {
        var known: Object = [:]
        for disk in disks { known[disk.s("uuid").lowercased()] = disk }
        for app in apps { for path in app.activePaths where known[path.s("volume_uuid").lowercased()] == nil {
            let uuid = path.s("volume_uuid")
            known[uuid.lowercased()] = diskHistory.values.compactMap { $0 as? Object }.first { $0.s("uuid").lowercased() == uuid.lowercased() } ?? ["uuid": uuid, "name": path.s("volume_name", "已配置外置硬盘")]
        } }
        return known.values.compactMap { $0 as? Object }.sorted { $0.s("name").localizedStandardCompare($1.s("name")) == .orderedAscending }
    }
    func relatedApps(_ uuid: String) -> [BridgeApp] { apps.filter { $0.activePaths.contains { $0.s("volume_uuid").lowercased() == uuid.lowercased() } } }
    func appDestination(_ app: BridgeApp) -> String { app.activePaths.first.map(destination) ?? "本机" }
    func authorization(_ required: Bool) {
        needsAuthorization = required; authorizationChecked = true
        if required && !authorizationPrompted { authorizationPrompted = true; onAuthorizationRequired() }
        onStatusChanged()
    }
    func destination(_ path: Object) -> String {
        let disk = disks.first { $0.s("uuid").lowercased() == path.s("volume_uuid").lowercased() }
        let previous = diskHistory.values.compactMap { $0 as? Object }.first { $0.s("uuid").lowercased() == path.s("volume_uuid").lowercased() }
        let name = disk?.s("name") ?? previous?.s("name") ?? path.s("volume_name", "外置硬盘")
        return name + (disk == nil ? (disksLoading ? "（读取中）" : "（未连接）") : "") + " / " + path.s("folder")
    }
    var visibleTasks: [BridgeTask] { tasks.filter { taskFilter == "all" || (taskFilter == "active" ? $0.active : taskFilter == "complete" ? $0.phase == "complete" : $0.attention) } }
    func agentRecentlyAlive() -> Bool {
        let url = runtime.appendingPathComponent("service.json")
        guard let statValue = try? fileStat(url.path) else { return false }
        let updated = Double(statValue.st_mtimespec.tv_sec) + Double(statValue.st_mtimespec.tv_nsec) / 1e9
        guard Date().timeIntervalSince1970 - updated < 15 else { return false }
        let stampValue = "\(statValue.st_dev):\(statValue.st_ino):\(statValue.st_size):\(statValue.st_mtimespec.tv_sec):\(statValue.st_mtimespec.tv_nsec)"
        if stampValue != cachedServiceStamp {
            cachedServiceStamp = stampValue
            cachedAgentPID = Int32(((try? readObject(url))?.n("pid")) ?? 0)
        }
        guard cachedAgentPID > 0 else { return false }
        return kill(cachedAgentPID, 0) == 0 || errno == EPERM
    }
    @discardableResult func send(_ action: String, _ values: Object = [:], visible: Bool = false, completion: @escaping (Object) -> Void = { _ in }) -> String? {
        if previewMode {
            return handlePreviewAction(action, values: values, visible: visible, completion: completion)
        }
        let id = UUID().uuidString
        do {
            try writeObject(["action": action, "values": values], to: runtime.appendingPathComponent("inbox/\(id).json"))
            callbacks[id] = completion; pendingDates[id] = Date()
            if visible { selectTask(id); selectPage("tasks") }
            configureTimer()
            if !agentRecentlyAlive() {
                let process = Process(); process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
                process.arguments = ["kickstart", "gui/\(getuid())/\(NativeInstaller.agentLabel)"]
                process.standardOutput = FileHandle.nullDevice; process.standardError = FileHandle.nullDevice; try? process.run()
            }
            return id
        } catch { self.error = error.localizedDescription; return nil }
    }
    func refreshDisks() {
        if previewMode { return }
        guard !disksLoading else { return }
        disksLoading = true
        let taskID = send("disks") { response in
            self.disksLoading = false
            self.applyDisks(response["result"] as? [Object] ?? [])
            try? writeObject(self.diskHistory, to: self.runtime.appendingPathComponent("disks.json"))
        }
        if taskID == nil { disksLoading = false }
    }
    func refreshStatus() {
        if previewMode { return }
        guard !statusPending else { statusRefreshQueued = true; return }
        lastStatus = Date(); statusPending = true; statusRefreshQueued = false
        let taskID = send("overview") { response in
            self.statusPending = false; self.overviewTaskID = nil
            if let result = response["result"] as? Object {
                self.mergeOverviewApps(result.list("apps"))
                self.preferences = result.o("preferences")
                self.retained = result.list("retained_copies")
                self.archivedBackups = result.list("archived_backups").map { BridgeApp(value: $0) }
                if result.b("requires_authorization") { self.authorization(true) }
            }
            self.onStatusChanged()
            if self.statusRefreshQueued {
                self.statusRefreshQueued = false
                self.refreshStatus()
            }
        }
        overviewTaskID = taskID
        if taskID == nil { statusPending = false }
    }
    func poll() {
        if previewMode { return }
        var statusChanged = false
        let automaticURL = runtime.appendingPathComponent("automatic.json")
        let nextAutomaticStamp = fileModificationStamp(automaticURL.path)
        if nextAutomaticStamp != automaticStamp {
            automaticStamp = nextAutomaticStamp
            let nextAutomatic = (try? readObject(automaticURL)) ?? [:]
            if !NSDictionary(dictionary: nextAutomatic).isEqual(to: automatic) {
                automatic = nextAutomatic
                statusChanged = true
            }
        }
        for (id, callback) in Array(callbacks) {
            guard let row = try? readObject(runtime.appendingPathComponent("tasks/\(id).json")) else {
                if Date().timeIntervalSince(pendingDates[id] ?? Date()) > 25 {
                    callbacks.removeValue(forKey: id); pendingDates.removeValue(forKey: id)
                    if id == overviewTaskID {
                        statusPending = false; overviewTaskID = nil; statusRefreshQueued = false
                    }
                    error = "后台尚未接收任务，请在设置中检查原生后台和授权。"; loading = false; planBusy = false; disksLoading = false; candidatesLoading = false; pendingAppCounts.removeAll(); pendingAppIDs.removeAll(); pendingCopyIDs.removeAll()
                    statusChanged = true
                }; continue
            }
            if row.s("action") == "disks", let partial = row["result"] as? [Object] { applyDisks(partial) }
            if ["complete", "failed", "stopped", "interrupted"].contains(row.s("phase")) {
                callbacks.removeValue(forKey: id); pendingDates.removeValue(forKey: id)
                if id == overviewTaskID { statusPending = false; overviewTaskID = nil }
                if row.s("phase") != "complete" { error = row.s("message"); if row.s("reason") == "authorization" { authorization(true) } }
                callback(row)
                if !publicTaskAction(row.s("action")) { try? nativeFM.removeItem(at: runtime.appendingPathComponent("tasks/\(id).json")) }
                statusChanged = true
            }
        }
        if windowVisible {
            let sizesURL = runtime.appendingPathComponent("sizes.json")
            let nextSizesStamp = fileModificationStamp(sizesURL.path)
            if nextSizesStamp != sizesStamp {
                sizesStamp = nextSizesStamp
                if let sizes = try? readObject(sizesURL), sizes.n("_updated_ns") != measurementVersion {
                    measurementVersion = sizes.n("_updated_ns"); applyMeasurements(sizes)
                }
            }
        }
        let historyDir = runtime.appendingPathComponent("history")
        if Date().timeIntervalSince(lastHistory) >= (windowVisible ? 1.0 : 5.0) {
            lastHistory = Date()
            let urls = (try? nativeFM.contentsOfDirectory(at: historyDir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            let composite = urls.map { url -> String in
                let stamp = fileModificationStamp(url.path) ?? ""
                return url.lastPathComponent + ":" + stamp
            }.sorted().joined(separator: "|")
            if composite != historyStamp {
                historyStamp = composite
                let nextTasks = urls.compactMap { try? readObject($0) }.map { BridgeTask(value: $0) }.sorted { $0.value.n("created_ns") > $1.value.n("created_ns") }
                let oldSummary = tasks.map { "\($0.id):\($0.phase):\($0.value.n("updated_ns"))" }
                let newSummary = nextTasks.map { "\($0.id):\($0.phase):\($0.value.n("updated_ns"))" }
                if oldSummary != newSummary {
                    tasks = nextTasks
                    statusChanged = true
                }
            }
        }
        if windowVisible {
            if let selectedTask {
                let detailURL = runtime.appendingPathComponent("tasks/\(selectedTask).json")
                let nextDetailStamp = fileModificationStamp(detailURL.path)
                if selectedTask != lastSelectedTask || nextDetailStamp != taskDetailStamp {
                    lastSelectedTask = selectedTask; taskDetailStamp = nextDetailStamp
                    let nextDetail = (try? readObject(detailURL)) ?? [:]
                    if !NSDictionary(dictionary: nextDetail).isEqual(to: taskDetail) { taskDetail = nextDetail }
                }
            } else if !taskDetail.isEmpty {
                lastSelectedTask = nil; taskDetailStamp = nil; taskDetail = [:]
            }
        }
        let version = automatic.n("finished_ns")
        let automaticFinished = version != automaticVersion && version != 0
        if !apps.isEmpty && !statusPending && (automaticFinished || (windowVisible && Date().timeIntervalSince(lastStatus) > 20)) {
            automaticVersion = version
            refreshStatus()
        }
        configureTimer()
        if statusChanged { onStatusChanged() }
    }
    func refresh(forceCatalog: Bool = false) {
        if previewMode { return }
        guard !loading else { return }
        loading = true
        let taskID = send("catalog", ["force": forceCatalog]) { response in
            self.loading = false
            guard let result = response["result"] as? Object else { self.onStatusChanged(); return }
            self.catalogLoaded = true
            self.apps = result.list("apps").map { BridgeApp(value: $0) }; self.preferences = result.o("preferences")
            if let sizes = try? readObject(self.runtime.appendingPathComponent("sizes.json")) { self.applyMeasurements(sizes, forceSave: true) }
            else { self.saveAppSnapshot() }
            self.retained = result.list("retained_copies"); if result.b("requires_authorization") { self.authorization(true) }
            self.archivedBackups = result.list("archived_backups").map { BridgeApp(value: $0) }
            if self.windowVisible { self.routeInitialPageIfNeeded() }
            self.onStatusChanged()
        }
        if taskID == nil { loading = false }
        refreshDisks()
    }
    func beginFlow(_ app: BridgeApp) {
        selection = app.id; plan = nil; error = ""
        if app.pending { flow = BridgeFlow(app: app, kind: "accept"); return }
        if app.incomplete { flow = BridgeFlow(app: app, kind: "recover"); return }
        if app.migrated { flow = BridgeFlow(app: app, kind: "restore"); return }
        guard !app.value.b("own") else { error = "不能迁移盘桥自身的运行数据。"; return }
        candidates = []; candidatesLoading = true; chosenSources = []; sharedConfirmed = false
        if targetDisk.isEmpty || !disks.contains(where: { $0.s("uuid") == targetDisk }) {
            targetDisk = disks.first?.s("uuid") ?? ""
        }
        targetFolder = preferences.s("default_directory", "Cache") + "/" + app.value.s("file_name", app.name)
        flow = BridgeFlow(app: app, kind: "migrate")
        let taskID = send("candidates", ["app_id": app.id]) { response in
            guard self.flow?.app.id == app.id else { return }
            self.candidatesLoading = false
            self.candidates = response["result"] as? [Object] ?? []
            let nonShared = self.candidates.filter { !$0.b("shared") }
            let preferred = nonShared.filter { $0.b("recommended", true) }
            self.chosenSources = Set((preferred.isEmpty ? nonShared : preferred).map { $0.s("path") })
        }
        if taskID == nil { candidatesLoading = false }
    }
    func addSources() {
        let panel = NSOpenPanel(); panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.allowsMultipleSelection = true
        if panel.runModal() == .OK {
            for url in panel.urls where !candidates.contains(where: { $0.s("path") == url.path }) {
                let shared = url.path.contains("/Library/Group Containers/")
                candidates.append(["path": url.path, "label": "用户选择的目录", "shared": shared]); chosenSources.insert(url.path)
            }
        }
    }
    func preview() {
        guard let flow else { return }; planBusy = true; error = ""
        let action = flow.kind == "restore" ? "rollback_plan" : "plan"
        let values: Object = flow.kind == "restore" ? ["app_id": flow.app.id] : ["app_id": flow.app.id, "sources": Array(chosenSources), "volume_uuid": targetDisk, "folder": targetFolder, "shared_confirmed": sharedConfirmed]
        let taskID = send(action, values) { response in self.planBusy = false; self.plan = response["result"] as? Object }
        if taskID == nil { planBusy = false }
    }
    func startPlan() {
        guard let flow, let plan else { return }
        let action = flow.kind == "restore" ? "rollback" : "migrate"
        let values: Object = flow.kind == "restore" ? ["app_id": flow.app.id, "confirmed": true] : ["plan_id": plan.s("plan_id")]
        self.flow = nil; self.plan = nil
        userSelectedPage = true
        send(action, values, visible: true) { _ in self.refreshStatus() }
    }
    func perform(_ action: String, app: BridgeApp, values: Object = [:], visible: Bool = false) {
        var value = values; value["app_id"] = app.id
        retainPendingApp(app.id)
        if visible { userSelectedPage = true }
        let taskID = send(action, value, visible: visible) { _ in
            self.releasePendingApp(app.id)
            self.refreshStatus()
        }
        if taskID == nil { releasePendingApp(app.id) }
    }
    func mountAll(visible: Bool = false) {
        if visible { userSelectedPage = true }
        send("mount", visible: visible) { _ in self.refreshStatus() }
    }
    func unmountApps(_ targetApps: [BridgeApp], visible: Bool = false) {
        let ids = targetApps.map(\.id)
        guard !ids.isEmpty else { return }
        for id in ids { retainPendingApp(id) }
        if visible { userSelectedPage = true }
        let taskID = send("unmount", ["app_ids": ids, "confirmed": true], visible: visible) { _ in
            for id in ids { self.releasePendingApp(id) }
            self.refreshStatus()
        }
        if taskID == nil {
            for id in ids { releasePendingApp(id) }
        }
    }
    func deleteRetainedCopy(_ copy: Object, phrase: String) {
        let copyID = copy.s("id")
        guard !copyID.isEmpty else { return }
        pendingCopyIDs.insert(copyID)
        let taskID = send(
            "delete_retained",
            ["copy_id": copyID, "archived": copy.b("archived"), "phrase": phrase],
            visible: false
        ) { _ in
            self.pendingCopyIDs.remove(copyID)
            self.refreshStatus()
        }
        if taskID == nil { pendingCopyIDs.remove(copyID) }
    }
    func setting(_ app: BridgeApp, _ field: String, _ value: Bool) { send("app_settings", ["app_id": app.id, field: value]) { _ in self.refreshStatus() } }
    func preference(_ key: String, _ value: Any) {
        send("set_preferences", [key: value]) { response in
            if let value = response["result"] as? Object { self.preferences = value }
            if key == "login_start" { self.refreshRegistration() }
        }
    }
    func openApp(_ app: BridgeApp) {
        retainPendingApp(app.id)
        let taskID = send("prepare_launch", ["app_id": app.id], visible: false) { response in
            self.releasePendingApp(app.id)
            let result = response.o("result").o(app.id)
            if result.b("ok"), !result.s("app_path").isEmpty { NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: result.s("app_path")), configuration: .init(), completionHandler: nil) }
            self.refreshStatus()
        }
        if taskID == nil { releasePendingApp(app.id) }
    }

    private func updatePreviewApp(_ id: String, _ mutate: (inout Object) -> Void) {
        apps = apps.map { app in
            guard app.id == id else { return app }
            var next = app.value
            mutate(&next)
            return app.updating(next)
        }
    }

    private func handlePreviewAction(_ action: String, values: Object, visible: Bool, completion: @escaping (Object) -> Void) -> String {
        let id = UUID().uuidString
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self else { return }
            var result: Any = Object()
            let appID = values.s("app_id")
            switch action {
            case "candidates":
                if let app = self.apps.first(where: { $0.id == appID }) {
                    result = PreviewData.mockCandidates(for: app)
                }
            case "plan":
                let sources = values["sources"] as? [String] ?? []
                let disk = self.disks.first { $0.s("uuid") == values.s("volume_uuid") }
                let folder = values.s("folder", "Cache/App")
                let profiles: [Object] = sources.enumerated().map { idx, src in
                    ["mount_point": src, "folder": sources.count == 1 ? folder : "\(folder)/dir-\(idx + 1)",
                     "volume_uuid": disk?.s("uuid", "PREVIEW-SSD-01") ?? "PREVIEW-SSD-01",
                     "volume_name": disk?.s("name", "Samsung T7") ?? "Samsung T7",
                     "bytes": Int64(12_800_000_000 / max(1, sources.count)), "files": Int64(1840 / max(1, sources.count))]
                }
                let planObject: Object = ["plan_id": id, "app_id": appID, "bytes": Int64(12_800_000_000), "files": Int64(1840),
                                          "destination": (disk?.s("path", "/Volumes/Samsung T7") ?? "/Volumes/Samsung T7") + "/" + folder,
                                          "profiles": profiles, "sources": sources]
                self.previewPlans[id] = planObject
                result = planObject
            case "rollback_plan":
                let app = self.apps.first { $0.id == appID }
                let bytes = app?.value.n("bytes") ?? 6_400_000_000
                result = ["app_id": appID, "bytes": bytes, "free": Int64(210_000_000_000), "enough_space": true,
                          "paths": app?.paths.map { $0.s("source") } ?? []]
            case "mount":
                let targets = appID.isEmpty ? self.migratedApps.map(\.id) : [appID]
                for target in targets {
                    self.updatePreviewApp(target) { val in
                        val["mounted"] = true; val["availability"] = "ready"; val["availability_note"] = ""
                        val["paths"] = val.list("paths").map { p in var m = p; m["mounted"] = true; m.removeValue(forKey: "message"); return m }
                    }
                }
            case "unmount":
                let targets = (values["app_ids"] as? [String]) ?? (appID.isEmpty ? [] : [appID])
                for target in targets {
                    self.updatePreviewApp(target) { val in
                        val["mounted"] = false; val["availability"] = "waiting"; val["availability_note"] = "已安全卸载"
                        val["paths"] = val.list("paths").map { p in var m = p; m["mounted"] = false; return m }
                    }
                }
            case "confirm":
                self.updatePreviewApp(appID) { val in
                    val["migration_state"] = "migrated"; val["phase"] = "active"; val["auto_mount"] = true
                    val["can_delete_original"] = val.b("original_retained")
                }
            case "app_settings":
                self.updatePreviewApp(appID) { val in
                    if let v = values["auto_mount"] as? Bool { val["auto_mount"] = v }
                    if let v = values["auto_open"] as? Bool { val["auto_open"] = v }
                }
            case "set_preferences":
                var prefs = self.preferences
                for (k, v) in values { prefs[k] = v }
                self.preferences = prefs
                result = prefs
            case "delete_original", "delete_archived_original":
                self.updatePreviewApp(appID) { val in
                    let freed = val.n("backup_bytes")
                    val["backup_bytes"] = Int64(0); val["original_retained"] = false; val["can_delete_original"] = false
                    val["released_bytes"] = val.n("released_bytes") + freed
                }
                self.archivedBackups.removeAll { $0.id == appID }
            case "delete_retained":
                let copyID = values.s("copy_id")
                self.retained.removeAll { $0.s("id") == copyID }
            case "estimate":
                self.updatePreviewApp(appID) { val in
                    if val["bytes"] == nil || val["bytes"] is NSNull {
                        val["bytes"] = Int64(4_260_000_000); val["size_status"] = "ready"
                    }
                }
            case "request_sizes":
                self.apps = self.apps.map { app in
                    guard app.bytesValue == nil else { return app }
                    var val = app.value; val["bytes"] = Int64(3_150_000_000); val["size_status"] = "ready"
                    return app.updating(val)
                }
            case "clear_tasks":
                let targetID = values.s("task_id")
                let removed = self.tasks.filter { !$0.active && (targetID.isEmpty || $0.id == targetID) }.map(\.id)
                result = ["removed_ids": removed]
            case "migrate":
                let storedPlan = self.previewPlans.removeValue(forKey: values.s("plan_id")) ?? [:]
                let targetID = storedPlan.s("app_id", appID)
                let profiles = storedPlan.list("profiles")
                let totalBytes = storedPlan.n("bytes", 12_800_000_000)
                if !targetID.isEmpty {
                    self.updatePreviewApp(targetID) { val in
                        val["managed"] = true; val["migration_state"] = "pending"; val["phase"] = "active_unconfirmed"
                        val["mounted"] = true; val["availability"] = "ready"; val["availability_note"] = ""
                        val["auto_mount"] = false; val["auto_open"] = false
                        val["bytes"] = totalBytes; val["bytes_live"] = true
                        val["backup_bytes"] = totalBytes; val["original_retained"] = true; val["can_delete_original"] = false
                        val["paths"] = profiles.enumerated().map { idx, p -> Object in
                            let src = p.s("mount_point")
                            return ["id": "\(targetID)__\(idx)", "source": src, "folder": p.s("folder"),
                                    "volume_uuid": p.s("volume_uuid"), "volume_name": p.s("volume_name"),
                                    "bytes": p.n("bytes"), "mounted": true, "original": src + ".AppDataMount-original-preview",
                                    "original_retained": true, "phase": "active_unconfirmed"]
                        }
                    }
                    self.managedSelection = targetID
                }
                let appName = self.apps.first(where: { $0.id == targetID })?.name ?? "演示应用"
                let row: Object = [
                    "id": id, "action": "migrate", "app_id": targetID, "group_id": targetID,
                    "app_name": appName, "phase": "complete", "label": "迁移完成，等待验收",
                    "elapsed": Double(4), "created_ns": stamp(), "updated_ns": stamp()
                ]
                self.tasks.insert(BridgeTask(value: row), at: 0)
                if visible { self.selectTask(id); self.selectPage("tasks") }
            case "rollback":
                let restoredApp = self.apps.first(where: { $0.id == appID })
                if let restoredApp {
                    for path in restoredApp.activePaths {
                        self.retained.append([
                            "id": UUID().uuidString, "app_id": appID, "name": restoredApp.name,
                            "app_path": restoredApp.value.s("app_path"), "volume_uuid": path.s("volume_uuid"),
                            "volume_name": path.s("volume_name", "外置硬盘"), "folder": path.s("folder"),
                            "bytes": path.n("bytes"), "archived": false
                        ])
                    }
                    self.updatePreviewApp(appID) { val in
                        val["migration_state"] = "unmigrated"; val["phase"] = "rolled_back"
                        val["mounted"] = false; val["availability"] = "internal"; val["availability_note"] = ""
                        val["auto_mount"] = false; val["auto_open"] = false
                        val["can_delete_original"] = val.b("original_retained")
                        val["paths"] = val.list("paths").map { p in var m = p; m["phase"] = "rolled_back"; m["mounted"] = false; return m }
                    }
                }
                let row: Object = [
                    "id": id, "action": "rollback", "app_id": appID,
                    "app_name": restoredApp?.name ?? "演示应用", "phase": "complete", "label": "还原完成",
                    "elapsed": Double(3), "created_ns": stamp(), "updated_ns": stamp()
                ]
                self.tasks.insert(BridgeTask(value: row), at: 0)
                if visible { self.selectTask(id); self.selectPage("tasks") }
            case "prepare_launch":
                result = [appID: ["ok": true, "app_path": ""]]
            default:
                break
            }
            completion(["id": id, "action": action, "phase": "complete", "result": result])
        }
        return id
    }
}
