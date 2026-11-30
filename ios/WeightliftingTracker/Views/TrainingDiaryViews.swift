import SwiftUI

/// "Milo's notes": the diary entry for a workout, with a gentle "Writing…" while it's made.
struct DiaryNotesCard: View {
    let text: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "book.closed.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.black)
                Text("Milo's notes")
                    .font(.custom(AppFont.main, size: 17, relativeTo: .headline))
                    .foregroundStyle(Theme.mainText)
            }
            if let text {
                Text(text)
                    .font(.custom(AppFont.small, size: 21, relativeTo: .body))
                    .foregroundStyle(Theme.smallText)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            } else {
                WritingIndicator()
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.panel))
        .accessibilityElement(children: .combine)
    }
}

/// "Writing" with three dots that pulse in turn.
private struct WritingIndicator: View {
    var body: some View {
        HStack(spacing: 4) {
            Text("Writing")
                .font(.custom(AppFont.small, size: 21, relativeTo: .body))
                .foregroundStyle(Theme.smallText.opacity(0.7))
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(Theme.smallText.opacity(0.7))
                    .frame(width: 5, height: 5)
                    .phaseAnimator([0.25, 1.0]) { dot, phase in
                        dot.opacity(phase)
                    } animation: { _ in
                        .easeInOut(duration: 0.5).delay(Double(index) * 0.18)
                    }
            }
        }
        .accessibilityLabel("Writing Milo's notes")
    }
}

/// Every diary entry, newest first: the story of your training.
struct DiaryView: View {
    @EnvironmentObject private var store: WorkoutLogStore

    var body: some View {
        let entries = store.sessions.filter { !$0.isActive && $0.diary != nil }
        List {
            Group {
                if entries.isEmpty {
                    Text("Finish a workout and Milo will write the first entry.")
                        .appFont(.subheadline)
                }
                ForEach(entries) { session in
                    NavigationLink(value: session) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(session.startedAt.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                                .appFont(.caption)
                            Text(session.name)
                                .appFont(.headline)
                            Text(session.diary ?? "")
                                .font(.custom(AppFont.small, size: 19, relativeTo: .body))
                                .foregroundStyle(Theme.smallText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .listRowBackground(Theme.panel)
        }
        .themedList()
        .navigationTitle("Training diary")
    }
}
