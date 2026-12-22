import Foundation
import CoreGraphics

enum TimerLayout {
    static let sidebarWidth: CGFloat = 199
    static let headerHeight: CGFloat = 44
    static let statusHeight: CGFloat = 25
    static let controlsHeight: CGFloat = 170
    static let dividerWidth: CGFloat = 1

    static func size(mini: Bool, sidebar: Bool) -> CGSize {
        if mini { return CGSize(width: 236, height: 100) }
        let extra = sidebar ? sidebarWidth + dividerWidth : 0
        return CGSize(width: 560 + extra, height: 500)
    }

    // All inputs are in AppKit screen coordinates. Leave room for the
    // rounded corners when the status item is near either screen edge.
    static func popover(size: CGSize, anchor: CGRect, visible: CGRect) -> (frame: CGRect, tip: CGFloat) {
        let centered = (anchor.midX - size.width / 2).rounded()
        let x = max(visible.minX + 6, min(centered, visible.maxX - size.width - 6))
        let top = min(visible.maxY, anchor.minY) - 2
        let y = max(visible.minY, top - size.height)
        let tip = min(size.width - 36, max(36, anchor.midX - x))
        return (CGRect(origin: CGPoint(x: x, y: y), size: size), tip)
    }

    // Keep the timer and controls in place when hiding the left pane.
    static func frame(from previous: CGRect, size: CGSize, savedOrigin: CGPoint?, screen: CGRect) -> CGRect {
        var origin = savedOrigin ?? CGPoint(x: previous.maxX - size.width, y: previous.maxY - size.height)
        origin.x = max(screen.minX, min(origin.x, screen.maxX - size.width))
        origin.y = max(screen.minY, min(origin.y, screen.maxY - size.height))
        return CGRect(origin: origin, size: size)
    }
}
