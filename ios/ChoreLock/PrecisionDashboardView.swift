import SwiftUI
import EventKit
import UIKit

// One physical pixel on both 2x and 3x displays.
struct PrecisionRule: View {
    @Environment(\.pixelLength) private var pixel
    var body: some View { PaperTheme.hairline.frame(height: pixel) }
}

extension View {
    func precisionBand(_ fill: Color = PaperTheme.card) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .background(fill)
            .overlay(alignment: .bottom) { PrecisionRule() }
    }
}

struct PrecisionSectionHeading: View {
    let title: String
    let count: Int
    var stock: PaperTheme.Stock = .olive

    var body: some View {
        HStack {
            Text(title.uppercased()).tracking(1.2)
            Spacer()
            Text(String(format: "%02d", count))
        }
        .font(PrecisionType.eyebrow)
        .foregroundStyle(stock.ink)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(stock.tile)
        .overlay(alignment: .bottom) { PrecisionRule() }
        .accessibilityAddTraits(.isHeader)
    }
}

struct PrecisionChoreReadout {
    let text: String
    let color: Color

    init(_ chore: Chore, proof: ChoreProofState, projection: ProjectedChore? = nil,
         today: Bool = true, running: Bool = false) {
        let result = Self.state(chore, proof, projection, today, running)
        text = result.0
        color = result.1
    }

    private static func state(_ chore: Chore, _ proof: ChoreProofState, _ projection: ProjectedChore?,
                              _ today: Bool, _ running: Bool) -> (String, Color) {
        if projection?.completedToday ?? chore.completedToday {
            return (chore.requirePhoto ? "VERIFIED" : "COMPLETED", PaperTheme.sage)
        }
        if today && chore.requirePhoto {
            switch proof {
            case .checking: return ("CHECKING…", PaperTheme.amber)
            case .savedOnPhone: return ("SAVED ON PHONE · RETRY", PaperTheme.amber)
            case .needsAnotherAngle, .oneThingLeft: return ("RETAKE NEEDED", PaperTheme.crimson)
            case .verified: return ("VERIFIED", PaperTheme.sage)
            case .idle: break
            }
            if chore.hasBeforePhoto == true { return ("BEFORE SAVED", PaperTheme.amber) }
            if chore.lastAttempt?.passed == 0 { return ("RETAKE NEEDED", PaperTheme.crimson) }
        }
        if (projection?.planKind ?? chore.planKind) == "sweep" {
            let minutes = projection?.sweepMinutes ?? chore.sweepMinutes ?? 0
            return running ? ("TIMER RUNNING", PaperTheme.sage)
                : ("\(minutes > 0 ? minutes : 5):00 TIMER", PaperTheme.muted)
        }
        if today, let days = chore.daysOverdue, days > 0 {
            return ("\(days)D OVERDUE", PaperTheme.crimson)
        }
        if !chore.requirePhoto, let minutes = chore.durationMinutes, minutes > 0 {
            return ("\(minutes):00 TIMER", PaperTheme.muted)
        }
        let parts = (projection?.dueTime ?? chore.dueTime ?? "").split(separator: ":")
        if parts.count >= 2, let hour = Int(parts[0]), let minute = Int(parts[1]) {
            let time = String(format: "%d:%02d", (hour + 11) % 12 + 1, minute)
            return ("DUE \(time) \(hour < 12 ? "AM" : "PM")", PaperTheme.muted)
        }
        return (chore.requirePhoto ? "PHOTO REQUIRED" : (today ? "DUE TODAY" : "SCHEDULED"), PaperTheme.muted)
    }
}

struct PrecisionDashboardView: View {
    @ObservedObject var api: APIClient
    @ObservedObject var cal: CalendarManager
    @Binding var shopFilter: String
    let activeStoreName: String?
    let tardyItems: [TardyItem]
    let onTardyAction: (TardyItem) -> Void
    let onTardySnooze: (TardyItem, String) -> Void
    let onOpenHistory: () -> Void
    let onOpenScoreDetail: () -> Void
    let onOpenJournal: (String?) -> Void
    let onOpenSorting: () -> Void
    let onOpenChores: () -> Void
    let onPhotoTap: (Chore, Bool) -> Void
    let onOpenSettings: () -> Void
    let onOpenOffDay: () -> Void
    @Environment(\.pixelLength) private var pixel

    @State private var reviewingOverdue = false
    @State private var afterReview: (() -> Void)?

    var body: some View {
        // The parent has already reserved the dock and safe areas.
        GeometryReader { geometry in
            if let status = api.status {
                let event = nextEvent(status)
                let anchors = status.chores.filter { $0.dueToday && isDaily($0) && $0.requirePhoto }
                let available = max(0, geometry.size.height - (tardyItems.isEmpty ? 0 : 44))
                let needsDelayButton = status.presenceState?.canDelayUntil1pm == true
                let stripHeight = max(needsDelayButton ? 108 : 96, available * 0.14)
                let heroHeight = max(74, available * 0.16)
                let scoreHeight = max(96, available * 0.18)
                VStack(spacing: 0) {
                    instruments(status)
                        .frame(height: stripHeight)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(alignment: .bottom) { PrecisionRule() }
                    if !tardyItems.isEmpty {
                        overdueBar
                    }
                    hero(status, anchors: anchors, event: event, height: heroHeight)
                        .frame(height: heroHeight)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(alignment: .bottom) { PrecisionRule() }
                    scores(status)
                        .frame(height: scoreHeight)
                    destinations(status, event: event)
                        .frame(height: max(0, available - stripHeight - heroHeight - scoreHeight))
                }
            } else {
                HStack {
                    ProgressView()
                    Spacer()
                    settings
                }
                .padding(.horizontal, 16)
                .precisionBand()
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(PaperTheme.ink)
        .background { ParchmentSurface().ignoresSafeArea(edges: .top) }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $reviewingOverdue, onDismiss: {
            // Let the parent present the camera, journal or history after dismissal.
            afterReview?()
            afterReview = nil
        }) {
            List {
                if let status = api.status {
                    AccountabilityCenterCard(status: status, tardyItems: tardyItems,
                        onPrimaryAction: { item in
                            afterReview = { onTardyAction(item) }
                            reviewingOverdue = false
                        },
                        onSnooze: onTardySnooze,
                        onOpenHistory: {
                            afterReview = onOpenHistory
                            reviewingOverdue = false
                        },
                        onOpenOffDay: {
                            afterReview = onOpenOffDay
                            reviewingOverdue = false
                        },
                        overdueOnly: true)
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                        .buttonStyle(.plain)
                }
            }
            .listStyle(.plain)
            .presentationDragIndicator(.visible)
            .onChange(of: tardyItems.isEmpty) { _, empty in
                if empty { reviewingOverdue = false }
            }
        }
    }

    private var overdueBar: some View {
        Button { reviewingOverdue = true } label: {
            Text("OVERDUE (\(tardyItems.count)) · REVIEW")
                .font(PrecisionType.monoReadout.weight(.bold))
                .tracking(1)
                .lineLimit(1)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(PaperTheme.crimson)
        }
    }

    private func isDaily(_ chore: Chore) -> Bool {
        chore.category == "daily" || chore.scheduleType == "daily"
    }

    private var settings: some View {
        Button(action: onOpenSettings) {
            Image(systemName: "gearshape")
                .font(.system(size: 17, weight: .medium))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Settings")
    }

    private func instruments(_ s: StatusResponse) -> some View {
        let grace = s.presenceState?.graceSecondsRemaining ?? 0
        let minutes = (grace + 59) / 60
        let progress = Double(s.score?.dailyPoints ?? 0) / 100
        let isDelayed = s.presenceState?.code == "delayed"
        let isArmedAtHome = s.presenceState?.isManualHome == true
            || s.pacing.homeWiFiConfirmed == true
            || s.presenceState?.code == "grace"
            || s.presenceState?.code == "delayed"
            || s.presenceState?.code == "restricted"
        let led = s.isPhoneLocked ? PaperTheme.crimson : (isDelayed || grace > 0) ? PaperTheme.amber
            : s.isRequirementsMet ? PaperTheme.sage : PaperTheme.muted
        let label = s.presenceState?.label ?? s.unlock?.reason ?? "Ready"
        let readout = isDelayed ? "HOME · DELAYED UNTIL 1:00 PM"
            : grace > 0 ? "HOME · \(minutes) MIN UNTIL LOCK"
            : s.presenceState?.code == "cleared" && s.isAtHome == true ? "HOME · ALL CAUGHT UP" : label.uppercased()
        return VStack(spacing: 6) {
            HStack(spacing: 6) {
                PrecisionLED(color: led)
                Text(readout).font(PrecisionType.monoSmall).minimumScaleFactor(0.85)
                    .lineLimit(2)
                Spacer(minLength: 0)
                PrecisionHardwareKey(title: "HISTORY", action: onOpenHistory)
                homeButton(isArmedAtHome: isArmedAtHome)
                settings
            }
            .padding(.trailing, -10)
            HStack(spacing: 8) {
                if s.presenceState?.canDelayUntil1pm == true {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        Task { await api.delayEnforcementUntil1PM() }
                    } label: {
                        Text("DELAY → 1 PM")
                            .font(PrecisionType.monoSmall.weight(.bold))
                            .tracking(0.5)
                            .lineLimit(1)
                            .foregroundStyle(PaperTheme.ink)
                            .padding(.horizontal, 10)
                            .frame(height: 30)
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(PaperTheme.hairline, lineWidth: pixel))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Delay enforcement until 1 PM")
                }
                Spacer(minLength: 0)
                let offDayActive = s.offDayStatus?.activeToday == true
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    onOpenOffDay()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "bed.double.fill")
                            .font(.system(size: 10, weight: .semibold))
                        Text(offDayActive ? "OFF DAY: ON" : "OFF DAY")
                            .font(PrecisionType.monoSmall.weight(.bold))
                            .tracking(0.5)
                            .lineLimit(1)
                    }
                    .foregroundStyle(offDayActive ? PaperTheme.accentInk : PaperTheme.ink)
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(offDayActive ? PaperTheme.sage : Color.clear)
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(paperThemeBorder(offDayActive), lineWidth: pixel))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Off Day and Sick Day controls")
            }
            // The server's arrival grace interval is fifteen minutes.
            DotMatrixMeter(progress: grace > 0 ? Double(minutes) / 15 : progress,
                           rows: 2, columns: grace > 0 ? 15 : 20,
                           activeColor: grace > 0 ? PaperTheme.amber
                            : s.isRequirementsMet ? PaperTheme.sage : PaperTheme.dotActive,
                           dotSize: grace > 0 ? 7.5 : 7, spacing: 4.5)
                .accessibilityLabel(grace > 0 ? "Grace remaining" : "Daily progress")
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
    }

    private func homeButton(isArmedAtHome: Bool) -> some View {
        Button {
            guard !isArmedAtHome else { return }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            Task { await api.triggerManualHome() }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: isArmedAtHome ? "house.fill" : "house")
                    .font(.system(size: 12, weight: .semibold))
                Text("HOME")
                    .font(PrecisionType.monoSmall.weight(.bold))
                    .tracking(0.4)
            }
            .foregroundStyle(isArmedAtHome ? PaperTheme.sage : PaperTheme.ink)
            .padding(.horizontal, 7)
            .frame(height: 30)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(
                isArmedAtHome ? Color.clear : PaperTheme.hairline,
                lineWidth: pixel
            ))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isArmedAtHome)
        .accessibilityLabel("Check in at home")
    }

    private func hero(_ s: StatusResponse, anchors: [Chore], event: String, height: CGFloat) -> some View {
        let buttonSize = min(56, height * 0.6)
        let next = anchors.first { !$0.completedToday }
            ?? s.chores.first { $0.dueToday && !$0.completedToday && $0.planKind != "journal" }
        let overdue = s.journal.overdueDate ?? ""
        let done = s.chores.filter(\.completedToday).count
        return HStack(spacing: 18) {
            if let next {
                let timed = next.planKind == "sweep" || (next.durationMinutes ?? 0) > 0
                let state = PrecisionChoreReadout(next, proof: api.choreProofStates[next.id] ?? .idle,
                    running: (s.score?.sweepUntil ?? 0) > Int(Date().timeIntervalSince1970))
                heroLabel(next.title, detail: state.text, color: state.color)
                PrecisionShutterButton(style: next.requirePhoto ? .primaryOrange : timed ? .outlinePlay : .outlineCheck,
                    size: buttonSize, accessibilityText: next.requirePhoto ? "Verify \(next.title)" : "Open chores for \(next.title)") {
                    if next.requirePhoto {
                        onPhotoTap(next, next.requireBeforeAfter == true && next.hasBeforePhoto != true)
                    } else {
                        onOpenChores()
                    }
                }
                .disabled(next.requirePhoto && api.choreProofStates[next.id] == .checking)
            } else if !overdue.isEmpty || s.journal.dueNow ||
                        (s.journal.requiredTonight == true && s.journal.today.wordCount < 30) {
                heroLabel("Evening journal", detail: overdue.isEmpty ? "DUE TONIGHT" : "OVERDUE",
                          color: overdue.isEmpty ? PaperTheme.muted : PaperTheme.crimson)
                PrecisionShutterButton(style: .outlineCheck, size: buttonSize, accessibilityText: "Write journal") {
                    onOpenJournal(overdue.isEmpty ? nil : overdue)
                }
            } else if let item = tardyItems.first {
                heroLabel(item.title, detail: "OVERDUE", color: PaperTheme.crimson)
                PrecisionShutterButton(style: item.requirePhoto ? .primaryOrange : .outlineCheck,
                    size: buttonSize, accessibilityText: "Open \(item.title)") { onTardyAction(item) }
            } else if !s.isRequirementsMet && !s.remainingUnlockItems.isEmpty {
                heroLabel("Review chores", detail: "\(s.remainingUnlockItems.count) REMAINING", color: PaperTheme.muted)
                PrecisionShutterButton(style: .outlineCheck, size: buttonSize, accessibilityText: "Open chores", action: onOpenChores)
            } else {
                heroLabel("All caught up", detail: "\(done) TASKS COMPLETED · \(event)", color: PaperTheme.muted, complete: true)
            }
        }
        .padding(.horizontal, 16)
    }

    private func heroLabel(_ title: String, detail: String, color: Color, complete: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(complete ? "DAY COMPLETE" : "NEXT ACTION")
                .font(PrecisionType.eyebrow).tracking(1.4)
                .foregroundStyle(complete ? PaperTheme.sage : PaperTheme.muted)
            Text(title).font(.system(size: 26, weight: .bold)).tracking(-0.6)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(detail).font(PrecisionType.monoSmall).foregroundStyle(color).lineLimit(2).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func paperThemeBorder(_ active: Bool) -> Color {
        active ? Color.clear : PaperTheme.hairline
    }

    private func scores(_ status: StatusResponse) -> some View {
        let score = status.score
        let score100 = min(100, max(0, score?.dailyScore100 ?? score?.dailyPoints ?? 0))
        let momentum = status.effectiveMomentum30 ?? score?.momentum30
        let achieved = score100 >= 100
        return HStack(spacing: 0) {
            Button(action: onOpenScoreDetail) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text("TODAY").font(PrecisionType.eyebrow).tracking(1)
                        if status.offDayStatus?.activeToday == true {
                            Text((status.offDayStatus?.activeKind ?? "off_day") == "sick_day" ? "SICK DAY" : "OFF DAY")
                                .font(PrecisionType.eyebrow)
                                .foregroundStyle(PaperTheme.amber)
                        }
                    }
                    .foregroundStyle(achieved ? PaperTheme.sage : PaperTheme.amber)
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text("\(score100)").font(.system(size: 30, weight: .bold, design: .monospaced))
                        Text("/100").font(PrecisionType.monoReadout).foregroundStyle(PaperTheme.muted)
                    }
                    .lineLimit(1).minimumScaleFactor(0.75)
                    Text("Week \(score?.weeklyPoints ?? 0)/\(score?.weeklyTarget ?? 850)")
                        .font(PrecisionType.monoSmall)
                        .foregroundStyle(score?.weeklyPassed == true ? PaperTheme.sage : PaperTheme.muted)
                        .lineLimit(1)
                }
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background(achieved ? PaperTheme.completeFill : PaperTheme.goldenrod.opacity(0.13))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .overlay(alignment: .trailing) { PaperTheme.hairline.frame(width: pixel) }
            Button(action: onOpenScoreDetail) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("30-DAY MOMENTUM")
                        .font(PrecisionType.eyebrow)
                        .tracking(0.8)
                        .foregroundStyle(PaperTheme.muted)
                    Momentum30GridView(momentum: momentum, dotSize: 6, spacing: 3, columns: 10, showCaption: true)
                    if let rolling = momentum?.rolling5dAvg, rolling > 0 {
                        Text("5d avg \(rolling)/100")
                            .font(PrecisionType.monoSmall)
                            .foregroundStyle(PaperTheme.muted)
                    }
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .frame(minHeight: 0, maxHeight: .infinity)
        .overlay(alignment: .bottom) { PrecisionRule() }
    }

    private func scoreCell(_ title: String, points: Int, target: Int, passed: Bool? = nil) -> some View {
        let fraction = Double(points) / Double(max(1, target))
        let achieved = passed ?? (fraction >= 1)
        return Button(action: onOpenScoreDetail) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(PrecisionType.eyebrow).tracking(1).foregroundStyle(achieved ? PaperTheme.sage : PaperTheme.amber)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(points)").font(.system(size: 22, weight: .bold, design: .monospaced))
                    Text("/\(target)").font(PrecisionType.monoReadout).foregroundStyle(PaperTheme.muted)
                }
                .lineLimit(1).minimumScaleFactor(0.75)
                DotMatrixMeter(progress: fraction, rows: 2, columns: 10,
                               activeColor: achieved ? PaperTheme.sage : PaperTheme.dotActive,
                               dotSize: 5.5, spacing: 3.5)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(achieved ? PaperTheme.completeFill : PaperTheme.goldenrod.opacity(0.13))
            .contentShape(Rectangle())
        }
        .accessibilityLabel("\(title) score, \(points) of \(target)")
    }

    private func pair<L: View, R: View>(@ViewBuilder left: () -> L, @ViewBuilder right: () -> R) -> some View {
        HStack(spacing: 0) {
            left().frame(minWidth: 0, maxWidth: .infinity)
                .overlay(alignment: .trailing) { PaperTheme.hairline.frame(width: pixel) }
            right().frame(minWidth: 0, maxWidth: .infinity)
        }
        .frame(minHeight: 0, maxHeight: .infinity)
        .overlay(alignment: .bottom) { PrecisionRule() }
    }

    // Shared bento cells have a 78 pt minimum that exceeds the SE row budget.
    private func tile(_ section: PaperTheme.Destination, readout: String, ledColor: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(section.rawValue.uppercased())
                    .font(.system(size: 14, weight: .bold, design: .monospaced)).tracking(0.65)
                    .foregroundStyle(section.ink)
                Spacer(minLength: 0)
                if let ledColor {
                    PrecisionLED(color: ledColor)
                        .overlay(Circle().stroke(section.ink, lineWidth: 1.5))
                }
            }
            Text(readout).font(PrecisionType.monoReadout).foregroundStyle(section.ink)
                .lineLimit(2)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(section.tile, ignoresSafeAreaEdges: [])
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func destinations(_ s: StatusResponse, event: String) -> some View {
        let store = activeStoreName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let open = s.shoppingLists.flatMap(\.items).filter { !$0.checked }.count
        let shopping = store.isEmpty ? "\(open) OPEN ITEMS"
            : "AT \(store.uppercased()) · \(StoreMatcher.match(storeName: store, in: s).totalCount) ITEMS"
        let nights = s.score?.journalThisWeek ?? 0
        let overdue = s.journal.overdueDate ?? ""
        let journal = !overdue.isEmpty ? "OVERDUE" : nights >= 4 ? "DONE · \(nights)/4" : "\(4 - nights) LEFT THIS WEEK"
        let count = (s.triage?.chores.count ?? 0) + (s.triage?.todos?.count ?? 0)
        let due = s.maintenanceDue?.count ?? 0
        let unscheduled = s.chores.filter {
            $0.isMaintenance && ($0.scheduledDate ?? "").isEmpty && ($0.lastCompletedDate ?? "").isEmpty
        }.count
        let maintenance = due > 0 ? "\(due) DUE" : unscheduled > 0 ? "\(unscheduled) TO SCHEDULE" : "ALL SCHEDULED"
        return VStack(spacing: 0) {
            pair {
                NavigationLink {
                    ShoppingView(api: api, shopFilter: $shopFilter, activeStoreName: activeStoreName)
                } label: {
                    tile(.shopping, readout: shopping, ledColor: store.isEmpty ? nil : PaperTheme.sage)
                }
            } right: {
                Button { onOpenJournal(overdue.isEmpty ? nil : overdue) } label: {
                    tile(.journal, readout: journal,
                        ledColor: !overdue.isEmpty ? PaperTheme.crimson : nights >= 4 ? PaperTheme.sage : nil)
                }
            }
            pair {
                Button(action: onOpenSorting) {
                    tile(.unsorted, readout: "\(count) WAITING", ledColor: count > 0 ? PaperTheme.amber : nil)
                }
            } right: {
                NavigationLink { CalendarCardView(api: api, cal: cal) } label: {
                    tile(.calendar, readout: event)
                }
            }
            pair {
                NavigationLink { MaintenanceHubView(api: api) } label: {
                    tile(.maintenance, readout: maintenance, ledColor: due > 0 ? PaperTheme.crimson : nil)
                }
            } right: {
                NavigationLink { RecipesView(api: api) } label: {
                    tile(.recipes, readout: "\(s.recipes?.count ?? 0) SAVED")
                }
            }
            pair {
                NavigationLink { FinancesView(api: api) } label: {
                    tile(.spending, readout: String(format: "$%.2f THIS MONTH", s.finances?.monthExpense ?? 0))
                }
            } right: {
                NavigationLink { DocumentsView(api: api) } label: {
                    tile(.documents, readout: "\(s.documents?.count ?? 0) FILES")
                }
            }
        }
    }

    private func nextEvent(_ s: StatusResponse) -> String {
        let now = Date()
        let calendar = Calendar.current
        let iso = ISO8601DateFormatter()
        let local = DateFormatter()
        local.locale = Locale(identifier: "en_US_POSIX")
        var events: [(date: Date, title: String, allDay: Bool)] = []
        for event in s.calendarEvents ?? [] where !event.isHoliday {
            local.dateFormat = event.startIso.count <= 10 ? "yyyy-MM-dd" : "yyyy-MM-dd'T'HH:mm:ss"
            if let date = iso.date(from: event.startIso) ?? local.date(from: String(event.startIso.prefix(19))) {
                events.append((date, event.title, event.isAllDay))
            }
        }
        for event in cal.events where !cal.isHolidayEvent(event) {
            if let date = event.startDate { events.append((date, event.title ?? "Event", event.isAllDay)) }
        }
        guard let next = events.filter({ $0.date >= now || ($0.allDay && calendar.isDateInToday($0.date)) })
            .min(by: { $0.date < $1.date }) else { return "NO UPCOMING" }
        let when = calendar.isDateInToday(next.date)
            ? (next.allDay ? "Today" : next.date.formatted(date: .omitted, time: .shortened))
            : next.date.formatted(.dateTime.month(.abbreviated).day())
        return "\(when) · \(next.title)".uppercased()
    }
}
