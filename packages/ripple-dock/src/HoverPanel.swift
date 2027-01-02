import AppKit

private final class LensPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private final class StripView: NSView {
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    var rows: [DockModel.Row] = []
    var images: [NSImage] = []
    var strip = DockStrip(bar: .zero, count: 0, separator: nil)
    var frames: [CGRect] = []
    var onClick: ((Int?) -> Void)?
    private var pressed: Int?

    override func mouseDown(with event: NSEvent) {
        pressed = strip.hit(convert(event.locationInWindow, from: nil), frames: frames)
    }
    override func mouseUp(with event: NSEvent) {
        defer { pressed = nil }
        guard let pressed, pressed == strip.hit(convert(event.locationInWindow, from: nil), frames: frames) else { return }
        onClick?(pressed)
    }
    override func rightMouseDown(with event: NSEvent) { onClick?(nil) }

    override func draw(_ dirtyRect: NSRect) {
        guard let first = frames.first, let last = frames.last, images.count == frames.count else { return }
        NSGraphicsContext.current?.imageInterpolation = .high
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        // Cover the resting images on this display alone. The part below the
        // bar is transparent except for the icons and their running marks.
        let plate = NSRect(x: first.minX - 5, y: first.minY - 2,
                           width: last.maxX - first.minX + 10, height: 29)
        let shape = NSBezierPath(roundedRect: plate, xRadius: 7, yRadius: 7)
        let surface = dark ? NSColor(srgbRed: 0.16, green: 0.18, blue: 0.22, alpha: 1)
                           : NSColor(srgbRed: 0.91, green: 0.93, blue: 0.96, alpha: 1)
        surface.setFill()
        shape.fill()
        NSColor.labelColor.withAlphaComponent(0.11).setStroke()
        shape.lineWidth = 0.5
        shape.stroke()

        for (i, f) in frames.enumerated() {
            let row = rows[i]
            if i > 0, row["separator"] != nil {
                let x = (frames[i - 1].maxX + f.minX) / 2
                NSColor.secondaryLabelColor.withAlphaComponent(0.4).setFill()
                NSRect(x: x - 0.5, y: f.minY + 4, width: 1, height: 14).fill()
            }
            let current = row["tile"] == "current"
            if current {
                NSColor.systemTeal.withAlphaComponent(0.15).setFill()
                NSBezierPath(roundedRect: f.insetBy(dx: -2, dy: -1), xRadius: 6, yRadius: 6).fill()
            }
            let opacity: CGFloat = row["tile"] == "inactive" ? 0.68 : row["tile"] == "sleeping" ? 0.83 : 1
            NSGraphicsContext.saveGraphicsState()
            if f.width > 25 {
                let shadow = NSShadow()
                shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
                shadow.shadowBlurRadius = 3
                shadow.shadowOffset = NSSize(width: 0, height: -1)
                shadow.set()
            }
            images[i].draw(in: f, from: .zero, operation: .sourceOver, fraction: opacity, respectFlipped: true, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
            if row["marker"] != "blank" {
                let width: CGFloat = current ? 14 : row["marker"] == "hiddenMark" ? 4 : 6
                let mark = NSRect(x: f.midX - width / 2, y: f.maxY + 0.5, width: width, height: 2)
                (current ? NSColor.systemTeal : NSColor.systemGray).setFill()
                NSBezierPath(roundedRect: mark, xRadius: 1, yRadius: 1).fill()
            }
        }
    }
}

final class HoverPanel {
    private let panel = LensPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                  backing: .buffered, defer: false)
    private let view = StripView()
    private let display: NSScreen
    private let size: CGFloat
    private var timer: Timer?
    private var nextProbe: TimeInterval = 0
    private var probing = false
    private var visibleBar: CGRect?
    private var activeBar: CGRect?
    private var progress: CGFloat = 0
    private var lastX: CGFloat = 0
    private var lastFrame: TimeInterval = 0
    private let entryDeadline = ProcessInfo.processInfo.systemUptime + 0.6
    private var onSelect: (DockModel.Row?) -> Void

    init(screen: NSScreen, size: Int, onSelect: @escaping (DockModel.Row?) -> Void) {
        self.display = screen
        self.size = CGFloat(size)
        self.onSelect = onSelect
        panel.title = "Ripple Dock"
        panel.contentView = view
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        view.onClick = { [weak self] index in
            guard let self else { return }
            if index == nil {
                self.close()
            }
            if let index, !self.view.rows.indices.contains(index) { return }
            self.onSelect(index.map { self.view.rows[$0] })
        }
        setTimer(active: false)
    }

    func update(rows: [DockModel.Row]) {
        guard rows != view.rows else { return }
        if rows.map({ $0["path"] }) != view.rows.map({ $0["path"] }) ||
            rows.map({ $0["separator"] }) != view.rows.map({ $0["separator"] }) {
            close()
            view.images = rows.map { NSWorkspace.shared.icon(forFile: $0["path"] ?? "") }
        }
        view.rows = rows
        view.needsDisplay = true
    }

    private func setTimer(active: Bool) {
        timer?.invalidate()
        let interval: TimeInterval = active ? 1.0 / 60 : 1.0 / 20
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = interval * 0.1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func close() {
        guard activeBar != nil else { return }
        panel.ignoresMouseEvents = true
        panel.orderOut(nil)
        activeBar = nil
        progress = 0
        view.frames = []
        timer?.invalidate()
        timer = nil
    }

    // Read just window metadata near the bar. A hidden or off-Space bar
    // should never create an invisible launcher over another application.
    private func locateBar(on screen: CGRect, now: TimeInterval) {
        guard !probing, now >= nextProbe else { return }
        probing = true
        nextProbe = now + 0.20
        let pids = Set(NSRunningApplication.runningApplications(withBundleIdentifier: "org.stablebar.app")
            .map(\.processIdentifier))
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] ?? []
            let match = windows.lazy.compactMap { info -> CGRect? in
                guard let owner = info[kCGWindowOwnerPID as String] as? Int32, pids.contains(owner),
                      (info[kCGWindowAlpha as String] as? Double ?? 1) > 0.1,
                      let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                      let f = CGRect(dictionaryRepresentation: bounds),
                      (16...96).contains(f.height), f.width >= screen.width * 0.90,
                      abs(f.midX - screen.midX) < 4, abs(f.minY - screen.minY) < 64,
                      f.minY >= screen.minY - 1 else { return nil }
                return f
            }.first
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.probing = false
                guard self.timer != nil else { return }
                self.visibleBar = match
                if match != self.activeBar { self.close() }
                if match != nil { self.tick() }
            }
        }
    }

    private func tick() {
        let location = NSEvent.mouseLocation
        if activeBar == nil && (view.rows.isEmpty || ProcessInfo.processInfo.systemUptime > entryDeadline) {
            timer?.invalidate()
            timer = nil
            return
        }
        let screens = NSScreen.screens
        guard let top = screens.first?.frame.maxY,
              screens.contains(display), display.frame.contains(location) else { close(); return }
        let point = CGPoint(x: location.x, y: top - location.y)
        var screen = display.frame
        screen.origin.y = top - display.frame.maxY
        let reach = CGFloat(view.rows.count * 15 + 110)
        guard point.y < screen.minY + 140, abs(point.x - screen.midX) < reach else {
            visibleBar = nil
            nextProbe = 0
            close()
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        let separator = view.rows.firstIndex { $0["separator"] != nil }
        locateBar(on: screen, now: now)
        guard let bar = visibleBar, screen.contains(CGPoint(x: bar.midX, y: bar.midY)) else { close(); return }
        let window = CGRect(x: max(screen.minX, floor(bar.midX - reach)), y: bar.minY,
                            width: min(screen.width, ceil(reach * 2)), height: bar.height + size + 6)
        let local = CGPoint(x: point.x - window.minX, y: point.y - window.minY)
        let strip = DockStrip(bar: bar.offsetBy(dx: -window.minX, dy: -window.minY),
                              count: view.rows.count, separator: separator)
        let entering = strip.canStart(at: local)
        let inside = entering || (activeBar == bar && strip.hit(local, frames: view.frames) != nil)
        if NSEvent.modifierFlags.contains(.command) { close(); return }
        if activeBar == nil {
            guard entering, NSEvent.pressedMouseButtons == 0 else { return }
            activeBar = bar
            view.strip = strip
            panel.setFrame(NSRect(x: window.minX, y: top - window.maxY, width: window.width, height: window.height),
                           display: false)
            setTimer(active: true)
            lastFrame = now - 1.0 / 60
        }
        panel.ignoresMouseEvents = !inside
        let elapsed = min(0.1, max(0, now - lastFrame))
        lastFrame = now
        let target: CGFloat = inside ? 1 : 0
        if progress == target && lastX == local.x && inside { return }
        progress += (target - progress) * (1 - exp(-elapsed * 35))
        if abs(progress - target) < 0.01 || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            progress = target
        }
        if progress == 0 { close(); return }
        if inside { lastX = local.x }
        view.frames = Magnification.frames(base: strip.base, mouseX: lastX, maxSize: size,
                                            bounds: view.bounds, progress: progress)
        view.needsDisplay = true
        if !panel.isVisible { panel.orderFrontRegardless() }
    }
}
