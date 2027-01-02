import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

enum Magnification {
    /// Ordered square icon frames in top-down coordinates. Supply the resting
    /// frames on every update, even while the enlarged icons are moving.
    static func frames(base: [CGRect], mouseX: CGFloat, maxSize: CGFloat,
                       bounds: CGRect, progress: CGFloat = 1) -> [CGRect] {
        guard let first = base.first, let last = base.last, mouseX.isFinite,
              progress > 0, maxSize > first.width else { return base }

        // Use a fractional slot so the separator doesn't break the falloff.
        let right = base.firstIndex { $0.midX >= mouseX } ?? base.count - 1
        let left = max(0, right - 1)
        let pitch = base[right].midX - base[left].midX
        let fraction = pitch > 0 ? min(1, (mouseX - base[left].midX) / pitch) : 0
        let focus = CGFloat(left) + fraction
        let growth = base.indices.map { i -> CGFloat in
            let distance = abs(CGFloat(i) - focus)
            guard distance < 2.5 else { return 0 }
            let size = min(maxSize, bounds.maxY - base[i].minY)
            return max(0, size - base[i].width) * (1 + cos(.pi * distance / 2.5)) / 2
        }

        // Keep every gap, including the separator. Limit growth as a group
        // only when the strip would otherwise exceed the available width.
        let extra = growth.reduce(0, +)
        let space = bounds.width - (last.maxX - first.minX)
        guard extra > 0, space > 0 else { return base }
        let scale = min(1, progress) * min(1, space / extra)
        var result = base
        var added: CGFloat = 0
        for i in result.indices {
            let delta = growth[i] * scale
            result[i].origin.x += added
            result[i].size.width += delta
            result[i].size.height += delta
            added += delta
        }

        // Anchor the same fractional slot under the pointer. Interpolating
        // offsets avoids a jump whenever the nearest icon changes.
        let a = base[left].midX - result[left].midX
        let b = base[right].midX - result[right].midX
        let shift = min(bounds.maxX - last.maxX - added,
                        max(bounds.minX - first.minX, a + (b - a) * fraction))
        for i in result.indices { result[i].origin.x += shift }
        return result
    }
}

/// The bar's horizontal list uses 28 pt tiles, 2 pt gaps and a 9 pt separator.
/// Keep these anchors independent of the moving artwork.
struct DockStrip {
    let base: [CGRect]
    let bar: CGRect

    init(bar: CGRect, count: Int, separator: Int?) {
        self.bar = bar
        let width = CGFloat(count * 30 - 2 + (separator == nil ? 0 : 9))
        let start = bar.midX - width / 2 + 3
        base = (0..<count).map { i in
            let x = start + CGFloat(i * 30 + (i >= (separator ?? count) ? 9 : 0))
            return CGRect(x: x, y: bar.midY - 12, width: 22, height: 22)
        }
    }

    func canStart(at point: CGPoint) -> Bool {
        guard let first = base.first, let last = base.last else { return false }
        return bar.contains(point) && point.x >= first.minX - 3 && point.x < last.maxX + 3
    }

    func hit(_ point: CGPoint, frames: [CGRect]) -> Int? {
        guard frames.count == base.count, point.y >= bar.minY else { return nil }
        // Include the bar above each image, and only its own extension below.
        return frames.indices.first { i in
            let f = frames[i]
            return point.x >= f.minX - 4 && point.x < f.maxX + 4 &&
                   point.y < max(bar.maxY, f.maxY + 4)
        }
    }
}
