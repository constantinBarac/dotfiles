import CoreGraphics
import Testing
@testable import HerdrIslandCore

struct IslandOutlineTests {
    @Test(arguments: [CGSize(width: 360, height: 32), CGSize(width: 420, height: 412)])
    func topCornersAreSquareAndBottomCornersAreRounded(size: CGSize) {
        let rect = CGRect(origin: .zero, size: size)
        let path = IslandOutline.path(in: rect, bottomRadius: size.height == 32 ? 13 : 22)
        #expect(path.contains(CGPoint(x: 1, y: 1)))
        #expect(path.contains(CGPoint(x: rect.maxX - 1, y: 1)))
        #expect(!path.contains(CGPoint(x: 1, y: rect.maxY - 1)))
        #expect(!path.contains(CGPoint(x: rect.maxX - 1, y: rect.maxY - 1)))
        #expect(path.contains(CGPoint(x: rect.midX, y: rect.maxY - 1)))
    }
}
