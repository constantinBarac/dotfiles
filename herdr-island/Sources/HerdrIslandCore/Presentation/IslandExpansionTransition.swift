import Foundation
import CoreGraphics

/// Samples a reversible resize while anchoring the surface to its top edge.
public struct IslandExpansionTransition: Sendable {
    private let source: IslandGeometry
    private let target: IslandGeometry
    private let duration: TimeInterval

    public init(from source: IslandGeometry, to target: IslandGeometry, reduceMotion: Bool = false) {
        self.source = source
        self.target = target
        duration = reduceMotion ? 0 : 0.22
    }

    public func isComplete(elapsed: TimeInterval) -> Bool {
        duration == 0 || elapsed >= duration
    }

    public func geometry(elapsed: TimeInterval) -> IslandGeometry {
        if isComplete(elapsed: elapsed) { return target }
        if elapsed <= 0 { return source }
        let progress = CGFloat(min(1, max(0, elapsed / duration)))
        let eased = progress * progress * (3 - 2 * progress)
        func blend(_ from: CGFloat, _ to: CGFloat) -> CGFloat { from + (to - from) * eased }
        let height = blend(source.frame.height, target.frame.height)
        let top = blend(source.frame.maxY, target.frame.maxY)
        let width = blend(source.frame.width, target.frame.width)
        let center = blend(source.frame.midX, target.frame.midX)
        return IslandGeometry(
            frame: CGRect(x: center - width / 2, y: top - height, width: width, height: height),
            notchWidth: target.notchWidth,
            headerHeight: target.headerHeight
        )
    }
}
