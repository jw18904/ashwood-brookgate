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

/// "Traditional Splits", step 2: the equipment the user has.
struct EquipmentChoiceView: View {
    let split: TrainingSplit
    let onNext: ([EquipmentKit]) -> Void

    /// Remembers the last choice so regulars can just tap Next.
    @AppStorage("lastEquipmentKits") private var saved = ""
    @State private var selected: Set<EquipmentKit> = []

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text("What equipment do you have?")
                    .appFont(.title3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                          spacing: 10) {
                    ForEach(EquipmentKit.allCases) { kit in
                        let isOn = selected.contains(kit)
                        Button {
                            toggle(kit)
                        } label: {
                            VStack(spacing: 6) {
                                EquipmentIcon(kit: kit)
                                    .frame(height: 24)
                                Text(kit.title)
                                    .font(.custom(AppFont.main, size: 15, relativeTo: .subheadline))
                                    .multilineTextAlignment(.center)
                            }
                            .foregroundStyle(isOn ? Color.white : .black)
                            .frame(maxWidth: .infinity, minHeight: 62)
                            .padding(.vertical, 6)
                            .background(isOn ? Color.black : .white, in: RoundedRectangle(cornerRadius: 16))
                            .contentShape(RoundedRectangle(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
                Text("Bodyweight exercises are always included. A bench is assumed if you have a barbell or dumbbells. Full gym includes machines, cables, kettlebells and everything else.")
                    .appFont(.footnote)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle(split.title)
        .sensoryFeedback(.selection, trigger: selected)
        .safeAreaInset(edge: .bottom) {
            Button {
                saved = EquipmentKit.allCases.filter(selected.contains).map(\.rawValue).joined(separator: ",")
                onNext(EquipmentKit.allCases.filter(selected.contains))
            } label: {
                BigButtonLabel(title: selected.isEmpty ? "Select your equipment" : "Next", color: .black)
            }
            .buttonStyle(SolidWhiteButtonStyle())
            .disabled(selected.isEmpty)
            .padding()
            .background(Theme.background)
        }
        .onAppear {
            if selected.isEmpty {
                selected = Set(saved.split(separator: ",").compactMap { EquipmentKit(rawValue: String($0)) })
            }
        }
        .hidesTabBar()
    }

    /// "Nothing" and "Full gym" can't be combined with the others.
    private func toggle(_ kit: EquipmentKit) {
        if kit == .nothing || kit == .fullGym {
            selected = selected.contains(kit) ? [] : [kit]
        } else {
            selected.remove(.nothing)
            selected.remove(.fullGym)
            if selected.contains(kit) { selected.remove(kit) } else { selected.insert(kit) }
        }
    }
}

/// "Traditional Splits", step 3: how long, then generate.
struct DurationChoiceView: View {
    @EnvironmentObject private var store: WorkoutLogStore

    let split: TrainingSplit
    let kits: [EquipmentKit]
    let onGenerate: (WorkoutDraft) -> Void

    @AppStorage("lastWorkoutMinutes") private var minutes = 45
    @State private var nothingFits = false
    private let options = [15, 20, 30, 45, 60, 75, 90]

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text("How long do you want to work out for?")
                    .appFont(.title3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    ForEach(options, id: \.self) { option in
                        let isOn = option == minutes
                        Button {
                            minutes = option
                        } label: {
                            Text("\(option) min")
                                .font(.appFont(.headline))
                                .foregroundStyle(isOn ? Color.white : .black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 18)
                                .background(isOn ? Color.black : .white, in: RoundedRectangle(cornerRadius: 16))
                                .contentShape(RoundedRectangle(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
                let count = WorkoutGenerator.exerciseCount(minutes: minutes)
                Text("About \(count) \(count == 1 ? "exercise" : "exercises") × \(WorkoutGenerator.setsPerExercise) sets, allowing \(WorkoutGenerator.minutesPerSet) minutes a set.")
                    .appFont(.footnote)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle("How long?")
        .sensoryFeedback(.selection, trigger: minutes)
        .safeAreaInset(edge: .bottom) {
            Button {
                if let draft = WorkoutGenerator.generate(split: split, kits: Set(kits), minutes: minutes, store: store) {
                    onGenerate(draft)
                } else {
                    withoutAnimation { nothingFits = true }
                }
            } label: {
                BigButtonLabel(title: "Generate workout", color: .black)
            }
            .buttonStyle(SolidWhiteButtonStyle())
            .padding()
            .background(Theme.background)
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
        .hidesTabBar()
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
