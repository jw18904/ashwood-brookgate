import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var logStore: WorkoutLogStore
    @Environment(\.selectedTab) private var selectedTab
    /// Changed when leaving this tab, so its page starts at the top again next time.
    @State private var scrollReset = UUID()

    @State private var selectedDate = Calendar.current.startOfDay(for: Date())
    @State private var displayedMonth = Calendar.current.dateInterval(of: .month, for: Date())!.start

    var body: some View {
        NavigationStack {
            List {
                Group {
                Section {
                    MonthCalendarView(
                        displayedMonth: $displayedMonth,
                        selectedDate: $selectedDate,
                        loggedDays: logStore.loggedDays
                    )
                }
                .listRowBackground(Theme.panel)

                // Progress charts between the calendar and the chosen day's workouts.
                StrengthSections()

                Section(selectedDate.formatted(date: .complete, time: .omitted)) {
                    let daySessions = logStore.sessions(on: selectedDate)
                    let entries = logStore.looseEntries(on: selectedDate)
                    if daySessions.isEmpty && entries.isEmpty {
                        Text("No exercises logged")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(daySessions) { session in
                        NavigationLink(value: session) {
                            SessionSummaryRow(session: session)
                        }
                    }
                    ForEach(entries) { entry in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.displayText)
                                Text(entry.workoutLabel)
                                    .appFont(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if logStore.isPersonalRecord(entry) {
                                PRBadge()
                            }
                            Text(entry.date, style: .time)
                                .appFont(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { offsets in
                        offsets.map { entries[$0] }.forEach(logStore.delete)
                    }
                }
                            }
                .listRowBackground(Theme.panel)

                // The Milo figure as a sign-off under the day's workouts.
                Section {
                    // Tap him: he turns round (see MiloLogo).
                    MiloLogo()
                        .frame(height: 76)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .padding(.top, 8)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            .id(scrollReset)
            .onChange(of: selectedTab) { old, _ in if old == .history { scrollReset = UUID() } }
            .themedList()
            // No top bar: the title sits where the Workout tab's greeting does (28 points down).
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack(alignment: .center) {
                    Text("History")
                        .appFont(.largeTitle)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 12)
                    NavigationLink {
                        DiaryView()
                    } label: {
                        Image(systemName: "book.closed")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(Theme.mainText)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Training diary")
                }
                .padding(.horizontal, 16)
                .padding(.top, 28)
                .padding(.bottom, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.background)
            }
            .navigationDestination(for: WorkoutSession.self) { session in
                SessionDetailView(session: session)
            }
        }
    }
}

struct MonthCalendarView: View {
    @Binding var displayedMonth: Date
    @Binding var selectedDate: Date
    let loggedDays: Set<Date>

    private let calendar = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Button { changeMonth(by: -1) } label: {
                    Image(systemName: "chevron.left")
                }
                .accessibilityLabel("Previous month")

                Spacer()
                Text(displayedMonth.formatted(.dateTime.month(.wide).year()))
                    .appFont(.headline)
                Spacer()

                Button { changeMonth(by: 1) } label: {
                    Image(systemName: "chevron.right")
                }
                .accessibilityLabel("Next month")
            }
            .buttonStyle(.borderless)
            .tint(.white)

            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .appFont(.caption2)
                        .foregroundStyle(.secondary)
                }
                ForEach(Array(dayCells.enumerated()), id: \.offset) { _, day in
                    if let day {
                        dayCell(day)
                    } else {
                        Color.clear.frame(height: 44)
                    }
                }
            }
        }
        .padding(.vertical, 8)
    }

    private func dayCell(_ day: Date) -> some View {
        let isSelected = calendar.isDate(day, inSameDayAs: selectedDate)
        let isToday = calendar.isDateInToday(day)
        let hasLog = loggedDays.contains(day)

        return Button {
            selectedDate = day
        } label: {
            VStack(spacing: 3) {
                Text("\(calendar.component(.day, from: day))")
                    .appFont(.body)
                    .foregroundStyle(Theme.mainText)
                    .underline(isToday && !isSelected)
                Circle()
                    .fill(hasLog ? (isSelected ? Color.white : Color.black) : Color.clear)
                    .frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isSelected ? Color.black : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
        .accessibilityValue(hasLog ? "Exercises logged" : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Weekday initials ordered from the locale's first day of the week.
    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    /// Leading blanks, then one start-of-day date per day of the displayed month.
    private var dayCells: [Date?] {
        guard let range = calendar.range(of: .day, in: .month, for: displayedMonth) else { return [] }
        let weekday = calendar.component(.weekday, from: displayedMonth)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        let days = range.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: displayedMonth) }
        return Array(repeating: nil, count: leading) + days
    }

    private func changeMonth(by value: Int) {
        if let month = calendar.date(byAdding: .month, value: value, to: displayedMonth) {
            displayedMonth = month
        }
    }
}

#Preview {
    HistoryView()
        .environmentObject(WorkoutLogStore())
}
