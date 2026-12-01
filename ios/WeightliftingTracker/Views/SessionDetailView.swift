import SwiftUI

/// One row in History: a workout with its duration, sets and volume.
struct SessionSummaryRow: View {
    let session: WorkoutSession

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(session.name)
                    .appFont(.headline)
                if session.isActive {
                    Text("In progress")
                        .appFont(.caption)
                        .foregroundStyle(.red)
                }
                Spacer()
                Text(session.startedAt, style: .time)
                    .appFont(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(session.statsSummary)
                .appFont(.caption)
                .foregroundStyle(.secondary)
            Text(session.loggedExerciseNames.joined(separator: " · "))
                .appFont(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(.vertical, 2)
    }
}

/// Everything logged in one workout.
struct SessionDetailView: View {
    @EnvironmentObject private var store: WorkoutLogStore
    @Environment(\.dismiss) private var dismiss

    let session: WorkoutSession
    @State private var confirmingDelete = false
    /// The ⋯ pop-up, then "Save as routine" (asking for a name) and its confirmation.
    @State private var showingOptions = false
    @State private var namingRoutine = false
    @State private var routineName = ""
    @State private var savedRoutineName: String?

    var body: some View {
        List {
            Group {
            if let diary = session.diary {
                Section("Milo's notes") {
                    Text(diary)
                        .font(.custom(AppFont.small, size: 20, relativeTo: .body))
                        .foregroundStyle(Theme.smallText)
                }
            }
            Section {
                LabeledContent("Started", value: session.startedAt.formatted(date: .abbreviated, time: .shortened))
                LabeledContent("Duration", value: SetFormat.duration(session.duration))
                LabeledContent("Sets", value: "\(session.loggedSets.count)")
                let volume = session.loggedSets.volumeKg
                if volume > 0 {
                    LabeledContent("Total volume", value: SetFormat.kg(volume))
                }
            } footer: {
                Text("Volume is reps × weight added up across every set.")
                    .appFont(.footnote)
            }

            ForEach(session.loggedExerciseNames, id: \.self) { name in
                let sets = session.sets(for: name)
                Section {
                    ForEach(sets) { log in
                        HStack {
                            Text("Set \(log.setNumber)")
                            Spacer()
                            if store.isPersonalRecord(log) {
                                PRBadge()
                            }
                            Text(log.setSummary)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { offsets in
                        offsets.map { sets[$0] }.forEach(store.delete)
                    }
                } header: {
                    Text(name)
                        .appFont(.headline)
                        .foregroundStyle(.primary)
                        .textCase(nil)
                }
            }
                    }
            .listRowBackground(Theme.panel)
        }
        .themedList()
        .navigationTitle(session.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    withoutAnimation { showingOptions = true }
                } label: {
                    Label("Workout options", systemImage: "ellipsis")
                }
                .tint(.white)
            }
        }
        .fullScreenCover(isPresented: $showingOptions) {
            MiloActionsPopup(title: "Workout options", actions: [
                .init(title: "Save as routine", systemImage: "square.and.arrow.down", perform: {
                    closeOptions {
                        routineName = session.name
                        withoutAnimation { namingRoutine = true }
                    }
                }),
                .init(title: "Delete workout", systemImage: "trash", isDestructive: true, perform: {
                    closeOptions { withoutAnimation { confirmingDelete = true } }
                }),
            ], onClose: { withoutAnimation { showingOptions = false } })
            .presentationBackground(.ultraThinMaterial)
        }
        .fullScreenCover(isPresented: $namingRoutine) {
            ConfirmPopup(
                title: "Save as routine",
                message: "Give it a name. It'll be in My routines on the Workout tab, ready to do again.",
                field: (placeholder: "Routine name", text: $routineName),
                confirmTitle: "Save",
                confirmIsDestructive: false,
                cancelTitle: "Cancel",
                onConfirm: saveRoutine,
                onResume: { withoutAnimation { namingRoutine = false } }
            )
            .presentationBackground(.ultraThinMaterial)
        }
        .fullScreenCover(isPresented: Binding(get: { savedRoutineName != nil },
                                              set: { if !$0 { savedRoutineName = nil } })) {
            ConfirmPopup(
                title: "Saved",
                message: "\u{201C}\(savedRoutineName ?? "")\u{201D} is in My routines on the Workout tab.",
                cancelTitle: "OK",
                onResume: { withoutAnimation { savedRoutineName = nil } }
            )
            .presentationBackground(.ultraThinMaterial)
        }
        .fullScreenCover(isPresented: $confirmingDelete) {
            ConfirmPopup(
                title: "Delete this workout?",
                message: "This deletes the workout and every set logged in it.",
                confirmTitle: "Delete",
                cancelTitle: "Keep",
                onConfirm: {
                    withoutAnimation { confirmingDelete = false }
                    store.delete(session)
                    dismiss()
                },
                onResume: { withoutAnimation { confirmingDelete = false } }
            )
            .presentationBackground(.ultraThinMaterial)
        }
    }

    /// Closes the ⋯ pop-up, then (once it's gone) opens whatever was chosen in it.
    private func closeOptions(then next: @escaping () -> Void) {
        withoutAnimation { showingOptions = false }
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            next()
        }
    }

    /// The exercises actually done, in order (supersets kept), each with the sets done and the
    /// reps and top weight of its last set. The cool-down and cardio are left out: they're added
    /// to every workout anyway.
    private var routineItems: [PlanItem] {
        session.plan.compactMap { planned -> PlanItem? in
            let logs = session.sets(for: planned.exerciseName)
            guard !logs.isEmpty, !StretchLibrary.isStretch(planned.exerciseName),
                  !CardioLibrary.isCardio(planned.exerciseName) else { return nil }
            var item = planned
            item.sets = logs.count
            item.reps = logs.max { $0.setNumber < $1.setNumber }?.reps ?? planned.reps
            item.weightKg = logs.compactMap(\.weightKg).max()
            return item
        }
        .normalizedSupersets()
    }

    private func saveRoutine() {
        let name = routineName.trimmingCharacters(in: .whitespaces)
        let finalName = name.isEmpty ? session.name : name
        store.saveRoutine(name: finalName, items: routineItems)
        withoutAnimation { namingRoutine = false }
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            withoutAnimation { savedRoutineName = finalName }
        }
    }
}
