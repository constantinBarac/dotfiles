import Foundation
import CoreGraphics

public struct RowFrame: Equatable, Sendable {
    public let token: CompletionToken
    public let frame: CGRect
    public init(token: CompletionToken, frame: CGRect) { self.token = token; self.frame = frame }
}
public enum VisibleRows {
    public static func tokens(rows: [RowFrame], viewport: CGRect, expanded: Bool) -> Set<CompletionToken> {
        guard expanded, viewport.width > 0, viewport.height > 0 else { return [] }
        return Set(rows.filter {
            $0.frame.width > 0 && $0.frame.height > 0 && $0.frame.origin.x.isFinite && $0.frame.origin.y.isFinite && $0.frame.width.isFinite && $0.frame.height.isFinite && viewport.contains($0.frame)
        }.map(\.token))
    }
}
