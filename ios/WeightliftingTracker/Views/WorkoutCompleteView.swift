import SwiftUI

/// Shown when a workout is finished: a burst of curly ribbons and spirals, then a summary of
/// what was done (time, sets, total lifted, PRs and each exercise), and Done to go home.
struct WorkoutCompleteView: View {
    @EnvironmentObject private var store: WorkoutLogStore
    @AppStorage(UserProfile.firstNameKey) private var firstName = ""

    let session: WorkoutSession
    let onDone: () -> Void

    @State private var shown = false

    private var lifted: [String] {
        session.loggedExerciseNames.filter { !StretchLibrary.isStretch($0) }
    }

    private var stretched: Int {
        session.loggedExerciseNames.filter(StretchLibrary.isStretch).count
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

/// Curly ribbons that shoot out from the middle, each ending in a little spiral, then fade away.
private struct CelebrationBurst: View {
    @State private var drawn = false
    @State private var settled = false

    private let ribbons = (0..<16).map(Ribbon.init(index:))

    var body: some View {
        ZStack {
            ForEach(ribbons) { ribbon in
                RibbonShape(ribbon: ribbon)
                    .trim(from: drawn ? ribbon.tailStart : 0, to: drawn ? 1 : 0)
                    .stroke(ribbon.color, style: StrokeStyle(lineWidth: ribbon.width, lineCap: .round, lineJoin: .round))
                    .opacity(settled ? 0 : 1)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            withAnimation(.easeOut(duration: 1.3)) { drawn = true }
            withAnimation(.easeInOut(duration: 1.2).delay(1.7)) { settled = true }
        }
    }
}

private struct Ribbon: Identifiable {
    let id: Int
    let angle: Double        // direction it flies, radians
    let length: Double       // fraction of the frame's smaller side
    let waves: Double        // how many wiggles along the way
    let amplitude: Double    // wiggle size, points
    let curl: Double         // spiral radius at the end, points
    let turns: Double        // how far the end spiral winds
    let width: CGFloat
    let color: Color
    /// The ribbon "travels": its start is trimmed away as it goes, leaving the curly end.
    let tailStart: CGFloat

    init(index: Int) {
        // Deterministic "randomness" so every celebration looks balanced.
        func r(_ salt: Int) -> Double {
            let x = sin(Double(index * 97 + salt * 31) * 12.9898) * 43758.5453
            return x - x.rounded(.down)
        }
        id = index
        angle = Double(index) / 16 * 2 * .pi + (r(1) - 0.5) * 0.35
        length = 0.32 + r(2) * 0.22
        waves = 1.5 + r(3) * 2
        amplitude = 6 + r(4) * 12
        curl = 8 + r(5) * 12
        turns = 1.2 + r(6) * 1.2
        width = 2.5 + CGFloat(r(7)) * 2
        let palette: [Color] = [.white, .black, Theme.gold, Color(red: 1.0, green: 0.89, blue: 0.77)]
        color = palette[index % palette.count]
        tailStart = 0.35 + CGFloat(r(8)) * 0.25
    }
}

private struct RibbonShape: Shape {
    let ribbon: Ribbon

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY + 20)
        let scale = min(rect.width, rect.height) * 1.4
        let dir = CGPoint(x: cos(ribbon.angle), y: sin(ribbon.angle))
        let normal = CGPoint(x: -dir.y, y: dir.x)
        let length = ribbon.length * scale

        var path = Path()
        // The wavy run outwards, wiggling more as it goes.
        let steps = 50
        var last = center
        for step in 0...steps {
            let t = Double(step) / Double(steps)
            let wiggle = ribbon.amplitude * sin(t * ribbon.waves * 2 * .pi) * t
            let point = CGPoint(x: center.x + dir.x * t * length + normal.x * wiggle,
                                y: center.y + dir.y * t * length + normal.y * wiggle)
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
            last = point
        }
        // A spiral at the end, winding inwards.
        let spiralCenter = CGPoint(x: last.x + normal.x * ribbon.curl, y: last.y + normal.y * ribbon.curl)
        let startAngle = atan2(last.y - spiralCenter.y, last.x - spiralCenter.x)
        let spiralSteps = 40
        for step in 1...spiralSteps {
            let u = Double(step) / Double(spiralSteps)
            let a = startAngle - u * ribbon.turns * 2 * .pi
            let radius = ribbon.curl * (1 - 0.55 * u)
            path.addLine(to: CGPoint(x: spiralCenter.x + cos(a) * radius, y: spiralCenter.y + sin(a) * radius))
        }
        return path
    }
}
