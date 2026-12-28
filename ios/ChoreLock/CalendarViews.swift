import EventKit
import SwiftUI
import UserNotifications

/// Unified event merging Shared Server Events (visible/editable by LocalValue08X) and Apple Calendar (EventKit).
struct UnifiedCalendarEvent: Identifiable {
    let id: String
    let serverId: Int?
    let ekEvent: EKEvent?
    let title: String
    let startDate: Date
    let isAllDay: Bool
    let location: String
    let notes: String
    let isHoliday: Bool
    let addedBy: String

    var isWritable: Bool {
        if isHoliday { return false }
        if serverId != nil { return true }
        return ekEvent?.calendar.allowsContentModifications ?? false
    }
}

struct CalendarCardView: View {
    @ObservedObject var api: APIClient
    @ObservedObject var cal: CalendarManager

    @State private var showMonthGrid = true
    @State private var showHolidays = true
    @State private var displayedMonth: Date = Date()

    // Zoomed-in Day Pop-out (not a new page!)
    @State private var selectedDay: Date? = nil
    @State private var popoutDragX: CGFloat = 0

    // Event detail / edit / convert / quick-add sheets
    @State private var inspectingEvent: UnifiedCalendarEvent? = nil
    @State private var editingEvent: UnifiedCalendarEvent? = nil
    @State private var convertingEvent: UnifiedCalendarEvent? = nil
    @State private var addEventDate: Date? = nil
    @State private var quickAddKind: QuickAddKind? = nil
    @State private var askContext: AssistantContext? = nil

    enum QuickAddKind: Identifiable {
        case reminder(Date)
        case todo
        case chore
        var id: String {
            switch self {
            case .reminder: return "reminder"
            case .todo: return "todo"
            case .chore: return "chore"
            }
        }
    }

    private let calendar = Calendar.current
    private let weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    private var allEvents: [UnifiedCalendarEvent] {
        var result: [UnifiedCalendarEvent] = []
        var seenKeys: Set<String> = []
        let isoFmt = ISO8601DateFormatter()

        // 1. Shared server events (synced with LocalValue08X)
        for se in api.status?.calendarEvents ?? [] {
            let dt = isoFmt.date(from: se.startIso) ?? parseShortDate(se.startIso) ?? Date()
            let key = "\(se.title.lowercased())|\(dayKey(dt))"
            seenKeys.insert(key)
            result.append(UnifiedCalendarEvent(
                id: "srv-\(se.id)",
                serverId: se.id,
                ekEvent: nil,
                title: se.title,
                startDate: dt,
                isAllDay: se.isAllDay,
                location: se.location,
                notes: se.notes,
                isHoliday: se.isHoliday,
                addedBy: se.addedBy
            ))
        }

        // 2. Apple Calendar events
        for ev in cal.events {
            let title = ev.title ?? "Event"
            let key = "\(title.lowercased())|\(dayKey(ev.startDate))"
            if seenKeys.contains(key) { continue }
            result.append(UnifiedCalendarEvent(
                id: "ek-\(ev.eventIdentifier ?? UUID().uuidString)-\(ev.startDate.timeIntervalSince1970)",
                serverId: nil,
                ekEvent: ev,
                title: title,
                startDate: ev.startDate,
                isAllDay: ev.isAllDay,
                location: ev.location ?? "",
                notes: ev.notes ?? "",
                isHoliday: cal.isHolidayEvent(ev),
                addedBy: "Apple Calendar"
            ))
        }

        let filtered = showHolidays ? result : result.filter { !$0.isHoliday }
        return filtered.sorted { $0.startDate < $1.startDate }
    }

    var body: some View {
        ZStack {

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 16) {
                        if !cal.hasAccess {
                            HStack {
                                Text("Connect Apple Calendar for two-way sync")
                                    .font(.caption).foregroundColor(PaperTheme.muted)
                                Spacer()
                                Button("Connect") { Task { await cal.requestAccessAndLoad() } }
                                    .font(.caption.bold())
                                    .buttonStyle(.borderedProminent)
                                    .tint(PaperTheme.amber)
                            }
                            .padding(12)
                            .background(PaperTheme.card)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(PaperTheme.cardBorder))
                            .cornerRadius(12)
                        }

                        if showMonthGrid {
                            monthGridView
                        } else {
                            agendaOnlyView(proxy: proxy)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                }
            }

            // Zoomed-in Day Pop-Out (NOT a new page; rounded corners, X top-left, swipe-from-left to dismiss)
            if let day = selectedDay {
                Color.black.opacity(0.42)
                    .ignoresSafeArea()
                    .onTapGesture { dismissPopout() }

                dayPopoutCard(for: day)
                    .offset(x: max(0, popoutDragX))
                    .gesture(
                        DragGesture(minimumDistance: 20)
                            .onChanged { val in
                                if val.translation.width > 0 {
                                    popoutDragX = val.translation.width
                                }
                            }
                            .onEnded { val in
                                if val.translation.width > 80 {
                                    dismissPopout()
                                } else {
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                        popoutDragX = 0
                                    }
                                }
                            }
                    )
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.85), value: selectedDay != nil)
        .destinationPaper(.calendar)
        .navigationTitle("Calendar")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                // Toggle Holidays on/off
                Button {
                    showHolidays.toggle()
                } label: {
                    Image(systemName: showHolidays ? "star.fill" : "star.slash")
                        .foregroundColor(showHolidays ? PaperTheme.amber : PaperTheme.muted)
                }

                // Toggle Month Grid vs Scheduled-Dates-Only Agenda View
                Button {
                    showMonthGrid.toggle()
                } label: {
                    Image(systemName: showMonthGrid ? "list.bullet" : "calendar")
                        .foregroundColor(PaperTheme.ink)
                }

                Button {
                    askContext = AssistantContext(kind: "global", itemId: nil, label: "")
                } label: {
                    Image(systemName: "wand.and.stars")
                        .foregroundColor(PaperTheme.accent)
                }

                Button {
                    addEventDate = selectedDay ?? Date()
                } label: {
                    Image(systemName: "plus")
                        .foregroundColor(PaperTheme.terracotta)
                }
            }
        }
        .task { await cal.requestAccessAndLoad() }
        .sheet(item: $inspectingEvent) { ev in
            EventDetailSheet(
                event: ev,
                onConvert: {
                    inspectingEvent = nil
                    convertingEvent = ev
                },
                onEdit: {
                    inspectingEvent = nil
                    editingEvent = ev
                },
                onDelete: {
                    deleteUnifiedEvent(ev)
                    inspectingEvent = nil
                }
            )
        }
        .sheet(item: $convertingEvent) { ev in
            ConvertCalendarEventSheet(api: api, cal: cal, event: ev)
        }
        .sheet(item: $editingEvent) { ev in
            EventEditorSheet(
                initialDate: ev.startDate,
                existing: ev,
                onSave: { title, date, isAllDay, location, notes in
                    saveEditedEvent(ev, title: title, date: date, isAllDay: isAllDay, location: location, notes: notes)
                    editingEvent = nil
                }
            )
        }
        .sheet(isPresented: Binding(
            get: { addEventDate != nil },
            set: { if !$0 { addEventDate = nil } }
        )) {
            EventEditorSheet(
                initialDate: addEventDate ?? Date(),
                existing: nil,
                onSave: { title, date, isAllDay, location, notes in
                    createNewEvent(title: title, date: date, isAllDay: isAllDay, location: location, notes: notes)
                    addEventDate = nil
                }
            )
        }
        .sheet(item: $quickAddKind) { kind in
            QuickRouteAddSheet(kind: kind, api: api)
        }
        .sheet(item: $askContext) { ctx in
            AskChoreLockSheet(api: api, context: ctx)
        }
    }

    // MARK: - Month Grid View

    private var monthGridView: some View {
        let days = daysInMonthGrid(for: displayedMonth)
        return VStack(spacing: 12) {
            HStack {
                Button {
                    displayedMonth = calendar.date(byAdding: .month, value: -1, to: displayedMonth) ?? displayedMonth
                } label: {
                    Image(systemName: "chevron.left").font(.headline).foregroundColor(PaperTheme.ink)
                }
                Spacer()
                Text(displayedMonth.formatted(.dateTime.month(.wide).year()))
                    .font(.title3.bold())
                    .foregroundColor(PaperTheme.ink)
                Spacer()
                Button {
                    displayedMonth = calendar.date(byAdding: .month, value: 1, to: displayedMonth) ?? displayedMonth
                } label: {
                    Image(systemName: "chevron.right").font(.headline).foregroundColor(PaperTheme.ink)
                }
            }
            .padding(.horizontal, 4)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(weekdays, id: \.self) { w in
                    Text(w)
                        .font(.caption2.bold())
                        .foregroundColor(PaperTheme.muted)
                        .frame(maxWidth: .infinity)
                }

                ForEach(Array(days.enumerated()), id: \.offset) { _, dateOpt in
                    if let d = dateOpt {
                        let dayEvents = events(on: d)
                        let isToday = calendar.isDateInToday(d)
                        Button {
                            popoutDragX = 0
                            selectedDay = d
                        } label: {
                            VStack(spacing: 4) {
                                Text("\(calendar.component(.day, from: d))")
                                    .font(.subheadline.weight(isToday ? .bold : .medium))
                                    .foregroundColor(isToday ? .white : PaperTheme.ink)
                                    .frame(width: 26, height: 26)
                                    .background(isToday ? PaperTheme.terracotta : Color.clear)
                                    .clipShape(Circle())

                                HStack(spacing: 3) {
                                    ForEach(dayEvents.prefix(3)) { ev in
                                        Circle()
                                            .fill(ev.isHoliday ? PaperTheme.amber : PaperTheme.sage)
                                            .frame(width: 5, height: 5)
                                    }
                                }
                                .frame(height: 6)
                            }
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .padding(.vertical, 4)
                            .background(PaperTheme.card)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(isToday ? PaperTheme.terracotta : PaperTheme.cardBorder))
                            .cornerRadius(10)
                        }
                    } else {
                        Color.clear.frame(minHeight: 54)
                    }
                }
            }
        }
    }

    // MARK: - Zoomed-in Day Pop-Out Card (X top-left, rounded corners, swipe-right to dismiss)

    private func dayPopoutCard(for day: Date) -> some View {
        let dayEvents = events(on: day)
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Button { dismissPopout() } label: {
                    Image(systemName: "xmark")
                        .font(.subheadline.bold())
                        .foregroundColor(PaperTheme.ink)
                        .frame(width: 32, height: 32)
                        .background(PaperTheme.canvas)
                        .clipShape(Circle())
                }
                Spacer()
                Text(day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    .font(.headline)
                    .foregroundColor(PaperTheme.ink)
                Spacer()
                Button { addEventDate = day } label: {
                    Image(systemName: "plus")
                        .font(.subheadline.bold())
                        .foregroundColor(.white)
                        .frame(width: 32, height: 32)
                        .background(PaperTheme.terracotta)
                        .clipShape(Circle())
                }
            }

            Divider()

            if dayEvents.isEmpty {
                Text("No events scheduled.")
                    .font(.subheadline)
                    .foregroundColor(PaperTheme.muted)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 32)
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(dayEvents) { ev in
                            HStack(alignment: .center, spacing: 8) {
                                Button {
                                    inspectingEvent = ev
                                } label: {
                                    HStack(alignment: .top, spacing: 10) {
                                        RoundedRectangle(cornerRadius: 3)
                                            .fill(ev.isHoliday ? PaperTheme.amber : PaperTheme.sage)
                                            .frame(width: 4)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(ev.title)
                                                .font(.headline)
                                                .foregroundColor(PaperTheme.ink)
                                                .multilineTextAlignment(.leading)
                                            Text(ev.isAllDay ? "All day" : ev.startDate.formatted(date: .omitted, time: .shortened))
                                                .font(.caption)
                                                .foregroundColor(PaperTheme.muted)
                                            if !ev.location.isEmpty {
                                                Label(ev.location, systemImage: "mappin.and.ellipse")
                                                    .font(.caption)
                                                    .foregroundColor(PaperTheme.dustyBlue)
                                                    .lineLimit(1)
                                            }
                                        }
                                        Spacer(minLength: 4)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if !ev.isHoliday {
                                    PrecisionOverflowMenu(title: ev.title) {
                                        eventActionMenuItems(for: ev)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(12)
                            .background(PaperTheme.canvas)
                            .cornerRadius(12)
                            .contextMenu {
                                if !ev.isHoliday {
                                    eventActionMenuItems(for: ev)
                                }
                            }
                        }
                    }
                }
                .frame(maxHeight: 340)
            }
        }
        .padding(20)
        .liquidGlassCard(cornerRadius: 16)
        .padding(.horizontal, 22)
    }

    // MARK: - Agenda View (Only dates with scheduled events; press-and-hold adds Event / Reminder / To-Do / Chore)

    private func agendaOnlyView(proxy: ScrollViewProxy) -> some View {
        let grouped = Dictionary(grouping: allEvents) { calendar.startOfDay(for: $0.startDate) }
        let sortedDates = grouped.keys.sorted()
        let todayStart = calendar.startOfDay(for: Date())
        let scrollTarget = sortedDates.first(where: { $0 >= todayStart }) ?? sortedDates.last

        return VStack(spacing: 14) {
            if sortedDates.isEmpty {
                VStack(spacing: 10) {
                    Text("No scheduled events.")
                        .font(.subheadline)
                        .foregroundColor(PaperTheme.muted)
                }
                .frame(maxWidth: .infinity, minHeight: 160)
                .background(PaperTheme.card)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(PaperTheme.cardBorder))
                .cornerRadius(16)
                .contextMenu { agendaPressHoldMenu(for: Date()) }
            } else {
                ForEach(sortedDates, id: \.self) { day in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                            .font(.subheadline.bold())
                            .foregroundColor(calendar.isDateInToday(day) ? PaperTheme.sage : PaperTheme.terracotta)

                        ForEach(grouped[day] ?? []) { ev in
                            HStack(spacing: 8) {
                                Button {
                                    inspectingEvent = ev
                                } label: {
                                    HStack {
                                        Circle()
                                            .fill(ev.isHoliday ? PaperTheme.amber : PaperTheme.sage)
                                            .frame(width: 8, height: 8)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(ev.title)
                                                .font(.headline)
                                                .foregroundColor(PaperTheme.ink)
                                                .multilineTextAlignment(.leading)
                                            Text(ev.isAllDay ? "All day" : ev.startDate.formatted(date: .omitted, time: .shortened))
                                                .font(.caption).foregroundColor(PaperTheme.muted)
                                        }
                                        Spacer(minLength: 4)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if !ev.isHoliday {
                                    PrecisionOverflowMenu(title: ev.title) {
                                        eventActionMenuItems(for: ev)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 6)
                            .contextMenu {
                                if !ev.isHoliday {
                                    eventActionMenuItems(for: ev)
                                }
                            }
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PaperTheme.card)
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(PaperTheme.cardBorder))
                    .cornerRadius(16)
                    .id(day)
                    .contextMenu { agendaPressHoldMenu(for: day) }
                }
            }
        }
        .onAppear {
            if let target = scrollTarget {
                DispatchQueue.main.async {
                    proxy.scrollTo(target, anchor: .top)
                }
            }
        }
    }

    @ViewBuilder
    private func eventActionMenuItems(for ev: UnifiedCalendarEvent) -> some View {
        Button { convertingEvent = ev } label: {
            Label("Make Task…", systemImage: "arrow.uturn.right.circle")
        }
        if ev.isWritable {
            Button { editingEvent = ev } label: {
                Label("Edit Event", systemImage: "pencil")
            }
            Divider()
            Button(role: .destructive) { deleteUnifiedEvent(ev) } label: {
                Label("Delete Event", systemImage: "trash")
            }
        }
        if ev.serverId != nil {
            Divider()
            Button {
                askContext = AssistantContext(kind: "event", itemId: ev.serverId, label: ev.title)
            } label: {
                Label("Ask ChoreLock…", systemImage: "wand.and.stars")
            }
        }
    }

    @ViewBuilder
    private func agendaPressHoldMenu(for day: Date) -> some View {
        Button { addEventDate = day } label: {
            Label("Event", systemImage: "calendar.badge.plus")
        }
        Button { quickAddKind = .reminder(day) } label: {
            Label("Reminder", systemImage: "bell.badge.plus")
        }
        Button { quickAddKind = .todo } label: {
            Label("Life Task", systemImage: "list.bullet")
        }
        Button { quickAddKind = .chore } label: {
            Label("Chore", systemImage: "checkmark.circle")
        }
    }

    // MARK: - Helpers

    private func dismissPopout() {
        selectedDay = nil
        popoutDragX = 0
    }

    private func events(on day: Date) -> [UnifiedCalendarEvent] {
        allEvents.filter { calendar.isDate($0.startDate, inSameDayAs: day) }
    }

    private func dayKey(_ d: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    private func parseShortDate(_ raw: String) -> Date? {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        if let d = df.date(from: String(raw.prefix(19))) { return d }
        df.dateFormat = "yyyy-MM-dd"
        return df.date(from: String(raw.prefix(10)))
    }

    private func daysInMonthGrid(for date: Date) -> [Date?] {
        guard let range = calendar.range(of: .day, in: .month, for: date),
              let firstOfMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: date)) else {
            return []
        }
        let firstWeekday = calendar.component(.weekday, from: firstOfMonth) - 1 // 0 = Sun
        var cells: [Date?] = Array(repeating: nil, count: firstWeekday)
        for day in range {
            if let d = calendar.date(byAdding: .day, value: day - 1, to: firstOfMonth) {
                cells.append(d)
            }
        }
        return cells
    }

    private func createNewEvent(title: String, date: Date, isAllDay: Bool, location: String, notes: String) {
        let iso = ISO8601DateFormatter().string(from: date)
        if cal.hasAccess {
            _ = cal.addEvent(title: title, startDate: date, isAllDay: isAllDay, location: location, notes: notes)
        }
        Task {
            await api.addCalendarEvent(title: title, startIso: iso, endIso: "", isAllDay: isAllDay, location: location, notes: notes)
        }
    }

    private func saveEditedEvent(_ ev: UnifiedCalendarEvent, title: String, date: Date, isAllDay: Bool, location: String, notes: String) {
        let iso = ISO8601DateFormatter().string(from: date)
        if let ek = ev.ekEvent {
            _ = cal.updateEvent(ek, title: title, startDate: date, isAllDay: isAllDay, location: location, notes: notes)
        }
        if let sid = ev.serverId {
            Task {
                await api.updateCalendarEvent(id: sid, title: title, startIso: iso, endIso: "", isAllDay: isAllDay, location: location, notes: notes)
            }
        }
    }

    private func deleteUnifiedEvent(_ ev: UnifiedCalendarEvent) {
        if let ek = ev.ekEvent {
            _ = cal.deleteEvent(ek)
        }
        if let sid = ev.serverId {
            Task { await api.deleteCalendarEvent(sid) }
        }
    }
}

// MARK: - Event Detail Sheet (Address, Time, Date, Notes, Convert, Edit, Delete)

struct EventDetailSheet: View {
    let event: UnifiedCalendarEvent
    let onConvert: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label(event.startDate.formatted(.dateTime.weekday(.wide).month(.wide).day().year()), systemImage: "calendar")
                    Label(event.isAllDay ? "All day" : event.startDate.formatted(date: .omitted, time: .shortened), systemImage: "clock.fill")
                    if !event.location.isEmpty {
                        Label(event.location, systemImage: "mappin.and.ellipse")
                    }
                }
                if !event.notes.isEmpty {
                    Section("Notes") {
                        Text(event.notes)
                    }
                }
                if !event.isHoliday {
                    Section("Actions") {
                        Button {
                            onConvert()
                        } label: {
                            Label("Make Task…", systemImage: "arrow.uturn.right.circle.fill")
                                .foregroundColor(PaperTheme.accent)
                                .fontWeight(.semibold)
                        }
                        if event.isWritable {
                            Button {
                                onEdit()
                            } label: {
                                Label("Edit Event", systemImage: "pencil")
                            }
                            Button(role: .destructive) {
                                onDelete()
                            } label: {
                                Label("Delete Event", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(PaperTheme.canvas.ignoresSafeArea())
            .navigationTitle(event.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Convert Calendar Event to Life Task or Chore Sheet

struct ConvertCalendarEventSheet: View {
    @ObservedObject var api: APIClient
    @ObservedObject var cal: CalendarManager
    let event: UnifiedCalendarEvent
    @Environment(\.dismiss) private var dismiss

    @State private var target: String = "life" // "life" | "chore"
    @State private var title: String
    @State private var notes: String
    @State private var priority: String = "normal" // "urgent" | "important" | "normal"
    @State private var slot: String
    @State private var useDueDate: Bool = true
    @State private var dueDate: Date
    @State private var includeTime: Bool
    @State private var dueTime: Date
    @State private var sharedWithLocalValue08X: Bool = false
    @State private var keepEvent: Bool = true
    @State private var isSubmitting: Bool = false

    init(api: APIClient, cal: CalendarManager, event: UnifiedCalendarEvent) {
        self.api = api
        self.cal = cal
        self.event = event
        _title = State(initialValue: event.title)
        let combinedNotes = [event.location, event.notes]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " — ")
        _notes = State(initialValue: combinedNotes)
        _dueDate = State(initialValue: event.startDate)
        _includeTime = State(initialValue: !event.isAllDay)
        _dueTime = State(initialValue: event.startDate)
        let hour = Calendar.current.component(.hour, from: event.startDate)
        if event.isAllDay {
            _slot = State(initialValue: "PM")
        } else if hour < 12 {
            _slot = State(initialValue: "AM")
        } else if hour < 15 {
            _slot = State(initialValue: "Lunch")
        } else {
            _slot = State(initialValue: "PM")
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Turn into", selection: $target) {
                        Text("Life Task").tag("life")
                        Text("Chore").tag("chore")
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Convert Calendar Event")
                }

                Section("Details") {
                    TextField("Title", text: $title)
                    TextField("Notes", text: $notes, axis: .vertical)
                        .lineLimit(2...4)

                    Picker("Priority", selection: $priority) {
                        Text("Urgent").tag("urgent")
                        Text("Important").tag("important")
                        Text("Normal").tag("normal")
                    }
                    .pickerStyle(.segmented)

                    if target == "life" {
                        Toggle(isOn: $sharedWithLocalValue08X) {
                            Label("Share with LocalValue08X", systemImage: "person.2.fill")
                        }
                        .tint(PaperTheme.sage)
                    }
                }

                Section("Schedule") {
                    Toggle("Set due date", isOn: $useDueDate)
                        .tint(PaperTheme.accent)
                    if useDueDate {
                        DatePicker("Date", selection: $dueDate, displayedComponents: .date)
                        Toggle("Include specific time", isOn: $includeTime)
                            .tint(PaperTheme.accent)
                        if includeTime {
                            DatePicker("Time", selection: $dueTime, displayedComponents: .hourAndMinute)
                        }
                    }

                    if target == "chore" {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Time slot")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(PaperTheme.muted)
                            HStack(spacing: 8) {
                                ForEach(TimeSlotStyle.allCases, id: \.rawValue) { style in
                                    let isSel = slot == style.rawValue
                                    Button {
                                        slot = style.rawValue
                                        includeTime = false
                                        if let slotDate = defaultTimeDate(for: style) {
                                            dueTime = slotDate
                                        }
                                    } label: {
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
                                        .cornerRadius(10)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }

                Section("Calendar Event") {
                    Toggle("Keep event on Calendar", isOn: $keepEvent)
                        .tint(PaperTheme.sage)
                }
            }
            .scrollContentBackground(.hidden)
            .background(PaperTheme.canvas.ignoresSafeArea())
            .navigationTitle("Convert Event")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(target == "chore" ? "Create Chore" : "Create Task") {
                        Task { await submitConversion() }
                    }
                    .fontWeight(.semibold)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSubmitting)
                }
            }
        }
    }

    private func defaultTimeDate(for style: TimeSlotStyle) -> Date? {
        let parts = style.defaultTime.split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]) else { return nil }
        return Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: dueDate)
    }

    private func submitConversion() async {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty, !isSubmitting else { return }
        isSubmitting = true
        defer { isSubmitting = false }

        let dateFmt = DateFormatter()
        dateFmt.dateFormat = "yyyy-MM-dd"
        dateFmt.locale = Locale(identifier: "en_US_POSIX")
        let isoDate = useDueDate ? dateFmt.string(from: dueDate) : ""

        let timeFmt = DateFormatter()
        timeFmt.dateFormat = "HH:mm"
        timeFmt.locale = Locale(identifier: "en_US_POSIX")
        let hhmm = (useDueDate && includeTime)
            ? timeFmt.string(from: dueTime)
            : (target == "chore" ? TimeSlotStyle.from(slot).defaultTime : "")

        if let serverId = event.serverId {
            let res = await api.convertCalendarEvent(
                serverId,
                target: target,
                title: trimmedTitle,
                notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
                priority: priority,
                slot: slot,
                dueDate: isoDate,
                dueTime: hhmm,
                sharedWithLocalValue08X: sharedWithLocalValue08X,
                keepEvent: keepEvent
            )
            if case .synced = res {
                if !keepEvent, let ek = event.ekEvent {
                    _ = cal.deleteEvent(ek)
                }
                dismiss()
            } else if res.didSucceedOrQueue {
                dismiss()
            }
        } else {
            // Apple Calendar-only event: create directly in Life or Chores
            let res: MutationResult
            if target == "chore" {
                res = await api.addChoreQuick(
                    title: trimmedTitle,
                    dueDate: isoDate,
                    dueTime: hhmm.isEmpty ? TimeSlotStyle.from(slot).defaultTime : hhmm,
                    requirePhoto: false,
                    note: notes.trimmingCharacters(in: .whitespacesAndNewlines),
                    isUrgent: priority == "urgent"
                )
            } else {
                let tier = priority == "urgent" ? "urgent" : (priority == "important" ? "important" : "todo")
                res = await api.addTodo(
                    title: trimmedTitle,
                    dueDate: isoDate,
                    tier: tier,
                    dateMode: "due",
                    dueTime: hhmm,
                    priority: priority,
                    notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
                    sharedWithLocalValue08X: sharedWithLocalValue08X,
                    parseNatural: false
                )
            }
            if case .synced = res {
                if !keepEvent, let ek = event.ekEvent {
                    _ = cal.deleteEvent(ek)
                }
                dismiss()
            } else if res.didSucceedOrQueue {
                dismiss()
            }
        }
    }
}

// MARK: - Event Editor Sheet

struct EventEditorSheet: View {
    let initialDate: Date
    let existing: UnifiedCalendarEvent?
    let onSave: (String, Date, Bool, String, String) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var date = Date()
    @State private var isAllDay = false
    @State private var location = ""
    @State private var notes = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $title)
                Toggle("All day", isOn: $isAllDay)
                DatePicker("Date", selection: $date, displayedComponents: isAllDay ? [.date] : [.date, .hourAndMinute])
                TextField("Address / Location", text: $location)
                TextField("Notes", text: $notes, axis: .vertical).lineLimit(3...6)
            }
            .navigationTitle(existing == nil ? "New Event" : "Edit Event")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(title.trimmingCharacters(in: .whitespacesAndNewlines), date, isAllDay, location, notes)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let e = existing {
                    title = e.title
                    date = e.startDate
                    isAllDay = e.isAllDay
                    location = e.location
                    notes = e.notes
                } else {
                    date = initialDate
                }
            }
        }
    }
}

// MARK: - Quick Route Add Sheet (Reminder / To-Do / Chore routed to their proper tabs, NEVER shown on Calendar)

struct QuickRouteAddSheet: View {
    let kind: CalendarCardView.QuickAddKind
    @ObservedObject var api: APIClient
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var reminderTime = Date().addingTimeInterval(3600)
    @State private var requirePhoto = false

    private var heading: String {
        switch kind {
        case .reminder: return "New Reminder"
        case .todo: return "New To-Do"
        case .chore: return "New Chore"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $title)
                if case .reminder = kind {
                    DatePicker("Remind at", selection: $reminderTime)
                }
                if case .chore = kind {
                    Toggle("Require photo verification", isOn: $requirePhoto)
                }
            }
            .navigationTitle(heading)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !t.isEmpty else { return }
                        switch kind {
                        case .reminder:
                            let content = UNMutableNotificationContent()
                            content.title = "Reminder"
                            content.body = t
                            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: reminderTime)
                            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "rem-\(UUID().uuidString)", content: content, trigger: trigger))
                            Task { await api.addTodo(title: t) }
                        case .todo:
                            Task { await api.addTodo(title: t) }
                        case .chore:
                            Task { await api.addChoreQuick(title: t, requirePhoto: requirePhoto) }
                        }
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
