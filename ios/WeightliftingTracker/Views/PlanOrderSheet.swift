import SwiftUI

/// Reorder a workout's exercises by dragging, and group them into supersets (2–4). "Set up a
/// superset" puts a tick box on every exercise; the ticked ones go together where the first of
/// them was. A superset moves as one, with a white bracket down its side; Split undoes it.
/// Used before a workout (setup) and during one (from the ⋯ menu).
struct PlanOrderSheet<Item: SupersetLinkable & Identifiable>: View {
    @Environment(\.dismiss) private var dismiss

    @State private var items: [Item]
    /// Choosing exercises for a new superset, and the ones ticked so far.
    @State private var picking = false
    @State private var picked: Set<Item.ID> = []
    let name: (Item) -> String
    let detail: (Item) -> String
    /// Exercises already finished (in a live workout), shown with a tick.
    let isDone: (Item) -> Bool
    let onDone: ([Item]) -> Void

    init(items: [Item], name: @escaping (Item) -> String, detail: @escaping (Item) -> String,
         isDone: @escaping (Item) -> Bool = { _ in false },
         onDone: @escaping ([Item]) -> Void) {
        _items = State(initialValue: items)
        self.name = name
        self.detail = detail
        self.isDone = isDone
        self.onDone = onDone
    }

    /// A row in the list: one exercise on its own, or a whole superset.
    private struct Block: Identifiable {
        let id: Item.ID
        let range: ClosedRange<Int>
    }

    private var blocks: [Block] {
        var result: [Block] = []
        var i = 0
        while i < items.count {
            let run = items.supersetRun(containing: i)
            result.append(Block(id: items[run.lowerBound].id, range: run))
            i = run.upperBound + 1
        }
        return result
    }

    var body: some View {
        let letters = items.supersetLetters()
        NavigationStack {
            List {
                Section {
                    if picking {
                        Text(picked.count < 2 ? "Tick 2 to 4 exercises to do together."
                             : "\(picked.count) ticked. Press Done to make them a superset.")
                            .appFont(.subheadline)
                    } else {
                        Button {
                            withAnimation(.snappy) {
                                picked = []
                                picking = true
                            }
                        } label: {
                            Label("Set up a superset", systemImage: "plus.circle")
                        }
                        .tint(.white)
                        .disabled(items.count < 2)
                    }
                }
                .listRowBackground(Theme.panel)

                Section {
                    ForEach(blocks) { block in
                        blockRow(block.range, letters: letters)
                    }
                    .onMove(perform: moveBlocks)
                    .listRowBackground(Theme.panel)
                } footer: {
                    Text(picking
                         ? "They'll go together, in this order, where the first one you ticked is now."
                         : "Drag ≡ to reorder; a superset moves as one. In a superset you do one set of each, back to back, then rest.")
                        .appFont(.footnote)
                }
            }
            .environment(\.editMode, .constant(picking ? .inactive : .active))
            .themedList()
            .navigationTitle(picking ? "Set up a superset" : "Order & supersets")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                if picking {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") {
                            withAnimation(.snappy) { picking = false }
                        }
                        .tint(.white)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done", action: makeSuperset)
                            .tint(.white)
                            .disabled(picked.count < 2)
                    }
                } else {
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
            }
            .sensoryFeedback(.selection, trigger: picked)
            .sensoryFeedback(.success, trigger: items.map(\.supersetID)) { _, _ in !picking }
        }
    }

    @ViewBuilder
    private func blockRow(_ range: ClosedRange<Int>, letters: [UUID: String]) -> some View {
        if range.count == 1 {
            itemRow(items[range.lowerBound])
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Superset \(items[range.lowerBound].supersetID.flatMap { letters[$0] } ?? "")")
                        .font(.appFont(.headline))
                        .foregroundStyle(Theme.mainText)
                    Spacer()
                    if !picking {
                        Button("Split") {
                            withAnimation(.snappy) { items = items.splittingSuperset(containing: range.lowerBound) }
                        }
                        .buttonStyle(.borderless)
                        .tint(.white)
                    }
                }
                // One white bracket round all the superset's exercises.
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(range), id: \.self) { index in
                        itemRow(items[index])
                    }
                }
                .padding(.leading, 18)
                .padding(.vertical, 2)
                .overlay(alignment: .leading) {
                    SupersetBracketShape()
                        .stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                        .frame(width: 10)
                }
            }
        }
    }

    private func itemRow(_ item: Item) -> some View {
        let isPicked = picked.contains(item.id)
        return HStack(spacing: 12) {
            if picking {
                Image(systemName: isPicked ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isPicked ? Color.black : Color.white)
                    .opacity(isPicked || picked.count < [Item].maxSupersetSize ? 1 : 0.35)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(name(item))
                    .lineLimit(1)
                Text(detail(item))
                    .appFont(.caption)
            }
            Spacer(minLength: 8)
            if !picking && isDone(item) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.black)
                    .accessibilityLabel("Done")
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard picking else { return }
            if isPicked {
                picked.remove(item.id)
            } else if picked.count < [Item].maxSupersetSize {
                picked.insert(item.id)
            }
        }
        .accessibilityAddTraits(picking ? (isPicked ? [.isButton, .isSelected] : .isButton) : [])
    }

    private func makeSuperset() {
        let indices = Set(items.indices.filter { picked.contains(items[$0].id) })
        withAnimation(.snappy) {
            items = items.groupedIntoSuperset(indices)
            picking = false
            picked = []
        }
    }

    /// Moves whole rows: a superset moves as one.
    private func moveBlocks(from source: IndexSet, to destination: Int) {
        var chunks = blocks.map { Array(items[$0.range]) }
        chunks.move(fromOffsets: source, toOffset: destination)
        withAnimation(.snappy) { items = chunks.flatMap { $0 }.normalizedSupersets() }
    }
}

/// A "[" down the left of a superset's exercises.
struct SupersetBracketShape: Shape {
    func path(in rect: CGRect) -> Path {
        let x = rect.minX + 1.5
        var path = Path()
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: x, y: rect.minY))
        path.addLine(to: CGPoint(x: x, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        return path
    }
}

/// One card's piece of the white bracket down the left of a superset, on screens where each
/// exercise is its own card. Each piece reaches half the gap to the next card (`overhang`), so
/// together they read as a single bracket.
struct SupersetBracket: View {
    let part: SupersetBracketPart
    var overhang: CGFloat = 6

    var body: some View {
        GeometryReader { geometry in
            Path { path in
                let x: CGFloat = 1.5
                let tick: CGFloat = 10
                let height = geometry.size.height
                if part == .top {
                    path.move(to: CGPoint(x: tick, y: 0))
                    path.addLine(to: CGPoint(x: x, y: 0))
                } else {
                    path.move(to: CGPoint(x: x, y: -overhang))
                }
                if part == .bottom {
                    path.addLine(to: CGPoint(x: x, y: height))
                    path.addLine(to: CGPoint(x: tick, y: height))
                } else {
                    path.addLine(to: CGPoint(x: x, y: height + overhang))
                }
            }
            .stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }
        .frame(width: 12)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
