import SwiftUI

// MARK: - Dashboard Warm Sunset Panorama Header

struct DashboardSunsetHeader: View {
    let greeting: String
    let dateLabel: String
    let dailyPoints: Int
    let dailyTarget: Int
    let weeklyPoints: Int
    let weeklyTarget: Int
    let weeklyPassed: Bool
    let isLockedNow: Bool
    let statusLine: String
    let onTapScore: () -> Void

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            GeometryReader { geo in
                Image("HomeSunset")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
            }
            LinearGradient(
                colors: [
                    Color(red: 0.063, green: 0.145, blue: 0.102).opacity(0.98),
                    Color(red: 0.067, green: 0.153, blue: 0.098).opacity(0.84),
                    Color.clear,
                ],
                startPoint: .bottom,
                endPoint: .top
            )

            VStack(alignment: .leading, spacing: 8) {
                Text(dateLabel.uppercased())
                    .font(.caption2.weight(.heavy))
                    .tracking(1.6)
                    .foregroundColor(PaperTheme.accent)
                Text(greeting)
                    .font(.system(size: 34, weight: .regular, design: .serif))
                    .foregroundColor(PaperTheme.ink)

                Button(action: onTapScore) {
                    HStack(spacing: 12) {
                        HStack(spacing: 5) {
                            Text("Today")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(PaperTheme.muted)
                            Text("\(dailyPoints)/\(dailyTarget)")
                                .font(.caption.weight(.bold))
                                .monospacedDigit()
                                .foregroundColor(PaperTheme.ink)
                        }
                        HStack(spacing: 5) {
                            Text("Week")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(PaperTheme.muted)
                            Text("\(weeklyPoints)/\(weeklyTarget)")
                                .font(.caption.weight(.bold))
                                .monospacedDigit()
                                .foregroundColor(weeklyPassed ? PaperTheme.sage : PaperTheme.accent)
                        }
                        Spacer()
                        HStack(spacing: 4) {
                            Image(systemName: isLockedNow ? "lock.fill" : "lock.open.fill")
                                .font(.caption2.weight(.bold))
                            Text(statusLine)
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                        }
                        .foregroundColor(isLockedNow ? PaperTheme.crimson : PaperTheme.sage)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(PaperTheme.card.opacity(0.86))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(PaperTheme.cardBorder, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(16)
        }
        .frame(height: 224)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(PaperTheme.cardBorder, lineWidth: 1)
        )
    }
}

// MARK: - Dismissible Score & Journal Detail Sheet

struct ScoreDetailSheet: View {
    @ObservedObject var api: APIClient
    let onOpenJournal: (String?) -> Void
    let onOpenSorting: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let s = api.status, let sc = s.score {
                        let nights = sc.journalThisWeek ?? 0
                        let bonus = sc.journalBonus ?? 0
                        let passed = sc.weeklyPassed == true
                        let overdue = sc.journalOverdueDate ?? ""
                        let score100 = min(100, max(0, sc.dailyScore100 ?? sc.dailyPoints))
                        let momentum = s.effectiveMomentum30 ?? sc.momentum30

                        // Daily /100 hero + 30-dot momentum grid
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .firstTextBaseline) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("TODAY")
                                        .font(.caption2.weight(.bold))
                                        .tracking(1)
                                        .foregroundColor(PaperTheme.muted)
                                    Text("\(score100)/100")
                                        .font(.system(size: 34, weight: .bold, design: .monospaced))
                                        .foregroundColor(score100 >= 100 ? PaperTheme.sage : PaperTheme.ink)
                                }
                                Spacer()
                                Text("Week \(sc.weeklyPoints)/\(sc.weeklyTarget)")
                                    .font(.caption.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundColor(passed ? PaperTheme.sage : PaperTheme.muted)
                            }
                            Momentum30GridView(momentum: momentum, dotSize: 8, spacing: 4, columns: 10, showCaption: true)
                            if let rolling = momentum?.rolling5dAvg {
                                Text("5-day rolling average: \(rolling)/100")
                                    .font(.caption)
                                    .foregroundColor(PaperTheme.muted)
                            }
                        }
                        .padding(16)
                        .liquidGlassCard(cornerRadius: 16)

                        // Weekly result card
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Weekly Goal")
                                    .font(.headline)
                                    .foregroundColor(PaperTheme.ink)
                                Spacer()
                                Text(passed ? "Passed" : "In Progress")
                                    .font(.caption.weight(.bold))
                                    .foregroundColor(passed ? PaperTheme.sage : PaperTheme.accent)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background((passed ? PaperTheme.sage : PaperTheme.accentFill).opacity(0.16))
                                    .clipShape(Capsule())
                            }
                            Text("\(sc.weeklyPoints) / \(sc.weeklyTarget) points · \(nights)/4 journal nights\(bonus > 0 ? " (+\(bonus) bonus)" : "")")
                                .font(.subheadline.weight(.medium))
                                .monospacedDigit()
                                .foregroundColor(PaperTheme.ink)

                            if sc.weeklyPoints >= sc.weeklyTarget && nights < 4 {
                                let rem = 4 - nights
                                Text("\(sc.weeklyTarget) points reached. \(rem) more journal night\(rem == 1 ? "" : "s") needed to pass.")
                                    .font(.caption)
                                    .foregroundColor(PaperTheme.amber)
                            } else if nights >= 4 && sc.weeklyPoints < sc.weeklyTarget {
                                Text("4 journal nights complete. \(sc.weeklyTarget - sc.weeklyPoints) points left to pass.")
                                    .font(.caption)
                                    .foregroundColor(PaperTheme.muted)
                            }
                            if let assignedMax = sc.assignedWeeklyMax, assignedMax < sc.weeklyTarget {
                                Button {
                                    dismiss()
                                    onOpenSorting()
                                } label: {
                                    Text("Assigned schedule reaches \(assignedMax) pts — assign extras from Sorting to reach \(sc.weeklyTarget).")
                                        .font(.caption.weight(.medium))
                                        .foregroundColor(PaperTheme.accent)
                                        .multilineTextAlignment(.leading)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(16)
                        .liquidGlassCard(cornerRadius: 16)

                        // Journal status card
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Evening Journal")
                                    .font(.headline)
                                    .foregroundColor(PaperTheme.ink)
                                Spacer()
                                Text("\(nights)/4 nights")
                                    .font(.caption.weight(.bold))
                                    .monospacedDigit()
                                    .foregroundColor(nights >= 4 ? PaperTheme.sage : PaperTheme.muted)
                            }
                            if !overdue.isEmpty {
                                Text("Overdue entry for \(overdue) — finish 30+ words to clear.")
                                    .font(.caption)
                                    .foregroundColor(PaperTheme.crimson)
                            } else if sc.journalRequiredTonight == true {
                                Text("Due by 9 PM tonight to stay on pace for 4 nights this week.")
                                    .font(.caption)
                                    .foregroundColor(PaperTheme.amber)
                            } else if nights >= 4 {
                                Text("4 nights earned. Extra nights add +10 bonus points each.")
                                    .font(.caption)
                                    .foregroundColor(PaperTheme.sage)
                            } else {
                                Text("Any 4 nights Mon–Sun (30+ words). Nights 5–7 add +10 each.")
                                    .font(.caption)
                                    .foregroundColor(PaperTheme.muted)
                            }
                            Button {
                                dismiss()
                                onOpenJournal(overdue.isEmpty ? nil : overdue)
                            } label: {
                                Text(overdue.isEmpty ? "Open Journal" : "Complete \(overdue) Journal")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(PaperTheme.accentInk)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(PaperTheme.accentFill)
                                    .cornerRadius(6)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(16)
                        .liquidGlassCard(cornerRadius: 16)

                        // Phone access card
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Phone Access")
                                    .font(.headline)
                                    .foregroundColor(PaperTheme.ink)
                                Spacer()
                                Text(s.isPhoneLocked ? "Phone Locked" : "Unlocked")
                                    .font(.caption.weight(.bold))
                                    .foregroundColor(s.isPhoneLocked ? PaperTheme.crimson : PaperTheme.sage)
                            }
                            Text(s.unlock?.reason ?? s.inconsolableMessage)
                                .font(.caption)
                                .foregroundColor(PaperTheme.muted)
                            Text("Laptop stays usable at all times. Music, podcasts, camera and journal remain available.")
                                .font(.caption2)
                                .foregroundColor(PaperTheme.muted)
                        }
                        .padding(16)
                        .liquidGlassCard(cornerRadius: 16)
                    }
                }
                .padding()
            }
            .pagePaper(.gold)
            .navigationTitle("Progress & Rules")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Deliberate Tap-to-Start Clutter Sweep Card

struct SweepTimerCard: View {
    let chore: Chore
    let sweepUntil: Int
    let sweepMinutes: Int
    let onStart: () -> Void

    @State private var nowTS: TimeInterval = Date().timeIntervalSince1970
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var remainingSec: Int {
        max(0, sweepUntil - Int(nowTS))
    }

    private var isRunning: Bool { remainingSec > 0 }

    private var formattedRemaining: String {
        let m = remainingSec / 60
        let s = remainingSec % 60
        return String(format: "%d:%02d remaining", m, s)
    }

    var body: some View {
        HStack(spacing: 12) {
            AppIconBadge(
                systemName: chore.completedToday ? "checkmark.circle.fill" : "timer",
                tint: chore.completedToday ? PaperTheme.sage : PaperTheme.accent,
                size: 48
            )
            VStack(alignment: .leading, spacing: 5) {
                Text(sweepMinutes > 0 ? "\(sweepMinutes)-minute clutter sweep" : chore.title)
                    .font(.headline.weight(.semibold))
                    .foregroundColor(chore.completedToday ? PaperTheme.muted : PaperTheme.ink)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    if chore.completedToday {
                        MetadataPill(text: "Completed", icon: "checkmark", tint: PaperTheme.sage)
                    } else if isRunning {
                        MetadataPill(text: formattedRemaining, icon: "timer", tint: PaperTheme.amber)
                    } else {
                        MetadataPill(text: "\(sweepMinutes) min", icon: "clock", tint: PaperTheme.muted)
                        if let pts = chore.points, pts > 0 {
                            MetadataPill(text: "+\(pts)", tint: PaperTheme.accent)
                        }
                    }
                }
            }
            Spacer(minLength: 4)
            if !chore.completedToday && !isRunning {
                Button(action: onStart) {
                    Text("Start")
                        .font(.caption.weight(.bold))
                        .foregroundColor(PaperTheme.accentInk)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(PaperTheme.accentFill)
                        .clipShape(Capsule())
                }
                .buttonStyle(GlassPressButtonStyle())
            } else if isRunning {
                MetadataPill(text: "Active", tint: PaperTheme.amber)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .liquidGlassCard(cornerRadius: 18, tint: isRunning ? PaperTheme.accent : (chore.completedToday ? PaperTheme.sage : .clear))
        .onReceive(timer) { dt in
            nowTS = dt.timeIntervalSince1970
        }
    }
}

// MARK: - Searchable, Dismissible Sorting Folder Sheet (Chores + Life)

struct SortingSheetView: View {
    @ObservedObject var api: APIClient
    @Environment(\.dismiss) private var dismiss

    @State private var filter: String = "all" // all | chores | life
    @State private var searchText: String = ""
    @State private var selectedChore: Chore? = nil
    @State private var selectedTodo: TodoItem? = nil
    @State private var showSuggestedPreview = false
    @State private var actionError: String? = nil

    // Editor state
    @State private var editSlot: String = "PM"
    @State private var editMode: String = "weekdays" // once | weekdays | interval
    @State private var editDays: Set<Int> = [0]
    @State private var editDate: Date = Date()
    @State private var editInterval: Int = 10

    private static let dayNames = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    private var unsortedChores: [Chore] {
        let list = api.status?.triage?.chores ?? []
        guard !searchText.isEmpty else { return list }
        let q = searchText.lowercased()
        return list.filter { $0.title.lowercased().contains(q) }
    }

    private var unsortedTodos: [TodoItem] {
        let list = api.status?.triage?.todos ?? []
        guard !searchText.isEmpty else { return list }
        let q = searchText.lowercased()
        return list.filter { $0.title.lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Weekday workload preview bar
                    if let loads = api.status?.weekdayLoads {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("This week")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(PaperTheme.muted)
                            HStack(spacing: 6) {
                                ForEach(0..<7, id: \.self) { idx in
                                    let cnt = loads["\(idx)"] ?? 0
                                    VStack(spacing: 2) {
                                        Text(SortingSheetView.dayNames[idx])
                                            .font(.caption2.weight(.semibold))
                                            .foregroundColor(PaperTheme.muted)
                                        Text("\(cnt)")
                                            .font(.caption.weight(.bold))
                                            .monospacedDigit()
                                            .foregroundColor(cnt > 2 ? PaperTheme.amber : PaperTheme.ink)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(PaperTheme.card)
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(cnt > 2 ? PaperTheme.amber.opacity(0.5) : PaperTheme.cardBorder))
                                    .cornerRadius(4)
                                }
                            }
                        }
                    }

                    // Filter pills (only show when both Chores and Life have items)
                    if !unsortedChores.isEmpty && !unsortedTodos.isEmpty {
                        HStack(spacing: 8) {
                            filterPill("All", key: "all")
                            filterPill("Chores (\(unsortedChores.count))", key: "chores")
                            filterPill("Life (\(unsortedTodos.count))", key: "life")
                        }
                    }

                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundColor(PaperTheme.muted)
                        TextField("Search", text: $searchText)
                            .font(.subheadline)
                        if !searchText.isEmpty {
                            Button { searchText = "" } label: {
                                Image(systemName: "xmark.circle.fill").foregroundColor(PaperTheme.muted)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(10)
                    .background(PaperTheme.editorField)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(PaperTheme.cardBorder))
                    .cornerRadius(6)

                    if let preview = api.status?.suggestedWeekPreview, !preview.isEmpty {
                        Button {
                            showSuggestedPreview.toggle()
                        } label: {
                            HStack {
                                Image(systemName: "calendar.badge.plus")
                                Text(showSuggestedPreview ? "Hide preview" : "Preview schedule (\(preview.count))")
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                Image(systemName: showSuggestedPreview ? "chevron.up" : "chevron.down")
                            }
                            .foregroundColor(PaperTheme.accent)
                            .padding(12)
                            .background(PaperTheme.pendingFill)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(PaperTheme.accent.opacity(0.35)))
                            .cornerRadius(6)
                        }
                        .buttonStyle(.plain)

                        if showSuggestedPreview {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(preview) { item in
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.title).font(.subheadline.weight(.semibold)).foregroundColor(PaperTheme.ink)
                                            Text(item.note).font(.caption).foregroundColor(PaperTheme.muted)
                                        }
                                        Spacer()
                                        let slotStyle = TimeSlotStyle.from(item.slot)
                                        MetadataPill(text: slotStyle.label, icon: slotStyle.icon, tint: slotStyle.tint)
                                    }
                                }
                                Button {
                                    Task {
                                        actionError = await api.applySuggestedWeek()
                                        showSuggestedPreview = false
                                    }
                                } label: {
                                    Text("Apply Schedule")
                                        .font(.subheadline.weight(.bold))
                                        .foregroundColor(PaperTheme.accentInk)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(PaperTheme.accentFill)
                                        .cornerRadius(6)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(14)
                            .liquidGlassCard(cornerRadius: 14)
                        }
                    }

                    if let err = actionError {
                        Text(err).font(.caption).foregroundColor(PaperTheme.crimson)
                    }

                    // Inline assignment editor if an item is selected
                    if let ch = selectedChore {
                        choreAssignEditor(ch)
                    } else if let td = selectedTodo {
                        todoAssignEditor(td)
                    }

                    // Chores list
                    if filter != "life" && !unsortedChores.isEmpty {
                        Text("Chores")
                            .font(.caption.weight(.bold))
                            .foregroundColor(PaperTheme.muted)
                        ForEach(unsortedChores) { ch in
                            HStack(spacing: 8) {
                                Button {
                                    selectedTodo = nil
                                    selectedChore = ch
                                    editSlot = ch.timeSlot ?? "PM"
                                    if ch.isMaintenance || ch.scheduleType == "interval" {
                                        editMode = "interval"
                                        editInterval = max(1, ch.intervalDays)
                                    } else {
                                        editMode = "weekdays"
                                        let parsed = (ch.scheduleDays ?? "0").split(separator: ",").compactMap { Int($0) }
                                        editDays = Set(parsed.isEmpty ? [0] : parsed)
                                    }
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(ch.title).font(.subheadline.weight(.semibold)).foregroundColor(PaperTheme.ink)
                                            Text(ch.isMaintenance ? "Every \(ch.intervalDays) days" : ((ch.points ?? 0) > 0 ? "+\(ch.points ?? 0) pts" : "Flexible"))
                                                .font(.caption).foregroundColor(PaperTheme.muted)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(PaperTheme.muted)
                                    }
                                    .padding(12)
                                    .liquidGlassCard(cornerRadius: 14)
                                }
                                .buttonStyle(.plain)

                                Button {
                                    if selectedChore?.id == ch.id { selectedChore = nil }
                                    api.deleteChoreWithUndo(ch)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(PaperTheme.crimson)
                                        .frame(width: 40, height: 48)
                                        .background(PaperTheme.crimson.opacity(0.14))
                                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(PaperTheme.crimson.opacity(0.35)))
                                        .cornerRadius(6)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Erase \(ch.title)")
                            }
                        }
                    }

                    // Life list
                    if filter != "chores" && !unsortedTodos.isEmpty {
                        Text("Life")
                            .font(.caption.weight(.bold))
                            .foregroundColor(PaperTheme.muted)
                        ForEach(unsortedTodos) { td in
                            HStack(spacing: 8) {
                                Button {
                                    selectedChore = nil
                                    selectedTodo = td
                                    editSlot = "Lunch"
                                    editDate = Date()
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(td.title).font(.subheadline.weight(.semibold)).foregroundColor(PaperTheme.ink)
                                            if !td.notes.isEmpty {
                                                Text(td.notes).font(.caption).foregroundColor(PaperTheme.muted).lineLimit(1)
                                            }
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(PaperTheme.muted)
                                    }
                                    .padding(12)
                                    .liquidGlassCard(cornerRadius: 14)
                                }
                                .buttonStyle(.plain)

                                Button {
                                    if selectedTodo?.id == td.id { selectedTodo = nil }
                                    api.deleteTodoWithUndo(td)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(PaperTheme.crimson)
                                        .frame(width: 40, height: 48)
                                        .background(PaperTheme.crimson.opacity(0.14))
                                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(PaperTheme.crimson.opacity(0.35)))
                                        .cornerRadius(6)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Erase \(td.title)")
                            }
                        }
                    }

                    if unsortedChores.isEmpty && unsortedTodos.isEmpty {
                        Text(searchText.isEmpty ? "Everything scheduled" : "No results")
                            .font(.subheadline)
                            .foregroundColor(PaperTheme.muted)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 28)
                    }
                }
                .padding()
            }
            .destinationPaper(.unsorted)
            .navigationTitle("Sorting")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func filterPill(_ label: String, key: String) -> some View {
        Button { filter = key } label: {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundColor(filter == key ? PaperTheme.accentInk : PaperTheme.muted)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(filter == key ? PaperTheme.accentFill : PaperTheme.card)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func slotPicker() -> some View {
        HStack(spacing: 8) {
            ForEach(TimeSlotStyle.allCases, id: \.rawValue) { style in
                let isSel = editSlot == style.rawValue
                Button { editSlot = style.rawValue } label: {
                    HStack(spacing: 5) {
                        Image(systemName: style.icon)
                            .font(.caption.weight(.semibold))
                        Text(style.label)
                            .font(.caption.weight(.bold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(isSel ? style.tint : PaperTheme.elevated)
                    .foregroundColor(isSel ? PaperTheme.accentInk : style.tint)
                    .cornerRadius(6)
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func choreAssignEditor(_ ch: Chore) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Assign · \(ch.title)")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(PaperTheme.ink)
                Spacer()
                Button("Cancel") { selectedChore = nil }
                    .font(.caption)
                    .foregroundColor(PaperTheme.muted)
            }
            slotPicker()
            Picker("Schedule", selection: $editMode) {
                Text("Weekdays").tag("weekdays")
                Text("One date").tag("once")
                Text("Every N days").tag("interval")
            }
            .pickerStyle(.segmented)

            if editMode == "weekdays" {
                HStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { idx in
                        let sel = editDays.contains(idx)
                        Button {
                            if sel { editDays.remove(idx) } else { editDays.insert(idx) }
                        } label: {
                            Text(SortingSheetView.dayNames[idx])
                                .font(.caption2.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(sel ? PaperTheme.accentFill : PaperTheme.elevated)
                                .foregroundColor(sel ? PaperTheme.accentInk : PaperTheme.ink)
                                .cornerRadius(4)
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                DatePicker(editMode == "interval" ? "First due date" : "Date", selection: $editDate, displayedComponents: .date)
                    .font(.subheadline)
                if editMode == "interval" {
                    Stepper("Every \(editInterval) days", value: $editInterval, in: 1...365)
                        .font(.subheadline)
                }
            }

            Button {
                let isoFmt = DateFormatter()
                isoFmt.dateFormat = "yyyy-MM-dd"
                var payload: [String: Any] = ["kind": "chore", "id": ch.id, "slot": editSlot, "mode": editMode]
                if editMode == "weekdays" {
                    payload["days"] = Array(editDays).sorted()
                } else {
                    payload["day"] = isoFmt.string(from: editDate)
                    if editMode == "interval" { payload["interval_days"] = editInterval }
                }
                Task {
                    actionError = await api.planTask(payload)
                    if actionError == nil { selectedChore = nil }
                }
            } label: {
                Text("Save Assignment")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(PaperTheme.accentInk)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(PaperTheme.accentFill)
                    .cornerRadius(6)
            }
            .buttonStyle(.plain)

            Button {
                selectedChore = nil
                api.deleteChoreWithUndo(ch)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "trash")
                    Text("Erase from List")
                }
                .font(.caption.weight(.bold))
                .foregroundColor(PaperTheme.crimson)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(PaperTheme.crimson.opacity(0.14))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(PaperTheme.crimson.opacity(0.35)))
                .cornerRadius(6)
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .liquidGlassCard(cornerRadius: 16, tint: PaperTheme.accent)
    }

    @ViewBuilder
    private func todoAssignEditor(_ td: TodoItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Schedule · \(td.title)")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(PaperTheme.ink)
                Spacer()
                Button("Cancel") { selectedTodo = nil }
                    .font(.caption)
                    .foregroundColor(PaperTheme.muted)
            }
            slotPicker()
            DatePicker("Date", selection: $editDate, displayedComponents: .date)
                .font(.subheadline)
            Button {
                let isoFmt = DateFormatter()
                isoFmt.dateFormat = "yyyy-MM-dd"
                Task {
                    actionError = await api.planTask([
                        "kind": "life",
                        "id": td.id,
                        "slot": editSlot,
                        "mode": "once",
                        "day": isoFmt.string(from: editDate),
                    ])
                    if actionError == nil { selectedTodo = nil }
                }
            } label: {
                Text("Schedule Life Task")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(PaperTheme.accentInk)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(PaperTheme.accentFill)
                    .cornerRadius(6)
            }
            .buttonStyle(.plain)

            Button {
                selectedTodo = nil
                api.deleteTodoWithUndo(td)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "trash")
                    Text("Erase from List")
                }
                .font(.caption.weight(.bold))
                .foregroundColor(PaperTheme.crimson)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(PaperTheme.crimson.opacity(0.14))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(PaperTheme.crimson.opacity(0.35)))
                .cornerRadius(6)
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .liquidGlassCard(cornerRadius: 16, tint: PaperTheme.accent)
    }
}
