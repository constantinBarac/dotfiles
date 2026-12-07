// Run with `swift scripts/check-collapse.swift` against a running Herdr Island app.
import CoreGraphics
import Foundation

let launcher = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .appendingPathComponent("raycast/herdr-island-picker.sh")
func panelFrames() -> [CGWindowID: CGRect] {
    let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
    return Dictionary(uniqueKeysWithValues: windows.compactMap { window -> (CGWindowID, CGRect)? in
        guard let owner = window[kCGWindowOwnerName as String] as? String,
              owner.replacingOccurrences(of: " ", with: "") == "HerdrIsland",
              let id = window[kCGWindowNumber as String] as? CGWindowID,
              let bounds = window[kCGWindowBounds as String] as? NSDictionary,
              let frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
        return (id, frame)
    })
}
func toggle() throws {
    let process = Process()
    process.executableURL = launcher
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { exit(2) }
}
func fail(_ message: String) -> Never {
    print(message); exit(1)
}
if panelFrames().values.contains(where: { $0.height > 100 }) {
    try toggle()
    Thread.sleep(forTimeInterval: 0.6)
}
for _ in 0..<3 {
    try toggle()
    Thread.sleep(forTimeInterval: 0.45)
    guard let (id, expanded) = panelFrames().first(where: { $0.value.height > 100 }) else { fail("Picker did not stay open; keep the pointer away from the island.") }
    var frames = [expanded]
    try toggle()
    let deadline = ProcessInfo.processInfo.systemUptime + 0.5
    while ProcessInfo.processInfo.systemUptime < deadline {
        if let next = panelFrames()[id], next != frames.last { frames.append(next) }
        Thread.sleep(forTimeInterval: 0.003)
    }
    guard let collapsed = frames.last, collapsed.height < 100 else { fail("Picker did not collapse.") }
    print(frames.map { "\(Int($0.width))×\(Int($0.height))" }.joined(separator: " → "))
    guard frames.count >= 4 else { fail("Not enough animation samples; turn off Reduce Motion for this check.") }
    guard frames.allSatisfy({ $0.width >= collapsed.width - 1 }),
          zip(frames, frames.dropFirst()).allSatisfy({ $0.width + 1 >= $1.width && $0.height + 1 >= $1.height }) else {
        fail("Collapse reversed direction or dipped below the final width.")
    }
    let widthDelta = expanded.width - collapsed.width
    let heightDelta = expanded.height - collapsed.height
    if widthDelta >= 10 {
        guard frames.allSatisfy({ frame in
            let expectedWidth = collapsed.width + widthDelta * (frame.height - collapsed.height) / heightDelta
            return abs(frame.width - expectedWidth) <= 2 && abs(frame.midX - collapsed.midX) <= 1 && abs(frame.minY - collapsed.minY) <= 1
        }) else { fail("The side and bottom edges did not move together around the top center.") }
    }
}
