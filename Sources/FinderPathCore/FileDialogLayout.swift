import Foundation
import CoreGraphics

public enum FileDialogLayout {
    /// Find a free interval on the action row, including layouts with an
    /// Options/New Folder button. Coordinates are in the same AX screen space.
    public static func pathField(panel: CGRect, contentLeft: CGFloat, cancel: CGRect, controls: [CGRect]) -> CGRect? {
        let y = cancel.midY - 14
        let left = max(contentLeft, panel.minX + 8)
        let right = min(cancel.minX - 14, panel.maxX - 8)
        guard right > left else { return nil }
        var intervals: [(CGFloat, CGFloat)] = [(left, right)]
        for control in controls where control.width > 0 && control.height > 0 && control.maxY > y-1 && control.minY < y+29 {
            let start = control.minX - 12
            let end = control.maxX + 12
            intervals = intervals.flatMap { lower, upper -> [(CGFloat, CGFloat)] in
                guard start < upper && end > lower else { return [(lower, upper)] }
                var remaining: [(CGFloat, CGFloat)] = []
                if start > lower { remaining.append((lower, min(start, upper))) }
                if end < upper { remaining.append((max(end, lower), upper)) }
                return remaining
            }
        }
        guard let best = intervals.max(by: { $0.1-$0.0 < $1.1-$1.0 }), best.1-best.0 >= 220 else { return nil }
        let frame = CGRect(x:best.0,y:y,width:best.1-best.0,height:28)
        return panel.insetBy(dx:8,dy:8).contains(frame) ? frame : nil
    }
}
