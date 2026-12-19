import AppKit
import SwiftUI
import Darwin

final class BridgeDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    let model: BridgeModel
    let application: URL
    let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    let menu = NSMenu()
    var window: NSWindow?, settingsWindow: NSWindow?
    var instanceLock: NativeLock?
    var animationTimer: Timer?
    var runtimeWatcher: DispatchSourceFileSystemObject?
    var spin: CGFloat = 0, exitingWhenSafe = false
    var menuTracking = false, duplicateInstance = false
    var lastStatusKey = "", currentStatusTitle = "待命"
    var iconCache: [String: NSImage] = [:]
    let previewMode: Bool
    var previewTempDir: URL?
    init(root: URL, runtime: URL, application: URL, previewMode: Bool = false, previewTempDir: URL? = nil) {
        self.previewMode = previewMode
        self.previewTempDir = previewTempDir
        model = BridgeModel(root: root, runtime: runtime); self.application = application; super.init()
        if previewMode { PreviewData.populate(model) }
        model.openSettings = { [weak self] in self?.showSettings() }
        if !previewMode {
            model.openAuthorization = { [weak self] in self?.authorize() }
            model.refreshRegistration = { [weak self] in self?.registration() }
            model.recheckAuthorization = { [weak self] in self?.recheckAuthorization() }
            model.onAuthorizationRequired = { [weak self] in
                DispatchQueue.main.async { self?.showManager(); self?.authorize() }
            }
            model.onStatusChanged = { [weak self] in
                DispatchQueue.main.async { self?.updateStatusItem() }
            }
        }
    }
    deinit {
        animationTimer?.invalidate()
        runtimeWatcher?.cancel()
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        if previewMode {
            NSApp.setActivationPolicy(.regular)
            buildMainMenu()
            NSStatusBar.system.removeStatusItem(status)
            showManager()
            return
        }
        NSApp.setActivationPolicy(.accessory)
        do { instanceLock = try NativeLock(model.runtime.appendingPathComponent("ui.lock"), label: "盘桥界面") }
        catch {
            duplicateInstance = true
            try? writeObject(["show": true], to: model.runtime.appendingPathComponent("show-window.json")); NSApp.terminate(nil); return
        }
        buildMainMenu(); status.menu = menu; menu.delegate = self
        status.button?.title = ""
        startRuntimeWatcher()
        registration()
        updateStatusItem()
        if !CommandLine.arguments.contains("--background") { showManager() }
    }
    func startRuntimeWatcher() {
        try? privateDirectory(model.runtime)
        let fd = Darwin.open(model.runtime.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in self?.checkShowWindowSignal() }
        source.setCancelHandler { close(fd) }
        runtimeWatcher = source
        source.resume()
        checkShowWindowSignal()
    }
    func checkShowWindowSignal() {
        let command = model.runtime.appendingPathComponent("show-window.json")
        if exists(command.path) { try? nativeFM.removeItem(at: command); showManager() }
    }
    func appIcon(for path: String) -> NSImage {
        if let cached = iconCache[path] { return cached }
        let image = NSWorkspace.shared.icon(forFile: path)
        image.size = NSSize(width: 18, height: 18)
        iconCache[path] = image
        return image
    }
    func buildMainMenu() {
        let bar = NSMenu(), applicationMenu = NSMenu(), holder = NSMenuItem()
        holder.submenu = applicationMenu; bar.addItem(holder)
        func item(_ title: String, _ selector: Selector, _ key: String = "") -> NSMenuItem { let item = NSMenuItem(title: title, action: selector, keyEquivalent: key); item.target = self; return item }
        applicationMenu.addItem(item("关于盘桥", #selector(about)))
        applicationMenu.addItem(item("设置…", #selector(settingsAction), ","))
        applicationMenu.addItem(.separator()); applicationMenu.addItem(item("退出盘桥", #selector(quit), "q"))
        let edit = NSMenu(title: "编辑"), editHolder = NSMenuItem(title: "编辑", action: nil, keyEquivalent: "")
        for (title, selector, key) in [("撤销", "undo:", "z"), ("剪切", "cut:", "x"), ("复制", "copy:", "c"), ("粘贴", "paste:", "v"), ("全选", "selectAll:", "a")] {
            edit.addItem(NSMenuItem(title: title, action: NSSelectorFromString(selector), keyEquivalent: key))
        }
        editHolder.submenu = edit; bar.addItem(editHolder); NSApp.mainMenu = bar
    }
    func registration() {
        guard !previewMode else { return }
        DispatchQueue.global(qos: .utility).async { [self] in
            do {
                try NativeInstaller.install(root: model.root, runtime: model.runtime, application: application)
                DispatchQueue.main.async {
                    self.model.send("probe") { response in
                        if response.o("result").b("passed") { self.model.authorization(false); self.model.error = "" }
                        self.model.refreshStatus()
                    }
                }
            }
            catch { DispatchQueue.main.async { self.model.error = error.localizedDescription; self.model.needsAuthorization = (error as? DBError)?.reason == "authorization"; self.updateStatusItem() } }
        }
    }
    @objc func showManager() {
        if window == nil {
            let value = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 1120, height: 740),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            value.title = "盘桥"
            value.toolbarStyle = .unified
            value.minSize = NSSize(width: 960, height: 620)
            value.delegate = self
            value.contentView = NSHostingView(rootView: BridgeView(model: model))
            value.isReleasedWhenClosed = false
            value.center()
            window = value
        }
        window?.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        model.setWindowVisible(true)
    }
    func showSettings() {
        if settingsWindow == nil {
            let value = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 470), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            value.delegate = self
            value.title = "盘桥设置"; value.contentView = NSHostingView(rootView: BridgeSettingsView(model: model)); value.isReleasedWhenClosed = false; value.center(); settingsWindow = value
        }
        settingsWindow?.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
    }
    func windowWillClose(_ notification: Notification) {
        guard let closed = notification.object as? NSWindow else { return }
        if closed === window {
            window?.contentView = nil
            window = nil
            model.setWindowVisible(false)
            if previewMode { NSApp.terminate(nil) }
        } else if closed === settingsWindow {
            settingsWindow?.contentView = nil
            settingsWindow = nil
        }
    }
    @objc func settingsAction() { showSettings() }
    func authorize() {
        let alert = NSAlert(); alert.messageText = "盘桥需要完全磁盘访问权限"
        alert.informativeText = "此权限用于迁移、挂载和还原应用数据。点击下方按钮后，在系统设置点 +，添加 Finder 中选中的盘桥.app，并开启开关。授权后选择系统的“退出并重新打开”；如果盘桥已关闭，重新打开即可自动复查并继续挂载。"
        alert.addButton(withTitle: "前往系统设置"); alert.addButton(withTitle: "稍后处理")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        NSWorkspace.shared.activateFileViewerSelecting([application])
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") { NSWorkspace.shared.open(url) }
    }
    func recheckAuthorization() {
        guard !previewMode else { return }
        DispatchQueue.global(qos: .utility).async { [self] in
            do {
                let binary = application.appendingPathComponent("Contents/MacOS/DiskBridge").path
                guard (NativeInstaller.load(NativeInstaller.file(NativeInstaller.agentLabel))?["ProgramArguments"] as? [String])?.first == binary else {
                    throw DBError("请先重新打开盘桥，完成原生后台登记。")
                }
                let lock = try NativeStore(model.root).lock("重新检查原生后台授权")
                defer { withExtendedLifetime(lock) {} }
                _ = try NativeSystem().run("/bin/launchctl", ["kickstart", "-k", "gui/\(getuid())/\(NativeInstaller.agentLabel)"], timeout: 15)
                DispatchQueue.main.async {
                    self.model.error = ""; self.model.needsAuthorization = false
                    self.model.send("probe") { response in
                        if response.o("result").b("passed") { self.model.error = ""; self.model.authorization(false) }
                        self.model.refreshStatus()
                    }
                }
            } catch { DispatchQueue.main.async { self.model.error = error.localizedDescription } }
        }
    }
    func updateStatusItem() {
        checkShowWindowSignal()
        let active = model.tasks.filter(\.active), automatic = model.automatic
        let busy = active.contains { $0.phase == "running" } || automatic.s("phase") == "running"
        let waiting = active.contains { $0.phase == "waiting" } || automatic.s("phase") == "waiting"
        let failures = model.tasks.filter { $0.phase == "failed" }.first
        let successTime = model.tasks.filter { $0.phase == "complete" }.first?.value.n("finished_ns") ?? 0
        let failed = model.needsAuthorization || ((failures?.value.n("finished_ns") ?? 0) > successTime) ||
            (automatic.s("phase") == "failed" && automatic.n("finished_ns") > successTime)
        let eligible = model.migratedApps.filter { $0.value.b("auto_mount") }
        let ready = !eligible.isEmpty && eligible.allSatisfy(\.mounted) && !busy && !waiting
        let unavailable = !eligible.isEmpty && !eligible.allSatisfy(\.mounted)
        let title = busy ? "正在执行任务" : waiting ? "等待处理" : failed ? "需要处理" : ready ? "挂载就绪" : unavailable ? "等待挂载" : "待命"
        currentStatusTitle = title
        if busy {
            if animationTimer == nil {
                let tick = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in self?.animateBusyIcon() }
                RunLoop.main.add(tick, forMode: .common)
                animationTimer = tick
            }
            animateBusyIcon()
            lastStatusKey = "busy"
        } else {
            if let animationTimer { animationTimer.invalidate(); self.animationTimer = nil }
            let key = "\(waiting):\(failed):\(ready):\(unavailable)"
            if key != lastStatusKey {
                lastStatusKey = key
                let symbol = waiting ? "clock" : failed ? "exclamationmark.circle" : ready ? "externaldrive.badge.checkmark" : unavailable ? "clock" : "externaldrive"
                let image = NSImage(systemSymbolName: symbol, accessibilityDescription: title); image?.isTemplate = true; status.button?.image = image
            }
        }
        status.button?.title = ""; status.button?.toolTip = "盘桥 · " + title; status.button?.setAccessibilityLabel("盘桥，" + title)
        if exitingWhenSafe && !model.tasks.contains(where: \.active) { NSApp.terminate(nil) }
    }
    func animateBusyIcon() {
        spin += 0.13
        let phase = spin
        let image = NSImage(size: NSSize(width: 22, height: 22), flipped: false) { _ in
            NSColor.black.setStroke()
            let arc = NSBezierPath(); arc.lineWidth = 1.6; arc.lineCapStyle = .round
            arc.appendArc(withCenter: NSPoint(x: 11, y: 11), radius: 8.5, startAngle: phase * 180 / .pi, endAngle: phase * 180 / .pi + 260)
            arc.stroke(); NSImage(systemSymbolName: "externaldrive", accessibilityDescription: nil)?.draw(in: NSRect(x: 5, y: 7, width: 12, height: 8)); return true
        }; image.isTemplate = true; status.button?.image = image
    }
    func refreshMenu(_ title: String) {
        menu.removeAllItems()
        let heading = NSMenuItem(title: "盘桥 · " + title, action: nil, keyEquivalent: ""); heading.isEnabled = false; menu.addItem(heading)
        if !model.attentionApps.isEmpty {
            for app in model.attentionApps {
                let item = NSMenuItem(title: "\(app.name) · \(app.stateName)（点击处理）", action: #selector(inspectApp(_:)), keyEquivalent: "")
                item.target = self; item.representedObject = app.id; item.image = appIcon(for: app.value.s("app_path")); menu.addItem(item)
            }
            menu.addItem(.separator())
        }
        for app in model.migratedApps where app.migrated {
            let stateText = app.value.b("status_cached") ? "核对中" : app.value.s("availability") == "busy" ? "处理中" : app.mounted ? "已挂载" : "等待挂载"
            let item = NSMenuItem(title: app.name + " · " + stateText, action: #selector(openApp(_:)), keyEquivalent: "")
            item.target = self; item.representedObject = app.id; item.image = appIcon(for: app.value.s("app_path")); menu.addItem(item)
        }
        if let task = model.tasks.first(where: \.active) {
            let stage = NSMenuItem(title: task.value.s("app_name", task.title) + " · " + task.value.s("label"), action: #selector(showTasks), keyEquivalent: "")
            stage.target = self; menu.addItem(stage)
        }
        menu.addItem(.separator())
        let mountedCount = model.migratedApps.filter(\.mounted).count
        let openItem = NSMenuItem(title: "打开盘桥…", action: #selector(showManager), keyEquivalent: ""); openItem.target = self; menu.addItem(openItem)
        let mountItem = NSMenuItem(title: "挂载全部应用", action: #selector(mountAll), keyEquivalent: ""); mountItem.target = self; menu.addItem(mountItem)
        if mountedCount > 0 {
            let unmountItem = NSMenuItem(title: "安全卸载全部应用（\(mountedCount)）…", action: #selector(unmountAll), keyEquivalent: "")
            unmountItem.target = self; menu.addItem(unmountItem)
        }
        let tasksItem = NSMenuItem(title: "后台任务…", action: #selector(showTasks), keyEquivalent: ""); tasksItem.target = self; menu.addItem(tasksItem)
        let settingsItem = NSMenuItem(title: "设置…", action: #selector(settingsAction), keyEquivalent: ""); settingsItem.target = self; menu.addItem(settingsItem)
        menu.addItem(.separator()); let quit = NSMenuItem(title: "退出盘桥", action: #selector(quit), keyEquivalent: ""); quit.target = self; menu.addItem(quit)
    }
    func menuWillOpen(_ menu: NSMenu) {
        menuTracking = true
        model.poll()
        updateStatusItem()
        refreshMenu(currentStatusTitle)
    }
    func menuDidClose(_ menu: NSMenu) { menuTracking = false }
    @objc func inspectApp(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String, let app = model.apps.first(where: { $0.id == id }) {
            model.openManagedApp(app); showManager()
        }
    }
    @objc func openApp(_ sender: NSMenuItem) { if let id = sender.representedObject as? String, let app = model.apps.first(where: { $0.id == id }) { model.openApp(app) } }
    @objc func mountAll() { model.mountAll(visible: false) }
    @objc func unmountAll() {
        let mounted = model.migratedApps.filter(\.mounted)
        guard !mounted.isEmpty else { return }
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "安全卸载全部 \(mounted.count) 个应用的数据卷？"
        alert.informativeText = "请先完全退出相关应用。卸载后原路径保持保护状态，可安全推出外置硬盘。"
        alert.addButton(withTitle: "安全卸载")
        alert.addButton(withTitle: "取消")
        if alert.runModal() == .alertFirstButtonReturn {
            model.unmountApps(mounted, visible: false)
        }
    }
    @objc func showTasks() { model.selectPage("tasks"); showManager() }
    @objc func about() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Development"
        NSApp.orderFrontStandardAboutPanel(options: [.applicationName: "盘桥", .applicationVersion: version, .credits: NSAttributedString(string: "应用数据外置管理 · Swift 原生实现")])
    }
    @objc func quit() { NSApp.terminate(nil) }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { showManager(); return true }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if previewMode {
            if let dir = previewTempDir { try? nativeFM.removeItem(at: dir) }
            return .terminateNow
        }
        if duplicateInstance { return .terminateNow }
        let active = model.tasks.filter(\.active)
        if !active.isEmpty {
            let alert = NSAlert(); alert.messageText = "仍有后台任务"
            alert.informativeText = "可以关闭窗口留在后台，或在安全检查点停止后退出。"
            alert.addButton(withTitle: "留在后台"); alert.addButton(withTitle: "安全停止后退出"); alert.addButton(withTitle: "取消")
            let answer = alert.runModal()
            if answer == .alertFirstButtonReturn { window?.orderOut(nil); return .terminateCancel }
            if answer == .alertSecondButtonReturn { exitingWhenSafe = true; for task in active { model.send("cancel", ["task_id": task.id]) }; return .terminateCancel }
            return .terminateCancel
        }
        let ownBinary = application.appendingPathComponent("Contents/MacOS/DiskBridge").path
        if (NativeInstaller.load(NativeInstaller.file(NativeInstaller.agentLabel))?["ProgramArguments"] as? [String])?.first == ownBinary {
            _ = try? NativeSystem().command("/bin/launchctl", ["bootout", "gui/\(getuid())/\(NativeInstaller.agentLabel)"], timeout: 10)
        }
        return .terminateNow
    }
}

@main struct DiskBridgeMain {
    static func main() {
        let args = CommandLine.arguments
        if args.contains("--preview") {
            let temp = nativeFM.temporaryDirectory.appendingPathComponent("DiskBridge-Preview-" + UUID().uuidString)
            try? privateDirectory(temp)
            let app = NSApplication.shared
            let delegate = BridgeDelegate(root: temp, runtime: temp, application: NativeInstaller.currentApplication(), previewMode: true, previewTempDir: temp)
            app.delegate = delegate
            withExtendedLifetime(delegate) { app.run() }
            return
        }
        func argument(_ name: String) -> String? { guard let index = args.firstIndex(of: name), index + 1 < args.count else { return nil }; return args[index + 1] }
        let application = NativeInstaller.currentApplication()
        let home = nativeFM.homeDirectoryForCurrentUser
        let runtime = URL(fileURLWithPath: normalized(argument("--runtime") ?? home.appendingPathComponent("Library/Application Support/DiskBridge/runtime").path))
        do {
            let root = try NativeInstaller.dataRoot(home: home, runtime: runtime, explicit: argument("--root"))
            if args.contains("--agent") { try NativeService(root: root, runtime: runtime).serve(); return }
            if args.contains("--install") { try NativeInstaller.install(root: root, runtime: runtime, application: application); print("盘桥原生后台与界面已登记。"); return }
            if args.contains("--diagnose") {
                let store = try NativeStore(root), task = NativeTask("diagnose")
                var results: Object = [:]
                for key in store.apps.keys where store.records.o(key).s("phase") == "active" {
                    do { results[key] = ["mounted": try NativeEngine(store, task: task).isMounted(key)] }
                    catch { results[key] = ["error": error.localizedDescription] }
                }
                var authorization: Object = [:]
                do { try NativeSystem().checkAuthorization(store); authorization["passed"] = true }
                catch { authorization = ["passed": false, "message": error.localizedDescription] }
                let data = try JSONSerialization.data(withJSONObject: ["native": true, "apps": results, "authorization": authorization], options: [.prettyPrinted, .sortedKeys]); print(String(decoding: data, as: UTF8.self)); return
            }
            let app = NSApplication.shared, delegate = BridgeDelegate(root: root, runtime: runtime, application: application)
            app.delegate = delegate; withExtendedLifetime(delegate) { app.run() }
        } catch { fputs("盘桥：\(error.localizedDescription)\n", stderr); exit(1) }
    }
}
