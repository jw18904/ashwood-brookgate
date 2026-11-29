import SwiftUI

/// How strongly a muscle is highlighted on the map.
enum MuscleHighlight {
    case none, secondary, primary
}

enum BodySide {
    case front, back
}

/// Front and back body outlines with a region for each muscle group.
/// With `onTap`, every region that belongs to a muscle group can be tapped (used to choose
/// what to train); without it, the map is display-only (used to show what an exercise works).
/// The map is visual only: screens that use it provide accessible alternatives.
struct MuscleMapView: View {
    let highlight: (Muscle) -> MuscleHighlight
    /// Overrides the highlight colours with a colour per muscle (e.g. readiness shading).
    var fill: ((Muscle) -> Color)? = nil
    var onTap: ((Muscle) -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            figure(.front, title: "Front")
            figure(.back, title: "Back")
        }
    }

    private func figure(_ side: BodySide, title: String) -> some View {
        VStack(spacing: 8) {
            BodyFigure(side: side, highlight: highlight, fill: fill, onTap: onTap)
                .aspectRatio(100.0 / 192.0, contentMode: .fit)
            Text(title)
                .appFont(.caption)
        }
        .frame(maxWidth: .infinity)
    }
}

enum MuscleMapStyle {
    /// Head, hands, knees and feet.
    static let body = Color.white.opacity(0.25)
    /// A muscle that isn't highlighted.
    static let muscle = Color.white.opacity(0.55)
    /// The main muscle worked: solid black.
    static let primary = Color.black
    /// Muscles that help: a lighter, see-through black.
    static let secondary = Color.black.opacity(0.4)

    static func fill(_ highlight: MuscleHighlight) -> Color {
        switch highlight {
        case .none: return muscle
        case .secondary: return secondary
        case .primary: return primary
        }
    }
}

private struct BodyFigure: View {
    let side: BodySide
    let highlight: (Muscle) -> MuscleHighlight
    let fill: ((Muscle) -> Color)?
    let onTap: ((Muscle) -> Void)?

    var body: some View {
        ZStack {
            UnitShape(path: MuscleMapGeometry.body(side))
                .fill(MuscleMapStyle.body)
                .accessibilityHidden(true)
            ForEach(MuscleMapGeometry.regions(side), id: \.muscle) { region in
                let shape = UnitShape(path: region.path)
                let level = highlight(region.muscle)
                let tappable = onTap != nil && region.muscle.group != nil
                shape
                    .fill(fill?(region.muscle) ?? MuscleMapStyle.fill(level))
                    .contentShape(shape)
                    .onTapGesture { onTap?(region.muscle) }
                    .allowsHitTesting(tappable)
                    .accessibilityHidden(true)
            }
        }
        .animation(.easeOut(duration: 0.15), value: MuscleMapGeometry.regions(side).map { highlight($0.muscle) })
    }
}

/// Draws a path defined in a 100 × 192 unit box, scaled to fill the frame.
private struct UnitShape: Shape {
    let path: Path

    func path(in rect: CGRect) -> Path {
        path.applying(CGAffineTransform(a: rect.width / 100, b: 0, c: 0, d: rect.height / 192,
                                        tx: rect.minX, ty: rect.minY))
    }
}

/// The figure's shapes, in a 100 × 192 unit box centred on x = 50.
/// Paired muscles are drawn on the left and mirrored to the right.
enum MuscleMapGeometry {
    struct Region {
        let muscle: Muscle
        let path: Path
    }

    static func body(_ side: BodySide) -> Path {
        var p = Path()
        p.addEllipse(in: CGRect(x: 42, y: 2, width: 16, height: 19))          // head
        p.addPath(rounded(45, 19, 10, 9, 3))                                  // neck
        p.addPath(pair(ellipse(cx: 23, cy: 92, rx: 3.6, ry: 5)))              // hands
        p.addPath(pair(rounded(39.5, 125.5, 8.5, 7, 3.5)))                    // knees
        p.addPath(pair(ellipse(cx: 43.5, cy: 183, rx: 5, ry: 3.4)))           // feet
        switch side {
        case .front:
            p.addPath(rounded(39, 80.5, 22, 11, 5))                           // hips
        case .back:
            p.addPath(pair(capsule(41.5, 165, 4.5, 15)))                      // achilles
        }
        return p
    }

    static func regions(_ side: BodySide) -> [Region] {
        switch side {
        case .front:
            return [
                Region(muscle: .traps, path: pair(polygon([(45.5, 25), (37, 31.2), (46, 31.2)]))),
                Region(muscle: .shoulders, path: pair(ellipse(cx: 32, cy: 37, rx: 6.8, ry: 7.4))),
                Region(muscle: .chest, path: pair(rounded(37.6, 31.6, 11.9, 15.2, 5))),
                Region(muscle: .biceps, path: pair(capsule(24.6, 43, 7.8, 19.5))),
                Region(muscle: .forearms, path: pair(capsule(20.4, 64.5, 8.2, 21.5))),
                Region(muscle: .core, path: rounded(39.2, 48.6, 21.6, 30.8, 7)),
                Region(muscle: .quads, path: pair(capsule(37.4, 93.5, 9.6, 31))),
                Region(muscle: .adductors, path: pair(capsule(47.3, 94, 2.5, 21))),
                Region(muscle: .calves, path: pair(capsule(39.8, 134.5, 7.8, 40))),
            ]
        case .back:
            return [
                Region(muscle: .back, path: pair(polygon([(38.2, 33), (49.6, 47), (49.6, 63.5),
                                                          (42.6, 64.5), (37.2, 49)]))),
                Region(muscle: .traps, path: polygon([(50, 23.5), (37.5, 31.6), (50, 46.5), (62.5, 31.6)])),
                Region(muscle: .shoulders, path: pair(ellipse(cx: 32, cy: 37, rx: 6.8, ry: 7.4))),
                Region(muscle: .triceps, path: pair(capsule(24.6, 43, 7.8, 19.5))),
                Region(muscle: .forearms, path: pair(capsule(20.4, 64.5, 8.2, 21.5))),
                Region(muscle: .lowerBack, path: rounded(41, 65.8, 18, 13.6, 5)),
                Region(muscle: .glutes, path: pair(rounded(38, 80.6, 11.6, 17.4, 6.5))),
                Region(muscle: .hamstrings, path: pair(capsule(38.2, 99.6, 10.8, 25.5))),
                Region(muscle: .calves, path: pair(capsule(39.2, 134.5, 9, 31))),
            ]
        }
    }

    // MARK: Shape helpers

    private static func capsule(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: min(w, h) / 2)
    }

    private static func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
    }

    private static func ellipse(cx: CGFloat, cy: CGFloat, rx: CGFloat, ry: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
    }

    private static func polygon(_ points: [(CGFloat, CGFloat)]) -> Path {
        var p = Path()
        p.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        p.closeSubpath()
        return p
    }

    /// The shape plus its mirror image across the centre line.
    private static func pair(_ p: Path) -> Path {
        var both = p
        both.addPath(p.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 100, ty: 0)))
        return both
    }
}

#Preview {
    MuscleMapView(highlight: { muscle in
        muscle == .chest ? .primary : [.triceps, .shoulders].contains(muscle) ? .secondary : .none
    })
    .padding()
    .background(Theme.background)
}
