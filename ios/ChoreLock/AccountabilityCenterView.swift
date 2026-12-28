import SwiftUI
import UIKit

struct AccountabilityCenterCard: View {
    let status: StatusResponse
    let tardyItems: [TardyItem]
    let onPrimaryAction: (TardyItem) -> Void
    let onSnooze: (TardyItem, String) -> Void
    let onOpenHistory: () -> Void
    var onOpenOffDay: (() -> Void)? = nil
    var overdueOnly = false

    @State private var expanded = true
    @State private var showAllOverdue = false

    private var tint: Color {
        if !tardyItems.isEmpty || status.isPhoneLocked || status.presenceState?.code == "restricted" {
            return PaperTheme.crimson
        }
        if status.presenceState?.code == "grace" {
            return PaperTheme.amber
        }
        if status.presenceState?.code == "cleared" || status.isRequirementsMet {
            return PaperTheme.sage
        }
        return PaperTheme.muted
    }

    private var presenceLabel: String {
        if let presence = status.presenceState, !presence.label.isEmpty {
            return presence.label
        }
        return status.unlock?.reason ?? "Ready"
    }

    private var presenceDetail: String {
        guard let presence = status.presenceState else { return "" }
        var detail = presence.detail.trimmingCharacters(in: .whitespacesAndNewlines)
        if let grace = presence.graceSecondsRemaining, grace > 0 {
            let minutes = max(1, (grace + 59) / 60)
            let graceText = "\(minutes)m grace remaining"
            detail = detail.isEmpty ? graceText : "\(detail) · \(graceText)"
        }
        return detail
    }

    private var visibleTardyItems: [TardyItem] {
        if showAllOverdue || tardyItems.count <= 3 { return tardyItems }
        return Array(tardyItems.prefix(3))
    }

    private func latenessSubtitle(for item: TardyItem) -> String {
        if item.daysOverdue >= 1 {
            return "\(item.daysOverdue)d overdue"
        }
        if item.minutesLate >= 60 {
            let h = item.minutesLate / 60
            let m = item.minutesLate % 60
            return "\(h)h \(m)m late"
        }
        if item.minutesLate > 0 {
            return "\(item.minutesLate)m late"
        }
        return item.isUrgent ? "Urgent" : "Past due"
    }

    var body: some View {
        VStack(spacing: 0) {
            if !overdueOnly {
                HStack(spacing: 10) {
                    PrecisionLED(color: tint)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(presenceLabel.uppercased()).font(PrecisionType.monoReadout)
                        if !presenceDetail.isEmpty {
                            Text(presenceDetail).font(.caption).foregroundStyle(PaperTheme.muted)
                        }
                    }
                    Spacer(minLength: 0)
                    if let onOpenOffDay {
                        PrecisionHardwareKey(title: status.offDayStatus?.activeToday == true ? "OFF DAY ON" : "OFF DAY", action: onOpenOffDay)
                    }
                    PrecisionHardwareKey(title: "HISTORY", action: onOpenHistory)
                }
                .padding(.horizontal, 16).padding(.vertical, 8)
                .precisionBand()
            }
            if !tardyItems.isEmpty {
                Button {
                    withAnimation(.easeOut(duration: 0.18)) { expanded.toggle() }
                } label: {
                    HStack(spacing: 8) {
                        PrecisionLED(color: PaperTheme.crimson)
                        Text("OVERDUE · \(tardyItems.count)").font(PrecisionType.monoReadout).tracking(0.6)
                        Spacer()
                        Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.caption.bold())
                    }
                    .foregroundStyle(PaperTheme.crimson)
                    .padding(.horizontal, 16).frame(minHeight: 44)
                    .precisionBand()
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(expanded ? "Expanded" : "Collapsed")
                if expanded {
                    ForEach(visibleTardyItems, id: \.uniqueKey) { item in overdueRow(item) }
                    if tardyItems.count > 3 {
                        Button {
                            withAnimation(.easeOut(duration: 0.18)) { showAllOverdue.toggle() }
                        } label: {
                            Text(showAllOverdue ? "SHOW FEWER" : "SHOW ALL \(tardyItems.count)")
                                .font(PrecisionType.monoSmall)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .precisionBand()
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func overdueRow(_ item: TardyItem) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).font(PrecisionType.rowTitle).fixedSize(horizontal: false, vertical: true)
                Text(latenessSubtitle(for: item).uppercased())
                    .font(PrecisionType.monoSmall).foregroundStyle(PaperTheme.crimson)
            }
            Spacer(minLength: 0)
            PrecisionHardwareKey(title: "OPEN") {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                onPrimaryAction(item)
            }
            .accessibilityLabel("Open \(item.title)")
            Menu {
                Button("1 hour") { onSnooze(item, "1h") }
                Button("3 hours") { onSnooze(item, "3h") }
                Button("Until 8 AM") { onSnooze(item, "until_8am") }
            } label: {
                PrecisionHardwareKey(title: "SNOOZE", action: {})
                    .allowsHitTesting(false)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Snooze \(item.title)")
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .precisionBand()
    }
}

struct ActivityHistorySheet: View {
    let events: [AuditEvent]

    @State private var filter: String = "all"

    private var filteredEvents: [AuditEvent] {
        switch filter {
        case "alerts":
            return events.filter { ev in
                ["presence", "lockout", "notification"].contains(ev.category.lowercased())
            }
        case "household":
            return events.filter { $0.category.lowercased() == "activity" }
        default:
            return events
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Filter", selection: $filter) {
                Text("All").tag("all")
                Text("Alerts & Lockout").tag("alerts")
                Text("Household").tag("household")
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            if filteredEvents.isEmpty {
                VStack(spacing: 10) {
                    AppIconBadge(systemName: "clock.arrow.circlepath", tint: PaperTheme.muted, size: 44)
                    Text("No history yet")
                        .font(.headline)
                        .foregroundColor(PaperTheme.ink)
                    Text(filter == "all"
                         ? "Presence, lockout, and household events will appear here."
                         : "No events match this filter yet.")
                        .font(.caption)
                        .foregroundColor(PaperTheme.muted)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
                .padding(28)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(filteredEvents) { event in
                            eventRow(event)
                        }
                    }
                    .padding(.bottom, 24)
                }
            }
        }
        .pagePaper(.teal)
        .navigationTitle("History")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func eventRow(_ event: AuditEvent) -> some View {
        HStack(alignment: .top, spacing: 10) {
            PrecisionLED(color: tintForCategory(event.category)).padding(.top, 6)

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(event.title)
                        .font(PrecisionType.rowTitle)
                        .foregroundColor(PaperTheme.ink)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Text(shortTimestamp(event.createdAt))
                        .font(PrecisionType.monoSmall)
                        .foregroundColor(PaperTheme.muted)
                        .lineLimit(1)
                }

                if !event.detail.isEmpty {
                    Text(event.detail)
                        .font(.caption)
                        .foregroundColor(PaperTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !actorLabel(event.actor).isEmpty {
                    Text(actorLabel(event.actor))
                        .font(PrecisionType.monoSmall)
                        .foregroundColor(PaperTheme.muted)
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .precisionBand()
    }

    private func tintForCategory(_ category: String) -> Color {
        switch category.lowercased() {
        case "presence": return PaperTheme.dustyBlue
        case "lockout": return PaperTheme.crimson
        case "notification": return PaperTheme.amber
        case "activity": return PaperTheme.sage
        default: return PaperTheme.muted
        }
    }

    private func actorLabel(_ actor: String) -> String {
        switch actor.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "LocalValue07X", "owner": return "LocalValue06X"
        case "LocalValue09X": return "LocalValue08X"
        case "assistant": return "Assistant"
        case "system", "chorelock": return "ChoreLock"
        case "": return ""
        default: return actor
        }
    }

    private static let isoFractionFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let localDateFormatters: [DateFormatter] = {
        let formats = [
            "yyyy-MM-dd'T'HH:mm:ss.SSSSSS",
            "yyyy-MM-dd'T'HH:mm:ss.SSS",
            "yyyy-MM-dd'T'HH:mm:ss",
            "yyyy-MM-dd HH:mm:ss",
        ]
        return formats.map { format in
            let f = DateFormatter()
            f.calendar = Calendar.current
            f.timeZone = TimeZone.current
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = format
            return f
        }
    }()

    private static let timeOnlyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar.current
        f.timeZone = TimeZone.current
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "h:mm a"
        return f
    }()

    private static let dateTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar.current
        f.timeZone = TimeZone.current
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMM d, h:mm a"
        return f
    }()

    private func parseDate(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let date = Self.isoFractionFormatter.date(from: trimmed) { return date }
        if let date = Self.isoFormatter.date(from: trimmed) { return date }
        let prefix19 = String(trimmed.prefix(19))
        for formatter in Self.localDateFormatters {
            if let date = formatter.date(from: trimmed) ?? formatter.date(from: prefix19) {
                return date
            }
        }
        return nil
    }

    private func shortTimestamp(_ raw: String) -> String {
        guard let date = parseDate(raw) else {
            return String(raw.prefix(16))
        }
        if Calendar.current.isDateInToday(date) {
            return Self.timeOnlyFormatter.string(from: date)
        }
        return Self.dateTimeFormatter.string(from: date)
    }
}
