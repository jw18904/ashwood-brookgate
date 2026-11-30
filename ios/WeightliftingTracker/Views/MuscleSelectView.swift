import SwiftUI

/// Step 1 of "Create my own workout": choose muscle groups on Milo and Flipped Milo (or the list
/// below them).
struct MuscleSelectView: View {
    let onNext: ([MuscleGroup]) -> Void

    @State private var selected: Set<MuscleGroup> = []

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Text("Tap the muscles you want to train")
                    .appFont(.subheadline)

                // Tapping any part of a group (e.g. the traps) selects the whole group (Back).
                MiloMuscleMap(
                    highlight: { muscle in
                        muscle.group.map(selected.contains) == true ? .primary : .none
                    },
                    onTap: { muscle in
                        if let group = muscle.group { toggle(group) }
                    }
                )
                .accessibilityHidden(true)
                .frame(maxWidth: 340)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 10) {
                    ForEach(MuscleGroup.allCases) { group in
                        let isOn = selected.contains(group)
                        Button {
                            toggle(group)
                        } label: {
                            Text(group.title)
                                .font(.appFont(.body))
                                .foregroundStyle(isOn ? Color.black : Theme.mainText)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(isOn ? Color.white : Theme.panel, in: Capsule())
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
                onNext(MuscleGroup.allCases.filter(selected.contains))
            } label: {
                BigButtonLabel(title: selected.isEmpty ? "Select muscle groups" : "Next", color: .black)
            }
            .buttonStyle(SolidWhiteButtonStyle())
            .disabled(selected.isEmpty)
            .padding()
            .background(Theme.background)
        }
        .hidesTabBar()
    }

    private func toggle(_ group: MuscleGroup) {
        if selected.contains(group) {
            selected.remove(group)
        } else {
            selected.insert(group)
        }
    }
}

#Preview {
    NavigationStack {
        MuscleSelectView { _ in }
    }
}
