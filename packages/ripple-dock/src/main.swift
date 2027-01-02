import AppKit
import Darwin

let env = ProcessInfo.processInfo.environment
guard let packagePath = env["PACKAGE_DIR"] else { fail(DockError("Missing package folder.")) }
let package = URL(fileURLWithPath: packagePath)
let state = env["STABLEBAR_STATE_DIR"].map {
    URL(fileURLWithPath: $0, isDirectory: true).appendingPathComponent("ripple-dock-pins.json")
}
let workspace = NSWorkspace.shared
let files = FileManager.default
let ignored = Set(["com.apple.apps.launcher", "org.stablebar.app"])

func readPins() throws -> [AppRef] {
    let decoder = JSONDecoder()
    if let state, files.fileExists(atPath: state.path) {
        return try decoder.decode([AppRef].self, from: Data(contentsOf: state)).unique()
    }
    let defaults = try decoder.decode([AppRef].self, from: Data(contentsOf: package.appendingPathComponent("pins.json")))
    return defaults.unique()
}

func resolved(_ ref: AppRef) -> AppRef? {
    if !ref.path.isEmpty, files.fileExists(atPath: ref.path),
       Bundle(path: ref.path)?.bundleIdentifier?.lowercased() == ref.key { return ref }
    guard let url = workspace.urlForApplication(withBundleIdentifier: ref.id),
          files.fileExists(atPath: url.path) else { return nil }
    return AppRef(id: ref.id, path: url.path)
}

func runningApps() -> [NSRunningApplication] {
    workspace.runningApplications.filter {
        !$0.isTerminated && $0.activationPolicy == .regular && $0.bundleURL != nil &&
            $0.bundleIdentifier.map { !ignored.contains($0.lowercased()) } == true
    }.sorted {
        let a = $0.launchDate ?? .distantPast, b = $1.launchDate ?? .distantPast
        return a != b ? a < b : $0.processIdentifier < $1.processIdentifier
    }
}

func model() throws -> DockModel {
    let active = workspace.frontmostApplication?.bundleIdentifier
    var live = [Item]()
    var byID = [String:Item]()
    for app in runningApps() {
        guard let id = app.bundleIdentifier, let url = app.bundleURL else { continue }
        let ref = AppRef(id:id, path:url.path).launcher
        let item = Item(ref:ref, name:app.localizedName ?? url.deletingPathExtension().lastPathComponent,
                        running:true, hidden:app.isHidden)
        if byID[ref.key] == nil { live.append(item) }
        if byID[ref.key] == nil || app.isActive || byID[ref.key]?.hidden == true { byID[ref.key] = item }
    }
    let pinned = try readPins().compactMap { ref -> Item? in
        if let app = byID[ref.key] { return app }
        guard let actual = resolved(ref) else { return nil }
        let name = (files.displayName(atPath: actual.path) as NSString).deletingPathExtension
        return Item(ref:actual, name:name)
    }

    let width = Int(NSScreen.screens.map { $0.frame.width }.min() ?? 1920)
    let limit = DockModel.capacity(width: width, requested: Int(env["DOCK_LIMIT"] ?? "") ?? 21)
    return DockModel(pins:pinned, running:live.compactMap { byID[$0.key] }, active:active,
                     toggle:env["DOCK_ACTIVE_CLICK"] != "Keep active", limit:limit,
                     hover:HoverSize(env["DOCK_HOVER_SIZE"]))
}

func hideApplication(_ app: NSRunningApplication) throws {
    func done() -> Bool { app.isHidden || app.isTerminated }
    func wait(_ timeout: TimeInterval) {
        let until = ProcessInfo.processInfo.systemUptime + timeout
        while !done() && ProcessInfo.processInfo.systemUptime < until {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.015))
        }
    }
    if hideAndConfirm(done: done, request: { _ = app.hide() }, wait: wait) { return }
    // Only use an existing Accessibility grant. Never prompt for a new one.
    if AXIsProcessTrusted() && !done() {
        let target = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(target, 0.3)
        if AXUIElementSetAttributeValue(target, kAXHiddenAttribute as CFString, kCFBooleanTrue) == .success {
            wait(0.18)
        }
    }
    if !done() { throw DockError("macOS did not hide the app.") }
}

func perform(_ action: Action, id: String) throws {
    let key = id.lowercased()
    let matches = runningApps().filter { $0.bundleIdentifier?.lowercased() == key }
    let front = workspace.frontmostApplication?.processIdentifier
    let app = matches.first(where: { $0.processIdentifier == front }) ??
        matches.first(where: \.isActive) ?? matches.first(where: { !$0.isHidden }) ?? matches.first
    if action == .show || action == .toggle || action == .hide {
        if let app, action.wantsHide(isFront: app.isActive || app.processIdentifier == front, isHidden: app.isHidden) {
            try hideApplication(app)
            return
        }
        if action == .hide { return }
        if let app, app.isHidden { _ = app.unhide() }
        // Use Launch Services' reopen semantics, including a minimised or closed last window.
        let url: URL
        if let liveURL = app?.bundleURL {
            url = URL(fileURLWithPath: AppRef(id:id, path:liveURL.path).launcher.path)
        }
        else if let pin = try readPins().first(where: { $0.key == key }), let target = resolved(pin) {
            url = URL(fileURLWithPath: target.path)
        } else { throw DockError("App not found.") }
        let open = Process()
        open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        open.arguments = ["-a", url.path]
        try open.run()
        open.waitUntilExit()
        if open.terminationStatus != 0 { throw DockError("Could not open the app.") }
        return
    }
    guard let state else { throw DockError("Missing StableBar state folder.") }
    let fd = Darwin.open(state.path + ".lock", O_CREAT | O_RDWR | O_NOFOLLOW, 0o600)
    guard fd >= 0 else { throw DockError("Cannot access the pin file.") }
    defer { close(fd) }
    guard flock(fd, LOCK_EX) == 0 else { throw DockError("Cannot lock the pin file.") }
    var pins = try readPins()
    let existing = pins.first { $0.key == key }
    let live = app?.bundleURL.map { AppRef(id:app?.bundleIdentifier ?? id, path:$0.path).launcher }
    guard let ref = existing ?? live else { throw DockError("The app is no longer running.") }
    pins.edit(action, ref:ref)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes, .sortedKeys]
    try encoder.encode(pins).write(to:state, options:.atomic)
}

// Discard stale entries after a restart. SID is StableBar's one-based
// NSScreen index. No global mouse monitor or screen recording is needed.
func enteredScreen() -> NSScreen? {
    guard let state else { return nil }
    let marker = state.deletingLastPathComponent().appendingPathComponent("ripple-dock/entered")
    guard let attrs = try? files.attributesOfItem(atPath: marker.path),
          attrs[.type] as? FileAttributeType == .typeRegular else { return nil }
    defer { _ = unlink(marker.path) }
    guard let date = attrs[.modificationDate] as? Date, abs(date.timeIntervalSinceNow) < 1,
          let raw = try? String(contentsOf: marker, encoding: .utf8), let sid = Int(raw),
          sid > 0, sid <= NSScreen.screens.count else { return nil }
    return NSScreen.screens[sid - 1]
}

final class Stream {
    private var lens: HoverPanel?
    var previous: Data?
    var pending: DispatchWorkItem?

    func publish() throws {
        let snapshot = try model().snapshot()
        var data = try JSONSerialization.data(withJSONObject:snapshot, options:[.sortedKeys, .withoutEscapingSlashes])
        guard data != previous else { return }
        if let rows = (snapshot["lists"] as? [String: [DockModel.Row]])?["strip"] {
            lens?.update(rows: rows)
        }
        previous = data
        data.append(10)
        try FileHandle.standardOutput.write(contentsOf:data)
    }

    func refresh() {
        do { try autoreleasepool { try publish() } }
        catch { fail(error) }
    }

    func schedule() {
        pending?.cancel()
        let job = DispatchWorkItem { [weak self] in self?.refresh() }
        pending = job
        DispatchQueue.main.asyncAfter(deadline:.now() + .milliseconds(55), execute:job)
    }

    func watch() throws {
        let size = HoverSize(env["DOCK_HOVER_SIZE"]).points
        if let screen = enteredScreen(), size > 22, env["STABLEBAR"] != nil {
            // Use the provider process so the overlay ends with this widget.
            _ = NSApplication.shared.setActivationPolicy(.accessory)
            lens = HoverPanel(screen: screen, size: size) { row in
                let task = Process()
                task.standardOutput = FileHandle.nullDevice
                if let row, let id = row["id"] {
                    let action = Action.click(toggle: env["DOCK_ACTIVE_CLICK"] != "Keep active",
                                              highlighted: row["tile"] == "current")
                    task.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
                    task.arguments = [action.rawValue, id]
                } else if let bar = env["STABLEBAR"] {
                    task.executableURL = URL(fileURLWithPath: bar)
                    task.arguments = ["--popup", "ripple-dock-menu"]
                }
                do { try task.run() } catch { NSLog("Ripple Dock: %@", error.localizedDescription) }
            }
        }
        let events = [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
                      NSWorkspace.didActivateApplicationNotification, NSWorkspace.didHideApplicationNotification,
                      NSWorkspace.didUnhideApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification,
                      NSWorkspace.didWakeNotification]
        for name in events {
            _ = workspace.notificationCenter.addObserver(forName:name, object:nil, queue:.main) { _ in self.schedule() }
        }
        _ = NotificationCenter.default.addObserver(forName:NSApplication.didChangeScreenParametersNotification,
                                                    object:nil, queue:.main) { _ in self.schedule() }
        // Some launchers switch their activation policy after launch without another notification.
        let timer = Timer.scheduledTimer(withTimeInterval:30, repeats:true) { _ in self.refresh() }
        timer.tolerance = 5
        try publish()
        if lens != nil { NSApplication.shared.run() }
        else { RunLoop.main.run() }
    }
}

func fail(_ error: Error) -> Never {
    FileHandle.standardError.write(Data("Ripple Dock • \(error.localizedDescription)\n".utf8))
    exit(1)
}

do {
    let args = CommandLine.arguments
    if args.count == 2 && args[1] == "watch" { try Stream().watch() }
    else if args.count == 2 && args[1] == "once" { try Stream().publish() }
    else if args.count == 3, let action = Action(rawValue:args[1]) { try perform(action,id:args[2]) }
    else { throw DockError("Usage: dock watch | once | show/hide/toggle/pin/unpin/left/right <bundle-id>") }
} catch { fail(error) }
