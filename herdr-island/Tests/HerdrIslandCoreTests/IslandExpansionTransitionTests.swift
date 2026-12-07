import Testing
import Foundation
import CoreGraphics
@testable import HerdrIslandCore

struct IslandExpansionTransitionTests {
    private let collapsed = IslandGeometry(frame: CGRect(x: 100, y: 968, width: 360, height: 32), notchWidth: 184, headerHeight: 32)
    private let expanded = IslandGeometry(frame: CGRect(x: 70, y: 588, width: 420, height: 412), notchWidth: 184, headerHeight: 32)

    @Test func testGrowsDownFromFixedTopAndReachesTargetAt220Milliseconds() {
        let transition = IslandExpansionTransition(from: collapsed, to: expanded)
        #expect(transition.geometry(elapsed: 0).frame == collapsed.frame)
        let halfway = transition.geometry(elapsed: 0.11).frame
        #expect(halfway.maxY == 1000)
        #expect(halfway.height == 222)
        #expect(halfway.midX == 280)
        #expect(halfway.minY < collapsed.frame.minY)
        #expect(transition.geometry(elapsed: 0.22).frame == expanded.frame)
        #expect(transition.geometry(elapsed: 1).frame == expanded.frame)
    }
    @Test func testCollapseAndInterruptedReversalStartAtCurrentGeometry() {
        let growing = IslandExpansionTransition(from: collapsed, to: expanded)
        let current = growing.geometry(elapsed: 0.07)
        let shrinking = IslandExpansionTransition(from: current, to: collapsed)
        #expect(shrinking.geometry(elapsed: 0).frame == current.frame)
        #expect(shrinking.geometry(elapsed: 0.11).frame.height < current.frame.height)
        #expect(shrinking.geometry(elapsed: 0.11).frame.maxY == 1000)
        #expect(shrinking.geometry(elapsed: 0.22).frame == collapsed.frame)
    }
    @Test func testReducedMotionIsImmediateAndNegativeTimeClampsToStart() {
        let reduced = IslandExpansionTransition(from: collapsed, to: expanded, reduceMotion: true)
        #expect(reduced.geometry(elapsed: 0).frame == expanded.frame)
        #expect(reduced.isComplete(elapsed: 0))
        let animated = IslandExpansionTransition(from: collapsed, to: expanded)
        #expect(animated.geometry(elapsed: -1).frame == collapsed.frame)
        #expect(!animated.isComplete(elapsed: 0.1))
        #expect(animated.isComplete(elapsed: 0.22))
    }
}
