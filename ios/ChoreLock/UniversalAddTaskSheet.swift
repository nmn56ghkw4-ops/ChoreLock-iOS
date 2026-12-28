import SwiftUI

enum UniversalTaskKind: String, CaseIterable {
    case chore, life
}

struct UniversalAddTaskSheet: View {
    private enum WhenChoice: String, CaseIterable {
        case today, tomorrow, weekend, pickDate = "date", someday
    }

    @ObservedObject var api: APIClient
    private let defaultWhen: WhenChoice
    private let onSave: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelLength) private var pixel
    @FocusState private var titleFocused: Bool
    @State private var kind: UniversalTaskKind
    @State private var title: String
    @State private var whenChoice: WhenChoice
    @State private var pickedDate: Date
    @State private var priority = "normal" // "urgent" | "important" | "normal"
    @State private var sharedWithLocalValue08X = false
    @State private var showMoreOptions = false
    @State private var useDueTime = false
    @State private var dueTimeDate = Date()
    @State private var repeatMode = "once"
    @State private var durationMinutes = 0
    @State private var requirePhoto = false
    @State private var notes = ""
    @State private var manualDateSet = false
    @State private var manualUrgentSet = false
    @State private var manualSharedSet = false
    @State private var saving = false
    @State private var saveError: String?

    @MainActor
    init(api: APIClient, initialKind: UniversalTaskKind, initialDateISO: String? = nil,
         initialTitle: String = "", onSave: @escaping () -> Void = {}) {
        self.api = api
        self.onSave = onSave
        let date = initialDateISO.flatMap(APIClient.parseLocalISODate) ?? Date()
        let choice: WhenChoice = Calendar.current.isDateInToday(date) ? .today
            : Calendar.current.isDateInTomorrow(date) ? .tomorrow : .pickDate
        defaultWhen = choice
        _kind = State(initialValue: initialKind)
        _title = State(initialValue: initialTitle)
        _pickedDate = State(initialValue: date)
        _whenChoice = State(initialValue: choice)
    }

    nonisolated static func weekendOffset(from date: Date) -> Int {
        let weekday = Calendar.current.component(.weekday, from: date)
        return weekday == 1 ? 0 : max(1, 7 - weekday)
    }

    nonisolated static func smartWeekendDate(from date: Date) -> Date {
        Calendar.current.date(byAdding: .day, value: weekendOffset(from: date), to: date) ?? date
    }

    private var selectedDate: Date {
        let now = Date()
        switch whenChoice {
        case .today, .someday: return now
        case .tomorrow: return Calendar.current.date(byAdding: .day, value: 1, to: now) ?? now
        case .weekend: return Self.smartWeekendDate(from: now)
        case .pickDate: return pickedDate
        }
    }

    private var words: [String] {
        title.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    }

    private var cleanTitle: String {
        words.filter { !["!urgent", "!important", "!normal", "@LocalValue09X"].contains($0.lowercased()) }.joined(separator: " ")
    }

    private func suggestControls() {
        let tokens = words.map { $0.lowercased() }
        if !manualDateSet {
            let phrase = " " + tokens.joined(separator: " ") + " "
            whenChoice = tokens.contains("tomorrow") ? .tomorrow
                : phrase.contains(" this weekend ") ? .weekend : defaultWhen
        }
        if !manualUrgentSet {
            if tokens.contains("!urgent") { priority = "urgent" }
            else if tokens.contains("!important") { priority = "important" }
            else if tokens.contains("!normal") { priority = "normal" }
        }
        if !manualSharedSet { sharedWithLocalValue08X = tokens.contains("@LocalValue09X") }
    }

    @MainActor
    private func save() {
        guard !saving, !cleanTitle.isEmpty else { return }
        saveError = nil
        saving = true
        let date = selectedDate
        let dueISO = whenChoice == .someday ? "" : APIClient.localTodayString(date)
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.dateFormat = "HH:mm"
        let time = useDueTime ? clock.string(from: dueTimeDate) : ""
        let weekday = (Calendar.current.component(.weekday, from: date) + 5) % 7
        let days = repeatMode == "weekly" ? String(weekday) : repeatMode == "daily" ? "0,1,2,3,4,5,6" : ""
        Task {
            let result: MutationResult
            if kind == .chore {
                result = await api.addChoreQuick(title: cleanTitle, dueDate: dueISO, dueTime: time,
                                        requirePhoto: requirePhoto, note: notes, isUrgent: priority == "urgent",
                                        scheduleType: repeatMode, scheduleDays: days, durationMinutes: durationMinutes)
            } else {
                let tier = priority == "urgent" ? "urgent" : (priority == "important" ? "important" : "todo")
                result = await api.addTodo(title: cleanTitle, dueDate: dueISO, tier: tier,
                                  dueTime: time, priority: priority, notes: notes,
                                  sharedWithLocalValue08X: sharedWithLocalValue08X, parseNatural: false, durationMinutes: durationMinutes)
            }
            if case .failed(let message) = result {
                saveError = message
                saving = false
                return
            }
            onSave()
            dismiss()
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("NEW TASK").font(PrecisionType.monoReadout.weight(.bold))
                Spacer()
                PrecisionHardwareKey(title: "CLOSE") { dismiss() }
            }
            .padding(.horizontal, 16).padding(.vertical, 4).precisionBand()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TextField("What needs to get done?", text: $title)
                        .font(PrecisionType.rowTitle)
                        .focused($titleFocused)
                        .padding(12)
                        .background(PaperTheme.editorField)
                        .overlay(Rectangle().strokeBorder(PaperTheme.hairline, lineWidth: pixel))
                        .onChange(of: title, initial: true) { suggestControls() }
                    VStack(alignment: .leading, spacing: 6) {
                        segments(UniversalTaskKind.allCases, selected: kind, label: { $0.rawValue }) { value in
                            kind = value
                            if value == .chore && whenChoice == .someday { whenChoice = .today }
                        }
                        Text(kind == .chore ? "COUNTS TOWARD ACCOUNTABILITY & DAILY SCORE" : "PERSONAL TASK · NO PHONE LOCKOUT")
                            .font(PrecisionType.eyebrow).foregroundStyle(PaperTheme.muted)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("WHEN").foregroundStyle(PaperTheme.dustyBlue)
                        segments(WhenChoice.allCases.filter { kind == .life || $0 != .someday },
                                 selected: whenChoice, label: { $0.rawValue }) { choice in
                            manualDateSet = true
                            whenChoice = choice
                        }
                        if whenChoice == .pickDate {
                            DatePicker("DATE", selection: $pickedDate, displayedComponents: .date)
                                .datePickerStyle(.compact)
                                .onChange(of: pickedDate) { manualDateSet = true }
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            flag("URGENT", active: priority == "urgent", color: PaperTheme.crimson, fill: PaperTheme.Stock.wine.tile) {
                                manualUrgentSet = true
                                priority = "urgent"
                            }
                            flag("IMPORTANT", active: priority == "important", color: PaperTheme.amber, fill: PaperTheme.Stock.gold.tile) {
                                manualUrgentSet = true
                                priority = "important"
                            }
                            flag("NORMAL", active: priority == "normal", color: PaperTheme.muted, fill: PaperTheme.Stock.olive.tile) {
                                manualUrgentSet = true
                                priority = "normal"
                            }
                        }
                        if kind == .life {
                            flag("SHARED · LocalValue10X", active: sharedWithLocalValue08X, color: PaperTheme.sage, fill: PaperTheme.completionFill) {
                                manualSharedSet = true
                                sharedWithLocalValue08X.toggle()
                            }
                        }
                    }
                    PrecisionRule()
                    Button { showMoreOptions.toggle() } label: {
                        HStack {
                            Text("MORE OPTIONS")
                            Spacer()
                            Image(systemName: showMoreOptions ? "chevron.up" : "chevron.down")
                        }
                        .frame(height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if showMoreOptions { options }
                }
                .font(PrecisionType.monoSmall)
                .padding(16)
                .precisionBand()
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .foregroundStyle(PaperTheme.ink)
        .background(PaperTheme.canvas)
        .tint(PaperTheme.dustyBlue)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if let saveError {
                    Text(saveError).foregroundStyle(PaperTheme.crimson).font(.callout)
                }
                Button(action: save) {
                    Text(kind == .chore ? "ADD CHORE" : "ADD LIFE TASK")
                        .font(PrecisionType.monoReadout.weight(.bold))
                        .foregroundStyle(PaperTheme.accentInk)
                        .frame(maxWidth: .infinity).frame(height: 48)
                        .background(kind == .chore ? PaperTheme.completionFill : PaperTheme.navigationFill, in: RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                .disabled(cleanTitle.isEmpty)
                .opacity(cleanTitle.isEmpty ? 0.55 : 1)
                .padding(16).background(PaperTheme.canvas)
            }
        }
        .disabled(saving)
        .interactiveDismissDisabled(saving)
        .onAppear { titleFocused = true }
    }

    private var options: some View {
        let dateBinding = Binding<Date>(
            get: { selectedDate },
            set: { newDate in
                manualDateSet = true
                pickedDate = newDate
                if Calendar.current.isDateInToday(newDate) {
                    whenChoice = .today
                } else if Calendar.current.isDateInTomorrow(newDate) {
                    whenChoice = .tomorrow
                } else {
                    whenChoice = .pickDate
                }
            }
        )
        return VStack(alignment: .leading, spacing: 12) {
            DatePicker("DUE DATE", selection: dateBinding, displayedComponents: .date)
                .datePickerStyle(.compact)
            Toggle("DUE TIME", isOn: $useDueTime)
            if useDueTime {
                DatePicker("TIME", selection: $dueTimeDate, displayedComponents: .hourAndMinute)
            }
            if kind == .chore {
                Text("REPEAT")
                segments(["once", "weekly", "daily"], selected: repeatMode,
                         label: { $0 == "once" ? "ONE-TIME" : $0 }) { repeatMode = $0 }
            }
            Text("TIMER")
            segments([0, 5, 15, 30], selected: durationMinutes,
                     label: { $0 == 0 ? "OFF" : "\($0)M" }) { durationMinutes = $0 }
            if kind == .chore { Toggle("PHOTO PROOF", isOn: $requirePhoto) }
            TextField("NOTES", text: $notes, axis: .vertical)
                .lineLimit(2...5).padding(12).background(PaperTheme.editorField)
        }
        .tint(PaperTheme.sage)
    }

    private func segments<Value: Hashable>(_ values: [Value], selected: Value,
                                            label: @escaping (Value) -> String,
                                            select: @escaping (Value) -> Void) -> some View {
        HStack(spacing: pixel) {
            ForEach(values, id: \.self) { value in
                let active = value == selected
                Button { select(value) } label: {
                    Text(label(value).uppercased())
                        .font(PrecisionType.eyebrow).lineLimit(1).minimumScaleFactor(0.75)
                        .foregroundStyle(active ? PaperTheme.activeBlockInk : PaperTheme.ink)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(active ? PaperTheme.activeBlockBg : PaperTheme.card)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(pixel).background(PaperTheme.hairline)
    }

    private func flag(_ label: String, active: Bool, color: Color, fill: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if active { Image(systemName: "checkmark").accessibilityHidden(true) }
                Text(label)
            }
            .foregroundStyle(active ? PaperTheme.accentInk : color)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(active ? fill : PaperTheme.card)
            .overlay(Rectangle().strokeBorder(PaperTheme.hairline, lineWidth: pixel))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
