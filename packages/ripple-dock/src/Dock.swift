import Foundation

struct AppRef: Codable, Equatable {
    let id: String
    let path: String
    var key: String { id.lowercased() }

    // Some launchers run a private bundle without an .app extension. StableBar
    // then treats the directory as an image file and draws an empty slot.
    var launcher: AppRef {
        guard !path.lowercased().hasSuffix(".app") else { return self }
        let name = URL(fileURLWithPath: path).lastPathComponent
        let candidate = "/Applications/\(name).app"
        guard Bundle(path: candidate)?.bundleIdentifier?.lowercased() == key else { return self }
        return AppRef(id: id, path: candidate)
    }
}

struct Item {
    let ref: AppRef
    let name: String
    var running = false
    var hidden = false
    var key: String { ref.key }
}

struct DockError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

enum Action: String {
    case toggle, show, hide, pin, unpin, left, right

    static func click(toggle: Bool, highlighted: Bool) -> Action {
        guard toggle else { return .show }
        // The bar can briefly take focus between mouse down and command execution.
        return highlighted ? .hide : .toggle
    }

    func wantsHide(isFront: Bool, isHidden: Bool) -> Bool {
        self == .hide || (self == .toggle && isFront && !isHidden)
    }

    // The only variable argument is a quoted identifier. Paths and names never go to zsh.
    func command(_ ref: AppRef) -> String {
        let quoted = ref.id.replacingOccurrences(of: "'", with: "'\\''")
        return "exec /bin/bash \"$PACKAGE_DIR/scripts/dock.sh\" \(rawValue) '\(quoted)'"
    }
}

extension Array where Element == AppRef {
    func unique() -> [AppRef] {
        var seen = Set<String>()
        return filter { !$0.id.isEmpty && seen.insert($0.key).inserted }
    }

    mutating func edit(_ action: Action, ref: AppRef) {
        let index = firstIndex { $0.key == ref.key }
        switch action {
        case .pin:
            if index == nil { append(ref) }
        case .unpin:
            if let index { remove(at: index) }
        case .left:
            if let index, index > 0 { swapAt(index, index - 1) }
        case .right:
            if let index, index + 1 < count { swapAt(index, index + 1) }
        case .show, .toggle, .hide: break
        }
    }
}

// AppKit may return false while a hide request is already in flight. Only an
// observed state change is success. Never send an Open event on this path.
func hideAndConfirm(done: () -> Bool, request: () -> Void, wait: (TimeInterval) -> Void) -> Bool {
    for timeout in [0.14, 0.30] {
        if done() { return true }
        request()
        wait(timeout)
    }
    return done()
}

struct HoverSize {
    let points: Int
    init(_ setting: String?) {
        if setting == "Off" { points = 22 }
        else if let raw = setting, let n = Int(raw), (23...60).contains(n) { points = n }
        else { points = 27 }
    }
}

struct DockModel {
    let pins: [Item]
    let running: [Item]    // Oldest launch first. A focus change should not reorder the strip.
    let active: String?
    let toggle: Bool
    let limit: Int
    var hover = HoverSize(nil)

    static func capacity(width: Int, requested: Int) -> Int {
        // Reserve space for the widgets on either side of the strip.
        let flank = min(380, width * 3 / 10)
        return max(1, min(24, requested, (width - 2 * flank - 50) / 30))
    }

    private static let cyan = ["light": "#05798C", "dark": "#80DEF0"]
    static let styles: [String: [String: Any]] = [
        "current": ["background": ["light": "#087D9221", "dark": "#80DEF026"]],
        "launched": ["opacity": 1],
        "sleeping": ["opacity": 0.82],
        "inactive": ["opacity": 0.63],
        "activeMark": ["width": 14, "accent": cyan],
        "openMark": ["width": 6, "accent": ["light": "#527284", "dark": "#8EAABA"]],
        "hiddenMark": ["width": 4, "accent": ["light": "#527284", "dark": "#8EAABA"]],
        "blank": ["width": 6, "accent": "#00000000", "opacity": 0],
        "activeText": ["foreground": cyan, "fontWeight": "semibold"],
        "normalText": ["opacity": 0.9]
    ]

    typealias Row = [String:String]
    func snapshot() -> [String:Any] {
        var seen = Set<String>()
        let fixed = pins.filter { seen.insert($0.key).inserted }
        let others = running.filter { seen.insert($0.key).inserted }
        let apps = fixed + others
        let front = active?.lowercased()
        var indices = Array(apps.indices.prefix(max(1, limit)))
        if let index = apps.firstIndex(where: { $0.key == front }), index >= indices.count {
            indices[indices.count - 1] = index
        }

        var menu = [Row]()
        var strip = [Row]()
        var separated = false
        for (i, item) in apps.enumerated() {
            let pinned = i < fixed.count
            let current = item.key == front && !item.hidden && item.running
            let ref = item.ref
            let state: (tile: String, mark: String, label: String)
            if current { state = ("current", "activeMark", "Front") }
            else if item.hidden { state = ("sleeping", "hiddenMark", "Hidden") }
            else if item.running { state = ("launched", "openMark", "Open") }
            else { state = ("inactive", "blank", "Closed") }

            var row = ["id":ref.id, "path":ref.path, "name":item.name,
                       "status":state.label, "statusStyle":current ? "activeText" : "normalText",
                       "pinIcon":pinned ? "pin.fill" : "pin",
                       "pinAction":(pinned ? Action.unpin : .pin).command(ref)]
            if pinned && i > 0 { row["left"] = Action.left.command(ref) }
            if pinned && i + 1 < fixed.count { row["right"] = Action.right.command(ref) }
            menu.append(row)

            if indices.contains(i) {
                var tile = ["id":ref.id, "path":ref.path, "tile":state.tile, "marker":state.mark,
                            "activate":Action.click(toggle: toggle, highlighted: current).command(ref)]
                if !pinned && !separated && !strip.isEmpty {
                    tile["separator"] = "1"
                    separated = true
                }
                strip.append(tile)
            }
        }
        let count = apps.filter(\.running).count
        let extra = apps.count - strip.count
        return [
            "text": "", "values": ["line": 1.0, "hoverSize": hover.points], "styles": Self.styles,
            "fields": ["summary":"\(count) open · \(fixed.count) pinned",
                       "dots":extra == 0 ? "1" : "", "extra":extra == 0 ? "" : "+\(extra)"],
            "lists": ["strip":strip, "apps":menu]
        ]
    }
}
