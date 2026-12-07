import CoreGraphics

public enum IslandOutline {
    /// SwiftUI's local coordinates place the top at minY and the bottom at maxY.
    public static func path(in rect: CGRect, bottomRadius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        guard !rect.isEmpty else { return path }
        let radius = max(0, min(bottomRadius, rect.width / 2, rect.height))
        guard radius > 0 else { path.addRect(rect); return path }
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.minY), radius: radius)
        path.closeSubpath()
        return path
    }
}
