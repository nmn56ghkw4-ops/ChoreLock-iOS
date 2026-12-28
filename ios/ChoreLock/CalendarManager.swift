import EventKit
import Foundation

/// Two-way Apple Calendar sync using native EventKit.
@MainActor
final class CalendarManager: ObservableObject {
    @Published var events: [EKEvent] = []
    @Published var hasAccess = false
    @Published var statusMessage: String? = nil

    private let store = EKEventStore()

    func requestAccessAndLoad() async {
        do {
            let granted = try await store.requestFullAccessToEvents()
            hasAccess = granted
            if granted {
                loadEvents()
            } else {
                statusMessage = "Calendar access denied in iOS Settings."
            }
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func loadUpcomingEvents() {
        loadEvents()
    }

    func loadEvents() {
        let cal = Calendar.current
        let start = cal.date(byAdding: .month, value: -2, to: Date()) ?? Date()
        let end = cal.date(byAdding: .month, value: 12, to: Date()) ?? Date()
        let pred = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        events = store.events(matching: pred).sorted { $0.startDate < $1.startDate }
    }

    func isHolidayEvent(_ ev: EKEvent) -> Bool {
        let calTitle = ev.calendar.title.lowercased()
        if calTitle.contains("holiday") || ev.calendar.type == .subscription {
            return true
        }
        return false
    }

    func addEvent(title: String, startDate: Date, isAllDay: Bool, location: String, notes: String) -> Bool {
        guard hasAccess else { return false }
        let ev = EKEvent(eventStore: store)
        ev.title = title
        ev.startDate = startDate
        ev.endDate = isAllDay ? startDate : startDate.addingTimeInterval(3600)
        ev.isAllDay = isAllDay
        ev.location = location.isEmpty ? nil : location
        ev.notes = notes.isEmpty ? nil : notes
        ev.calendar = store.defaultCalendarForNewEvents
        do {
            try store.save(ev, span: .thisEvent)
            loadEvents()
            return true
        } catch {
            statusMessage = "Could not save event: \(error.localizedDescription)"
            return false
        }
    }

    func updateEvent(_ ev: EKEvent, title: String, startDate: Date, isAllDay: Bool, location: String, notes: String) -> Bool {
        guard hasAccess, ev.calendar.allowsContentModifications else { return false }
        ev.title = title
        ev.startDate = startDate
        ev.endDate = isAllDay ? startDate : startDate.addingTimeInterval(3600)
        ev.isAllDay = isAllDay
        ev.location = location.isEmpty ? nil : location
        ev.notes = notes.isEmpty ? nil : notes
        do {
            try store.save(ev, span: .thisEvent)
            loadEvents()
            return true
        } catch {
            return false
        }
    }

    func deleteEvent(_ ev: EKEvent) -> Bool {
        guard hasAccess, ev.calendar.allowsContentModifications else { return false }
        do {
            try store.remove(ev, span: .thisEvent)
            loadEvents()
            return true
        } catch {
            return false
        }
    }
}
