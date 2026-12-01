import SwiftUI

/// The Milo figure, drawn from the logo's own shapes. An Easter egg: tap him and he turns
/// round in 3D to show his back, and stays that way (everywhere) until he's tapped again.
struct MiloLogo: View {
    @AppStorage("miloFacingAway") private var facingAway = false
    /// Grows by 180° with every tap, so he always turns the same way.
    @State private var angle: Double?

    var body: some View {
        let shown = angle ?? (facingAway ? 180 : 0)
        ZStack {
            MiloFigure(side: .front)
                .modifier(TurningSide(angle: shown, isBack: false))
            MiloFigure(side: .back)
                .modifier(TurningSide(angle: shown, isBack: true))
        }
        .contentShape(Rectangle())
        .onTapGesture {
            let start = angle ?? (facingAway ? 180 : 0)
            facingAway.toggle()
            withAnimation(.spring(response: 0.8, dampingFraction: 0.78)) { angle = start + 180 }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: facingAway)
        .accessibilityElement()
        .accessibilityLabel("Milo")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(facingAway ? "Turns Milo back round" : "Turns Milo round")
    }
}

/// Shows one side of the figure while it faces the viewer: the front from -90° to 90°, the
/// back otherwise (the back is drawn already turned, so it's rotated a further 180°).
private struct TurningSide: ViewModifier, Animatable {
    var angle: Double
    let isBack: Bool

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        let frontShowing = cos(angle * .pi / 180) >= 0
        content
            .rotation3DEffect(.degrees(isBack ? angle + 180 : angle), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .opacity(frontShowing == !isBack ? 1 : 0)
    }
}

/// The figure, front or back, in black, fitted to the space it's given.
struct MiloFigure: View {
    nonisolated enum Side { case front, back }
    let side: Side
    var color: Color = .black
    /// Colours the muscles an exercise works (see MiloMuscleMap); nil draws plain Milo.
    var highlight: ((Muscle) -> MuscleHighlight)? = nil
    /// Makes each muscle's region tappable (used to choose what to train).
    var onTap: ((Muscle) -> Void)? = nil
    /// Colours whole muscles in any colour (e.g. by strength progress); nil leaves a muscle as it is.
    var fill: ((Muscle) -> Color?)? = nil
    /// Muscles to outline in white (e.g. the one selected).
    var outline: ((Muscle) -> Bool)? = nil

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / Self.width, size.height / Self.height)
            let dx = (size.width - Self.width * scale) / 2
            let dy = (size.height - Self.height * scale) / 2
            func point(_ p: (Double, Double)) -> CGPoint {
                // From behind, everything is mirrored left to right.
                let x = side == .back ? Self.width - p.0 : p.0
                return CGPoint(x: dx + x * scale, y: dy + p.1 * scale)
            }
            func shape(_ points: [(Double, Double)]) -> Path {
                var path = Path()
                path.addLines(points.map(point))
                path.closeSubpath()
                return path
            }

            // From behind there's no chest, just a solid back (backFill).
            let figure = side == .back ? Self.backPieces + Self.backFill : Self.pieces
            for piece in figure {
                context.fill(shape(piece), with: .color(color))
            }

            // Muscles in their own colours: each colour's regions merged, coloured where they cover Milo.
            if let fill {
                var byColor: [Color: [Muscle]] = [:]
                for muscle in Muscle.allCases {
                    if let color = fill(muscle) { byColor[color, default: []].append(muscle) }
                }
                for (color, muscles) in byColor {
                    let area = muscles.flatMap { MiloMuscleMap.regions(for: $0, side: side) }
                        .reduce(Path()) { $0.union(shape($1)) }
                    guard !area.isEmpty else { continue }
                    context.drawLayer { layer in
                        layer.clip(to: area)
                        for piece in figure {
                            layer.fill(shape(piece), with: .color(color))
                        }
                    }
                }
            }
            if let outline {
                let area = Muscle.allCases.filter { outline($0) }
                    .flatMap { MiloMuscleMap.regions(for: $0, side: side) }
                    .reduce(Path()) { $0.union(shape($1)) }
                if !area.isEmpty {
                    context.drawLayer { layer in
                        layer.clip(to: area)
                        for piece in figure {
                            layer.stroke(shape(piece), with: .color(.white), lineWidth: 2.5)
                        }
                    }
                }
            }

            // Muscles worked: each muscle's region, coloured only where it covers Milo's own shapes.
            guard let highlight else { return }
            for level in [MuscleHighlight.secondary, .primary] {
                // All of this shade's regions merged into one area, so neighbouring muscles don't
                // leave a hairline seam where they meet.
                let area = Muscle.allCases.filter { highlight($0) == level }
                    .flatMap { MiloMuscleMap.regions(for: $0, side: side) }
                    .reduce(Path()) { $0.union(shape($1)) }
                guard !area.isEmpty else { continue }
                context.drawLayer { layer in
                    layer.clip(to: area)
                    for piece in figure {
                        layer.fill(shape(piece), with: .color(MiloMuscleMap.color(level)))
                    }
                }
            }
        }
        .overlay {
            if let onTap {
                GeometryReader { geo in
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { location in
                            if let muscle = muscle(at: location, in: geo.size) { onTap(muscle) }
                        }
                }
            }
        }
        .aspectRatio(Self.width / Self.height, contentMode: .fit)
        .accessibilityHidden(true)
    }

    /// The muscle under a tap, if any. Where regions overlap, the smallest one wins, so small
    /// muscles stay easy to hit.
    private func muscle(at location: CGPoint, in size: CGSize) -> Muscle? {
        let scale = min(size.width / Self.width, size.height / Self.height)
        let dx = (size.width - Self.width * scale) / 2
        let dy = (size.height - Self.height * scale) / 2
        var x = (location.x - dx) / scale
        if side == .back { x = Self.width - x }
        let point = CGPoint(x: x, y: (location.y - dy) / scale)

        func polygon(_ points: [(Double, Double)]) -> Path {
            var path = Path()
            path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
            path.closeSubpath()
            return path
        }
        func area(_ points: [(Double, Double)]) -> Double {
            abs(zip(points, points.dropFirst() + points.prefix(1))
                .reduce(0) { $0 + $1.0.0 * $1.1.1 - $1.1.0 * $1.0.1 }) / 2
        }
        return Muscle.allCases
            .flatMap { muscle in MiloMuscleMap.regions(for: muscle, side: side).map { (muscle, $0) } }
            .filter { polygon($0.1).contains(point) }
            .min { area($0.1) < area($1.1) }?
            .0
    }

    // MARK: The logo's shapes (from Design/Milo logo/milo_figure.json), front-facing

    static let width = 816.2
    static let height = 1000.0

    private static func p(_ points: [(Double, Double)]) -> [(Double, Double)] { points }

    static let pieces: [[(Double, Double)]] = [
        p([(255.8, 799.6), (214.9, 822.7), (173.0, 939.3), (134.9, 1000.0), (199.9, 1000.0), (181.6, 947.3),
           (281.6, 879.6), (291.8, 836.6), (252.0, 851.7)]),
        p([(370.8, 744.2), (296.6, 702.3), (271.9, 785.1), (261.7, 837.7), (280.0, 835.6), (306.8, 825.4)]),
        p([(483.1, 619.6), (471.3, 741.0), (572.3, 785.6), (539.5, 786.7), (513.2, 820.0), (523.4, 906.0),
           (502.4, 974.2), (613.1, 974.7), (549.7, 932.8), (616.9, 764.1), (547.0, 667.9)]),
        p([(357.9, 604.0), (298.8, 687.3), (394.9, 739.9), (442.2, 655.0)]),
        p([(524.4, 422.4), (496.5, 425.6), (463.7, 457.8), (470.7, 490.1), (500.3, 506.2), (525.0, 431.0)]),
        p([(619.0, 443.3), (574.4, 407.3), (544.3, 414.8), (521.2, 486.3), (567.4, 483.1)]),
        p([(465.3, 325.6), (432.0, 339.1), (407.3, 408.9), (454.6, 446.5), (484.1, 419.1), (516.9, 347.1)]),
        p([(606.1, 316.5), (584.6, 399.2), (630.3, 435.2), (639.4, 425.6), (627.6, 325.6)]),
        p([(209.6, 289.1), (197.7, 302.0), (159.1, 364.9), (167.1, 368.6), (220.8, 327.2)]),
        p([(230.0, 155.3), (197.2, 155.3), (176.8, 178.9), (214.4, 180.0)]),
        p([(124.1, 141.3), (95.6, 162.3), (87.6, 224.1), (101.6, 246.1), (109.6, 295.0), (139.2, 309.0),
           (208.0, 235.9), (194.5, 195.1), (168.7, 189.1)]),
        p([(677.1, 130.6), (703.4, 166.6), (735.1, 192.4), (755.5, 264.9), (772.7, 293.4), (816.2, 312.7),
           (800.6, 274.0), (769.5, 266.5), (764.1, 260.6), (756.6, 183.8), (722.2, 154.8)]),
        p([(1.6, 77.4), (0.0, 149.4), (21.0, 189.1), (74.7, 204.2), (81.1, 163.4), (32.2, 154.2)]),
        p([(340.7, 2.7), (191.8, 94.6), (210.6, 140.2), (249.3, 144.0), (228.9, 184.8), (213.9, 197.2),
           (259.0, 251.5), (264.9, 167.1), (334.2, 26.3), (278.9, 169.8), (302.5, 239.1), (234.8, 297.7),
           (228.4, 414.3), (303.6, 471.8), (329.9, 474.5), (362.2, 552.9), (364.9, 591.1), (449.2, 642.1),
           (482.5, 612.6), (505.1, 526.1), (460.5, 497.0), (454.1, 465.3), (448.1, 455.7), (376.1, 401.9),
           (353.0, 400.9), (351.4, 404.6), (399.8, 515.3), (368.6, 469.1), (329.4, 394.4), (283.2, 387.4),
           (268.7, 312.7), (275.7, 306.8), (382.1, 280.0), (429.9, 129.0), (408.4, 302.5), (566.9, 249.9),
           (558.8, 199.9), (606.1, 297.7), (705.5, 329.9), (750.7, 416.4), (774.9, 427.2), (778.1, 425.0),
           (764.1, 392.8), (746.9, 312.2), (684.6, 273.5), (698.5, 183.8), (646.4, 109.6), (535.7, 96.7)]),
        p([(77.4, 0.0), (78.5, 91.3), (142.4, 122.5), (144.5, 144.5), (167.7, 168.2), (192.9, 139.2),
           (176.2, 95.6), (165.0, 88.7), (106.4, 73.1)]),
    ]

    /// From behind, the chest piece and the gaps around it close up into one back.
    static let backFill: [[(Double, Double)]] = [
        p([(448.1, 455.7), (463.7, 457.8), (496.5, 425.6), (524.4, 422.4), (525.0, 431.0), (500.3, 506.2),
           (505.1, 526.1), (460.5, 497.0), (454.1, 465.3)]),
    ]

    /// Flipped Milo: the same pieces with a straight waist, a bum formed by the tops of the thighs,
    /// and one leg reshaped from behind (no kneecap: one piece from the thigh break to the foot, with
    /// straight sides down to the knee and a slim calf).
    /// Front-facing coordinates; they're mirrored when drawn.
    static let backPieces: [[(Double, Double)]] = [
        p([(370.8, 744.2), (296.6, 702.3), (244.2, 791.6), (224.0, 826.0), (178.0, 939.3), (134.9, 1000.0),
           (199.9, 1000.0), (181.6, 947.3), (268.0, 878.0), (318.4, 833.5)]),
        p([(444.0, 627.0), (444.0, 690.0), (458.0, 706.0), (471.3, 741.0), (572.3, 785.6), (539.5, 786.7),
           (513.2, 820.0), (523.4, 906.0), (502.4, 974.2), (613.1, 974.7), (549.7, 932.8), (616.9, 764.1),
           (500.0, 627.0)]),
        p([(350.0, 627.0), (298.8, 687.3), (394.9, 739.9), (416.0, 704.0), (432.0, 690.0), (432.0, 627.0)]),
        p([(524.4, 422.4), (496.5, 425.6), (463.7, 457.8), (470.7, 490.1), (500.3, 506.2), (525.0, 431.0)]),
        p([(619.0, 443.3), (574.4, 407.3), (544.3, 414.8), (521.2, 486.3), (567.4, 483.1)]),
        p([(465.3, 325.6), (432.0, 339.1), (407.3, 408.9), (454.6, 446.5), (484.1, 419.1), (516.9, 347.1)]),
        p([(606.1, 316.5), (584.6, 399.2), (630.3, 435.2), (639.4, 425.6), (627.6, 325.6)]),
        p([(209.6, 289.1), (197.7, 302.0), (159.1, 364.9), (167.1, 368.6), (220.8, 327.2)]),
        p([(230.0, 155.3), (197.2, 155.3), (176.8, 178.9), (214.4, 180.0)]),
        p([(124.1, 141.3), (95.6, 162.3), (87.6, 224.1), (101.6, 246.1), (109.6, 295.0), (139.2, 309.0),
           (208.0, 235.9), (194.5, 195.1), (168.7, 189.1)]),
        p([(677.1, 130.6), (703.4, 166.6), (735.1, 192.4), (755.5, 264.9), (772.7, 293.4), (816.2, 312.7),
           (800.6, 274.0), (769.5, 266.5), (764.1, 260.6), (756.6, 183.8), (722.2, 154.8)]),
        p([(1.6, 77.4), (0.0, 149.4), (21.0, 189.1), (74.7, 204.2), (81.1, 163.4), (32.2, 154.2)]),
        p([(340.7, 2.7), (191.8, 94.6), (210.6, 140.2), (249.3, 144.0), (228.9, 184.8), (213.9, 197.2),
           (259.0, 251.5), (264.9, 167.1), (334.2, 26.3), (278.9, 169.8), (302.5, 239.1), (234.8, 297.7),
           (228.4, 414.3), (303.6, 471.8), (329.9, 474.5), (362.2, 552.9), (364.9, 591.1), (368.0, 615.0),
           (488.0, 615.0), (505.1, 526.1), (460.5, 497.0), (454.1, 465.3), (448.1, 455.7), (376.1, 401.9),
           (353.0, 400.9), (351.4, 404.6), (399.8, 515.3), (368.6, 469.1), (329.4, 394.4), (283.2, 387.4),
           (268.7, 312.7), (275.7, 306.8), (382.1, 280.0), (429.9, 129.0), (408.4, 302.5), (566.9, 249.9),
           (558.8, 199.9), (606.1, 297.7), (705.5, 329.9), (750.7, 416.4), (774.9, 427.2), (778.1, 425.0),
           (764.1, 392.8), (746.9, 312.2), (684.6, 273.5), (698.5, 183.8), (646.4, 109.6), (535.7, 96.7)]),
        p([(77.4, 0.0), (78.5, 91.3), (142.4, 122.5), (144.5, 144.5), (167.7, 168.2), (192.9, 139.2),
           (176.2, 95.6), (165.0, 88.7), (106.4, 73.1)]),
    ]
}

#Preview {
    MiloLogo()
        .frame(height: 200)
        .padding()
        .background(Theme.background)
}
