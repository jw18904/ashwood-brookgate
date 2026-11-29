import SwiftUI

/// Step 1 of "Create my own workout": choose muscle groups on the body map (or the list below it).
struct MuscleSelectView: View {
    let onNext: ([Muscle]) -> Void

    @State private var selected: Set<Muscle> = []

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Text("Tap the muscles you want to train")
                    .appFont(.subheadline)

                MuscleMapView(
                    highlight: { selected.contains($0) ? .primary : .none },
                    onTap: toggle
                )
                .frame(maxWidth: 340)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 10) {
                    ForEach(Muscle.majorGroups) { muscle in
                        let isOn = selected.contains(muscle)
                        Button {
                            toggle(muscle)
                        } label: {
                            Text(muscle.title)
                                .appFont(.body)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(isOn ? Color.red : Theme.panel, in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle("Muscle groups")
        .sensoryFeedback(.selection, trigger: selected)
        .safeAreaInset(edge: .bottom) {
            Button {
                onNext(Muscle.majorGroups.filter(selected.contains))
            } label: {
                BigButtonLabel(title: selected.isEmpty ? "Select muscle groups" : "Next")
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .disabled(selected.isEmpty)
            .padding()
            .background(Theme.background)
        }
        .hidesTabBar()
    }

    private func toggle(_ muscle: Muscle) {
        if selected.contains(muscle) {
            selected.remove(muscle)
        } else {
            selected.insert(muscle)
        }
    }
}

#Preview {
    NavigationStack {
        MuscleSelectView { _ in }
    }
}
