import SwiftUI

/// Shown when a workout is finished: a burst of curly ribbons and spirals, then a summary of
/// what was done (time, sets, total lifted, PRs and each exercise), and Done to go home.
struct WorkoutCompleteView: View {
    @EnvironmentObject private var store: WorkoutLogStore
    @AppStorage(UserProfile.firstNameKey) private var firstName = ""

    let session: WorkoutSession
    let onDone: () -> Void

    @State private var shown = false
    /// Milo's notes, once written.
    @State private var diary: String?

    private var lifted: [String] {
        session.loggedExerciseNames.filter { !StretchLibrary.isStretch($0) }
    }

    private var stretched: Int {
        session.loggedExerciseNames.filter { StretchLibrary.isStretch($0) }.count
    }

    private var prCount: Int {
        session.loggedSets.filter(store.isPersonalRecord).count
    }

    var body: some View {
        ZStack(alignment: .top) {
            Theme.background.ignoresSafeArea()

            CelebrationBurst()
                .frame(height: 360)
                .ignoresSafeArea(edges: .top)

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                        .padding(.top, 70)
                    DiaryNotesCard(text: diary ?? session.diary)
                    stats
                    exerciseList
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
                .opacity(shown ? 1 : 0)
                .offset(y: shown ? 0 : 24)
            }
            .scrollIndicators(.hidden)
        }
        .safeAreaInset(edge: .bottom) {
            Button(action: onDone) {
                BigButtonLabel(title: "Done", color: .black)
            }
            .buttonStyle(SolidWhiteButtonStyle())
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.35)) { shown = true }
        }
        .sensoryFeedback(.success, trigger: shown)
        .task {
            guard session.diary == nil else { return }
            let text = await TrainingDiary.write(DiaryFacts(session: session, store: store))
            withAnimation(.easeInOut(duration: 0.4)) { diary = text }
            store.setDiary(text, for: session)
        }
    }

    private var header: some View {
        let name = firstName.trimmingCharacters(in: .whitespaces)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Workout done!")
                .font(.custom(AppFont.main, size: 40, relativeTo: .largeTitle))
                .foregroundStyle(Theme.mainText)
            Text(name.isEmpty ? "Nice work. That's another one in the bank."
                 : "Nice work, \(name). That's another one in the bank.")
                .font(.custom(AppFont.small, size: 24, relativeTo: .title3))
                .foregroundStyle(Theme.smallText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var stats: some View {
        let sets = session.loggedSets
        return VStack(spacing: 10) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                StatTile(value: SetFormat.duration(session.duration), label: "Time")
                StatTile(value: "\(sets.count)", label: sets.count == 1 ? "Set" : "Sets")
                StatTile(value: SetFormat.kg(sets.volumeKg), label: "Total lifted")
                StatTile(value: "\(lifted.count)", label: lifted.count == 1 ? "Exercise" : "Exercises")
            }
            if prCount > 0 {
                HStack(spacing: 10) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Theme.goldGradient)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(prCount) new \(prCount == 1 ? "PR" : "PRs")")
                            .font(.custom(AppFont.main, size: 20, relativeTo: .title3))
                            .foregroundStyle(Theme.goldGradient)
                        Text("Personal records")
                            .font(.custom(AppFont.small, size: 15, relativeTo: .footnote))
                            .foregroundStyle(Theme.gold.opacity(0.8))
                    }
                    Spacer(minLength: 0)
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.black))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.gold.opacity(0.6), lineWidth: 1))
            }
        }
    }

    private var exerciseList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What you did")
                .appFont(.headline)
            VStack(spacing: 0) {
                ForEach(Array(lifted.enumerated()), id: \.element) { index, name in
                    let logs = session.sets(for: name)
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(name)
                                .font(.custom(AppFont.main, size: 16, relativeTo: .body))
                                .foregroundStyle(Theme.mainText)
                            Text(logs.setsSummary)
                                .appFont(.subheadline)
                        }
                        Spacer(minLength: 8)
                        if logs.contains(where: store.isPersonalRecord) {
                            PRBadge()
                        }
                    }
                    .padding(.vertical, 10)
                    if index < lifted.count - 1 {
                        Divider().overlay(Color.black.opacity(0.12))
                    }
                }
                if stretched > 0 {
                    Divider().overlay(Color.black.opacity(0.12))
                    Label("Cool-down: \(stretched) \(stretched == 1 ? "stretch" : "stretches")", systemImage: "leaf")
                        .appFont(.subheadline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 10)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.panel))
        }
    }
}

private struct StatTile: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.custom(AppFont.main, size: 26, relativeTo: .title2))
                .foregroundStyle(Theme.mainText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .appFont(.subheadline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.panel))
    }
}

// MARK: - The flourish

/// Hand-drawn doodles that burst out from the middle (squiggles ending in a loose curl, little
/// circles and pairs of motion dashes) in a waxy crayon line, then quickly fade away.
private struct CelebrationBurst: View {
    @State private var drawn = false
    @State private var settled = false

    var body: some View {
        BurstDrawing(progress: drawn ? 1 : 0)
            .opacity(settled ? 0 : 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                withAnimation(.easeOut(duration: 0.9)) { drawn = true }
                withAnimation(.easeIn(duration: 0.25).delay(0.75)) { settled = true }   // gone the moment they stop
            }
    }
}

/// The doodles at a point in their drawing: 0 is nothing, 1 is fully drawn.
private struct BurstDrawing: View {
    let progress: CGFloat

    private static var ribbons: [Ribbon] { (0..<12).map { Ribbon(index: $0) } }
    private static var doodles: [Doodle] { (0..<9).map { Doodle(index: $0) } }

    var body: some View {
        ZStack {
            ForEach(Self.ribbons) { ribbon in
                CrayonLine(color: ribbon.color, width: ribbon.width, seed: ribbon.id,
                           from: ribbon.tailStart * progress, to: progress) { layer in
                    RibbonShape(ribbon: ribbon, layer: layer)
                }
            }
            ForEach(Self.doodles) { doodle in
                CrayonLine(color: doodle.color, width: Doodle.width, seed: 100 + doodle.id,
                           from: 0, to: progress) { layer in
                    DoodleShape(doodle: doodle, layer: layer)
                }
                .scaleEffect(0.4 + 0.6 * progress)
            }
        }
    }
}

private let doodlePalette: [Color] = [.white, .black, Theme.gold, Color(red: 1.0, green: 0.89, blue: 0.77)]

// MARK: Crayon line

/// Draws a line three times, each pass wobbling a little differently and some broken into
/// uneven dashes, so together they look like a waxy crayon stroke rather than a clean line.
private struct CrayonLine<S: Shape>: View {
    let color: Color
    let width: CGFloat
    let seed: Int
    let from: CGFloat
    let to: CGFloat
    let shape: (Int) -> S

    var body: some View {
        ZStack {
            // A solid waxy core…
            shape(0)
                .trim(from: from, to: to)
                .stroke(color.opacity(0.9),
                        style: StrokeStyle(lineWidth: width * 0.55, lineCap: .round, lineJoin: .round))
            // …and thin broken streaks either side of it, like crayon grain on rough paper.
            ForEach(1..<Noise.layers, id: \.self) { layer in
                shape(layer)
                    .trim(from: from, to: to)
                    .stroke(color.opacity(0.65),
                            style: StrokeStyle(lineWidth: width * 0.32, lineCap: .butt, lineJoin: .round,
                                               dash: Self.dash(seed: seed, layer: layer),
                                               dashPhase: CGFloat((seed + layer * 3) % 9)))
            }
        }
    }

    /// Irregular dashes with tiny gaps: the skips a crayon leaves on rough paper.
    static func dash(seed: Int, layer: Int) -> [CGFloat] {
        (0..<8).map { i in
            let r = CGFloat(Noise.unit(seed * 13 + layer * 7 + i))
            return i.isMultiple(of: 2) ? 2 + r * 7 : 0.6 + r * 1.8
        }
    }
}

private enum Noise {
    /// Deterministic 0..<1 "randomness", so every celebration looks balanced.
    static func unit(_ n: Int) -> Double {
        let x = sin(Double(n) * 12.9898) * 43758.5453
        return x - x.rounded(.down)
    }

    /// How many passes make up one crayon line: the core and the streaks around it.
    static let layers = 5

    /// How far each pass sits from the middle of the line, as a share of its width.
    private static let spread: [Double] = [0, -0.3, 0.3, -0.12, 0.15]

    /// Joins points into a line with a slight hand-drawn waver; every crayon pass (layer)
    /// shares the hand's waver but sits a little to one side and adds its own fine grain.
    static func line(_ points: [CGPoint], seed: Int, layer: Int, width: CGFloat) -> Path {
        var path = Path()
        guard points.count > 1 else { return path }
        let s = Double(seed)
        for i in points.indices {
            let t = Double(i) / Double(points.count - 1)
            var wobble = sin(t * 8 + s) * 1.1 + spread[layer % spread.count] * Double(width)
            if layer > 0 {
                wobble += sin(t * 45 + s * 3 + Double(layer) * 2.3) * 0.4
                    + sin(t * 110 + Double(layer) * 5.1) * 0.3
            }
            let a = points[max(i - 1, 0)], b = points[min(i + 1, points.count - 1)]
            let dx = b.x - a.x, dy = b.y - a.y
            let length = max(sqrt(dx * dx + dy * dy), 0.001)
            let point = CGPoint(x: points[i].x - dy / length * wobble, y: points[i].y + dx / length * wobble)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }
}

// MARK: Squiggles with a curl

private struct Ribbon: Identifiable {
    let id: Int
    let angle: Double        // direction it flies, radians
    let length: Double       // fraction of the frame's smaller side
    let waves: Double        // how many wiggles along the way
    let amplitude: Double    // wiggle size, points
    let curl: Double         // radius of the curl at the end, points
    let turns: Double        // how far the end curls round (under one full turn)
    let width: CGFloat
    let color: Color
    /// The ribbon "travels": its start is trimmed away as it goes, leaving the curly end.
    let tailStart: CGFloat

    init(index: Int) {
        func r(_ salt: Int) -> Double { Noise.unit(index * 97 + salt * 31) }
        id = index
        angle = Double(index) / 12 * 2 * .pi + (r(1) - 0.5) * 0.4
        length = 0.3 + r(2) * 0.2
        waves = 1.2 + r(3) * 1.6
        amplitude = 6 + r(4) * 10
        curl = 9 + r(5) * 9
        turns = 0.5 + r(6) * 0.35
        width = 4.5 + CGFloat(r(7)) * 1.5
        color = doodlePalette[index % doodlePalette.count]
        tailStart = 0.35 + CGFloat(r(8)) * 0.25
    }
}

private struct RibbonShape: Shape {
    let ribbon: Ribbon
    let layer: Int

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY + 20)
        let scale = min(rect.width, rect.height) * 1.4
        let dir = CGPoint(x: cos(ribbon.angle), y: sin(ribbon.angle))
        let normal = CGPoint(x: -dir.y, y: dir.x)
        let length = ribbon.length * scale

        var points: [CGPoint] = []
        // The wavy run outwards, wiggling more as it goes.
        let steps = 50
        for step in 0...steps {
            let t = Double(step) / Double(steps)
            let wiggle = ribbon.amplitude * sin(t * ribbon.waves * 2 * .pi) * t
            points.append(CGPoint(x: center.x + dir.x * t * length + normal.x * wiggle,
                                  y: center.y + dir.y * t * length + normal.y * wiggle))
        }
        // A loose curl at the end, tightening a little.
        let last = points[points.count - 1]
        let curlCenter = CGPoint(x: last.x + normal.x * ribbon.curl, y: last.y + normal.y * ribbon.curl)
        let startAngle = atan2(last.y - curlCenter.y, last.x - curlCenter.x)
        let curlSteps = 24
        for step in 1...curlSteps {
            let u = Double(step) / Double(curlSteps)
            let a = startAngle - u * ribbon.turns * 2 * .pi
            let radius = ribbon.curl * (1 - 0.3 * u)
            points.append(CGPoint(x: curlCenter.x + cos(a) * radius, y: curlCenter.y + sin(a) * radius))
        }
        return Noise.line(points, seed: ribbon.id, layer: layer, width: ribbon.width)
    }
}

// MARK: Little circles, motion dashes and zigzags

private struct Doodle: Identifiable {
    enum Kind { case circle, dashes, zigzag }

    static let width: CGFloat = 3.6

    let id: Int
    let kind: Kind
    let angle: Double        // direction from the middle, radians
    let distance: Double     // fraction of the frame's smaller side
    let size: Double         // points
    let rotation: Double     // radians
    let color: Color

    init(index: Int) {
        func r(_ salt: Int) -> Double { Noise.unit(index * 53 + salt * 17) }
        id = index
        kind = [Kind.circle, .dashes, .zigzag][index % 3]
        angle = (Double(index) + 0.5) / 9 * 2 * .pi + (r(1) - 0.5) * 0.4
        distance = 0.3 + r(2) * 0.25
        size = 7 + r(3) * 5
        rotation = r(4) * 2 * .pi
        color = doodlePalette[(index + 1) % doodlePalette.count]
    }
}

private struct DoodleShape: Shape {
    let doodle: Doodle
    let layer: Int

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) * 1.4
        let origin = CGPoint(x: rect.midX + cos(doodle.angle) * doodle.distance * scale,
                             y: rect.midY + 20 + sin(doodle.angle) * doodle.distance * scale)
        let size = doodle.size
        let seed = 100 + doodle.id

        // Builds a stroke in the doodle's own frame, then turns and places it.
        func place(_ points: [CGPoint]) -> [CGPoint] {
            let c = cos(doodle.rotation), s = sin(doodle.rotation)
            return points.map { CGPoint(x: origin.x + $0.x * c - $0.y * s, y: origin.y + $0.x * s + $0.y * c) }
        }

        switch doodle.kind {
        case .circle:
            // Slightly overshoots where it started, like a quick pen circle.
            let points = (0...36).map { i -> CGPoint in
                let a = Double(i) / 36 * 2 * .pi * 1.08
                return CGPoint(x: cos(a) * size, y: sin(a) * size * 0.92)
            }
            return Noise.line(place(points), seed: seed, layer: layer, width: Doodle.width)
        case .dashes:
            // Two short curved strokes side by side, like motion marks.
            var path = Path()
            for offset in [-0.55, 0.55] {
                let points = (0...10).map { i -> CGPoint in
                    let t = Double(i) / 10 - 0.5
                    return CGPoint(x: t * size * 2.2, y: offset * size + t * t * size * 0.8)
                }
                path.addPath(Noise.line(place(points), seed: seed + Int(offset * 10), layer: layer, width: Doodle.width))
            }
            return path
        case .zigzag:
            // A short wave, three bumps long.
            let points = (0...30).map { i -> CGPoint in
                let t = Double(i) / 30
                return CGPoint(x: (t - 0.5) * size * 3.6, y: sin(t * 3 * 2 * .pi) * size * 0.45)
            }
            return Noise.line(place(points), seed: seed, layer: layer, width: Doodle.width)
        }
    }
}
