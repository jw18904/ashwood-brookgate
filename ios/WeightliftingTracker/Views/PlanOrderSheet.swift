import SwiftUI

/// Reorder a workout's exercises by dragging, and link neighbours into supersets (2–4).
/// Used before a workout (setup) and during one (from the ⋯ menu).
struct PlanOrderSheet<Item: SupersetLinkable & Identifiable>: View {
    @Environment(\.dismiss) private var dismiss

    @State private var items: [Item]
    let name: (Item) -> String
    let detail: (Item) -> String
    let onDone: ([Item]) -> Void

    init(items: [Item], name: @escaping (Item) -> String, detail: @escaping (Item) -> String,
         onDone: @escaping ([Item]) -> Void) {
        _items = State(initialValue: items)
        self.name = name
        self.detail = detail
        self.onDone = onDone
    }

    var body: some View {
        let letters = items.supersetLetters()
        NavigationStack {
            List {
                Section {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        HStack(spacing: 12) {
                            Capsule()
                                .fill(item.supersetID == nil ? Color.clear : Color.white)
                                .frame(width: 4)
                                .padding(.vertical, -6)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(name(item))
                                    .lineLimit(1)
                                Text(item.supersetID.flatMap { letters[$0] }.map { "Superset \($0) · \(detail(item))" } ?? detail(item))
                                    .appFont(.caption)
                            }
                            Spacer(minLength: 8)
                            if index + 1 < items.count {
                                let linked = items.isLinkedToNext(index)
                                Button {
                                    withAnimation(.snappy) { items = items.togglingLink(after: index) }
                                } label: {
                                    Image(systemName: linked ? "link.circle.fill" : "link.circle")
                                        .font(.title2)
                                        .foregroundStyle(linked ? Color.black : Color.white)
                                }
                                .buttonStyle(.borderless)
                                .disabled(!linked && !items.canLink(after: index))
                                .accessibilityLabel(linked ? "Unlink from the next exercise" : "Superset with the next exercise")
                            }
                        }
                    }
                    .onMove { from, to in
                        withAnimation(.snappy) {
                            items.move(fromOffsets: from, toOffset: to)
                            items = items.normalizedSupersets()
                        }
                    }
                    .listRowBackground(Theme.panel)
                } footer: {
                    Text("Drag ≡ to reorder. Tap the link to superset an exercise with the one below it (up to 4 together). In a superset you do one set of each, back to back, then rest.")
                        .appFont(.footnote)
                }
            }
            .environment(\.editMode, .constant(.active))
            .themedList()
            .navigationTitle("Order & supersets")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .tint(.white)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        onDone(items)
                        dismiss()
                    }
                    .tint(.white)
                }
            }
            .sensoryFeedback(.selection, trigger: items.map(\.supersetID))
        }
    }
}

/// Between two exercise cards on the setup screen: tap to superset them (or unlink).
struct SupersetLinkChip: View {
    let linked: Bool
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(linked ? "Superset · tap to unlink" : "Superset with next",
                  systemImage: linked ? "link" : "plus")
                .font(.custom(AppFont.main, size: 13, relativeTo: .caption))
                .foregroundStyle(linked ? Color.white : Color.black)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Capsule().fill(linked ? Color.black : Color.white.opacity(0.45)))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .frame(maxWidth: .infinity)
    }
}
