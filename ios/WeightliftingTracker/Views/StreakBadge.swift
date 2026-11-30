import SwiftUI

/// A small bull's head, front on, and "Streak: X days", shown under the home greeting.
struct StreakBadge: View {
    let days: Int

    var body: some View {
        HStack(spacing: 8) {
            BullHead()
                .fill(.black, style: FillStyle(eoFill: true))
                .frame(width: 22, height: 22)
            Text(Streak.label(days))
                .font(.custom(AppFont.main, size: 17, relativeTo: .headline))
                .foregroundStyle(Theme.mainText)
                .contentTransition(.numericText())
        }
        .padding(.leading, 10)
        .padding(.trailing, 14)
        .padding(.vertical, 7)
        .background(Capsule().fill(Theme.panel))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Streak.label(days))
    }
}

/// A bull's head facing forward, drawn like the Milo logo: flat angular facets with thin gaps
/// between them. Drawn on a 100 × 100 grid and scaled to fit; fill it with `eoFill` so the
/// nostrils show as holes in the muzzle.
struct BullHead: Shape {
    /// The left-hand pieces; the right-hand side is their mirror image.
    private static let leftPieces: [[CGPoint]] = [
        shape([(40, 29), (26, 28), (16, 22), (22, 15), (29, 21), (41, 22)]),   // horn, base
        shape([(14, 19), (8, 2), (15, 5), (20, 13)]),                          // horn, tip
        shape([(32, 34), (15, 41), (6, 35), (17, 30), (34, 30)]),              // ear
        shape([(35, 32), (38, 43), (43, 50), (43, 66), (40, 73), (35, 55)]),   // cheek
    ]

    private static let middlePieces: [[CGPoint]] = [
        shape([(38, 25), (62, 25), (59, 40), (54, 48), (55, 68), (50, 73), (45, 68), (46, 48), (41, 40)]), // brow and nose
        shape([(38, 77), (62, 77), (66, 87), (57, 96), (43, 96), (34, 87)]),                             // muzzle
        shape([(42, 84), (47, 86), (44, 90)]),                                                            // nostril (hole)
        shape([(58, 84), (53, 86), (56, 90)]),                                                            // nostril (hole)
    ]

    private static func shape(_ points: [(CGFloat, CGFloat)]) -> [CGPoint] {
        points.map { CGPoint(x: $0.0, y: $0.1) }
    }

    private static let pieces: [[CGPoint]] =
        leftPieces + leftPieces.map { $0.map { CGPoint(x: 100 - $0.x, y: $0.y) } } + middlePieces

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let scale = side / 100
        let origin = CGPoint(x: rect.midX - side / 2, y: rect.midY - side / 2)
        var path = Path()
        for piece in Self.pieces {
            path.addLines(piece.map { CGPoint(x: origin.x + $0.x * scale, y: origin.y + $0.y * scale) })
            path.closeSubpath()
        }
        return path
    }
}

#Preview {
    StreakBadge(days: 4)
        .padding()
        .background(Theme.background)
}
