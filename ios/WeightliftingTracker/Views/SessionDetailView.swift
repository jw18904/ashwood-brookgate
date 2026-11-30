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
                Menu {
                    Button("Delete workout", systemImage: "trash", role: .destructive) {
                        withoutAnimation { confirmingDelete = true }
                    }
                } label: {
                    Label("More", systemImage: "ellipsis")
                }
                .tint(.white)
            }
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
}
