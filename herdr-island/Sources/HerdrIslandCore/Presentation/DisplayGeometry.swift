import Foundation
import CoreGraphics

public struct ScreenGeometry: Sendable {
    public let frame: CGRect
    public let visibleFrame: CGRect
    public let safeAreaTop: CGFloat
    public let topLeft: CGRect?
    public let topRight: CGRect?
    public init(frame: CGRect, visibleFrame: CGRect, safeAreaTop: CGFloat, topLeft: CGRect? = nil, topRight: CGRect? = nil) {
        self.frame = frame; self.visibleFrame = visibleFrame; self.safeAreaTop = safeAreaTop; self.topLeft = topLeft; self.topRight = topRight
    }
}
public struct IslandGeometry: Sendable {
    public let frame: CGRect
    public let notchWidth: CGFloat
    public let headerHeight: CGFloat
}
public enum DisplayGeometry {
    public static func layout(screen: ScreenGeometry, expanded: Bool) -> IslandGeometry {
        var notch: CGFloat = 0, center = screen.frame.midX
        if screen.safeAreaTop > 0, let left = screen.topLeft, let right = screen.topRight, right.minX > left.maxX {
            notch = right.minX - left.maxX; center = (right.minX + left.maxX) / 2
        }
        let top = screen.frame.maxY
        let header = notch > 0 ? max(28, screen.safeAreaTop) : 30
        let availableWidth = max(1, screen.frame.width - 16)
        let collapsedWidth = notch > 0 ? notch + 128 : 168
        let width = min(availableWidth, expanded ? max(420, notch + 176) : collapsedWidth)
        let height = min(expanded ? header + 380 : header, max(1, top - screen.frame.minY - 8))
        let x = min(max(center - width / 2, screen.frame.minX + 8), screen.frame.maxX - width - 8)
        return IslandGeometry(frame: CGRect(x: x, y: top - height, width: width, height: height), notchWidth: notch, headerHeight: header)
    }
}
