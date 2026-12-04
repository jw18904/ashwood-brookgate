import SwiftUI

/// "Traditional Splits", step 1: push, pull, legs or full body, with how ready each is.
struct SplitChoiceView: View {
    @EnvironmentObject private var store: WorkoutLogStore
    let onChoose: (TrainingSplit) -> Void

    var body: some View {
        let groups = Readiness.byGroup(store: store)
        let recommended = Readiness.recommended(groups: groups)
        ScrollView {
            VStack(spacing: 16) {
                // Too long for the bar at the top, so it's the page's own heading (it wraps).
                Text("Select a traditional split workout")
                    .appFont(.largeTitle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                Text("Muscles take about 4 days to fully recover. Here's how ready you are.")
                    .appFont(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ForEach(TrainingSplit.allCases) { split in
                    Button {
                        onChoose(split)
                    } label: {
                        SplitCard(split: split, groups: groups, isRecommended: split == recommended)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle("")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .hidesTabBar()
    }
}

private struct SplitCard: View {
    let split: TrainingSplit
    let groups: [MuscleGroup: Double]
    let isRecommended: Bool

    var body: some View {
        let readiness = Readiness.of(split, groups: groups)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(split.title)
                    .font(.appFont(.title2))
                Spacer()
                if isRecommended {
                    Label("Recommended", systemImage: "star.fill")
                        .font(.custom(AppFont.main, size: 13, relativeTo: .caption))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.black, in: Capsule())
                }
            }
            Text("\(Readiness.percent(readiness)) ready")
                .font(.appFont(.headline))
            ReadinessBar(value: readiness)
            Text(split.groupWeights.map { "\($0.group.title) \(Readiness.percent(groups[$0.group] ?? 1))" }
                .joined(separator: " · "))
                .font(.appFont(.caption))
        }
        .foregroundStyle(.black)
        .padding()
        .background(.white, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(isRecommended ? Color.black : .clear, lineWidth: 3))
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(split.title), \(Readiness.percent(readiness)) ready\(isRecommended ? ", recommended" : "")")
        .accessibilityAddTraits(.isButton)
    }
}

/// How worked a set of muscles still is: the orange fills up the more recently they were
/// trained, and the bar is all grey once they're fully recovered.
struct ReadinessBar: View {
    /// Readiness, 0 (just trained) to 1 (fully recovered).
    let value: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.black.opacity(0.1))
                Capsule().fill(Theme.background).frame(width: geo.size.width * (1 - max(0, min(1, value))))
            }
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }
}

/// "Traditional Splits", step 2: how long and what equipment, on one page (the same as Today's
/// Optimized Workout), then generate.
struct SplitSetupView: View {
    @EnvironmentObject private var store: WorkoutLogStore

    let split: TrainingSplit
    let onGenerate: (WorkoutDraft) -> Void

    @State private var nothingFits = false

    var body: some View {
        OptimisedSetupView(title: split.title, buttonTitle: "Generate workout") { minutes, kits in
            if let draft = WorkoutGenerator.generate(split: split, kits: Set(kits), minutes: minutes, store: store) {
                onGenerate(draft)
            } else {
                withoutAnimation { nothingFits = true }
            }
        }
        .fullScreenCover(isPresented: $nothingFits) {
            ConfirmPopup(
                title: "No exercises available",
                message: "There aren't any \(split.title.lowercased()) exercises for that equipment. Try adding more equipment.",
                cancelTitle: "OK",
                onResume: { withoutAnimation { nothingFits = false } }
            )
            .presentationBackground(.ultraThinMaterial)
        }
    }
}

/// Simple drawings of a barbell, dumbbell, resistance band, or "nothing".
struct EquipmentIcon: View {
    let kit: EquipmentKit

    var body: some View {
        Group {
            if kit == .nothing {
                Image(systemName: "nosign")
                    .resizable()
                    .scaledToFit()
                    .fontWeight(.bold)
            } else if kit == .fullGym {
                Image(systemName: "figure.strengthtraining.traditional")
                    .resizable()
                    .scaledToFit()
            } else {
                Canvas { context, size in
                    for path in paths(in: size) {
                        context.fill(path, with: .foreground)
                    }
                }
                .aspectRatio(2.2, contentMode: .fit)
            }
        }
        .accessibilityHidden(true)
    }

    private func paths(in size: CGSize) -> [Path] {
        let w = size.width, h = size.height, mid = h / 2
        func plate(_ x: CGFloat, _ width: CGFloat, _ height: CGFloat) -> Path {
            Path(roundedRect: CGRect(x: x, y: mid - height / 2, width: width, height: height),
                 cornerRadius: width * 0.3)
        }
        func mirrored(_ p: Path) -> Path {
            p.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: w, ty: 0))
        }
        switch kit {
        case .barbell:
            let bar = Path(roundedRect: CGRect(x: 0, y: mid - h * 0.05, width: w, height: h * 0.1),
                           cornerRadius: h * 0.05)
            let plates = [plate(w * 0.10, w * 0.055, h * 0.95),
                          plate(w * 0.165, w * 0.05, h * 0.72),
                          plate(w * 0.225, w * 0.025, h * 0.3)]
            return [bar] + plates + plates.map(mirrored)
        case .dumbbells:
            let handle = Path(roundedRect: CGRect(x: w * 0.22, y: mid - h * 0.08, width: w * 0.56, height: h * 0.16),
                              cornerRadius: h * 0.08)
            let plates = [plate(w * 0.06, w * 0.09, h * 0.9), plate(w * 0.155, w * 0.07, h * 0.66)]
            return [handle] + plates + plates.map(mirrored)
        case .bands:
            let loop = Path(roundedRect: CGRect(x: w * 0.08, y: h * 0.22, width: w * 0.84, height: h * 0.56),
                            cornerRadius: h * 0.28)
            return [loop.strokedPath(StrokeStyle(lineWidth: h * 0.14))]
        case .nothing, .fullGym:
            return []
        }
    }
}
