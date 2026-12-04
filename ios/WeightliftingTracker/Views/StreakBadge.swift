import SwiftUI

/// A small bull's head, front on, and "Streak: X days", shown under the home greeting.
struct StreakBadge: View {
    let days: Int

    var body: some View {
        HStack(spacing: 8) {
            MiloFlame()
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


/// A flame drawn like the Milo logo: a black flame with its inner flame cut out and three straight
/// gaps running from the core to the edge. The gaps and core are see-through, so whatever is behind
/// shows through them, as between the logo's shapes. Drawn on a 100 x 100 grid and scaled to fit.
struct MiloFlame: View {
    /// One tall tip leaning a little right, and a smaller tongue on the left.
    private static let outline: [(Double, Double)] = [
        (57, 0), (67, 17), (79, 33), (88, 51), (89, 69), (82, 85), (68, 96), (50, 100),
        (32, 96), (19, 85), (12, 70), (13, 54), (19, 38), (28, 24), (32, 41), (39, 31),
        (46, 19), (51, 10),
    ]
    /// The inner flame, cut out.
    private static let core: [(Double, Double)] = [
        (53, 46), (62, 60), (66, 74), (61, 86), (50, 90), (39, 86), (35, 74), (41, 61),
    ]
    /// Gaps from the core out through the edge.
    private static let gaps: [[(Double, Double)]] = [
        [(53, 47), (70, 10)], [(63, 64), (100, 52)], [(38, 70), (0, 58)],
    ]
    /// Gap width, in grid units.
    private static let gapWidth = 4.5

    var color: Color = .black

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 100
            let dx = (size.width - 100 * scale) / 2
            let dy = (size.height - 100 * scale) / 2
            func point(_ p: (Double, Double)) -> CGPoint { CGPoint(x: dx + p.0 * scale, y: dy + p.1 * scale) }
            func shape(_ points: [(Double, Double)]) -> Path {
                var path = Path()
                path.addLines(points.map(point))
                path.closeSubpath()
                return path
            }
            context.fill(shape(Self.outline), with: .color(color))
            // Cut the core and the gaps out of the flame.
            context.blendMode = .destinationOut
            context.fill(shape(Self.core), with: .color(.black))
            var cuts = Path()
            for gap in Self.gaps { cuts.addLines(gap.map(point)) }
            context.stroke(cuts, with: .color(.black), style: StrokeStyle(lineWidth: Self.gapWidth * scale, lineCap: .butt))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
