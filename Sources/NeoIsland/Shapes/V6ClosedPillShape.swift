// Copied verbatim from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/V6ClosedPillShape.swift — GPL-3.0, see LICENSE.

import SwiftUI

/// v6 closed-island pill: flat top, rounded bottom. Corner radius defaults
/// to `height / 2` so the bottom is a full semicircle.
///
/// Renders as one continuous ink shape regardless of the underlying display:
/// on MacBook it extends past the physical notch (they merge visually since
/// both are black); on external displays it sits as a standalone pill.
struct V6ClosedPillShape: Shape {
    var cornerRadius: CGFloat?
    /// Concave "shoulders" where the island meets the top edge of the
    /// screen, curving into the notch like the opened island does.
    /// 0 keeps the flat top (external displays, icons).
    var shoulderRadius: CGFloat = 0

    /// Shoulder size of the closed island on a notched MacBook.
    static let notchShoulderRadius: CGFloat = 6

    func path(in rect: CGRect) -> Path {
        let s = max(0, min(shoulderRadius, rect.width / 4, rect.height / 3))
        let r = min(cornerRadius ?? rect.height / 2, (rect.width - 2 * s) / 2, rect.height - s)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        if s > 0 {
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX - s, y: rect.minY + s),
                control: CGPoint(x: rect.maxX - s, y: rect.minY)
            )
        }
        path.addLine(to: CGPoint(x: rect.maxX - s, y: rect.maxY - r))
        path.addArc(
            center: CGPoint(x: rect.maxX - s - r, y: rect.maxY - r),
            radius: r,
            startAngle: .degrees(0),
            endAngle: .degrees(90),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: rect.minX + s + r, y: rect.maxY))
        path.addArc(
            center: CGPoint(x: rect.minX + s + r, y: rect.maxY - r),
            radius: r,
            startAngle: .degrees(90),
            endAngle: .degrees(180),
            clockwise: false
        )
        if s > 0 {
            path.addLine(to: CGPoint(x: rect.minX + s, y: rect.minY + s))
            path.addQuadCurve(
                to: CGPoint(x: rect.minX, y: rect.minY),
                control: CGPoint(x: rect.minX + s, y: rect.minY)
            )
        }
        path.closeSubpath()
        return path
    }
}

enum V6Palette {
    static let ink = Color(red: 0x0d / 255.0, green: 0x0d / 255.0, blue: 0x0f / 255.0)
    static let paper = Color(red: 0xf1 / 255.0, green: 0xea / 255.0, blue: 0xd9 / 255.0)
}
