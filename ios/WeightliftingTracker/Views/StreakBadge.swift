import SwiftUI

/// A small bull's head, front on, and "Streak: X days", shown under the home greeting.
struct StreakBadge: View {
    let days: Int

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "flame.fill")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(.black)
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
        shape([(31, 30), (19, 29), (10, 22), (7, 12), (14, 16), (21, 21), (32, 23)]), // horn, base
        shape([(6, 10), (8, 0), (14, 5), (14, 14)]),                                // horn, tip
        shape([(23, 36), (9, 42), (2, 37), (9, 32), (24, 32)]),                     // ear
        shape([(25, 39), (37, 47), (40, 69), (35, 74), (27, 58)]),                  // cheek
    ]

    private static let middlePieces: [[CGPoint]] = [
        shape([(34, 23), (66, 23), (75, 36), (62, 44), (38, 44), (25, 36)]),            // brow
        shape([(44, 48), (56, 48), (57, 71), (43, 71)]),                                // nose
        shape([(34, 75), (66, 75), (71, 85), (63, 96), (37, 96), (29, 85)]),            // muzzle
        shape([(38, 82), (45, 84), (41, 90)]),                                          // nostril (hole)
        shape([(62, 82), (55, 84), (59, 90)]),                                          // nostril (hole)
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
