import Testing
import Foundation
import CoreGraphics
@testable import HerdrIslandCore

struct DisplayGeometryTests {
    @Test func testNotchUsesGlobalAuxiliaryGapAndTopAnchor() {
        let screen = ScreenGeometry(frame: CGRect(x: -1512, y: 100, width: 1512, height: 982), visibleFrame: CGRect(x: -1512, y: 100, width: 1512, height: 950), safeAreaTop: 32, topLeft: CGRect(x: -1512, y: 1050, width: 660, height: 32), topRight: CGRect(x: -660, y: 1050, width: 660, height: 32))
        let collapsed = DisplayGeometry.layout(screen: screen, expanded: false)
        #expect(collapsed.frame.maxY == 1082)
        #expect(collapsed.frame.midX == -756)
        #expect(collapsed.notchWidth == 192)
        #expect(collapsed.frame.width == 320)
        let expanded = DisplayGeometry.layout(screen: screen, expanded: true)
        #expect(expanded.frame.maxY == collapsed.frame.maxY)
        #expect(expanded.frame.midX == collapsed.frame.midX)
        #expect(expanded.frame.width == 420)
        let transition = IslandExpansionTransition(from: collapsed, to: expanded)
        let early = transition.geometry(elapsed: 0.04).frame
        #expect(early.midX == collapsed.frame.midX)
        #expect(early.maxY == collapsed.frame.maxY)
        #expect(early.minX < collapsed.frame.minX && early.maxX > collapsed.frame.maxX)
        #expect(early.minY < collapsed.frame.minY)
        let horizontalProgress = (early.width - collapsed.frame.width) / (expanded.frame.width - collapsed.frame.width)
        let verticalProgress = (early.height - collapsed.frame.height) / (expanded.frame.height - collapsed.frame.height)
        #expect(abs(horizontalProgress - verticalProgress) < 0.000001)
        #expect(screen.frame.contains(expanded.frame))
    }
    @Test func testUnnotchedScreenStartsAtPhysicalTopAndFitsNarrowScreen() {
        let screen = ScreenGeometry(frame: CGRect(x: 1920, y: -500, width: 280, height: 700), visibleFrame: CGRect(x: 1920, y: -500, width: 280, height: 676), safeAreaTop: 0)
        let collapsed = DisplayGeometry.layout(screen: screen, expanded: false)
        #expect(collapsed.frame.width == 168)
        let layout = DisplayGeometry.layout(screen: screen, expanded: true)
        #expect(collapsed.frame.maxY == screen.frame.maxY)
        #expect(layout.frame.maxY == screen.frame.maxY)
        #expect(layout.frame.width <= 280)
        #expect(screen.frame.contains(layout.frame))
        #expect(layout.notchWidth == 0)
    }
}
